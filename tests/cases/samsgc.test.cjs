'use strict';
// SAMS GC Phase 2, commit 4 - the test matrix for the DORMANT compaction
// engine (feat-sams-gc: aa002d7b orphan rollback + 4b68f301 companion gate
// + 41ee5a43 bank-9 engine, no caller yet).
//
// Scope ruling (overnight mission): EVERYTHING except trigger behavior.
// The C3 trigger integration is HELD - auto-retry surfaces the pre-existing
// reopen-after-failed-load DSR defect (io.err.file_error(7), diagnosed on
// pure base ccbd40f5; see scratch/gc/REPORT-reopen-defect.md). Resume
// checklist for the trigger layer: scratch/gc/c3-held/README. NO
// trigger-behavior assertions live here; the one place the future trigger
// would change an expectation is marked TODO(C3) in the E1 case below.
//
// RED reference (archived, uncommitted diagnostic-lane tooling):
//   scratch/gc/red-e1.cjs + scratch/gc/logs/snapshots.jsonl - on the stacked
//   branch pre-rollback, the E1 recipe's MED death left an orphan: the
//   prepared slot stayed IN USE holding its carve with the identity cleared
//   ('' / displayed '[New file]', Phase-0 report §3.6 lineage), freecnt
//   stayed drained by the leaked pages, and each retry stacked another
//   orphan toward "Too many files.". GREEN (this tree, aa002d7b contract,
//   re-measured for this file by scratch/gc/probe-commit4*.cjs):
//   freecnt restores EXACTLY to the pre-open value, no phantom occupants,
//   the ledger diffs clean against the FCB-derived expectation, and a
//   refused retry stacks nothing.
//
// Geometry notes (measured live, 3080; pool-side facts are VDP-mode
// independent - the suite runs in all three modes):
//   boot:      freecnt 209, resident #1 '' L1 tx>40+3 ix>20x1, blockEnd>f3
//   E1 stage:  BIGA 400x78 Q4-reuses #1 on the boot runs, TINY carves #2,
//              BIGB 400x78 carves #3 (ix relocated top-down near >ee)
//   MED 300x78 dies at the producer wall ("Index full.", ~f464) with the
//              pool at freecnt 189 - compaction NEVER FIRES on this tree
//              (the engine is dormant), so the death itself is EXPECTED and
//              pinned as such below; do not mistake it for a regression.
//   retry:     refused at fh.file.open by the DSR with code 7 (~f24) - the
//              adjudicated-hold defect; the pin is that the refusal leaves
//              the pool and table bit-identical (zero stack-up).
//
// Inherited coverage: the allocg guard-reject resume regression lives in
// tests/cases/allocg-reject.test.cjs and runs green in all three modes in
// the CI-of-record (its "3080-only" residual was discharged in the Phase-2
// final report); this file does not duplicate it.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

// ---------------------------------------------------------------------------
// Geometry, resolved from build/list so a moved struct fails loudly.
// ---------------------------------------------------------------------------
const ADDR = {};
for (const [key, sym] of Object.entries({
    freecnt: 'sams.pool.free.cnt', bitmap: 'sams.pool.bitmap',
    slotNum: 'edb.slot.num', dirty: 'edb.dirty', lines: 'edb.lines',
    pabstat: 'fh.pabstat', dialog: 'cmdb.dialog', confirm: 'dialog.bufs.confirm',
})) {
    const a = symbolAddress(sym);
    assert.ok(a !== null, `${sym} must be in build/list`);
    ADDR[key] = a;
}
// equ.asm ground truth - guard against a stale listing.
assert.equal(ADDR.freecnt, 0xa608, 'geometry drift: sams.pool.free.cnt moved');
assert.equal(ADDR.bitmap, 0xa60a, 'geometry drift: sams.pool.bitmap moved');
assert.equal(ADDR.slotNum, 0xada4, 'geometry drift: edb.slot.num moved');

const POOL_COUNT = 211; // sams.pool.count (>20 .. >f2)

/** n lines of roughly width chars, tagged for identification. */
function mkLines(n, width, tag) {
    const out = [];
    for (let i = 1; i <= n; i++) {
        const head = `${tag}${String(i).padStart(4, '0')} `;
        out.push(head + 'x'.repeat(Math.max(0, width - head.length)));
    }
    return out;
}

function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

const freecnt = (m) => m.peek16(ADDR.freecnt);

