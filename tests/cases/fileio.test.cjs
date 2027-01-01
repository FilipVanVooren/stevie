'use strict';
// File I/O with files that are big enough to matter.
//
// The existing cases read and write a handful of records; a user reports I/O
// errors while loading and saving a ±3300 line source file from an IDE card,
// where a single operation runs for seconds and crosses SAMS pages, index
// pages and thousands of disk sectors. These cases keep such a file openable
// and byte-identical after a round trip, and hold on to what the report turned
// up (docs/devs/file-io-diagnostics.md):
//
//   * line termination used to append its character to an 80-column line,
//     handing the DSR an 81-byte record for the DIS/VAR 80 length in the PAB;
//   * "I/O error code:" used to show whatever DSRLNK left in a register -
//     part of an address, or >00 when the DSR that reported the error was
//     walked past - instead of the status code in VDP PAB byte 1;
//   * saving restores the SAMS windows, so the highest page of the editor
//     buffer has to be put back afterwards.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, clearMessage, FILE_STATE} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/**
 * Lines in the "big" file: enough to cross the 1024-line index page and many
 * SAMS pages, at a record length that never fills a disk sector exactly.
 * js99er's DSR loses end-of-file on records whose length plus the count byte
 * divides 256 (31, 63, ...), which Stevie cannot tell from a broken file.
 *
 * STEVIE_TEST_BIG_LINES reproduces a file of a given size, e.g. the reported
 * TI Invaders source: STEVIE_TEST_BIG_LINES=3300 tests/run.sh fileio
 */
const LINES = Number(process.env.STEVIE_TEST_BIG_LINES || 1200);
const WIDTH = 41;

/** DSR status codes, from spectra2's equates/fio.equ (bits 5-7 of PAB byte 1). */
const IO_ERR = {noError: 0, writeProtected: 1, badOpen: 2, illegalOperation: 3,
                outOfSpace: 4, eof: 5, deviceError: 6, fileError: 7};

/** Records of the big file: distinct content, no trailing blanks. */
function bigFile(lines = LINES) {
    return Array.from({length: lines},
                      (_, i) => `LINE ${String(i + 1).padStart(5, '0')} * ${'x'.repeat(WIDTH - 17)}`
                                .padEnd(WIDTH, '.'));
}

/** Boot with DSK1 holding `files` and an empty, writable DSK2. */
function boot(files = {}) {
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles(files), DSK2: disk.emptyDiskImage()}});
}

/** Run until the write flush landed in the image, then read the file back. */
function savedRecords(machine, name, drive = 'DSK2') {
    disk.flushWrites(machine);
    machine.run(30);
    return disk.records(machine, name, {drive});
}

test('the file state addresses still match the assembler listing', () => {
    for (const [name, entry] of Object.entries(FILE_STATE)) {
        assert.equal(symbolAddress(entry.symbol), entry.address,
                     `harness FILE_STATE.${name} no longer points at ${entry.symbol}.`);
    }
});

test('a big file loads into the editor without an I/O error', () => {
    const machine = boot({BIGFILE: bigFile()});

    // Drive the open manually and POLL for the completion banner: the
    // banner is a one-shot overlay (pane.topline.oneshot.clearmsg wipes
    // column 50+ after a short delay), so a single post-settle read
    // races it - and before §26 the slot-tag redraw also ate its first
    // character on every status refresh.
    clearMessage(machine);
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type('DSK1.BIGFILE').run(5);
    machine.press('enter');
    let banner = '';
    for (let i = 0; i < 6000 && !banner; i++) {
        machine.run(1);
        const top = machine.screen()[0] || '';
        if (/Load done/i.test(top)) banner = top.trim();
        else if (/Index full/i.test(machine.text())) break;  // failure path
    }

    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Loading a big file must not report an I/O error.'));
    assert.ok(banner !== '',
              assertions.describe(machine, 'The top line must report the load.'));
    assert.match(banner, /Load done/i,
                 assertions.describe(machine, 'The top line must report the load.'));
    assert.equal(machine.fileState().lines, LINES,
                 assertions.describe(machine, `All ${LINES} records must reach the editor buffer.`));
});

