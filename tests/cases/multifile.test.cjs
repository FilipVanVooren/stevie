'use strict';
// Multi-file buffer observables (WIP §3.3 / §3.5).
//
// With the fm.loadfile rewire landed (4B.2b-8) several files can be open at
// once: each open file owns an FCB slot, and opening a file that is already
// open activates its slot instead of duplicating it (dedupe).
//
// The two dirty-buffer cases below (switching without a prompt; edits
// surviving a switch) are skipped: edit-preservation across a switch is not
// working yet (WIP §11.15), so dialog.open's "Unsaved changes" prompt is kept
// as the safety net. They are the regression tests for that fix.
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

// DEFERRED (WIP §11.15): the §3.5 goal is that opening a file from a dirty
// buffer switches without a prompt, because edb.file.prepare snapshots the
// outgoing buffer. Edit-preservation across a switch is not working yet (see
// the test below), so dialog.open's "Unsaved changes" prompt is deliberately
// kept as the safety net - removing it now would turn a dirty switch into
// silent edit loss. This is the regression test for the day the prompt is
// removed together with the preservation fix.
test.skip('switching from an edited buffer does not prompt to save', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');

    // Edit ALPHA so the buffer is dirty.
    machine.alphaLock(true).type('X');
    assert.notEqual(machine.peek16(symbolAddress('edb.dirty')), 0,
                    'typing should mark the buffer dirty');

    // Goal: opening BETA from dirty ALPHA switches without prompting, so
    // BETA loads directly (today dialog.open raises the "Unsaved changes"
    // dialog here - kept until preservation works).
    machine.openFile('DSK1.BETA');
    assertions.screenContains(machine, 'BETA');
});

// KNOWN BUG (WIP §11.15): edits do not survive a buffer switch. Type into a
// file, switch to another and back, and the buffer reverts to its on-disk
// content - the edited text is not preserved by the activate path, even though
// dedupe re-activates the same slot (edb.slot.num returns to 1) and allocates
// no new pages (the pool free count is unchanged). Probe evidence:
//   open ALPHA  -> slot=1 free=208 line1="ALPHA LINE ONE"
//   type MARKER -> slot=1 free=208 line1="MARKERXYZALPHA LINE ONE"
//   open BETA   -> slot=2 free=207
//   open ALPHA  -> slot=1 free=207 line1="ALPHA LINE ONE"   <- edit gone
// Skipped until text-run preservation across activate is fixed; this is the
// regression test for it.
test.skip('edits survive switching away and back', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');

    // Type a distinctive marker; in INS mode it lands at the cursor.
    machine.alphaLock(true).type('MARKERXYZ');
    assertions.screenContains(machine, 'MARKERXYZ');

    // Switch to BETA, then back to ALPHA (dedupe activates ALPHA's slot).
    // ALPHA's edit was snapshotted with its slot on the way out, so it must
    // still be there on the way back.
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.ALPHA');
    assertions.screenContains(machine, 'MARKERXYZ');
});