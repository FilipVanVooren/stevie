'use strict';
// Load-into-Buffer dialog: TRUE same-slot replace on a confirmed occupied
// target (loadbuffix lane, Bug B-1 - wip-loadbufdiag REPORT.md §4.1 +
// owner ruling "true same-slot replace").
//
// Contract under test:
//   When the user explicitly confirms loading into an ALREADY-OCCUPIED
//   target buffer, that buffer is released and the file loads INTO IT -
//   matching the 'Buffer in use - ENTER replace' hint. Pre-fix, with a
//   free slot anywhere below the cap the confirm path performed a
//   BESIDE-LOAD instead: pending.slot was clobbered 0 -> >ffff (auto),
//   the incoming file carved into the FIRST-FREE slot, and the target was
//   freed afterwards (frame-traced in the diagnostic; re-measured on this
//   tree pre-fix: target #1 ended FREE with the file in #3). Under a FULL
//   table the same gesture already took the proven same-slot takeover
//   shape (two committed loadbuf tests pin it) - the fix makes the
//   not-full case take that SAME proven branch unconditionally, so the
//   dialog's meaning no longer flips with table fullness.
//
//   Scope guard: the bare-ENTER auto flow never sets the confirm flag, so
//   it keeps dedupe+first-free exactly as before; only the explicit
//   selected-target confirm changes (map: edk.act.cmdb.load.buf.asm
//   proceed path gated on @loadbuf.confirm).
//
// Staging is user-producible: two buffers open (target occupied WITH a
// visible coexisting neighbor so a beside/auto landing stays visible),
// digit at the occupied slot, confirm ENTER. White-box landing census per
// the diagnostic's approach + the pool-ledger invariant (multifile /
// allocg-reject idiom: free.cnt == pool size - marked bitmap bytes).
// Observables include the sanctioned colour channel for the Bug-A
// residue non-regression check (steering item d).

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {colorRows, screenRows} = require('../harness/screen.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

const GEOM = {
    '2480': {rows: 24, paneTop: 16},
    '3080': {rows: 30, paneTop: 22},
    '6080': {rows: 60, paneTop: 47},
}[mode];
assert.ok(GEOM, `unknown STEVIE_TEST_MODE ${mode}`);

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

/** Resident word peek. */
function word(machine, symbol) {
    const address = symbolAddress(symbol);
    assert.notEqual(address, null, `${symbol} is not in build/list.`);
    return machine.peek16(address);
}
function slotNum(machine) {
    return word(machine, 'edb.slot.num');
}

/** White-box FCB record reader (SAMS page >1f; state-aware). */
function fcbSlot(machine, index) {
    const ram = machine.memory().sams.ram;
    const b = 0x1f000 + 8 + index * 256;
    const u16 = (off) => (ram[b + off] << 8) | ram[b + off + 1];
    let name = '';
    const len = ram[b + 38];
    if (len > 0 && len < 80) {
        for (let k = 0; k < len; k++) name += String.fromCharCode(ram[b + 39 + k]);
    }
    return {inUse: u16(248) === 0xffff, name: name.trim()};
}
function slotsInUse(machine) {
    let n = 0;
    for (let i = 0; i < 10; i++) if (fcbSlot(machine, i).inUse) n++;
    return n;
}

// Pool ledger (allocg-reject.test.cjs idiom): sams.pool.count = 211 pages
// (>20..>f2 inclusive); free.cnt must equal pool size minus marked bytes.
const POOL_BASE = 0x20;
const POOL_COUNT = 211;
function poolLedgerConsistent(machine) {
    const bitmapAddr = symbolAddress('sams.pool.bitmap');
    const cntAddr = symbolAddress('sams.pool.free.cnt');
    assert.notEqual(bitmapAddr, null, 'sams.pool.bitmap is not in build/list.');
    assert.notEqual(cntAddr, null, 'sams.pool.free.cnt is not in build/list.');
    let marked = 0;
    for (let i = 0; i < POOL_COUNT; i++) {
        if (machine.peek8(bitmapAddr + i) !== 0) marked++;
    }
    const free = machine.peek16(cntAddr);
    assert.equal(free, POOL_COUNT - marked,
                 `pool ledger broken: free.cnt=${free}, marked=${marked}, pool=${POOL_COUNT}`);
    return free;
}

/** Cells above the pane deviating from their row-modal paper nibble
 *  (loadbuf-residue.test.cjs metric - Bug-A non-regression check). */
function deviantCellsAbovePane(machine) {
    const census = colorRows(machine, {trim: false}).slice(0, GEOM.paneTop);
    const out = [];
    census.forEach((rowBytes, r) => {
        const counts = {};
        for (const b of rowBytes) counts[b & 0x0f] = (counts[b & 0x0f] || 0) + 1;
        let modal = -1, best = -1;
        for (const [k, n] of Object.entries(counts)) if (n > best) { modal = +k; best = n; }
        rowBytes.forEach((b, c) => {
            if ((b & 0x0f) !== modal) out.push(`r${r}c${c}(full >${b.toString(16)})`);
        });
    });
    return out;
}

/**
 * Residue census with the Item A legitimate-geometry exclusion (default-
 * select lane): the fresh-raise highlight bar paints TAT cols 1..79 of
 * the selected panel row while col 0 stays MARGIN by design (rowxy's
 * ori tmp0,1 - the dialog.bufs.paint extent), so the single cell class
 * (selected row, col 0) deviating from its row modal is expected geometry.
 * EXCLUSION SCOPE (deliberately narrow per review condition): ONLY that
 * one cell on the row @cmdb.dialog.var selects; every other cell keeps
 * full detection power - partial spans, wrong rows and picker-colbar
 * residue anywhere else still fail the verdict exactly as before. When no
 * valid selection exists (sentinel/corrupt/past-cap) NOTHING is excluded.
 * Non-vacuity guard: when the exclusion applies, the selected row must
 * actually carry a modal paper distinct from another rendered panel row -
 * a 'clean' verdict without a painted bar fails loudly instead of passing
 * vacuously (mirrors loadbuf-residue.test.cjs's anti-vacuous-pass rule).
 */
function selBarScreenRow(machine) {
    const rows = screenRows(machine, {trim: false}).slice(0, GEOM.paneTop);
    const origin = rows.findIndex((r) => /^ {2}#\d+\s/.test(r));
    if (origin < 0) return null;
    const cap = word(machine, 'edb.table.limit');
    const sel = word(machine, 'cmdb.dialog.var');
    if (!(sel >= 0 && sel < cap)) return null; // unselected/corrupt: no exclusion
    return origin + sel;
}

function deviantCellsAbovePaneSelBar(machine) {
    const deviants = deviantCellsAbovePane(machine);
    const selRow = selBarScreenRow(machine);
    if (selRow === null) return deviants;
    const census = colorRows(machine, {trim: false});
    const modalPaper = (r) => {
        const counts = {};
        for (const b of census[r] || []) counts[b & 0x0f] = (counts[b & 0x0f] || 0) + 1;
        let modal = -1, best = -1;
        for (const [k, n] of Object.entries(counts)) if (n > best) { modal = +k; best = n; }
        return modal;
    };
    const rows = screenRows(machine, {trim: false}).slice(0, GEOM.paneTop);
    const neighbour = rows.findIndex((r, i) => i !== selRow && /^ {2}#\d+\s/.test(r));
    assert.ok(neighbour >= 0 && modalPaper(selRow) !== modalPaper(neighbour),
              `selection-bar exemption requested but row ${selRow} shows no distinct `
              + `highlight (modal paper >${modalPaper(selRow).toString(16)} vs neighbour `
              + `>${modalPaper(neighbour).toString(16)}) - refusing a vacuous clean verdict`);
    return deviants.filter((d) => !d.startsWith(`r${selRow}c0(`));
}

function noCrash(machine, label) {
    assert.ok(!/crash/i.test(machine.text()),
                `${label} crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
}
function promptUp(machine) {
    return /Load into buffer/.test(machine.text());
}
function confirmUp(machine) {
    return /Buffer in use/.test(machine.text());
}
function openAuto(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    machine.run(60);
    return machine;
}
function raisePicker(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.combo('fctn+b').run(60);
    return machine;
}
function waitLoaded(machine, name, {timeout = 6000} = {}) {
    const wanted = String(name).toUpperCase();
    const deadline = Date.now() + timeout;
    for (;;) {
        if (topLineContent(machine).toUpperCase().startsWith(wanted)) return machine;
        assert.ok(Date.now() < deadline,
                  `loading ${name} timed out;\nscreen:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
        machine.run(10);
    }
}

// ----------------------------------------------------------------------------

test('confirmed occupied target: the file lands IN the replaced slot (true same-slot replace)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');           // #1 = target (occupied, clean)
    waitLoaded(machine, 'DSK1.ALPHA');
    openAuto(machine, 'DSK1.GAMMA');           // #2 = coexisting neighbor
    waitLoaded(machine, 'DSK1.GAMMA');
    assert.equal(slotNum(machine), 2);
    assert.equal(slotsInUse(machine), 2, 'setup: ALPHA #1 + GAMMA #2');
    const freecntBefore = poolLedgerConsistent(machine);

    raisePicker(machine, 'DSK1.BETA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    // (d) BUG-A NON-REGRESSION, inspected WHILE THE DIALOG IS UP - the
    // moment the raise-time TAT strip runs. (Post-session editor censuses
    // are deliberately NOT asserted here: a foreign boot-settling/
    // cursor cell at r1c0 (full >11, paper 1 - NOT the bar's paper e) was
    // measured in settled-editor states and belongs to machinery outside
    // this lane's contract; this flow never paints a colbar anyway.)
    // Item A note (default-select lane): the raised prompt now carries its
    // legitimate default highlight bar, whose col-0 margin cell is expected
    // geometry - the census runs through the narrowly-scoped exclusion
    // (selected row's col 0 only; all other cells keep full detection
    // power, see deviantCellsAbovePaneSelBar). The BUG-A class this
    // census guards - picker-colbar attribute cells surviving the raise -
    // is measured across cols 0..24 of OTHER rows and still fails here.
    const raiseResidue = deviantCellsAbovePaneSelBar(machine);
    assert.deepEqual(raiseResidue, [],
                     `attribute residue inside the raised dialog:\n${raiseResidue.join('\n')}`);
    machine.type('1').run(5);                  // buffer #1 = ALPHA (occupied)
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'an occupied target must raise the confirm');

    // The confirm ENTER: true same-slot replace (owner ruling).
    machine.press('enter').run(60);
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    machine.run(120);                          // let any deferred machinery settle

    // (a) LANDING CENSUS: the file sits in the REPLACED slot itself.
    assert.equal(slotNum(machine), 1,
                 'the confirmed replace must land in the targeted slot #1');
    assert.match(fcbSlot(machine, 0).name, /BETA/,
                 'FCB slot 0 must hold the incoming file after the replace');
    assert.equal(slotsInUse(machine), 2,
                 'replace semantics: ALPHA released, BETA claimed its slot - count stays 2');

    // (b) PRIOR CONTENT GONE: ALPHA survives nowhere (screen or table).
    assert.ok(!/ALPHA LINE/.test(machine.text()), 'the outgoing content must be gone from the screen');
    assert.ok(!/ALPHA/.test(fcbSlot(machine, 0).name), 'slot 0 must no longer hold ALPHA');

    // (c) NEIGHBOR INTACT + POOL LEDGER CONSISTENT AFTER THE REPLACE.
    machine.combo('ctrl+2').run(60);
    assert.match(topLineContent(machine), /GAMMA/, 'the coexisting neighbor must survive');
    const freecntAfter = poolLedgerConsistent(machine);
    assert.ok(freecntAfter > 0 && freecntAfter < POOL_COUNT,
             `freecnt sanity: expected a live pool value, got ${freecntAfter} (before=${freecntBefore})`);
    noCrash(machine, 'true same-slot replace');

    // Editability smoke: the replaced buffer accepts typing.
    machine.type('ZZZ').run(20);
    assert.match(machine.text(), /ZZZ/, 'the replaced buffer must be editable');
    noCrash(machine, 'true same-slot replace editability');
});

test('confirmed replace of a DIRTY target also takes the same slot (D2 gates both)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    waitLoaded(machine, 'DSK1.ALPHA');
    machine.alphaLock(true).type('EDITME').run(20);   // dirty #1
    machine.alphaLock(false);
    assert.equal(word(machine, 'edb.dirty'), 0xffff, 'setup: ALPHA must be dirty');
    openAuto(machine, 'DSK1.GAMMA');
    waitLoaded(machine, 'DSK1.GAMMA');

    raisePicker(machine, 'DSK1.BETA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    machine.type('1').run(5);
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'the D2 gate confirms dirty targets too');

    machine.press('enter').run(60);
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    machine.run(120);
    assert.equal(slotNum(machine), 1, 'the dirty replace must land in the targeted slot #1');
    assert.match(fcbSlot(machine, 0).name, /BETA/, 'FCB slot 0 must hold the incoming file');
    assert.ok(!/EDITME|ALPHA LINE/.test(machine.text()),
              'the confirmed-outgoing buffer (and its edits) must be gone');
    assert.equal(slotsInUse(machine), 2, 'count stays stable across the dirty replace');
    poolLedgerConsistent(machine);
    noCrash(machine, 'dirty-target same-slot replace');
});
// ----------------------------------------------------------------------------
// Last-buffer shape (edb.file.close CASE C): closing the ACTIVE slot when it
// is the table's ONLY allocation reseeds it in place as a clean [New file]
// instead of freeing it (the editor always keeps a current buffer). The
// proceed path therefore hands the load to the AUTO target in this shape:
// at #0 the Q4 reuse idiom lands the file IN the replaced slot; above #0
// the carve takes first-free (disclosed limitation - see the EDGE pin).
// ----------------------------------------------------------------------------