test('a big file is written back record for record', () => {
    const source = bigFile();
    const machine = boot({BIGFILE: source});

    machine.openFile('DSK1.BIGFILE');
    machine.saveFile('DSK2.SAVED');

    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Saving a big file must not report an I/O error.'));
    assert.deepEqual(savedRecords(machine, 'SAVED'), source,
                     assertions.describe(machine, 'The saved file must hold the loaded records.'));
});

// Saving restores the SAMS windows, which restarts the editor buffer at its
// first page. The highest page in use has to be put back afterwards: packing a
// line that grew beyond its page allocates from there, and pointing it at a
// page that already holds lines overwrites them.
test('a save leaves the SAMS bookkeeping of the buffer alone', () => {
    const machine = boot({BIGFILE: bigFile(300)});
    const hipage = symbolAddress('edb.sams.hipage');
    assert.ok(hipage !== null, 'edb.sams.hipage is missing from the assembler listing.');

    machine.openFile('DSK1.BIGFILE');
    const loaded = machine.peek16(hipage);
    assert.ok(loaded > machine.peek16(symbolAddress('edb.sams.lopage')),
              assertions.describe(machine, '300 lines must span more than one SAMS page.'));

    machine.saveFile('DSK2.SAVED');

    assert.equal(machine.peek16(hipage), loaded,
                 assertions.describe(machine, 'A save must leave the highest page in use alone.'));
    assert.equal(machine.fileState().lines, 300,
                 assertions.describe(machine, 'All lines must still be in the buffer.'));

    machine.type('STILL EDITABLE');
    assert.match(machine.screen()[1], /STILL EDITABLE/,
                 assertions.describe(machine, 'The editor must still take text after a save.'));
});

// A save must not move the editor. It unpacks every record into row 0 of the
// frame buffer on its way through, and the exit used to jump to goto.toprow
// with a row offset of 0: the top line survived, but the cursor was reset to
// the top of the screen, column 0 (reported: "after saving you move to the
// top of screen or top of file"). View and cursor must be where the save
// found them.
test('a save keeps the cursor and the view where they were', () => {
    const machine = boot({BIGFILE: bigFile(200)});
    machine.openFile('DSK1.BIGFILE');

    const topline = symbolAddress('fb.topline');
    assert.ok(topline !== null, 'fb.topline is missing from the assembler listing.');

    // Walk into the file until the view has to scroll - the modes run from 24
    // to 60 rows, so a fixed number of presses cannot cover them all.
    for (let i = 0; i < 200 && machine.peek16(topline) === 0; i++) machine.press('down');
    for (let i = 0; i < 5; i++) machine.press('right');

    const before = {
        cursor: machine.cursor(),
        top: machine.peek16(topline),
        rows: machine.screen().slice(1)   // row 0 is the message pane: after
    };                                    // a save it shows the new filename
    assert.ok(before.top > 0, 'The view should have scrolled for this test.');

    machine.saveFile('DSK2.SAVED');
    clearMessage(machine);

    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Saving must not report an I/O error.'));
    assert.deepEqual(machine.cursor(), before.cursor,
                     assertions.describe(machine, 'The cursor jumped after the save.'));
    assert.equal(machine.peek16(topline), before.top,
                 assertions.describe(machine, 'The view jumped after the save.'));
    assert.deepEqual(machine.screen().slice(1), before.rows,
                     assertions.describe(machine, 'The editor view changed after the save.'));

    // And the editor still takes text where the cursor is.
    machine.type('STILL EDITABLE');
    assert.equal(machine.cursor().line, before.cursor.line,
                 assertions.describe(machine, 'Typing after a save must stay on the cursor\u2019s line.'));
});

