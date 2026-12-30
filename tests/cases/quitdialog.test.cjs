'use strict';
// Quit-confirm dialog UX (branch fix-quit-dialog-ux).
//
// Coverage for the quit-dialog changes that the M2.5-era pins in
// multifile.test.cjs do not reach:
//   - SPACE must NOT discard (deliberation on a destructive action);
//     only FCTN/6 does. The keymap keeps SPACE bound so the range's
//     SPACE-closes fallback cannot seize it - edk.act.quit.key
//     swallows it instead.
//   - The shortcut row renders on the BOTTOM content row (@cmdb.panhint,
//     pane.botrow-2) with the explainer sentence one row above
//     (@cmdb.panhint2), inside the pane box.
// Model: multifile.test.cjs (boot with DSK1 fixtures, real key matrix,
// screen assertions from VDP RAM).

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];

/** Row index of the first screen line containing `needle`, or -1. */
function rowOf(machine, needle) {
    const rows = machine.screen() || [];
    for (let i = 0; i < rows.length; i++) {
        if ((rows[i] || '').includes(needle)) return i;
    }
    return -1;
}

/** Raise the quit-confirm dialog over one dirty buffer. */
function raiseQuit(machine) {
    machine.press('quit').run(60);
    assertions.screenContains(machine, 'Unsaved changes');
}

test('SPACE in the quit dialog is swallowed - it neither quits nor discards', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(20);   // #1 dirty (the active slot)

    raiseQuit(machine);
    machine.press('space').run(60);                     // the accidental-key path

    // The dialog survives a stray SPACE ...
    assertions.screenContains(machine, 'Unsaved changes');
    // ... nothing was discarded: the buffer is still open, the edit is
    // intact, and the resident dirty flag never moved.
    assert.equal(machine.peek16(symbolAddress('edb.dirty')), 0xffff,
                 'SPACE must not clear the dirty flag');
    assert.equal(fcbState(machine, 0), 0xffff,
                 'SPACE must not close or free the buffer');

    // The dialog is still alive and its keys still work: F9 goes back
    // to the editor with the edit intact (proves SPACE did not corrupt
    // the dispatch state either).
    machine.press('esc').run(60);
    assertions.screenLacks(machine, 'Unsaved changes');
    assertions.screenContains(machine, 'MARKER-A');
});

/** White-box read of one FCB slot's state word (SAMS page >1f; see the
 *  multifile pool-range case for the window layout). */
function fcbState(machine, slot) {
    const ram = machine.memory().sams.ram;
    const base = 0x1f000 + 8 + slot * 256;
    return (ram[base + 248] << 8) | ram[base + 249];
}

test('the quit dialog renders the shortcut row on the bottom content row with the explainer above it', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(20);

    raiseQuit(machine);

    const SHORTCUTS = 'F9 Back  F6 Discard & Quit  ENTER Save all';
    const EXPLAIN = 'Press ENTER to save all modified files. F6 discards all changes and quits.';

    const rShort = rowOf(machine, SHORTCUTS);
    const rExpl = rowOf(machine, EXPLAIN);
    assert.ok(rShort >= 0, `shortcut row missing (screen:\n${machine.text()})`);
    assert.ok(rExpl >= 0, `explainer row missing (screen:\n${machine.text()})`);
    // Order: the explainer sits ABOVE the shortcut row in every mode
    // (hint2 renders at botrow-4, or botrow-3 when cmdb.rows < 9; the
    // shortcut row is pinned at botrow-2 by @cmdb.panhint).
    assert.ok(rExpl < rShort,
              `explainer (row ${rExpl}) must render above the shortcuts (row ${rShort})`);
    // The shortcut row is the BOTTOM content row: directly above the
    // pane's box rule (pane.botrow-1). Find the last full-width rule
    // row of the pane box and compare.
    const rows = machine.screen() || [];
    let rRule = -1;
    for (let i = rows.length - 1; i >= 0; i--) {
        // The pane box rule renders as an unbroken run of middots
        // (hchar); the header rule is the same shape higher up, so take
        // the LAST one - that is pane.botrow-1.
        if (/^\u00b7{40,}$/.test((rows[i] || '').trim())) { rRule = i; break; }
    }
    assert.ok(rRule > rShort, `pane box rule row not found below the shortcuts (rule=${rRule}, shortcuts=${rShort})`);
    assert.equal(rShort, rRule - 1,
                 'the shortcut row must sit directly above the pane box rule (bottom content row)');
    // No double-render: the binding display exists exactly once - the
    // old status-line keys copy stays empty (txt.keys.quit).
    const hits = (rows || []).filter(r => (r || '').includes('Discard & Quit')).length;
    assert.equal(hits, 1, 'the shortcut row must render exactly once');
    // The old SPACE binding is gone from the display.
    assertions.screenLacks(machine, 'F6/SPACE Discard');
});
