'use strict';
// Horizontal scrolling (FCTN-5 / ^W) slides a view window over each line. The
// window shares the 80 column frame buffer with the text, so a scroll used to
// refresh straight from the editor buffer and drop whatever had only been typed
// into the frame buffer. fb.hscroll now crunches the current row first, so a
// scroll never loses a line - not its head when the window slides past it, nor
// a line that is shorter than the offset.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');
const disk = require('../harness/disk.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot an editor with `lines` typed into the buffer, cursor back at home. */
function prepare(lines) {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type(lines.join('\n'));
    machine.run(4);
    machine.press('home').run(4);
    machine.run(4);
    return machine;
}

test('a scroll keeps a full line on screen', () => {
    const machine = prepare(['A'.repeat(80)]);

    // Slide the window 16 columns right: columns 16..79 stay visible. The bug
    // emptied the row here, because the refresh unpacked a buffer that the
    // typed line had never reached.
    machine.combo('fctn+5').run(15);
    assertions.lineEquals(machine, 1, 'A'.repeat(64));

    machine.combo('ctrl+w').run(15);
    assertions.lineEquals(machine, 1, 'A'.repeat(80));
});

test('the head of a line survives a scroll right and back', () => {
    // Columns 0..15 slide out of the window; they must come back untouched.
    const head = '0123456789ABCDEF';
    const machine = prepare([head + 'X'.repeat(64)]);

    machine.combo('fctn+5').run(15);
    assertions.lineEquals(machine, 1, 'X'.repeat(64));   // only the tail window

    machine.combo('ctrl+w').run(15);
    assertions.lineEquals(machine, 1, head + 'X'.repeat(64));
});

test('lines shorter than the offset survive the round trip', () => {
    // A 5 column line is fully hidden by a 16 column scroll, and must return.
    const machine = prepare(['ALPHA', 'BETA', 'GAMMA']);

    machine.combo('fctn+5').run(15);
    assertions.lineEquals(machine, 1, '');               // hidden, not erased
    machine.combo('ctrl+w').run(15);

    assertions.lineEquals(machine, 1, 'ALPHA');
    assertions.lineEquals(machine, 2, 'BETA');
    assertions.lineEquals(machine, 3, 'GAMMA');
    assert.equal(assertions.toplineLineCount(machine), 3,
                 'A scroll must not invent or drop buffer lines.');
});
// ---------------------------------------------------------------------------
// P1-a: the scrolled-row crunch data loss (WIP-hscroll-pack-data-loss.md).
// While the view window is scrolled the frame-buffer row holds only the
// visible slice, so edk.line.pack.fb used to store that slice as the WHOLE
// line and everything left of fb.vwco was overwritten away. The dispatch in
// pack.fb now diverts scrolled rows to edb.line.merge (bank 6), which
// rebuilds the record as hidden-prefix + window content.
// ---------------------------------------------------------------------------

/** Boot an editor with DSK1 holding `files` and an empty, writable DSK2. */
function bootWith(files) {
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles(files), DSK2: disk.emptyDiskImage()}});
}

/** Run until the save flush landed in the image, then read the file back. */
function savedRecords(machine, name, drive = 'DSK2') {
    disk.flushWrites(machine);
    machine.run(30);
    return disk.records(machine, name, {drive});
}

test('a scrolled row crunch keeps the hidden prefix (P1-a repro)', () => {
    // The WIP doc's scenario, made exact: a 40-column line under a
    // 16-column window slide, one insert at the hidden home column, then
    // the crunch that fires when the cursor leaves the row. Before the
    // fix the saved record came back as "X" + 24 dots (25 bytes): the
    // first 16 columns were gone.
    const src = ['0123456789ABCDEF'.padEnd(40, '.'), 'SECOND LINE'];
    const machine = bootWith({SRC: src});
    machine.openFile('DSK1.SRC');

    machine.combo('fctn+5').run(20);                      // window -> cols 16..79
    assertions.lineEquals(machine, 1, '.'.repeat(24));    // prefix out of view

    machine.press('home').run(10);
    machine.alphaLock(true).type('X');                    // edit at hidden column 0
    machine.run(10);
    machine.press('down').run(25);                        // crunches the dirty row

    // The refreshed screen shows the merged record's window slice:
    // the insert survived inside it.
    assertions.lineEquals(machine, 1, 'X' + '.'.repeat(24));

    machine.saveFile('DSK2.OUT');
    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Saving after a scrolled crunch must be clean.'));
    const recs = savedRecords(machine, 'OUT');
    assert.equal(recs.length, 2,
                 assertions.describe(machine, 'Both records must survive the round trip.'));
    // Per the WIP doc the merged record is stored[0..vwco-1] + window
    // content; where an insert lands inside the window is outside P1-a's
    // scope. The user-visible contract: the hidden columns are preserved.
    assert.equal(recs[0], '0123456789ABCDEF' + 'X' + '.'.repeat(24),
                 assertions.describe(machine,
                     'The crunched row must keep its hidden prefix plus the edited window.'));
    assert.equal(recs[1], 'SECOND LINE',
                 assertions.describe(machine, 'The untouched neighbour record must round trip.'));
});

test('the unscrolled crunch path is unchanged (vwco==0 pin)', () => {
    // The fast-path guard must leave the classic flow byte-identical:
    // load, move off a full-width row, save - records come back untouched.
    const line1 = 'E'.repeat(40) + 'F'.repeat(40);        // exactly 80 columns
    const machine = bootWith({PINTEST: [line1, 'SECOND LINE']});
    machine.openFile('DSK1.PINTEST');
    machine.press('home').run(4);

    machine.press('down').run(8);                         // crunch at vwco == 0
    machine.press('up').run(8);

    machine.saveFile('DSK2.SAVED');
    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Saving after an unscrolled crunch must be clean.'));
    assert.deepEqual(savedRecords(machine, 'SAVED'), [line1, 'SECOND LINE'],
                     assertions.describe(machine,
                         'An unscrolled round trip must preserve every record byte for byte.'));
});