// Block-to-clipboard carries the very same fb.keep.cursor exit as the save
// (edk.fb.clip.asm), but shipped untested (WIP-save-bugs.md follow-up #3):
// the copy unpacks every record into row 0 of the frame buffer, and without
// the keep-cursor restore the view and the cursor would jump exactly like the
// save bug did. Same contract as the save case above: view, cursor and text
// input position must survive the copy unchanged. Note which "clipboard" this
// exercises: ctrl+c copies into the IN-MEMORY clipboard (edb.block.copy,
// restored via fb.yxsave/fb.restore); the file-backed clip actions
// edk.act.fb.clip.save.1..3 carry the same keep-cursor exit but have no
// keymap binding, so they are unreachable from the keyboard (WIP-save-bugs.md
// follow-up 3 records this).
test('a block-to-clipboard keeps the cursor and the view where they were', () => {
    const machine = boot({BIGFILE: bigFile(200)});
    machine.openFile('DSK1.BIGFILE');

    const topline = symbolAddress('fb.topline');
    const m1 = symbolAddress('edb.block.m1');
    assert.ok(topline !== null, 'fb.topline is missing from the assembler listing.');
    assert.ok(m1 !== null, 'edb.block.m1 is missing from the assembler listing.');
    assert.equal(machine.peek16(m1), 0xffff, 'The block marker should start unset.');

    // Walk into the file until the view has to scroll, then place the cursor
    // off the left edge so a horizontal jump would also show up below.
    for (let i = 0; i < 200 && machine.peek16(topline) === 0; i++) machine.press('down');
    for (let i = 0; i < 5; i++) machine.press('right');
    assert.ok(machine.peek16(topline) > 0, 'The view should have scrolled for this test.');

    // Mark the block start here, extend a few lines down, then copy.
    machine.combo('ctrl+space').run(40);
    assert.notEqual(machine.peek16(m1), 0xffff,
                    'CTRL+SPACE must engage the block marker before the copy.');
    for (let i = 0; i < 4; i++) machine.press('down');

    // Geometry contract lives in the words fb.keep.cursor restores, not in
    // raw screen rows: ending block mode legitimately repaints the key-hint
    // bar and the marker glyphs, so a row-by-row compare would flag the mode
    // exit itself as movement. Cursor + fb.topline are exactly what the fix
    // rebuilds, and both jumping would be caught here just the same.
    const before = {
        cursor: machine.cursor(),
        top: machine.peek16(topline)
    };

    machine.combo('ctrl+c').run(80);      // copyblock_or_clipboard
    clearMessage(machine);

    assert.deepEqual(machine.cursor(), before.cursor,
                     assertions.describe(machine, 'The cursor jumped after the clip.'));
    assert.equal(machine.peek16(topline), before.top,
                 assertions.describe(machine, 'The view jumped after the clip.'));
    assert.doesNotMatch(machine.text(), /crashed/i, 'The copy must not crash the machine.');

    // Copying must leave the SOURCE intact: same record count afterwards.
    // This also pins the in-memory semantics - the reachable clipboard here
    // never touches a drive, so BIGFILE must still hold exactly its lines.
    assert.equal(disk.records(machine, 'BIGFILE', {drive: 'DSK1'}).length, 200,
                 assertions.describe(machine, 'The copy altered the source file.'));

    // And the editor still takes text where the cursor is.
    machine.type('STILL EDITABLE');
    assert.equal(machine.cursor().line, before.cursor.line,
                 'Typing after a clip must stay on the cursor\u2019s line.');
});