/** Marked bitmap byte count (any nonzero: hard >0100 or soft corridor >0200). */
function markedCount(m) {
    let n = 0;
    for (let i = 0; i < POOL_COUNT; i++) if (m.peek8(ADDR.bitmap + i) !== 0) n++;
    return n;
}

/** The pool ledger invariant: free.cnt agrees with the bitmap walk exactly. */
function assertLedger(m, what) {
    assert.equal(freecnt(m) + markedCount(m), POOL_COUNT,
                 `${what}: free.cnt + marked pages must equal the pool count`);
}

/** The set of marked pool pages (page numbers >20..>f2). */
function markedSet(m) {
    const s = new Set();
    for (let i = 0; i < POOL_COUNT; i++) if (m.peek8(ADDR.bitmap + i) !== 0) s.add(0x20 + i);
    return s;
}

/**
 * Exact ledger-vs-records diff: every marked page must belong to an in-use
 * slot's union extents and vice versa (validate-e1.cjs idiom). Stray marks
 * are leaks; missing marks are corruption waiting to happen. Only sound
 * while no slot has been reseeded to the boot-empty shape in between (stale
 * FCB extents of a reseeded slot would show up as phantom 'missing') - none
 * of these cases closes the last buffer.
 */
function assertLedgerExact(m, what) {
    const marked = markedSet(m);
    const want = new Set();
    for (const s of liveSlots(m)) {
        const top = Math.max(s.txend, s.txstart + s.txlen - 1);
        for (let p = s.txstart; p <= top; p++) want.add(p);
        for (let p = s.ixstart; p <= s.ixstart + s.ixlen - 1; p++) want.add(p);
        for (let p = s.ixstart; p <= s.idxhi; p++) want.add(p);
    }
    const stray = [...marked].filter((p) => !want.has(p));
    const missing = [...want].filter((p) => !marked.has(p));
    assert.deepStrictEqual(
        {stray: stray.map((p) => '> ' + p.toString(16)), missing: missing.map((p) => '> ' + p.toString(16))},
        {stray: [], missing: []},
        `${what}: the bitmap must agree with the FCB-derived record extents exactly`);
}

/** White-box FCB read of one slot (table on SAMS page >1f). */
function fcbOf(m, slotIdx) {
    const ram = m.memory().sams.ram;
    const b = 0x1f000 + 8 + slotIdx * 256;
    const u16 = (o) => (ram[b + o] << 8) | ram[b + o + 1];
    return {state: u16(248), dirtySnap: u16(6), linesSnap: u16(4),
            topline: u16(232), fbrow: u16(250),
            txstart: u16(238), txlen: u16(240), txend: u16(242),
            ixstart: u16(244), ixlen: u16(246), idxhi: u16(228)};
}

/** Raw text-extent bytes of a slot (pages txstart .. max(txend, carve top)). */
function textBytes(m, slotIdx) {
    const f = fcbOf(m, slotIdx);
    const ram = m.memory().sams.ram;
    const top = Math.max(f.txend, f.txstart + f.txlen - 1);
    const out = [];
    for (let p = f.txstart; p <= top; p++) out.push(...ram.subarray(p * 0x1000, p * 0x1000 + 0x1000));
    return Buffer.from(out);
}

/** In-use slots as comparable records (stable keys only). */
function liveSlots(m) {
    const ram = m.memory().sams.ram;
    const out = [];
    for (let i = 0; i < 10; i++) {
        const b = 0x1f000 + 8 + i * 256;
        const u16 = (o) => (ram[b + o] << 8) | ram[b + o + 1];
        if (u16(248) !== 0xffff) continue; // state != in-use: free-slot fields are garbage
        const nameLen = ram[b + 38];
        let name = '';
        if (nameLen > 0 && nameLen < 80) {
            for (let k = 0; k < nameLen; k++) name += String.fromCharCode(ram[b + 39 + k]);
        }
        out.push({slot: i + 1, name: name.trim(), lines: u16(4) + 1, dirty: u16(6) !== 0,
                  txstart: u16(238), txlen: u16(240), txend: u16(242),
                  ixstart: u16(244), ixlen: u16(246), idxhi: u16(228)});
    }
    return out.sort((a, b) => a.slot - b.slot);
}

const topRaw = (m) => (m.screen()[0] ?? '');
const topContent = (m) => topRaw(m).slice(3).replace(/^\s+/, '');

