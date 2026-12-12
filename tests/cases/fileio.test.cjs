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

const {bootStevie, FILE_STATE} = require('../harness/stevie.cjs');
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

    machine.openFile('DSK1.BIGFILE');

    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Loading a big file must not report an I/O error.'));
    assert.match(machine.screen()[0], /Load completed/i,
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
