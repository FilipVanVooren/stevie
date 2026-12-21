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

// ---------------------------------------------------------------------------
// M2.4b: closing a buffer (F6 in the buffer dialog) and the dialog-ID leak
// ---------------------------------------------------------------------------

/** White-box read of one FCB slot (SAMS page >1f, see the pool-range case). */
function fcb(machine, slot) {
    const ram = machine.memory().sams.ram;
    const base = 0x1f000 + 8 + slot * 256;
    const u16 = (off) => (ram[base + off] << 8) | ram[base + off + 1];
    return {
        state: u16(248), txstart: u16(238), txlen: u16(240), txend: u16(242),
        ixstart: u16(244), ixlen: u16(246),
        /** Pages the close frees: the text used extent + the index run. */
        get freedPages() { return (this.txend - this.txstart + 1) + this.ixlen; },
    };
}

/** The pool's free page count (sams.pool.free.cnt, >a608). */
function freecnt(machine) {
    return machine.peek16(symbolAddress('sams.pool.free.cnt'));
}

// Closing a buffer that is NOT the active one must not switch the editor -
// its runs go back to the pool and the active buffer keeps running.
test('F6 closes an inactive clean buffer without switching', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    const alpha = fcb(machine, 0);
    machine.openFile('DSK1.BETA');
    const betaSlot = slotNum(machine) - 1;
    assert.notEqual(0, betaSlot, 'sanity: ALPHA and BETA in different slots');
    const before = freecnt(machine);
    const freedPages = alpha.freedPages;

    openBufs(machine);
    machine.type('1').run(20);       // select #1 (ALPHA - inactive, clean)
    machine.press('f6').run(120);    // close it

    // The active buffer is untouched - no switch happened.
    assert.equal(slotNum(machine), betaSlot + 1,
                 'closing an inactive buffer must not switch the editor');
    // Its pages went back to the pool and the slot is free.
    assert.equal(freecnt(machine), before + freedPages,
                 "the closed buffer's pages must return to the pool");
    assert.notEqual(fcb(machine, 0).state, 0xffff, 'the slot must be free');
    // The dialog stays open, row #1 now shows (free).
    assertions.screenContains(machine, /#1\s+\(free\)/);
    machine.press('esc').run(60);
    assertions.screenContains(machine, 'BETA LINE ONE');
});

// Closing the ACTIVE buffer with others open: the next in-use slot is
// activated first (edb.table.save has no >ffff guard - the order matters).
test('F6 closes the active buffer and activates the next one', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    const betaSlot = slotNum(machine) - 1;
    const beta = fcb(machine, betaSlot);
    const before = freecnt(machine);
    const freedPages = beta.freedPages;

    openBufs(machine);
    machine.type('2').run(20);       // select #2 (BETA - the active buffer)
    machine.press('f6').run(120);    // close it -> case B

    // The next in-use slot (ALPHA, #1) is activated.
    assert.equal(slotNum(machine), 1, 'the next in-use slot must activate');
    assert.equal(freecnt(machine), before + freedPages);
    assert.notEqual(fcb(machine, betaSlot).state, 0xffff, 'the slot must be free');
    assertions.screenContains(machine, /#2\s+\(free\)/);
    machine.press('esc').run(60);
    assertions.screenContains(machine, 'ALPHA LINE ONE');
});

// Closing the LAST buffer leaves a clean New-file buffer behind (case C:
// edb.clear.sams frees the runs and reseeds, tv.reset re-initialises).
test('F6 closes the last buffer into a New file', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    openBufs(machine);
    machine.press('f6').run(120);    // the only buffer -> case C

    assert.equal(slotNum(machine), 1, 'the New-file slot stays active');
    // The dialog row no longer identifies as ALPHA (the reseed cleared
    // the name), and the editor behind it is empty.
    assertions.screenLacks(machine, 'DSK1.ALPHA');
    machine.press('esc').run(60);
    assertions.screenLacks(machine, 'ALPHA LINE ONE');
});

// A dirty slot raises the confirm (F6 discard / F9 cancel) instead of
// closing - the prompt asks the FCB table, not the resident dirty flag,
// so it works for inactive slots too (their dirty lives in the snapshot).
test('F6 on a dirty buffer raises the confirm; F9 cancels it', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER');       // dirty
    openBufs(machine);
    machine.press('f6').run(60);    // #1 selected (ALPHA - active, dirty)

    assertions.screenContains(machine, 'Unsaved changes');
    assert.equal(machine.peek16(symbolAddress('dialog.bufs.confirm')), 0xffff,
                 'the confirm flag must be raised');

    machine.press('esc').run(60);   // F9 cancels the confirm
    assert.equal(machine.peek16(symbolAddress('dialog.bufs.confirm')), 0,
                 'cancel must clear the flag');
    assertions.screenContains(machine, 'FE/X select buffer');   // hint restored

    machine.press('esc').run(60);   // close the dialog
    assertions.screenContains(machine, 'MARKER');               // edit intact
    assert.equal(fcb(machine, 0).state, 0xffff, 'the buffer must still be open');
});

