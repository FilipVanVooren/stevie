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
// The FCB table itself lives on a SAMS page (>1f) mapped through the >b000
// window; at rest that window shows the index page, not the table, so the
// table is not peekable through the CPU address space. Cases observe the
// multi-file state through the resident mirror edb.slot.num (>ada4, = active
// slot index + 1, written by edb.table.load) and the screen - except the
// pool-range case at the bottom, which reads the raw SAMS page array
// (machine.memory().sams.ram) directly.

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

// ---------------------------------------------------------------------------
// M2.2b: the buffer-list dialog ("Open buffers", File menu -> B)
// ---------------------------------------------------------------------------

/** Open the buffer dialog: FCTN+9 (main menu), f (file menu), b (buffers). */
function openBufs(machine) {
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
}

test('the buffer dialog lists every slot with number, name and line count', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    openBufs(machine);
    // Occupied slots: number, name and line count (edb.lines + 1). The
    // count regression: loaddone's FCB snapshot must capture the ADJUSTED
    // line count - before the fix the last-opened file showed lines+2.
    assertions.screenContains(machine, '#1  DSK1.ALPHA');
    assertions.screenContains(machine, /DSK1\.ALPHA\s+3 lines/);
    assertions.screenContains(machine, /DSK1\.BETA\s+3 lines/);
    assertions.screenContains(machine, /DSK1\.GAMMA\s+3 lines/);
    // Free slots are numbered too (Q10: stable references), and the footer
    // shows the free SAMS page count.
    assertions.screenContains(machine, '#10 (free)');
    assertions.screenContains(machine, /SAMS free:\s+\d+ pages/);
    machine.press('esc').run(60);   // F9 back out
});

test('ENTER in the buffer dialog switches to the selected buffer', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    machine.openFile('DSK1.ALPHA');
    const alpha = slotNum(machine);
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    const gamma = slotNum(machine);
    assert.notEqual(alpha, gamma, 'sanity: ALPHA and GAMMA in different slots');
    openBufs(machine);
    // The dialog opens on slot #1 (ALPHA); its name rides in the command
    // line (edb.file.name - the inverted state branch regression).
    assertions.screenContains(machine, '>DSK1.ALPHA');
    machine.press('enter').run(120);
    assert.equal(slotNum(machine), alpha, 'ENTER must activate the ALPHA slot');
    machine.waitForText('ALPHA LINE ONE', {timeout: 300});
});

test('digit keys jump to a slot, F9 closes the dialog', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    openBufs(machine);
    machine.type('2').run(20);      // jump to #2 (BETA)
    assertions.screenContains(machine, '>DSK1.BETA');
    machine.press('esc').run(60);   // FCTN+9 closes the dialog
    assertions.screenLacks(machine, 'Open buffers');
    machine.waitForText('BETA LINE ONE', {timeout: 300});
});

test('the SAMS runs of every open file stay inside the pool', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    // White-box: the FCB table lives on SAMS page >1f. Every in-use slot's
    // index and text runs must start inside the pool (>20..>f2). The
    // allocix scan bug (A left its sum in the wrong register) made the
    // second file's index run start at >1e - below the pool, on a system
    // page - and marked bitmap[-2], the free.cnt word.
    const ram = machine.memory().sams.ram;
    const base = 0x1f000;
    const u16 = (off) => (ram[base + off] << 8) | ram[base + off + 1];
    for (let i = 0; i < 3; i++) {
        const slot = 8 + i * 256;
        assert.equal(u16(slot + 248), 0xffff, `slot ${i} should be in use`);
        const tx = u16(slot + 238);
        const ix = u16(slot + 244);
        assert.ok(tx >= 0x20 && tx <= 0xf2,
                  `slot ${i} text run starts at page >${tx.toString(16)} - outside the pool`);
        assert.ok(ix >= 0x20 && ix <= 0xf2,
                  `slot ${i} index run starts at page >${ix.toString(16)} - outside the pool`);
    }
});