test('last buffer at #1 (clean): the confirmed replace still lands IN #1 via Q4', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    // Fresh boot: slot #1 holds the pristine [New file] - count==1, cur==0,
    // the exact case-C shape. No opens needed.
    assert.equal(slotsInUse(machine), 1, 'setup: the boot [New file] is the sole allocation');
    assert.equal(slotNum(machine), 1);
    const freecntBefore = poolLedgerConsistent(machine);

    raisePicker(machine, 'DSK1.BETA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    machine.type('1').run(5);                  // #1 = the boot [New file] (occupied)
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'the occupied boot slot must raise the confirm (D2 gates it)');

    machine.press('enter').run(60);
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    machine.run(120);

    // LANDING CENSUS: Q4 reused the reseeded slot - the file IS in #1.
    assert.equal(slotNum(machine), 1, 'the last-buffer replace must land in slot #1');
    assert.match(fcbSlot(machine, 0).name, /BETA/,
                 'FCB slot 0 must hold the incoming file after the Q4-reuse replace');
    assert.equal(slotsInUse(machine), 1, 'replace semantics: one buffer in, one buffer out');
    poolLedgerConsistent(machine);
    assert.ok(machine.peek16(symbolAddress('sams.pool.free.cnt')) > 0, 'pool still live');
    void freecntBefore;
    noCrash(machine, 'last-buffer clean replace (#1 via Q4)');
});