// Full-width lines are the shape that broke naive record handling (the
// 81-byte-record bug above); an exact 80-column round trip pins the writer
// against it, empty lines included.
test('full-width and empty lines round-trip intact', () => {
    const wide = Array.from({length: 6},
        (_, i) => `LINE ${i} `.padEnd(80, String.fromCharCode(65 + i)));
    const source = ['', wide[0], wide[1], '', wide[2]];

    const machine = boot({WIDE: source});
    machine.openFile('DSK1.WIDE');
    machine.saveFile('DSK2.SAVED');

    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Saving must not report an I/O error.'));
    assert.deepEqual(savedRecords(machine, 'SAVED'), source,
                     assertions.describe(machine, 'Full-width and empty lines must come back exactly.'));
});

// A record longer than the length in the PAB is an error on a real DSR; the
// emulated one silently truncates, so the check is on what Stevie hands over.
test('line termination keeps every record within the DIS/VAR 80 limit', () => {
    const wide = 'B'.repeat(80);
    const source = ['FIRST LINE', wide, 'LAST LINE'];
    const machine = boot({WIDE: source});

    machine.openFile('DSK1.WIDE');
    machine.saveFile('DSK2.WIDE', {lineTerm: true});

    const records = savedRecords(machine, 'WIDE');
    assert.ok(records, assertions.describe(machine, 'The save must produce a file.'));
    const tooLong = records.filter((record) => record.length > 80);
    assert.deepEqual(tooLong, [],
                     assertions.describe(machine,
                       `Records of ${tooLong.map((r) => r.length).join(', ')} bytes exceed the ` +
                       'DIS/VAR 80 record length the PAB declares.'));

    // The full-width line loses its terminator, not its last character.
    const lines = records.map((record) => record.endsWith('\r') ? record.slice(0, -1) : record);
    assert.deepEqual(lines, source,
                     assertions.describe(machine, 'Every line must be saved as it was loaded.'));
});

// What the DSR left in bits 5-7 of VDP PAB byte 1 is what Stevie stores in
// @fh.pabstat and shows after "I/O error code:". The byte itself cannot be
// compared here: Stevie closes the file after a failure, and closing writes a
// fresh opcode and mode into the PAB.
test('a failed load reports the status code the DSR reported', () => {
    const machine = boot({PRESENT: ['HELLO']});

    assert.throws(() => machine.openFile('DSK1.MISSING'), /Failed loading file/);

    const code = machine.ioErrorCode();
    assert.ok(code > 0 && code <= IO_ERR.fileError,
              assertions.describe(machine, `"I/O error code: ${code}" must be a DSR status code.`));
    assert.equal(machine.fileState().pabStatus, code,
                 assertions.describe(machine, 'The message must show the stored status code.'));
});

// Reading to end of file is the normal way a load ends, so a successful load
// leaves io.err.eof behind - and never the address byte of a PAB pointer.
// HISTORY is on by default, and the history write that follows a load would
// leave its own status in @fh.pabstat, so this case switches it off.
test('a finished load leaves the end-of-file status code', () => {
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskFiles(
                                           {STEVCFG: ['history = off'],
                                            SMALL: ['ONE', 'TWO']}),
                                        DSK2: disk.emptyDiskImage()}});

    machine.openFile('DSK1.SMALL');

    assert.equal(machine.fileState().pabStatus, IO_ERR.eof,
                 assertions.describe(machine,
                   `The last read must report ${IO_ERR.eof} (end of file), not ` +
                   machine.fileState().pabStatus));
});

test('a second failing load reports the same thing as the first', () => {
    const machine = boot({PRESENT: ['HELLO']});
    const seen = [];

    for (const attempt of [1, 2]) {
        try {
            machine.openFile('DSK1.MISSING');
            assert.fail(`attempt ${attempt} loaded a file that is not on the disk`);
        } catch (error) {
            assert.match(String(error.message), /Failed loading file/, String(error.message));
        }
        seen.push({code: machine.ioErrorCode(), message: machine.ioFailure()});
        machine.run(150);                 // let the one-shot clear the message
    }

    assert.deepEqual(seen[1], seen[0],
                     assertions.describe(machine, 'A repeated failure must not change what Stevie reports.'));
});

