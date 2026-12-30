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
// ---------------------------------------------------------------------------
// Item 2 regression: the info-line sentence must render EXACTLY -
// 'Unsaved changes in slot #N[, #M...]' at the normal info-line column
// (X=2). Pre-fix the composed copy in tv.unsaved.msg came out shifted
// one byte ('lUnsaved changes in slot#1, #2': a stray character from
// before the wrapper template and its trailing space lost) because the
// hand-rolled pair-copy loop word-loaded tpl.quit.wrapper from an ODD
// address - the template sat one byte off the alignment the loop's
// `mov *tmp0,tmp3` needs. These pins lock the rendered text, the
// column and the odd fixture sizes (1 / 2 / 10 dirty slots).
// ---------------------------------------------------------------------------

/** Assert the quit dialog's info line holds `sentence` verbatim at X=2. */
function assertInfoLine(machine, sentence) {
    const rows = machine.screen() || [];
    const r = rows.findIndex(row => (row || '').includes('Unsaved changes in slot'));
    assert.ok(r >= 0, `info line missing (screen:\n${machine.text()})`);
    const line = rows[r];
    // Pane box: side bars at col 0 / 79, content starts at X=2.
    assert.equal(line[0], '\u00b7', `info line must sit inside the pane box, got ${JSON.stringify(line)}`);
    assert.equal(line[1], ' ', 'one space between the bar and the content column');
    assert.equal(line.slice(2, 2 + sentence.length), sentence,
                 `info line text drifted at X=2 (got ${JSON.stringify(line)})`);
    // Nothing but padding between the sentence end and the right bar.
    assert.equal(line.slice(2 + sentence.length, 79).trim(), '',
                 `trailing garbage past the sentence (got ${JSON.stringify(line)})`);
    assert.equal(line[79], '\u00b7', 'the right pane bar must close the line');
}

test('the quit dialog info line reads exactly "Unsaved changes in slot #1" for one dirty slot', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(20);   // sole dirty slot (#1, active)

    raiseQuit(machine);
    assertInfoLine(machine, 'Unsaved changes in slot #1');
});

test('the quit dialog info line lists several dirty slots comma-separated', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(20);   // #1 dirty
    machine.openFile('DSK1.BETA');
    machine.alphaLock(true).type('MARKER-B').run(20);   // #2 dirty (active)

    raiseQuit(machine);
    assertInfoLine(machine, 'Unsaved changes in slot #1, #2');
});

test('the quit dialog info line survives the ten-dirty-slot worst case', () => {
    // edb.table.max = 10: every slot dirty. Entries "#1, #2, ..., #10"
    // = 39 chars + the 24-char wrapper = 63, inside the 76-char budget -
    // the composer's structural bound (qstart banner) made visible.
    const names = ['ONE', 'TWO', 'THREE', 'FOUR', 'FIVE', 'SIX', 'SEVEN', 'EIGHT', 'NINE', 'TEN'];
    const files = {};
    for (const n of names) files[n] = [`${n} LINE ONE`, `${n} LINE TWO`];
    const machine = boot(files);
    for (const n of names) {
        machine.openFile(`DSK1.${n}`);
        machine.alphaLock(true).type('M').run(10);      // dirty each as it becomes active
    }

    raiseQuit(machine);
    const want = 'Unsaved changes in slot #1, #2, #3, #4, #5, #6, #7, #8, #9, #10';
    assertInfoLine(machine, want);
});