/** Error lines still on screen (stale-message detector + terminal signals). */
function errLines(m) {
    return m.text().split('\n')
        .map((r) => r.trim())
        .filter((r) => /Index full|Failed |I\/O error code|Too many files/i.test(r));
}

/** Run frames until no stale error line remains (bounded). */
function clearErrText(m, timeout = 300) {
    for (let i = 0; i < timeout; i++) {
        if (errLines(m).length === 0) return true;
        m.run(1);
    }
    return errLines(m).length === 0;
}

/**
 * Load through the Open dialog, DETECTING failure instead of throwing - the
 * E1/NOSUCH legs must observe the terminal state, not die on it. Returns
 * {ok, reason, errLines?, frames}. (allocg-reject openLoad idiom, extended
 * with the 'Failed ...' / I/O-error-code signals the harness openFile lacks.)
 */
function tryLoad(m, name, timeout = 4500) {
    clearErrText(m);
    const wanted = String(name).toUpperCase();
    m.combo('ctrl+o').run(20).press('f3').run(5);
    m.type(name).run(5);
    m.press('enter');
    for (let round = 0; round < 5; round++) {
        const t = m.text();
        if (/Load into buffer|Buffer in use/.test(t)) { m.press('enter').run(15); continue; }
        break;
    }
    for (let f = 0; f < timeout; f++) {
        m.run(1);
        if ((f & 7) === 0) {
            const errs = errLines(m);
            if (errs.length) {
                // Let the message finish drawing BEFORE reading it back: the
                // pane renders progressively, and 6080 showed a captured
                // "Failed loading fi" fragment failing whole-string asserts.
                m.run(60);
                return {ok: false, reason: 'error', frames: f, errLines: errLines(m)};
            }
            if (topContent(m).toUpperCase().startsWith(wanted)) { m.run(40); return {ok: true, frames: f}; }
        }
    }
    return {ok: false, reason: 'timeout', frames: timeout, errLines: errLines(m)};
}

/**
 * Close buffer #(slotNo, 1-based) through the ^K buffer dialog. Detection
 * rides the resident dialog-ID word (cmdb.dialog == id.dialog.bufs = 109),
 * not screen text: under load the pane renders progressively and a text match
 * can lag the raise by hundreds of frames (observed live). NB id.dialog.bufs
 * is a numeric EQU - symbolAddress() yields its VALUE-as-address (>006d),
 * useless for peeking - hence the literal (allocg-reject lesson). Clean
 * slots close on the first F6; a raised confirm gets the second-F6 discard
 * fallback so the helper never wedges on a dirty slot.
 */
const BUFS_DIALOG_ID = 109; // id.dialog.bufs (equ.asm) - the "File Buffers" list
function closeSlotByNumber(m, slotNo) {
    const up = () => m.peek16(ADDR.dialog) === BUFS_DIALOG_ID;
    let raised = false;
    for (let attempt = 0; attempt < 3 && !raised; attempt++) {
        m.combo('ctrl+k').run(30);
        for (let f = 0; f < 300 && !raised; f++) { m.run(1); raised = up(); }
        if (!raised) m.press('esc').run(30);
    }
    assert.ok(raised, 'the buffer dialog must raise (cmdb.dialog never reached 109)');
    for (let i = 1; i < slotNo; i++) m.press('down').run(20);
    m.press('f6').run(120);
    if (m.peek16(ADDR.confirm) === 0xffff || /Unsaved|discard/i.test(m.text())) {
        m.press('f6').run(120); // confirmed discard
    }
    m.run(40);
    m.press('esc').run(60);
    return m;
}

/** Switch to buffer #(n) via the Ctrl+digit chord (^0 = #10). */
const jumpTo = (m, n) => m.combo(n === 10 ? 'ctrl+0' : `ctrl+${n}`).run(80);