test('the editor still works after a file operation failed', () => {
    const machine = boot({PRESENT: ['HELLO']});

    try {
        machine.openFile('DSK1.MISSING');
    } catch (error) {
        assert.match(String(error.message), /Failed loading file/);
    }
    machine.run(150);

    machine.type('BACK TO WORK');
    assert.match(machine.screen().slice(1, 3).join('\n'), /BACK TO WORK/,
                 assertions.describe(machine, 'A failed load must not leave the editor frozen.'));
});

// The cursor can rest on the row just past the last line: fb.cursor.down and
// fb.cursor.bot stop there rather than clamping to the last line. Typing on it
// makes it a new line, but the crunch that writes the row back only appended
// data and repointed the index, so the line count never grew. A save walks
// lines 0..edb.lines, never reached the row, and the text was lost even though
// it sat on screen the whole time.
test('typing on the row below the last line survives a save', () => {
    const machine = boot({SRC: ['LINE ONE', 'LINE TWO']});

    machine.openFile('DSK1.SRC');
    const linesAddr = symbolAddress('edb.lines');
    assert.ok(linesAddr !== null, 'edb.lines is missing from the assembler listing.');
    assert.equal(machine.peek16(linesAddr), 2, 'Two records load as two counted lines.');

    // Step past the last line: the cursor stops on the empty row below it.
    machine.press('down').run(15);
    machine.press('down').run(15);
    assert.equal(machine.peek16(symbolAddress('fb.row')), 2,
                 'The cursor should rest one row past the counted lines.');

    machine.alphaLock(true).type('BELOW').run(20);
    machine.press('down').run(25);                 // crunches the dirty row

    machine.saveFile('DSK2.OUT');
    const saved = savedRecords(machine, 'OUT');
    assert.deepEqual(saved, ['LINE ONE', 'LINE TWO', 'BELOW'],
                     assertions.describe(machine, 'The new last line must reach the file.'));
});

test('rename-save lands the new name and leaves the original untouched', () => {
    const SEED = ['RENAME SEED ONE', 'RENAME SEED TWO'];
    const machine = boot({ALPHA: SEED});
    machine.openFile('DSK1.ALPHA');                     // opens under its own name
    machine.alphaLock(true).type('MARKER-R').run(20);   // dirty the buffer

    machine.saveFile('DSK1.GAMMA');                     // UI-driven save-as path
    disk.flushWrites(machine);

    // The new name landed WITH the edit...
    const recsG = disk.records(machine, 'GAMMA');
    assert.ok(recsG.some(r => r.includes('RENAME SEED ONE')) &&
              recsG.some(r => r.includes('MARKER-R')),
              `GAMMA must carry the buffer content, got ${JSON.stringify(recsG)}`);
    // ...the original file on disk is untouched (the load-time copy, never
    // re-saved by the rename)... ...
    assert.deepEqual(disk.records(machine, 'ALPHA'), SEED,
                     assertions.describe(machine, 'Rename-save must not touch the original file.'));
    // ...and the buffer now answers to the new name (File Buffers dialog).
    machine.combo('ctrl+k').run(60);
    machine.waitForText(/\u00b7\s*File Buffers/);
    assertions.screenContains(machine, 'GAMMA');
    machine.press('esc').run(120);

    // NOTE (source-cited, deliberately NOT asserted): neither save path
    // writes the history list - fm.savefile.asm and edk.act.save.all.asm
    // contain no history-record call (the 'hist' hit in save.all is a
    // comment about message-buffer overflow). History records LOADS only
    // (the history.test contract), so Recent keeps listing DSK1.ALPHA and
    // never learns GAMMA. Consequence flagged to the orchestrator: RESUME
    // = ON after a rename-save reopens the OLD name (theory-not-proven:
    // no cross-boot run performed in this lane).
});