// The NON-quit path shares the composer (edb.file.dirty.list) and the
// tv.unsaved.msg reservation: dialog.unsaved (id 101, raised by the
// new-file/load/run/cart flows) appends its own verb suffix to the
// name-bearing form. Cheap guard that the quit-dialog string work does
// not disturb it (same module, adjacent templates).
test('the unsaved-changes dialog still composes the name-bearing singular message', () => {
    const machine = boot({ALPHA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(30);   // #1 dirty, sole entry

    // The real raise chain: F9 (main menu) -> File menu -> New file,
    // whose dirty gate composes BEFORE any drawing (multifile.test.cjs
    // cracked this route; key.uc.* entries are plain character codes).
    machine.press('esc').run(150);
    machine.type('f').run(200);
    machine.type('n').run(250);
    assertions.screenContains(machine, 'Unsaved changes');

    const base = symbolAddress('tv.unsaved.msg');
    const len = machine.peek8(base);
    let s = '';
    for (let i = 1; i <= len; i++) s += String.fromCharCode(machine.peek8(base + i));
    assert.equal(s, '#1 DSK1.ALPHA has unsaved changes',
                 `id-101 message drifted (len=${len}, got ${JSON.stringify(s)})`);
});

// ---------------------------------------------------------------------------
// Item 3: ENTER on the quit dialog must save every savable buffer WITHOUT
// parking the view on whatever slot the save walk activated last, and must
// re-raise the dialog FRESH (rows/marks/info line rebuilt from the refreshed
// FCB snapshots) with wording that names the unsavable leftovers and points
// at F9-manual-save vs F6-discard. Skip policy untouched: ENTER never
// discards - the nameless/special buffers stay dirty until handled.
// Flow under test: edk.act.quit.key ENTER -> edk.act.quit.enter (bank 9).
// ---------------------------------------------------------------------------

/** Resident mirror of the active slot number (edb.slot.num = index + 1,
 *  written by edb.table.load - the multifile.test.cjs observable). */
function slotNum(machine) {
    const address = symbolAddress('edb.slot.num');
    assert.notEqual(address, null, 'edb.slot.num is not in build/list.');
    return machine.peek16(address);
}

const RETRY_EXPLAIN = 'Nameless or special files cannot be saved - F9 to save, F6 to discard all.';

/** The buffer-list row for slot n as rendered in the quit dialog, or null. */
function slotRow(machine, n) {
    return (machine.screen() || []).find(r => new RegExp(`^\\s*#${n}\\s`).test(r || '')) || null;
}

test('ENTER restores the pre-save view and re-raises fresh when an unnamed buffer blocks the quit', () => {
    // Scenario: named dirty #1 (BETA) + a nameless New file #2 carved
    // afterwards - the user's disorienting case: the old flow ended the
    // walk on the LAST SAVED slot (#1) and left the stale dialog up.
    const machine = boot({BETA: ['BETA LINE ONE', 'BETA LINE TWO']});
    machine.openFile('DSK1.BETA');                          // #1
    machine.alphaLock(true).type('MARKER-B1').run(20);      // #1 dirty
    machine.combo('ctrl+2').run(80);                        // carve #2 (New file), active
    machine.type('UNNAMED EDIT').run(20);                   // #2 dirty, unsavable

    machine.press('quit').run(60);
    assertions.screenContains(machine, 'Unsaved changes');
    machine.press('enter').run(300);                        // save-all + rescan + re-raise

    // (i) The named file reached the emulated disk WITH its edit.
    disk.flushWrites(machine);
    const recs = disk.records(machine, 'BETA');
    assert.ok(recs.some(r => r.includes('MARKER-B1')),
              `BETA on disk must carry the edit, got ${JSON.stringify(recs)}`);
    // (ii) The view is not parked: the PRE-SAVE active slot (#2) is active.
    assert.equal(slotNum(machine), 2,
                 'ENTER must restore the pre-save active slot (#2), not park on the last-saved one (#1)');
    // (iii) The dialog re-raised FRESH: same header, but the info line
    // lists ONLY the remaining unsavable slot (#1 gone - saved), proving
    // the list was recomposed, not left stale.
    assertions.screenContains(machine, 'Unsaved changes');
    assertInfoLine(machine, 'Unsaved changes in slot #2');
    // (iv) The retry explainer names the leftovers and the ways out.
    assertions.screenContains(machine, RETRY_EXPLAIN);
    // (v) Stale '*' marks retired by the fresh draw: the saved row (#1)
    // lost its dirty marker, the unsavable one (#2) kept it.
    const r1 = slotRow(machine, 1);
    const r2 = slotRow(machine, 2);
    assert.ok(r1 && r2, `both slot rows must render (got ${JSON.stringify([r1, r2])})`);
    assert.ok(!r1.includes('*'), `the SAVED row must lose its stale * mark, got ${JSON.stringify(r1)}`);
    assert.ok(r2.includes('*'), `the unsavable dirty row must keep its * mark, got ${JSON.stringify(r2)}`);
    // ENTER never silently discarded: the nameless buffer's edit survives
    // behind the dialog.
    // (vi) F9 still goes back - to the RESTORED buffer, edit intact, and
    // the keyboard is demonstrably still alive after the re-raise.
    machine.press('esc').run(120);
    assertions.screenLacks(machine, 'Unsaved changes');
    assert.equal(slotNum(machine), 2, 'F9 must not move the active slot');
    assertions.screenContains(machine, 'UNNAMED EDIT');
});

test('ENTER from a named-active buffer keeps that buffer active and lists only the remainder', () => {
    // Scenario: unnamed boot buffer dirty FIRST (#1), named ALPHA dirty
    // and ACTIVE (#2). The walk skips #1 and saves the active #2 in
    // place - the pre-save context must come back unchanged.
    const machine = boot({ALPHA: ['ALPHA LINE ONE', 'ALPHA LINE TWO']});
    machine.type('UNNAMED EDIT').run(20);                   // #1 (New file) dirty
    machine.openFile('DSK1.ALPHA');                         // #2
    machine.alphaLock(true).type('MARKER-B').run(20);       // #2 dirty (active)

    machine.press('quit').run(60);
    machine.press('enter').run(300);

    disk.flushWrites(machine);
    const recs = disk.records(machine, 'ALPHA');
    assert.ok(recs.some(r => r.includes('MARKER-B')),
              `ALPHA on disk must carry the edit, got ${JSON.stringify(recs)}`);
    assert.equal(slotNum(machine), 2, 'the pre-save active slot (#2) must still be active');
    assertions.screenContains(machine, 'Unsaved changes');
    assertInfoLine(machine, 'Unsaved changes in slot #1');  // only the unsavable one remains
    assertions.screenContains(machine, RETRY_EXPLAIN);
    machine.press('esc').run(120);                          // F9: back, keyboard alive
    assertions.screenLacks(machine, 'Unsaved changes');
    assertions.screenContains(machine, 'MARKER-B');
});

// The discard arm survives the re-raise flow: F6 on the RETRY dialog
// still goes straight to winrestore + tv.quit - observable headless as
// the console taking the machine back ("READY - PRESS ANY KEY"), the
// same handover the pre-re-raise F6 path produced.
test('F6 on the retry-raised dialog still discards everything and quits to the monitor', () => {
    const machine = boot({BETA: ['BETA LINE ONE', 'BETA LINE TWO']});
    machine.openFile('DSK1.BETA');                          // #1
    machine.alphaLock(true).type('MARKER-B1').run(20);      // #1 dirty (savable)
    machine.combo('ctrl+2').run(80);                        // carve #2 (New file), active
    machine.type('UNNAMED EDIT').run(20);                   // #2 dirty (unsavable)

    machine.press('quit').run(60);
    machine.press('enter').run(300);                        // save-all -> retry re-raise
    assertions.screenContains(machine, 'Nameless or special files cannot be saved');

    machine.press('f6').run(60);                            // discard all & quit
    machine.waitForText('PRESS ANY KEY', {timeout: 600});   // tv.quit -> console
    assertions.screenLacks(machine, 'Unsaved changes');
});