// ---------------------------------------------------------------------------
// (a) E1 recipe - the orphan-rollback contract on the dormant tree.
// ---------------------------------------------------------------------------
test('E1 rollback contract: a producer-death load restores the pool exactly and stacks nothing on retry', () => {
    const BIGA = mkLines(400, 78, 'A');
    const TINY = ['T0001', 'T0002', 'T0003'];
    const BIGB = mkLines(400, 78, 'B');
    const MED = mkLines(300, 78, 'M');
    const m = boot({BIGA, TINY, BIGB, MED});
    assertLedger(m, 'boot');

    for (const n of ['DSK1.BIGA', 'DSK1.TINY', 'DSK1.BIGB']) {
        const r = tryLoad(m, n);
        assert.ok(r.ok, `staging load ${n} must succeed: ${JSON.stringify(r)}`);
        assertLedger(m, `after ${n}`);
    }
    closeSlotByNumber(m, 2); // TINY (#2) - frees its mid-pool hole
    assertLedger(m, 'after closing TINY');

    const baseFreecnt = freecnt(m);
    const baseSlots = liveSlots(m);
    assert.equal(baseSlots.length, 2, `E1 baseline must hold exactly two buffers, got ${JSON.stringify(baseSlots.map((s) => s.name))}`);
    for (const s of baseSlots) assert.match(s.name, /^DSK1\./, `baseline slots must carry real names: ${s.name}`);
    assertLedgerExact(m, 'pre-MED-attempt');

    // -- THE DEATH (expected on a dormant tree - see header). MED's carve
    // hits the producer wall; compaction never fires because the engine has
    // no caller on this tree (C3 trigger held). The RED baseline showed the
    // same death PLUS an orphan aftermath; the death itself is not the bug.
    const rMed = tryLoad(m, 'DSK1.MED', 6000);
    assert.ok(!rMed.ok, 'MED must fail on the dormant tree (compaction is unreachable)');
    assert.ok(rMed.errLines.some((l) => /Index full/i.test(l)),
              `MED must die at the producer wall with "Index full.": ${JSON.stringify(rMed)}`);
    m.run(120);

    // -- ROLLBACK CONTRACT: the prepared slot went back to its pre-open
    // state. freecnt restores EXACTLY (RED: stayed drained by the leak),
    // the table shows no phantom occupant (RED: slot #2 ''/'[New file]'
    // holding the carve), and the ledger diffs clean against the records.
    assert.equal(freecnt(m), baseFreecnt,
                 'the failed load must restore freecnt exactly (orphan-rollback contract, aa002d7b)');
    assert.deepStrictEqual(liveSlots(m), baseSlots,
                         'the failed load must leave the table bit-identical (no orphan, no lost buffer)');
    for (const s of liveSlots(m)) {
        assert.notEqual(s.name, '', 'no in-use slot may carry a cleared identity (phantom orphan)');
        assert.match(s.name, /^DSK1\./, `every survivor keeps its real name: got '${s.name}'`);
    }
    assertLedgerExact(m, 'post-MED-death');

    // -- CALLER-CONTEXT PIN (condition 4, formally committed): every live
    // buffer's state - identity, line count, dirty flag, run extents - is
    // bit-identical across the whole affair, INCLUDING the buffer that was
    // active before the attempt. The active-slot NUMBER may land elsewhere
    // (measured: #3 -> #1, the table predecessor of the released carve):
    // the load necessarily activates the prepared slot, and the rollback
    // lands on a live successor - the pin is state integrity plus a sane,
    // correctly-rendered landing, not landing-slot identity.
    const landed = m.peek16(ADDR.slotNum);
    const landedSlot = baseSlots.find((s) => s.slot === landed);
    assert.ok(landedSlot, `the editor must land on a live buffer, got slot #${landed}`);
    assert.match(topRaw(m), new RegExp(`^#${landed}\\s`), 'the top line must render the landed slot tag');
    assert.ok(topRaw(m).includes(landedSlot.name),
              `the top line must show the landed buffer's real name: ${JSON.stringify(topRaw(m))}`);
    assert.doesNotMatch(topRaw(m), /\[New file\]/, 'a rolled-back load must not paint [New file] over a live buffer');
    assert.equal(m.peek16(ADDR.dirty), 0, 'the landed buffer must be clean after the affair');

    // -- RETRY LEG. TODO(C3): with the trigger wired AND the reopen defect
    // fixed, this retry would reach the loader (and compaction would fire);
    // until then the retry is refused at fh.file.open by the pre-existing
    // DSR defect - fingerprint pinned below so the day it changes, the test
    // says so loudly. Resume checklist: scratch/gc/c3-held/README.
    // What MUST hold today either way: the refused attempt STACKS NOTHING.
    clearErrText(m);
    const rRetry = tryLoad(m, 'DSK1.MED', 6000);
    assert.ok(!rRetry.ok, 'the retry must not silently succeed on a dormant tree');
    assert.ok(rRetry.errLines.some((l) => /Failed loading file: DSK1\.MED/i.test(l)),
              `retry terminal signal expected: ${JSON.stringify(rRetry)}`);
    assert.ok(rRetry.errLines.some((l) => /I\/O error code: 7/i.test(l)),
              `the reopen defect's code-7 fingerprint must show: ${JSON.stringify(rRetry)}`);
    assert.equal(m.peek16(ADDR.pabstat), 7, 'fh.pabstat must carry io.err.file_error(7) from the refused open');
    m.run(120);
    assert.equal(freecnt(m), baseFreecnt, 'the refused retry must stack nothing (freecnt unchanged)');
    assert.deepStrictEqual(liveSlots(m), baseSlots, 'the refused retry must stack nothing (table unchanged)');
    assertLedgerExact(m, 'post-retry');
    assert.doesNotMatch(m.text(), /crash/i, 'no CPU crash anywhere in the E1 affair');
    m.press('esc').run(30);
});