test('last buffer at #1 (dirty): the confirmed replace discards the edits AND lands IN #1', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    // Dirty the BOOT [New file] directly (no load needed): typing makes the
    // sole buffer dirty - the D2 gate confirms dirty targets too.
    machine.alphaLock(true).type('EDITME').run(20);
    machine.alphaLock(false);
    assert.equal(word(machine, 'edb.dirty'), 0xffff, 'setup: the boot buffer must be dirty');

    raisePicker(machine, 'DSK1.BETA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    machine.type('1').run(5);
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'the D2 gate confirms dirty targets too');

    machine.press('enter').run(60);
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    machine.run(120);

    assert.equal(slotNum(machine), 1, 'the dirty last-buffer replace must land in slot #1');
    assert.match(fcbSlot(machine, 0).name, /BETA/, 'FCB slot 0 must hold the incoming file');
    assert.ok(!/EDITME/.test(machine.text()), 'the confirmed-outgoing edits must be gone');
    assert.equal(slotsInUse(machine), 1, 'count stays stable across the dirty last-buffer replace');
    poolLedgerConsistent(machine);
    noCrash(machine, 'last-buffer dirty replace (#1 via Q4)');
});

test('EDGE (disclosed limitation): a last buffer ABOVE slot #1 releases the target; the file arrives at first-free, not the target', () => {
    // KNOWN LIMITATION, never aspirational behavior - asserted as observable
    // reality per the test-honesty rule. Choreography: move the sole buffer
    // above slot #1 (digit-'2' load carves #2 while the boot [New file]
    // still holds #1; ^K-close #1 - inactive, case A - leaves #2 alone), so
    // the next confirmed replace targets a case-C shape at slot index 1.
    // There, Q4 cannot fire (its reuse condition requires cur==0), so the
    // auto-routed load takes the FIRST-FREE slot instead of the target.
    // Follow-up (named candidate, bank-8 scoped, NOT tonight's lane): extend
    // _edb.file.claim/Q4 past slot 0 so same-slot landing survives here too.
    const machine = boot({ALPHA, BETA, GAMMA});
    raisePicker(machine, 'DSK1.ALPHA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    machine.type('2').run(5);                  // #2 = free -> straight proceed
    machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.ALPHA');
    machine.run(60);
    assert.equal(slotNum(machine), 2, 'setup: ALPHA now sits in #2');
    assert.equal(slotsInUse(machine), 2, 'setup: boot [New file] #1 + ALPHA #2');

    // Close #1 (the inactive [New file]) through the File Buffers switcher:
    // case A (not active) frees it cleanly, leaving #2 as the sole buffer.
    machine.combo('ctrl+k').run(60);
    assert.match(machine.text(), /File Buffers|Buffer/i, 'the switcher must be up');
    machine.press('f6').run(60);               // selection starts on row #1
    if (/Unsaved|discard/i.test(machine.text())) machine.press('f6').run(120);
    machine.run(40);
    machine.press('esc').run(60);
    assert.equal(slotsInUse(machine), 1, 'setup: #1 closed, ALPHA #2 remains sole');
    assert.equal(slotNum(machine), 2, 'setup: the active slot stays #2');

    raisePicker(machine, 'DSK1.GAMMA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    machine.type('2').run(5);                  // #2 = ALPHA (occupied, LAST buffer)
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'the occupied last buffer must raise the confirm');

    machine.press('enter').run(60);
    waitLoaded(machine, 'DSK1.GAMMA');
    machine.run(120);

    // OBSERVABLE REALITY (the disclosed edge): the file ARRIVES, the target
    // is RELEASED, but the landing is first-free (#1), NOT the target (#2).
    // And case C never frees: the reseeded [New file] REMAINS allocated in
    // #2 beside the incoming buffer - the table ends at TWO allocations
    // (measured), unlike the #1 shape where Q4 reused the reseed itself.
    assert.ok(/GAMMA LINE ONE/.test(machine.text()) ||
              topLineContent(machine).toUpperCase().includes('GAMMA'),
              'the incoming file must arrive even in the edge shape');
    assert.equal(slotNum(machine), 1,
                 'EDGE: without the bank-8 follow-up the landing degrades to first-free (#1)');
    const tgt = fcbSlot(machine, 1);
    assert.ok(tgt.inUse && !/ALPHA/.test(tgt.name),
              `EDGE: the targeted slot #2 must hold the case-C reseed, not ALPHA (got ${JSON.stringify(tgt)})`);
    assert.equal(slotsInUse(machine), 2,
                 'EDGE: GAMMA (#1) + the case-C reseed (#2) both stay allocated - documented shape');
    poolLedgerConsistent(machine);
    noCrash(machine, 'EDGE last-buffer-above-#1 (disclosed limitation)');
});
