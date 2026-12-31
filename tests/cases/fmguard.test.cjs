'use strict';
// fm.delfile.guard refusal-message regressions (the #160 sibling).
//
// The refused-delete message ("File is open in buffer #N") used to store
// its length byte as chars+1 while error.display copies len+1 bytes total
// (length byte + len chars, WIP §22.3/§26 history) - one byte over-copied
// past the digit and rendered as a trailing garbage glyph, exactly the
// save-all defect PR #160 fixed for edk.act.save.all (commit 7428a825:
// the producer there now stores chars). The guard kept the stale
// chars+1 convention (">1A00 Length 26 = 25 chars + 1"), so the pane
// rendered e.g. "File is open in buffer #1·". errpane.test.cjs documents
// this deferred sibling ("its own pre-existing trailing-garbage sibling
// is a separate defect") and therefore asserts startsWith only; the
// exact-text assertions below are the regression pin for the guard side.
//
// Both digit widths are covered: slot numbers run 1..edb.table.max (=10),
// so N reaches two digits only when a tenth buffer occupies slot index 9.
//
// Model: errpane.test.cjs (same boot/refusal navigation, same geometry
// constants), multifile.test.cjs (many-files-open fixtures).

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

const LINES = ['L1', 'L2'];

// Pane geometry (errpane.test.cjs): the status line is the last row, the
// 3-row message pane sits above it, header on ROWS-4 and message on ROWS-3.
const ROWS = {2480: 24, 3080: 30, 6080: 60}[mode];
const MSG_ROW = ROWS - 3;      // pane.botrow-2

/** Raise the Delete-file dialog and ask to delete a file that is open. */
function refuseDeletingOpenFile(machine, fname) {
    machine.combo('ctrl+d').run(30);            // no block marked -> Delete dialog
    machine.waitForText('Delete file');
    machine.press('f3').run(5);                 // clear the prefilled name
    machine.type(fname).run(10);
    machine.press('enter').run(60);             // fm.delfile.guard refuses
}

/**
 * Assert the guard message renders EXACTLY: trimmed row equals `message`,
 * and the cell right after the text is a blank pad - not the trailing
 * garbage glyph of the chars+1 over-copy.
 */
function assertExactMessage(machine, message) {
    const lines = machine.screen({trim: false});
    const row = lines[MSG_ROW] ?? '';
    assert.equal(row.trim(), message,
                 `guard message must render exactly ${JSON.stringify(message)}, got ${JSON.stringify(row.trim())}`);
    assert.equal(row[message.length], ' ',
                 `cell after the message must be blank padding, got ${JSON.stringify(row[message.length])} - the chars+1 length byte over-copies one byte past the text`);
}

test('a refused delete renders "File is open in buffer #1" exactly - single digit, no trailing glyph', () => {
    const machine = boot({ALPHA: [...LINES]});
    machine.openFile('DSK1.ALPHA');                       // ALPHA open in a buffer

    refuseDeletingOpenFile(machine, 'DSK1.ALPHA');
    assertExactMessage(machine, 'File is open in buffer #1');
});

test('a refused delete renders "File is open in buffer #10" exactly - two-digit slot, no trailing glyph', () => {
    // Ten buffers fill every physical FCB slot (edb.table.max = 10); the
    // tenth lands on slot index 9, so the refusal counts to two digits.
    const files = {};
    for (let i = 1; i <= 10; i++) files['AA' + String(i).padStart(3, '0')] = [...LINES];
    const machine = boot(files);
    for (let i = 1; i <= 10; i++) {
        machine.openFile('DSK1.AA' + String(i).padStart(3, '0'));
    }

    refuseDeletingOpenFile(machine, 'DSK1.AA010');
    assertExactMessage(machine, 'File is open in buffer #10');
});