// ---------------------------------------------------------------------------
// (e) Companion gate fix (4b68f301): an I/O-error load that rolls back must
// not let the error callback reset the SUCCESSOR's filename.
// ---------------------------------------------------------------------------
test('companion gate: an I/O-error load leaves the successor filename intact (4b68f301)', () => {
    const BIGA = mkLines(400, 78, 'A');
    const TINY = ['T0001', 'T0002', 'T0003'];
    const BIGB = mkLines(400, 78, 'B');
    const m = boot({BIGA, TINY, BIGB});

    for (const n of ['DSK1.BIGA', 'DSK1.TINY', 'DSK1.BIGB']) {
        const r = tryLoad(m, n);
        assert.ok(r.ok, `staging load ${n} must succeed: ${JSON.stringify(r)}`);
    }
    closeSlotByNumber(m, 2);
    assertLedger(m, 'pre-NOSUCH');
    const baseFreecnt = freecnt(m);
    const baseSlots = liveSlots(m);
    assertLedgerExact(m, 'pre-NOSUCH-exact');

    // DSK1.NOSUCH exists nowhere on DSK1: the open fails inside the loader,
    // which takes the abort path - the same gated rollback shape as the E1
    // death, driven by a DSR I/O error instead of the pool wall.
    const r = tryLoad(m, 'DSK1.NOSUCH');
    assert.ok(!r.ok, 'loading a missing file must fail');
    assert.ok(r.errLines.some((l) => /Failed loading file: DSK1\.NOSUCH/i.test(l)),
              `terminal signal expected: ${JSON.stringify(r)}`);
    assert.ok(r.errLines.some((l) => /I\/O error code: 2/i.test(l)),
              `the DSR open-failure code must surface: ${JSON.stringify(r)}`);
    m.run(120);

    assert.equal(m.ioErrorCode(), 2, 'the harness-visible error code must be the DSR open failure');
    assert.equal(m.peek16(ADDR.pabstat), 2, 'fh.pabstat must carry the DSR status');
    const ioFail = m.ioFailure();
    assert.ok(ioFail !== null && /DSK1\.NOSUCH/i.test(ioFail), `the message pane must name the file: ${ioFail}`);

    // The rollback ran (same gates as E1): pool restored, table intact...
    assert.equal(freecnt(m), baseFreecnt, 'the failed open must restore freecnt exactly');
    assert.deepStrictEqual(liveSlots(m), baseSlots, 'the failed open must leave the table bit-identical');
    assertLedgerExact(m, 'post-NOSUCH');

    // ...and the COMPANION GATE held: the error callback skipped its
    // '[New file]' name reset because @fh.temp3 marked the rollback, so the
    // resident successor keeps its identity. RED reference (pre-4b68f301):
    // the E1 trace showed '[New file] 400' painted over live BIGA content;
    // with the gate the same trace reads 'DSK1.BIGA 400'.
    const landed = m.peek16(ADDR.slotNum);
    const landedSlot = baseSlots.find((s) => s.slot === landed);
    assert.ok(landedSlot, 'the editor must land on a live buffer');
    assert.match(topRaw(m), new RegExp(`^#${landed}\\s`), 'top line renders the landed slot');
    assert.ok(topRaw(m).includes(landedSlot.name),
              `the successor's filename must survive the rolled-back I/O-error load: ${JSON.stringify(topRaw(m))}`);
    assert.doesNotMatch(topRaw(m), /\[New file\]/,
                        'the fioerr name-reset must not hit the successor (4b68f301 gate)');
    assert.doesNotMatch(m.text(), /crash/i, 'no CPU crash in the NOSUCH affair');
    m.press('esc').run(30);
});

