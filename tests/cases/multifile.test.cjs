'use strict';
// Multi-file buffer observables (WIP §3.3 / §3.5).
//
// With the fm.loadfile rewire landed (4B.2b-8) several files can be open at
// once: each open file owns an FCB slot, and opening a file that is already
// open activates its slot instead of duplicating it (dedupe).
//
// The two dirty-buffer cases below (switching without a prompt; edits
// surviving a switch) are the regression tests for the edit-preservation
// fix (WIP §11.15): edb.file.flushrow packs the uncommitted framebuffer
// row into the SAMS text run before the FCB snapshot, and dialog.open's
// "Unsaved changes" gate is gone - a dirty switch preserves the edits.
//
// The FCB table itself lives on a SAMS page mapped through the >b000 window,
// which the harness cannot peek (at rest that window shows the index page, not
// the table). So these cases observe the multi-file state through the resident
// mirror edb.slot.num (>ada4, = active slot index + 1, written by
// edb.table.load) and the screen, not by reading the table directly.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Resident mirror of the active slot number (edb.slot.num, >ada4). */
function slotNum(machine) {
    const address = symbolAddress('edb.slot.num');
    assert.notEqual(address, null, 'edb.slot.num is not in build/list.');
    return machine.peek16(address);
}

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

test('each open file activates its own slot', () => {
    const machine = boot({ALPHA, BETA, GAMMA});

    machine.openFile('DSK1.ALPHA');
    const a = slotNum(machine);
    machine.openFile('DSK1.BETA');
    const b = slotNum(machine);
    machine.openFile('DSK1.GAMMA');
    const c = slotNum(machine);

    // Three distinct files open at once occupy three distinct slots. The
    // openFile helper already waited for each file's name on the status line,
    // so a wrong slot (activating the wrong buffer) would have timed out.
    assert.notEqual(a, b, 'ALPHA and BETA should be in different slots.');
    assert.notEqual(b, c, 'BETA and GAMMA should be in different slots.');
    assert.notEqual(a, c, 'ALPHA and GAMMA should be in different slots.');
});

test('re-opening an open file activates its slot instead of duplicating it', () => {
    const machine = boot({ALPHA, BETA});

    machine.openFile('DSK1.ALPHA');
    const a1 = slotNum(machine);
    machine.openFile('DSK1.BETA');
    const b = slotNum(machine);
    assert.notEqual(a1, b, 'ALPHA and BETA should take different slots first.');

    // ALPHA is already open: this must activate its existing slot, not
    // allocate a new one (the dedupe check in edb.file.prepare).
    machine.openFile('DSK1.ALPHA');
    const a2 = slotNum(machine);
    assert.equal(a2, a1, 're-opening ALPHA should activate its original slot.');
});

// Switching from a dirty buffer must not prompt: edb.file.prepare
// flushes the uncommitted row and snapshots the outgoing buffer, so the
// edits survive and the open switches straight through (WIP §3.5; the
// dialog.open "Unsaved changes" gate is removed together with the
// preservation fix).
test('switching from an edited buffer does not prompt to save', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');

    // Edit ALPHA so the buffer is dirty.
    machine.alphaLock(true).type('X');
    assert.notEqual(machine.peek16(symbolAddress('edb.dirty')), 0,
                    'typing should mark the buffer dirty');

    // Opening BETA from dirty ALPHA switches without prompting, so BETA
    // loads directly (the old dialog.open "Unsaved changes" gate is gone).
    machine.openFile('DSK1.BETA');
    assertions.screenContains(machine, 'BETA');
});

// Regression test for the edit-preservation fix (WIP §11.15): type into a
// file, switch to another and back, and the edit must still be there. The
// uncommitted framebuffer row is packed into the SAMS text run by
// edb.file.flushrow before the FCB snapshot, so the activate path restores
// it (before the fix the buffer reverted to its on-disk content while the
// slot bookkeeping stayed correct).
test('edits survive switching away and back', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');

    // Type a distinctive marker; in INS mode it lands at the cursor.
    machine.alphaLock(true).type('MARKERXYZ');
    assertions.screenContains(machine, 'MARKERXYZ');

    // Switch to BETA, then back to ALPHA (dedupe activates ALPHA's slot).
    // ALPHA's edited row was flushed into its text run before the snapshot,
    // so it must still be there on the way back.
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.ALPHA');
    assertions.screenContains(machine, 'MARKERXYZ');
});
// Decision Q3 (WIP §3.6/§9): a file that is open in a buffer cannot be
// deleted - the buffer would keep a copy of a file that is gone from the
// disk. edk.act.cmdb.file.delete goes through fm.delfile.guard (bank 8),
// which checks the FCB table first and refuses with a numbered message.
test('deleting a file that is open in a buffer is refused', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    const slot = slotNum(machine);

    machine.combo('ctrl+d').run(30);            // no block marked -> Delete dialog
    machine.waitForText('Delete file');
    machine.press('f3').run(5);                 // clear the prefilled name
    machine.type('DSK1.ALPHA').run(10);
    machine.press('enter').run(60);

    // The refusal names the buffer by its slot number (Q10).
    assertions.screenContains(machine, /open in buffer #1/);
    // The refused file stays open, edits and all.
    assert.equal(slotNum(machine), slot, 'the refused file must stay open');
    assertions.screenContains(machine, 'ALPHA LINE ONE');
});

// The guard's proceed path: a file that is NOT open deletes as before.
test('deleting a file that is not open goes through', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');

    machine.combo('ctrl+d').run(30);
    machine.waitForText('Delete file');
    machine.press('f3').run(5);
    machine.type('DSK1.BETA').run(10);
    // "File deleted" confirms the DSR delete ran (the guard passed it
    // through to fm.delfile). The overlay is brief and the directory
    // refresh that follows transiently blanks the screen (existing
    // delete-flow behaviour, guard or no guard), so wait for the editor
    // to come back before asserting on it.
    machine.press('enter');
    machine.waitForText('File deleted', {timeout: 300});
    assert.notEqual(slotNum(machine), 0, 'ALPHA must still be open');
    machine.waitForText('ALPHA LINE ONE', {timeout: 300});
});