// The confirmed discard closes the slot - even when it is inactive, whose
// dirty flag lives in the FCB snapshot (slotsDirty), not in edb.dirty.
test('F6 confirmed on a dirty buffer discards it', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER');       // ALPHA dirty
    machine.openFile('DSK1.BETA');                // switch away; ALPHA stays open
    const before = freecnt(machine);
    const alpha = fcb(machine, 0);
    const freedPages = alpha.freedPages;

    openBufs(machine);
    machine.type('1').run(20);       // select #1 (ALPHA - inactive, dirty)
    machine.press('f6').run(60);     // raise the confirm
    assertions.screenContains(machine, 'Unsaved changes');
    machine.press('f6').run(120);    // confirm: discard

    assert.equal(slotNum(machine), 2, 'the active buffer must be untouched');
    assert.equal(freecnt(machine), before + freedPages);
    assert.notEqual(fcb(machine, 0).state, 0xffff, 'the discarded slot must be free');
    assertions.screenContains(machine, /#1\s+\(free\)/);
    machine.press('esc').run(60);
    assertions.screenContains(machine, 'BETA LINE ONE');
});

// ENTER rides edk.act.cmdb.load (a bank-1 action), bypassing the key
// dispatch - it must clear the dialog ID itself, or dialog-scoped keys
// (digits, F6) keep dispatching to the hidden dialog.
test('ENTER in the buffer dialog clears the dialog ID', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    openBufs(machine);
    machine.press('enter').run(120);     // switch to the selected (#1 = ALPHA)
    assert.equal(machine.peek16(symbolAddress('cmdb.dialog')), 0,
                 'the dialog ID must not linger after ENTER');
    assertions.screenContains(machine, 'ALPHA LINE ONE');
});

// A confirm left pending by an ENTER bypass (the dialog never saw the
// key) must not survive into the next dialog session.
test('a confirm left pending by an ENTER bypass is cleared on dialog open', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER');       // dirty
    openBufs(machine);
    machine.press('f6').run(60);     // confirm up (#1 selected)
    machine.press('enter').run(120); // ENTER bypasses the key action
    assert.equal(machine.peek16(symbolAddress('dialog.bufs.confirm')), 0xffff,
                 'the bypass leaves the flag set');
    openBufs(machine);               // reopen
    assert.equal(machine.peek16(symbolAddress('dialog.bufs.confirm')), 0,
                 'dialog open must clear a stale confirm');
    machine.press('f6').run(60);
    assertions.screenContains(machine, 'Unsaved changes');  // confirm raised again
    machine.press('esc').run(60);    // cancel
    machine.press('esc').run(60);    // close
    assertions.screenContains(machine, 'MARKER');
});

// The close frees the text run's WHOLE used extent, not the carve-time
// txlen: the loader grows the run through sams.pool.extend without
// committing txlen (bank 2 has no room for a table write), so a file
// longer than one text page would leak every page the run grew into if
// the close freed by txlen. 100 lines padded to 80 chars = ~96 B each
// (16-byte aligned) = ~9.6 KB = 3 text pages.
const BIG = Array.from({length: 100}, (_, i) =>
    ('BIG LINE ' + String(i + 1).padStart(3, '0') + ' OF ONE HUNDRED').padEnd(80, 'X'));

test('closing a multi-page buffer reclaims all of its pages', () => {
    const machine = boot({BIG, ALPHA});
    machine.openFile('DSK1.BIG');
    const big = fcb(machine, 0);
    assert.ok(big.txend > big.txstart,
              'sanity: the 100-line file must grow the text run past one page');
    machine.openFile('DSK1.ALPHA');
    const before = freecnt(machine);

    openBufs(machine);
    machine.type('1').run(20);       // select #1 (BIG - inactive)
    machine.press('f6').run(120);    // close it

    assert.equal(freecnt(machine), before + big.freedPages,
                 'the whole used extent must return to the pool');
    assert.notEqual(fcb(machine, 0).state, 0xffff, 'the slot must be free');
    machine.press('esc').run(60);
    assertions.screenContains(machine, 'ALPHA LINE ONE');
});