// ---------------------------------------------------------------------------
// (b) P2 churn contract: repeated open/close cycles accumulate zero orphans.
// ---------------------------------------------------------------------------
test('P2 churn: repeated open/close cycles accumulate zero orphans', () => {
    const ANCHOR = ['N0001', 'N0002', 'N0003'];
    const ALPHA = mkLines(150, 60, 'a');
    const BETA = mkLines(150, 60, 'b');
    const GAMMA = mkLines(150, 60, 'g');
    const m = boot({ANCHOR, ALPHA, BETA, GAMMA});

    // The anchor buffer stays open for the whole churn. Shape note (measured
    // in the diagnostic lane, scratch/gc/probe-commit4b.cjs PART A): closing
    // the LAST buffer enters the reseed state where the open-dialog chord
    // stopped answering within 2400 frames and typed text landed in the
    // editor - not chased here (out of mission scope, zero src edits), and
    // the churn stays inside the two-buffer regime real users live in.
    const rAnchor = tryLoad(m, 'DSK1.ANCHOR');
    assert.ok(rAnchor.ok, `the anchor load must succeed: ${JSON.stringify(rAnchor)}`);
    const cycleBase = freecnt(m);
    const baseLive = liveSlots(m);
    assert.equal(baseLive.length, 1, 'churn baseline holds exactly the anchor');
    assert.equal(baseLive[0].name, 'DSK1.ANCHOR');
    assertLedgerExact(m, 'churn-baseline');

    // Five cycles over three names - ALPHA and BETA each run twice, which
    // also exercises the normal same-file reopen (F5 lineage: a NORMAL
    // close+reopen is fine; the poison is abnormal-end-specific).
    const names = ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA', 'DSK1.ALPHA', 'DSK1.BETA'];
    for (let i = 0; i < names.length; i++) {
        const name = names[i];
        const r = tryLoad(m, name);
        assert.ok(r.ok, `cycle ${i}: opening ${name} must succeed: ${JSON.stringify(r)}`);
        let live = liveSlots(m);
        assert.equal(live.length, baseLive.length + 1, `cycle ${i}: exactly one buffer beyond the anchor`);
        const opened = live.find((s) => s.name === name);
        assert.ok(opened, `cycle ${i}: ${name} must occupy a slot, got ${JSON.stringify(live.map((s) => s.name))}`);
        assert.ok(freecnt(m) < cycleBase, `cycle ${i}: the open must consume pool pages`);
        assertLedger(m, `cycle ${i} open`);

        closeSlotByNumber(m, opened.slot);
        m.run(60);
        live = liveSlots(m);
        assert.deepStrictEqual(live.map((s) => s.name), baseLive.map((s) => s.name),
                               `cycle ${i}: after the close only the anchor may remain`);
        assert.equal(freecnt(m), cycleBase,
                     `cycle ${i}: a clean close must return every page (zero orphan accumulation)`);
        assertLedgerExact(m, `cycle ${i} closed`);
    }

    // The anchor survived five carves-and-releases untouched.
    const anchorNow = liveSlots(m).find((s) => s.name === 'DSK1.ANCHOR');
    assert.deepStrictEqual(anchorNow, baseLive[0], 'the anchor buffer must be bit-identical after the churn');
    assert.equal(errLines(m).length, 0, 'no error line may survive a healthy churn session');
    assert.doesNotMatch(m.text(), /crash/i, 'no CPU crash in the churn');
    m.press('esc').run(30);
});

// ---------------------------------------------------------------------------
// (c)+(d) Integrity matrix: content bytes, dirty flags, view round-trips,
// snapshot save/load cycle + reopen, slottag/topline rendering - plus the
// dirty-confirm close mechanics, all user-producible states.
// ---------------------------------------------------------------------------
test('integrity matrix: bytes, views, dirty flags and the save/reopen cycle survive the exercised flows', () => {
    const SRC = mkLines(200, 78, 'S');
    const OTHER = ['O0001', 'O0002', 'O0003', 'O0004', 'O0005'];
    const m = boot({SRC, OTHER});

    m.openFile('DSK1.SRC');
    const srcSlot = m.peek16(ADDR.slotNum) - 1;
    m.openFile('DSK1.OTHER');
    const otherSlot = m.peek16(ADDR.slotNum) - 1;
    assert.notEqual(srcSlot, otherSlot, 'SRC and OTHER must occupy different slots');
    assertLedger(m, 'integrity-staging');

    // -- View round-trip across activates (pristine buffer).
    jumpTo(m, srcSlot + 1);
    m.run(40);
    const bytes0 = textBytes(m, srcSlot);
    assert.ok(bytes0.length >= 4 * 1024, 'sanity: the text extent must span real pages');
    m.press('bot').run(80);
    const rowsAtBot = m.text().split('\n').slice(0, 5).map((r) => r.slice(0, 44));
    assert.ok(rowsAtBot.some((r) => /S01\d\d|S0200/.test(r)),
              `parking at the buffer end must show the tail: ${JSON.stringify(rowsAtBot)}`);

    jumpTo(m, otherSlot + 1);
    m.run(40);
    assert.match(topRaw(m), new RegExp(`^#${otherSlot + 1}\\s`), 'slottag rendering follows the active slot');
    assert.ok(topRaw(m).includes('DSK1.OTHER'), 'the top line renders the active buffer name');
    const deact = fcbOf(m, srcSlot);
    assert.ok(deact.topline > 0, `deactivating must snapshot the parked view row (got >${deact.topline.toString(16)})`);
    assert.ok(deact.fbrow > 0, 'deactivating must snapshot the frame-buffer row');
    assert.equal(deact.dirtySnap, 0, 'a pristine buffer snapshots clean');

    jumpTo(m, srcSlot + 1);
    m.run(60);
    const rowsBack = m.text().split('\n').slice(0, 5).map((r) => r.slice(0, 44));
    assert.deepStrictEqual(rowsBack, rowsAtBot,
                           'the view must round-trip exactly across the activate pair');
    assert(Buffer.compare(bytes0, textBytes(m, srcSlot)) === 0,
         'buffer bytes must be identical across the activate round-trip');

    // -- Snapshot save cycle: an UNEDITED buffer saves byte-identically.
    m.saveFile('DSK1.SRCBAK');
    disk.flushWrites(m);
    const recs = disk.records(m, 'SRCBAK');
    assert.ok(recs !== null, 'DSK1.SRCBAK must exist on the drive');
    assert.equal(recs.length, SRC.length, 'the saved record count must match the buffer');
    recs.forEach((r, i) => assert.equal(r, SRC[i], `record ${i} must round-trip byte-identically`));

    // -- Dirty leg: a single-character insert at the load cursor (the proven
    // idiom - bot-parked appends wander through the input-path quirks
    // multifile documents; this insert has one predictable outcome).
    m.press('top').run(40);
    m.alphaLock(true);
    m.type('Z').run(60);
    for (let f = 0; f < 240 && m.peek16(ADDR.dirty) === 0; f++) m.run(1);
    assert.equal(m.peek16(ADDR.lines), 200, 'an insert must not change the line count');
    assert.notEqual(m.peek16(ADDR.dirty), 0, 'typing must dirty the resident buffer');
    assertions.screenContains(m, 'ZS0001', 'the inserted character must show at the line start');

    m.saveFile('DSK1.SRCEDIT');
    disk.flushWrites(m);
    const recs2 = disk.records(m, 'SRCEDIT');
    assert.ok(recs2 !== null && recs2.length === SRC.length, 'the edited save must write all records');
    assert.equal(recs2[0], 'Z' + SRC[0], 'the edited record must be the insert applied to the original');
    assert.equal(recs2[0].length, SRC[0].length + 1, 'the edited record grows by exactly the insert');
    recs2.slice(1).forEach((r, i) => assert.equal(r, SRC[i + 1], `unedited record ${i + 1} must stay byte-identical`));

    // -- Dirty-confirm close: a FRESH type re-arms the confirm (save cleared
    // it; the dialog asks the dirty truth at F6 time - probe-commit4d).
    // Discard with the anchor sibling present: the non-Q4-clear shape.
    // Known terrain on the re-dirty keystroke: under heavier VDP modes the
    // first key after a dialog round-trip can be dropped - the documented
    // mode-specific drop family (kbd-timing.test.cjs, WIP-keyboard-timing.md;
    // measured on 6080 here: the first Q vanished over 400 frames, an
    // immediate retype landed at t+0 - scratch/gc/probe-commit4g.cjs). The
    // bounded poll plus ONE conditional retype keeps the leg deterministic in
    // every mode; the contract is "a fresh edit re-arms the confirm", not
    // "the first keypress always lands". (The Z insert above keeps its exact
    // byte pin instead - it never dropped across the mode runs, and a retype
    // there would corrupt the record-identity assertion.)
    m.type('Q').run(60);
    for (let f = 0; f < 240 && m.peek16(ADDR.dirty) === 0; f++) m.run(1);
    if (m.peek16(ADDR.dirty) === 0) {
        m.type('Q').run(60);
        for (let f = 0; f < 240 && m.peek16(ADDR.dirty) === 0; f++) m.run(1);
    }
    assert.notEqual(m.peek16(ADDR.dirty), 0, 'the re-dirty edit must register');
    assertLedger(m, 'pre-discard');
    const markedBefore = markedSet(m);
    const freecntBefore = freecnt(m);
    const srcFcb = fcbOf(m, srcSlot);
    m.combo('ctrl+k').run(30);
    let raised = false;
    for (let f = 0; f < 300 && !raised; f++) { m.run(1); raised = m.peek16(ADDR.dialog) === BUFS_DIALOG_ID; }
    assert.ok(raised, 'the buffer dialog must raise');
    m.press('f6').run(60); // row #1 = SRC (dirty) selected
    assertions.screenContains(m, 'Unsaved changes', 'closing a dirty buffer must raise the confirm');
    assert.equal(m.peek16(ADDR.confirm), 0xffff, 'the confirm flag must be raised');
    m.press('f6').run(120); // confirmed discard
    m.run(60);
    m.press('esc').run(60);

    const markedAfter = markedSet(m);
    const freed = [...markedBefore].filter((p) => !markedAfter.has(p));
    const gained = [...markedAfter].filter((p) => !markedBefore.has(p));
    assert.ok(freed.length > 0, 'the discard must release the slot pages');
    const srcExtent = new Set();
    {
        const top = Math.max(srcFcb.txend, srcFcb.txstart + srcFcb.txlen - 1);
        for (let p = srcFcb.txstart; p <= top; p++) srcExtent.add(p);
        for (let p = srcFcb.ixstart; p <= srcFcb.ixstart + srcFcb.ixlen - 1; p++) srcExtent.add(p);
        for (let p = srcFcb.ixstart; p <= srcFcb.idxhi; p++) srcExtent.add(p);
    }
    for (const p of freed) {
        assert.ok(srcExtent.has(p),
          `freed page >${p.toString(16)} must belong to the discarded slot's extents (nothing else may be touched)`);
    }
    // Measured side effect (scratch/gc/probe-commit4e.cjs): the dirty-active
    // discard ALSO marks a transient corridor/reservation region (measured:
    // 27 consecutive pages directly above the survivor's carve, block.end
    // dropping with it) that the next pool operation reclaims - the reopen
    // leg below proves the healing with the exact ledger diff. The counter
    // movement therefore equals freed minus gained; pinning the naive
    // freecntBefore + freed == freecntAfter would freeze the transient.
    assert.equal(freecnt(m), freecntBefore + freed.length - gained.length,
                 'the counter movement must equal the bitmap diff exactly');
    assertLedger(m, 'post-discard');
    assert.deepStrictEqual(liveSlots(m).map((s) => s.name), ['DSK1.OTHER'],
                           'only the anchor sibling may survive the discard');
    assert.equal(m.peek16(ADDR.slotNum), otherSlot + 1, 'the active buffer must be untouched by the discard');

    // -- Reopen cycle: the edited copy comes back with its edit, and the
    // DISCARDED edit (Q, never saved) must NOT be there.
    m.openFile('DSK1.SRCEDIT');
    m.run(60); // settle the mirrors before reading them
    assert.equal(m.peek16(ADDR.lines), 200, 'the reopened buffer must hold the saved line count');
    assert.match(topRaw(m), /^#\d+\s+DSK1\.SRCEDIT/, 'slottag/topline rendering after the reopen');
    assert.equal(m.peek16(ADDR.dirty), 0, 'a freshly loaded buffer is clean');
    m.press('top').run(60);
    assertions.screenContains(m, 'ZS0001', 'the saved edit must survive the reopen');
    assertions.screenContains(m, 'S0002', 'the original content must survive the reopen');
    assertions.screenLacks(m, /ZQS0001/, 'the DISCARDED edit must not come back from disk');
    assertLedgerExact(m, 'integrity-final');
    assert.doesNotMatch(m.text(), /crash/i, 'no CPU crash in the integrity matrix');
    m.press('esc').run(30);
});