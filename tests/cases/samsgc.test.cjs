'use strict';
// SAMS GC Phase 2 commit 4 + C3 - the test matrix, EVOLVED for the wired
// repair-and-retry trigger (feat-sams-gc lineage + c3-honest-terminal).
//
// Scope ruling (C3/O3, owner-adjudicated): the engine is NO LONGER DORMANT.
// fm.loadfile carries the trigger: a pool-side load death (@fh.temp3 marker
// + @fh.pabstat == 0) runs ONE sams.gc.compact pass (bank 9 vec.16) and, on
// success, ONE re-prepare + re-load with re-registered callbacks; termination
// is STRUCTURAL (no loop, no latch). The reopen-after-failed-load firmware
// defect (io.err.file_error 7 at fh.file.open, reproduced on pure base -
// scratch/gc/REPORT-reopen-defect.md) makes the in-machine retry die, so the
// adjudicated terminal outcome (R1, orchestrator ruling under the owner's
// honesty mandate) is: compact ran, retry attempted, the loader's OWN honest
// fioerr report on screen (filename + true DSR code). Full reasoning, the
// truth-table flip vs "Index full.", and the R1-vs-R2 comparison live in
// scratch/c3/REPORT.md (uncommitted lane artifact).
//
// PIN EVOLUTION (dormancy pins -> trigger-discipline pins; every change is
// deliberate, coverage is NOT weakened - it is re-pointed):
//   OLD "MED must fail (compaction unreachable)"  -> NEW: MED still fails,
//     but the failure now PROVES the trigger fired: episode timeline pins
//     attempt-1's "Index full." THEN the terminal fioerr pair, the live-slot
//     run extents MOVE (compaction ran - the old pin froze geometry that C3
//     legitimately relocates), and the ledger diffs exact against the records
//     (compaction's rebuild agrees with the FCB-derived truth).
//   OLD "table bit-identical after the failed load" -> NEW: identity-level
//     table equality (slot/name/lines/dirty) + assertLedgerExact. Raw extent
//     equality is dropped BECAUSE compaction moved the runs; the movedness
//     itself is now the positive compact-ran proof. The orphan contract
//     (zero stack-up) survives exactly: freecnt restores to the pre-attempt
//     value, no phantom occupants, refused attempts stack nothing.
//   OLD manual-retry leg (TODO(C3)) -> REMOVED, subsumed: the IN-MACHINE
//     retry is now exactly that refused open-after-poisoning event; its
//     stacks-nothing contract is pinned on the auto-retry aftermath, and the
//     defect fingerprint (pabstat 7 + code-7 line) moved into the terminal
//     assertion. When O4/hardware heals the defect, these pins fail LOUDLY
//     and the retry-success behavior gets re-pinned (req: no latches -
//     retries must start succeeding with zero code change).
//   NEW trigger-discipline pins: healthy flows never relocate a resident
//     slot (churn anchor + integrity sibling signatures); the pabstat gate
//     is proven by the E1/NOSUCH A/B (pool-side death -> compact ran;
//     I/O-error death -> extents identical, compact did NOT run); single
//     attempt per failure (state-freeze window after the terminal message);
//     no latch residue (@fh.temp3 consumed at every exit).
//
// RED reference (archived, uncommitted diagnostic-lane tooling):
//   scratch/gc/red-e1.cjs + scratch/gc/logs/snapshots.jsonl - on the stacked
//   branch pre-rollback, the E1 recipe's MED death left an orphan: the
//   prepared slot stayed IN USE holding its carve with the identity cleared
//   ('' / displayed '[New file]', Phase-0 report §3.6 lineage), freecnt
//   stayed drained by the leaked pages, and each retry stacked another
//   orphan toward "Too many files." GREEN lineage: aa002d7b rollback
//   contract (freecnt restores EXACTLY, no phantom occupants, ledger diffs
//   clean, refused retry stacks nothing) + 4b68f301 companion gate + the
//   C3 held package (scratch/gc/c3-held/) restored minus its probes.
//
// Geometry notes (measured live, 3080; pool-side facts are VDP-mode
// independent - the suite runs in all three modes):
//   boot:      freecnt 209, resident #1 '' L1 tx>40+3 ix>20x1, blockEnd>f3
//   E1 stage:  BIGA 400x78 Q4-reuses #1 on the boot runs, TINY carves #2,
//              BIGB 400x78 carves #3 (ix relocated top-down near >ee)
//   MED 300x78 dies at the producer wall ("Index full.", ~f464) with the
//              pool at freecnt 189 - the trigger then runs ONE compaction
//              pass (extents move, freecnt preserved) and ONE retry whose
//              fh.file.open the firmware refuses (~f592 terminal message).
//   retry:     the AUTO retry is the refused shape (code 7); the pin is that
//              the refusal leaves the pool and table consistent (zero
//              stack-up) and the terminal text honest (R1).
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
const {colorRows} = require('../harness/screen.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

// ---------------------------------------------------------------------------
// Geometry, resolved from build/list so a moved struct fails loudly.
// ---------------------------------------------------------------------------
const ADDR = {};
for (const [key, sym] of Object.entries({
    freecnt: 'sams.pool.free.cnt', bitmap: 'sams.pool.bitmap',
    slotNum: 'edb.slot.num', dirty: 'edb.dirty', lines: 'edb.lines',
    pabstat: 'fh.pabstat', temp3: 'fh.temp3', dialog: 'cmdb.dialog', confirm: 'dialog.bufs.confirm',
    vis: 'tv.error.visible',
})) {
    const a = symbolAddress(sym);
    assert.ok(a !== null, `${sym} must be in build/list`);
    ADDR[key] = a;
}
// equ.asm ground truth - guard against a stale listing.
assert.equal(ADDR.freecnt, 0xa608, 'geometry drift: sams.pool.free.cnt moved');
assert.equal(ADDR.bitmap, 0xa60a, 'geometry drift: sams.pool.bitmap moved');
assert.equal(ADDR.slotNum, 0xada4, 'geometry drift: edb.slot.num moved');
// tv.struct word offsets are RAM geometry - mode independent (wip-redresidue
// diagnostic ground truth: tv.error.visible => a230).
assert.equal(ADDR.vis, 0xa230, 'geometry drift: tv.error.visible moved');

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
 * tryLoad variant that KEEPS POLLING past the first error line and records
 * every distinct error-line episode ({frame, lines}) until either the file
 * loads, the terminal 'Failed loading file' signal lands, or the budget runs
 * out. The C3 repair-and-retry paints TWO messages in sequence (attempt-1's
 * producer-wall text, then attempt-2's fioerr report ~128 frames later at
 * 3080), so a first-sighting return would miss the order - and the order IS
 * the evidence of which producer fired when. Returns {ok, reason, frames,
 * episodes, errLines} (errLines = the final screen state).
 */
function tryLoadTraced(m, name, timeout = 9000) {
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
    const episodes = [];
    let lastKey = '';
    for (let f = 0; f < timeout; f++) {
        m.run(1);
        if ((f & 3) === 0) {
            const errs = errLines(m);
            const key = JSON.stringify(errs);
            if (key !== lastKey) { episodes.push({frame: f, lines: errs}); lastKey = key; }
            if (errs.some((l) => /Failed loading file/i.test(l))) {
                m.run(60); // let the terminal message finish drawing
                return {ok: false, reason: 'terminal-error', frames: f, episodes, errLines: errLines(m)};
            }
            if (topContent(m).toUpperCase().startsWith(wanted)) {
                m.run(40);
                return {ok: true, frames: f, episodes, errLines: errLines(m)};
            }
        }
    }
    return {ok: false, reason: 'timeout', frames: timeout, episodes, errLines: errLines(m)};
}

/** Identity-level table signature: WHO holds buffers and their STATE -
 *  deliberately WITHOUT the raw run extents, which compaction legitimately
 *  relocates (the extent movement itself is pinned separately as the
 *  compact-ran proof). Extent-carrying comparison lives in liveSlots. */
function identitySig(m) {
    return JSON.stringify(liveSlots(m).map(({slot, name, lines, dirty}) => ({slot, name, lines, dirty})));
}

/** Full run-extent signature of every live slot - moves IFF compaction ran
 *  (or a slot was genuinely re-carved); identical across a healthy session. */
function runSig(m) {
    return JSON.stringify(liveSlots(m).map(({slot, name, txstart, txlen, txend, ixstart, ixlen, idxhi}) =>
        ({slot, name, txstart, txlen, txend, ixstart, ixlen, idxhi})));
}

/** Single-attempt / settle pin: record the observable machine state, run a
 *  bounded window, require it unchanged. A retry LOOP would keep moving the
 *  pool counters or the marker word inside any such window; the frozen state
 *  proves the structural termination (no backward edge, no latch re-arm). */
function assertStateFrozen(m, what, windowFrames = 600) {
    const snap = () => [freecnt(m), m.peek16(ADDR.pabstat), m.peek16(ADDR.temp3), markedCount(m)];
    const before = snap();
    m.run(windowFrames);
    assert.deepStrictEqual(snap(), before,
        `${what}: machine state must be frozen after the terminal message (single attempt, no loop, no latch)`);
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
// Compaction indicator helpers (feat-compact-indicator): fm.loadfile's repair
// block paints a transient BOTTOM-ROW message on the compact call edge (owner
// directive from live-hardware testing - the synchronous pass froze the UI and
// read as a hang). Final string: the owner's full phrase, which fits the
// 80-column row with room to spare (sibling bottom-row strings in
// data.strings.asm reach 29 chars; the literal lives as a LOCAL stri in
// fm.loadfile.asm per the edb.lock overlay precedent - the resident string
// segment is full by its own admission).
// ---------------------------------------------------------------------------
const INDICATOR = 'Compaction in progress...';

/** Bottom-row text: pane.botrow is the grid's last row in every VDP mode
 *  (equ.vdp.*: 23/24 rows, 29/30, 59/60), so the last grid row IS it. */
function botRow(m) {
    const rows = m.screen();
    return rows[rows.length - 1] ?? '';
}

/**
 * tryLoadTraced PLUS per-frame bottom-row sampling: records every distinct
 * botrow value ({frame, text}) and every error-line episode ({frame, lines}),
 * stopping at the same terminals as tryLoadTraced. The compaction indicator
 * lives only for the duration of the synchronous compact pass, so ONLY a
 * per-frame bot sample can prove it was painted between attempt-1's death and
 * the terminal (the 4-frame err sampler alone would sail past it).
 */
function loadTracedBot(m, name, timeout = 9000) {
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
    const bots = [];
    const errEpisodes = [];
    let lastBot = null;
    let lastKey = '';
    for (let f = 0; f < timeout; f++) {
        m.run(1);
        // BOTH channels sampled EVERY frame: the 4-frame err cadence of
        // tryLoadTraced can lag the true paint frame (6080 measured the
        // indicator landing 2 frames before the "Index full." episode was
        // SIGHTED though both paint in one synchronous chain) - the ordering
        // pin below compares exact frames, so it needs exact sighting.
        const bot = botRow(m);
        if (bot !== lastBot) { bots.push({frame: f, text: bot}); lastBot = bot; }
        const errs = errLines(m);
        const key = JSON.stringify(errs);
        if (key !== lastKey) { errEpisodes.push({frame: f, lines: errs}); lastKey = key; }
        if (errs.some((l) => /Failed loading file/i.test(l))) {
            m.run(60); // let the terminal message finish drawing
            return {ok: false, reason: 'terminal-error', frames: f, bots, errEpisodes};
        }
        if ((f & 3) === 0) {
            if (topContent(m).toUpperCase().startsWith(wanted)) {
                m.run(40);
                return {ok: true, reason: 'loaded', frames: f, bots, errEpisodes};
            }
        }
    }
    return {ok: false, reason: 'timeout', frames: timeout, bots, errEpisodes};
}

// ---------------------------------------------------------------------------
// (a) E1 recipe - the orphan-rollback contract PLUS the C3 trigger
// discipline on the producer-wall death: compact runs once, the retry is
// attempted once, the terminal report is honest, nothing stacks up.
// ---------------------------------------------------------------------------
test('E1 rollback + C3 trigger: a producer death compacts once, retries once, ends honest and stacks nothing', () => {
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
    const baseRuns = runSig(m); // pre-repair geometry: its MOVEMENT below is the compact-ran proof
    assert.equal(baseSlots.length, 2, `E1 baseline must hold exactly two buffers, got ${JSON.stringify(baseSlots.map((s) => s.name))}`);
    for (const s of baseSlots) assert.match(s.name, /^DSK1\./, `baseline slots must carry real names: ${s.name}`);
    assertLedgerExact(m, 'pre-MED-attempt');

    // -- THE DEATH + REPAIR-AND-RETRY (C3/O3 ruling R1). MED's carve hits
    // the producer wall; the marker+pabstat gate admits it (pool-side death):
    // ONE compaction pass, then ONE re-prepare/re-load whose fh.file.open the
    // firmware refuses with code 7 (the known reopen-after-failed-load
    // defect). The EPISODE ORDER is the evidence: attempt-1's "Index full."
    // first, then the loader's own fioerr report - which producer fired when
    // is proven, not assumed. On the defect-present tree MED still fails;
    // when O4/hardware heals the defect this pin fails LOUDLY and the
    // retry-success path gets re-pinned (requirement: no latch may exist to
    // suppress that day - the trigger must simply start working).
    const rMed = tryLoadTraced(m, 'DSK1.MED', 9000);
    assert.ok(!rMed.ok,
              `MED must still fail while the reopen defect stands: ${JSON.stringify(rMed.episodes)}`);
    assert.ok(rMed.episodes.some((e) => e.lines.some((l) => /Index full/i.test(l))),
              `attempt-1 must die at the producer wall with "Index full.": ${JSON.stringify(rMed.episodes)}`);
    assert.ok(rMed.errLines.some((l) => /Failed loading file: DSK1\.MED/i.test(l)),
              `terminal state must carry the fioerr producer's honest report (R1): ${JSON.stringify(rMed.errLines)}`);
    assert.ok(rMed.errLines.some((l) => /I\/O error code: 7/i.test(l)),
              `the true DSR code must surface in the terminal message: ${JSON.stringify(rMed.errLines)}`);
    assert.equal(m.peek16(ADDR.pabstat), 7,
                 "fh.pabstat must carry io.err.file_error(7) from the AUTO retry's refused open (the defect fingerprint - replaces the old manual-retry leg, which tested the same refused-open event one UI round later)");

    // -- SINGLE ATTEMPT / structural termination: after the terminal message
    // the observable machine state must be FROZEN - no retry loop, no
    // re-arm. The episode trace shows exactly one transition pair; this pins
    // the aftermath (a loop would keep moving counters inside any window).
    assertStateFrozen(m, 'post-terminal E1');

    // -- NO LATCH RESIDUE: the rollback marker was consumed at the verdict
    // (fm.loadfile clears @fh.temp3 before giveup); nothing one-way persists
    // that could suppress a future successful retry.
    assert.equal(m.peek16(ADDR.temp3), 0, '@fh.temp3 must be consumed at settle - no latch state may persist');

    // -- INDICATOR RESIDUE (feat-compact-indicator): the bottom-row compaction
    // indicator painted before the sync pass must not outlive ANY terminal.
    // Here attempt-2's fioerr terminator erases the row itself (fm.loadsave.cb.fioerr
    // opens with the botrow hchar erase + closes with busy.off).
    assert.ok(!botRow(m).includes(INDICATOR),
              `no residual compaction indicator may sit on the bottom row after the terminal settles: ${JSON.stringify(botRow(m))}`);

    // -- COMPACT RAN (positive proof, R1 condition a): the resident slots'
    // runs MOVED - wholesale relocation is compaction's signature and nothing
    // else in this affair moves them - and the rebuilt ledger agrees with the
    // FCB-derived records EXACTLY (stray=[] missing=[], measured clean).
    assert.notEqual(runSig(m), baseRuns,
                    'compaction must have relocated the live runs (marker+pabstat gate passed: pool-side death)');
    assertLedgerExact(m, 'post-compaction');

    // -- ORPHAN / STACK-UP CONTRACT across the whole repair cycle:
    // compaction preserves the page count and attempt-2's rollback returns
    // its carve exactly, so freecnt lands back on the pre-attempt value
    // (measured 189/189 at 3080), the table shows no phantom occupant, and
    // identity-level state matches. Raw-extent equality against baseSlots is
    // deliberately NOT pinned anymore - compaction legitimately moved the
    // runs; identitySig-style comparison + ledger exactness carry the
    // integrity claim, runSig-movedness carries the compact-ran claim.
    assert.equal(freecnt(m), baseFreecnt,
                 'the failed load + repair cycle must restore freecnt exactly (orphan-rollback contract aa002d7b + count-preserving compaction)');
    const finalSlots = liveSlots(m);
    assert.equal(finalSlots.length, baseSlots.length, 'no slot may stack up or vanish across the repair cycle');
    assert.deepStrictEqual(
        finalSlots.map(({slot, name, lines, dirty}) => ({slot, name, lines, dirty})),
        baseSlots.map(({slot, name, lines, dirty}) => ({slot, name, lines, dirty})),
        'identity-level table state must survive the repair cycle (no orphan, no lost buffer)');
    for (const s of finalSlots) {
        assert.notEqual(s.name, '', 'no in-use slot may carry a cleared identity (phantom orphan)');
        assert.match(s.name, /^DSK1\./, `every survivor keeps its real name: got '${s.name}'`);
    }

    // -- CALLER-CONTEXT PIN (condition 4, formally committed): every live
    // buffer's identity/state - name, line count, dirty flag - survives the
    // whole affair, INCLUDING the buffer that was active before the attempt
    // (run extents are covered by the ledger-exact + compact-ran pins above;
    // they legitimately moved). The active-slot NUMBER may land elsewhere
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
    const baseRuns = runSig(m); // C3 A/B: this signature must NOT move (no compact on I/O-error deaths)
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

    // -- C3 PABSTAT-GATE PIN (the A/B half against E1): the I/O-error death
    // carries pabstat 2 != 0, so fm.loadfile's trigger routes to giveup
    // WITHOUT compacting - the resident runs must not move one byte. E1 pins
    // the positive half (pool-side death -> extents move); together they pin
    // the gate itself, and the raw-extent equality above stays sound HERE
    // precisely because no relocation machinery ran.
    assert.equal(runSig(m), baseRuns,
                 'an I/O-error death must NOT invoke compaction (pabstat gate: only pool-side deaths are repaired)');
    // -- NO LATCH RESIDUE on the giveup exit either (marker consumed at the gate).
    assert.equal(m.peek16(ADDR.temp3), 0, '@fh.temp3 must be consumed at the gate/giveup exit - no latch residue');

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
// (f) C3 dedupe-reopen discipline: re-opening an ALREADY-OPEN file activates
// its slot without invoking the repair trigger. The noLoad tail MUST exit
// before rollback - the held package's fall-through made every dedupe re-open
// run a spurious compact pass and reload whatever @fh.fname.ptr last named
// (cfg.hist.add's internals repoint it at the history file itself), painting
// a phantom DSK1.STEVHIST buffer over the activated slot. multifile's re-open
// suite caught that live first; this case is the direct regression lock.
// ---------------------------------------------------------------------------
test('C3 dedupe re-open: activates the slot and never invokes compaction', () => {
    const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
    const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
    const m = boot({ALPHA, BETA});

    assert.ok(tryLoad(m, 'DSK1.ALPHA').ok, 'ALPHA must load');
    const alphaSlot = m.peek16(ADDR.slotNum);
    assert.ok(tryLoad(m, 'DSK1.BETA').ok, 'BETA must load');
    const betaSlot = m.peek16(ADDR.slotNum);
    assert.notEqual(alphaSlot, betaSlot, 'ALPHA and BETA must occupy different slots');

    const baseRuns = runSig(m);
    const baseSlots = liveSlots(m);
    const baseFreecnt = freecnt(m);
    assertLedgerExact(m, 'pre-dedupe');

    // ALPHA is already open: prepare returns >ffff (dedupe hit) -> the file
    // is activated, history records it, and fm.loadfile exits via noLoad.
    clearErrText(m);
    const r = tryLoad(m, 'DSK1.ALPHA', 6000);
    assert.ok(r.ok, `the dedupe re-open must reach the loaded state: ${JSON.stringify(r)}`);
    assert.equal(m.peek16(ADDR.slotNum), alphaSlot, "the re-open must activate ALPHA's original slot");
    m.run(120);

    // No repair machinery may have run: runs unmoved (compact absent), table
    // identities AND extents unchanged, pool counter untouched, no error.
    assert.equal(runSig(m), baseRuns, 'a dedupe re-open must NOT invoke compaction (no relocation)');
    assert.deepStrictEqual(liveSlots(m), baseSlots, 'a dedupe re-open must leave the table bit-identical');
    assert.equal(freecnt(m), baseFreecnt, 'a dedupe re-open must not move the pool counter');
    assertLedgerExact(m, 'post-dedupe');
    assert.equal(errLines(m).length, 0, 'no error line may appear during a healthy dedupe re-open');
    assert.doesNotMatch(topRaw(m), /\[New file\]/, 'the activated slot keeps its real identity');
    assert.ok(topRaw(m).includes('DSK1.ALPHA'), `top line shows the activated buffer: ${JSON.stringify(topRaw(m))}`);
    assert.doesNotMatch(m.text(), /crash/i, 'no CPU crash in the dedupe affair');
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

    // The anchor survived five carves-and-releases untouched. This deep
    // comparison CARRIES RUN EXTENTS - it doubles as the C3 healthy-flow pin:
    // five healthy open/close cycles never invoked compaction, because the
    // anchor's runs never moved (the trigger rides the marker gate alone;
    // healthy loads exit via the loaded block without ever setting it).
    const anchorNow = liveSlots(m).find((s) => s.name === 'DSK1.ANCHOR');
    assert.deepStrictEqual(anchorNow, baseLive[0], 'the anchor buffer must be bit-identical after the churn (also proves: healthy flows never invoke compaction)');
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
    // -- C3 HEALTHY-FLOW PIN baseline: OTHER stays resident through every
    // leg below (views, saves, dirty-confirm close of SRC, reopen) and must
    // NEVER be relocated - compaction is marker-gated and no healthy flow
    // sets the marker, so any movement of OTHER here would mean the trigger
    // fired outside its contract.
    const otherStaged = liveSlots(m).find((s) => s.name === 'DSK1.OTHER');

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
    assert.deepStrictEqual(liveSlots(m).find((s) => s.name === 'DSK1.OTHER'), otherStaged,
                           'the resident sibling must stay bit-identical across the whole healthy matrix (compaction never fires without the marker gate)');
    assert.doesNotMatch(m.text(), /crash/i, 'no CPU crash in the integrity matrix');
    m.press('esc').run(30);
});
// ---------------------------------------------------------------------------
// (g) Compaction indicator (feat-compact-indicator, owner directive): the
// synchronous sams.gc.compact pass freezes the UI for its duration; owners on
// live hardware read that as a hang and asked for a bottom-row "Compaction in
// progres..." message until compaction finishes, then continue loading. The
// implementation paints 'Compaction in progress...' on pane.botrow INSIDE the
// marker+pabstat-gated repair block, ON the compact call edge (fm.loadfile.asm
// _rl1), so a path that skips compaction can never show it. Pins:
//   (a) PAINTED between attempt-1's pool-death message and the terminal on the
//       E1 fragmentation-failure scenario (per-frame bot sampling - the err
//       sampler's 4-frame cadence would sail past a short pass);
//   (b) NEVER painted on healthy loads (the three staging opens run through
//       the same per-frame sampler - this ties into the trigger-discipline
//       pins above without weakening them: no existing assertion changes);
//   (c) CLEARED/REPLACED at every observable terminal - after settle the row
//       carries no residual indicator (the E1 test additionally pins the
//       terminal screen itself; the compact-reject/rpskip clear tails are
//       code-traced guarantees: no simulator-forced shape reaches them today,
//       see the report);
//   (d) EXACT string, house-pin style: the rendered row contains the owner's
//       phrase verbatim exactly once, and the literal exists as the pinned
//       label txt.compacting in the build listing.
// ---------------------------------------------------------------------------
test('compaction indicator: painted across the sync pass only, exact string, no residual at terminals', () => {
    const BIGA = mkLines(400, 78, 'A');
    const TINY = ['T0001', 'T0002', 'T0003'];
    const BIGB = mkLines(400, 78, 'B');
    const MED = mkLines(300, 78, 'M');
    const m = boot({BIGA, TINY, BIGB, MED});
    assertLedger(m, 'boot');

    // -- the literal itself: pinned label + residency sanity (bank 2 local).
    assert.ok(symbolAddress('txt.compacting') !== null,
              'txt.compacting must exist in the build listing (string-residency guard)');

    // -- PIN (b): healthy loads NEVER paint the indicator. Three successful
    // opens, each traced per-frame on the bottom row.
    for (const n of ['DSK1.BIGA', 'DSK1.TINY', 'DSK1.BIGB']) {
        const r = loadTracedBot(m, n);
        assert.ok(r.ok, `staging load ${n} must succeed: ${JSON.stringify(r.reason)}`);
        const hits = r.bots.filter((b) => b.text.includes(INDICATOR));
        assert.deepStrictEqual(hits, [],
            `a healthy load must NEVER paint the compaction indicator (${n}): ${JSON.stringify(hits)}`);
    }
    closeSlotByNumber(m, 2); // TINY (#2) - frees its mid-pool hole (E1 recipe)
    assertLedger(m, 'after closing TINY');

    // -- THE DEATH + REPAIR (same E1 geometry): MED dies at the producer wall,
    // the gated repair paints the indicator before entering the synchronous
    // compact pass, then attempt 2 runs to its honest fioerr terminal.
    const rMed = loadTracedBot(m, 'DSK1.MED', 9000);
    assert.ok(!rMed.ok,
              `MED must still fail while the reopen defect stands: ${JSON.stringify(rMed.reason)}`);
    assert.ok(rMed.errEpisodes.some((e) => e.lines.some((l) => /Index full/i.test(l))),
              `attempt-1 must die at the producer wall with "Index full.": ${JSON.stringify(rMed.errEpisodes)}`);
    assert.ok(rMed.errEpisodes.some((e) => e.lines.some((l) => /Failed loading file: DSK1\.MED/i.test(l))),
              `the terminal must be the loader's honest fioerr report (R1): ${JSON.stringify(rMed.errEpisodes.slice(-3))}`);

    // -- PIN (a) TIMING: indicator episodes exist, and EVERY one sits strictly
    // between attempt-1's first "Index full." sighting and the terminal frame.
    const idxFull = rMed.errEpisodes.find((e) => e.lines.some((l) => /Index full/i.test(l)));
    const terminal = rMed.errEpisodes.find((e) => e.lines.some((l) => /Failed loading file/i.test(l)));
    assert.ok(idxFull && terminal && idxFull.frame < terminal.frame,
              `episode order must be Index-full THEN terminal: ${JSON.stringify(rMed.errEpisodes)}`);
    const indFrames = rMed.bots.filter((b) => b.text.includes(INDICATOR)).map((b) => b.frame);
    assert.ok(indFrames.length > 0,
              `the indicator must be painted during the synchronous compact pass (per-frame trace): ${JSON.stringify(rMed.bots.slice(-6))}`);
    for (const f of indFrames) {
        // Same-frame is EXPECTED and proven, not tolerated: attempt-1's memfull
        // callback and the repair-block paint are ONE synchronous chain inside
        // the load call, so the death message and the indicator land in the
        // same emulated frame (both channels sample per-frame now) - what
        // matters is that the indicator NEVER precedes the death sighting and
        // never outlives the terminal.
        assert.ok(f >= idxFull.frame,
            `indicator frame ${f} must not precede attempt-1's "Index full." (frame ${idxFull.frame})`);
        assert.ok(f < terminal.frame,
            `indicator frame ${f} must not outlive the terminal (frame ${terminal.frame})`);
    }

    // -- PIN (d) EXACT STRING: every indicator episode renders the owner's
    // phrase verbatim, exactly once on the row (no variant spelling, no dup).
    for (const b of rMed.bots.filter((x) => x.text.includes(INDICATOR))) {
        const count = b.text.split(INDICATOR).length - 1;
        assert.equal(count, 1,
            `the indicator must render exactly once, verbatim '${INDICATOR}': ${JSON.stringify(b.text)}`);
    }

    // -- PIN (c): after the terminal settles, the row carries NO residual
    // indicator - attempt-2's error terminator erased/replaced it.
    m.run(300);
    assert.ok(!botRow(m).includes(INDICATOR),
              `no residual indicator after settle: ${JSON.stringify(botRow(m))}`);
    assert.doesNotMatch(m.text(), /crash/i, 'no CPU crash in the indicator affair');
    m.press('esc').run(30);
});

// ---------------------------------------------------------------------------
// (h) Red-residue regression (fix-errline-tat-residue, spec: the
// wip-redresidue diagnostic REPORT.md): the message pane's red is per-cell
// VDP TAT attribute bytes (>00f6) over rows pane.botrow-3..-1, painted by
// pane.errline.show. The repair-and-retry path used to skip EVERY restore
// idiom: _rl3's edb.file.prepare ran tv.reset -> errpane.init, which cleared
// tv.error.visible with no TAT restore, and every later painter writes
// CHARACTER cells only - so whenever attempt 2 got past the reopen defect
// (impossible on this js99er tree: pabstat=7 refusal, pinned by the E1 case
// above), the glyphs were repainted away while the red attributes persisted
// region-locally forever. The fix calls pane.errline.hide on the repair
// block's compact-success edge (fm.loadfile.asm, right after sams.gc.compact
// reports and BEFORE _rl3 re-stages the descriptor - hide eats
// @parm1/@parm2 and nothing is live in them there yet; bank-2 stub relay via
// bank1 vec.8, mirroring the show sibling - the established restore idiom
// every other screen-taking flow uses first).
//
// HONESTY DISCLOSURES (skill §9 - nothing here is fabricated):
//   * The LITERAL success-after-retry terminal is NOT reproducible on this
//     emulator tree: the reopen-after-failed-load firmware defect refuses
//     attempt 2 deterministically (diagnostic proved it frame-level, f=571).
//     What IS reproducible and pinned here is its exact antecedent: the
//     smoking-gun window where tv.error.visible==0 while the pane TAT rows
//     must already be back at the idle baseline. PRE-FIX that window holds
//     the RED attributes (the residue mechanism itself - diagnostic
//     f=564-580); POST-FIX hide() restores them before attempt 2 paints.
//     The final glyph-overwrite step on a healed machine rests on source
//     trace only (char-only painters + full-height fb dumps) - labelled,
//     never claimed as a live repro.
//   * Colour-channel reach: the 6080 emulated VDP exposes fewer colour-table
//     rows than Stevie draws, so the pane rows sit outside what colorRows
//     reaches (errpane.test.cjs colorsFor precedent). In that mode the TAT
//     discrimination pins SKIP with a logged disclosure; the episode-shape,
//     honesty and heal legs still run. The fix pin is proven in the
//     2480/3080 legs of this suite (all three modes build+run the case).
//   * Flag-reader hygiene (diagnostic §1): after any fb.calc.scrrows, 
//     tv.error.visible may read >0001 (ABS write-back normalizes >ffff).
//     This pin therefore tests vis === 0 exactly for the window and never
//     equality-compares against >ffff anywhere.
//   * The heal-after-scheme-action leg uses a fresh successful load - the
//     public operation the diagnostic's Phase E exercised. Its load head
//     clears the flag BEFORE pane.colorscheme.load repaints, which is the
//     ONLY safe ordering after a failure-shaped terminal (flag normalized
//     nonzero -> the scheme-load errpane hook would RE-paint red on a bare
//     ^Z cycle without the clear; that caveat is code-trace-only here -
//     no pin claims the cycle route).
// ---------------------------------------------------------------------------

/**
 * Pane-row TAT probe: signature + red-detection over the three rows directly
 * above the bottom row. Row indexing rides the botRow idiom (pane.botrow IS
 * the grid's last row in every VDP mode - equ.vdp.*: 23/29/59), so it stays
 * mode-independent WITHOUT resolving the mode-dependent pane.botrow EQU from
 * the single-mode build/list. Returns null when the emulated VDP's colour
 * table cannot reach the pane rows (6080-class limit, see disclosures).
 */
function paneTatProbe(m) {
    const grid = m.screen().length;
    const idx = [grid - 4, grid - 3, grid - 2]; // pane.botrow-3 .. pane.botrow-1
    const rows = colorRows(m);                  // capped at the VDP-reported rows
    if (idx[0] >= rows.length) return null;
    return {
        idx,
        sig: idx.map((r) => rows[r].join(',')).join('|'),
        red: idx.some((r) => rows[r].some((b) => (b & 0x0f) === 6)), // >00f6 paper nibble
    };
}

/** Locality reference: every colour-table row OUTSIDE the top line, the pane
 *  rows and the bottom row, joined. Must not move across the affair - the
 *  residue surface is region-local by definition (diagnostic §2.3 census). */
function tatBodySig(m) {
    const grid = m.screen().length;
    const rows = colorRows(m);
    const out = [];
    for (let r = 1; r < rows.length; r++) {
        if (r === grid - 1) break;                       // bottom status row
        if (r >= grid - 4 && r <= grid - 2) continue;    // pane rows
        out.push(rows[r].join(','));
    }
    return out.join('|');
}

/**
 * loadTracedTat-at variant PLUS per-frame (tv.error.visible, pane-TAT,
 * fh.pabstat) transition recording: every frame whose visibility word OR
 * pane-row colour signature changes lands in states ({frame, vis, sig,
 * red, pab}). The residue window is defined by vis==0 EXACTLY (post-
 * errpane.init, pre-fioerr re-show) AND pab==0 (before attempt-2's first
 * I/O event), so only per-frame sampling of BOTH channels can catch it -
 * the 4-frame text cadence alone would sail past a short window. The pab
 * gate matters for a measured reason: pane.errline.show stores the TAT
 * attributes BEFORE its final `seto @tv.error.visible`, and the failure
 * chain interleaves with frame boundaries (observed: the refused-open
 * abort spreads over ~12 frames), so the per-frame sampler CAN catch the
 * terminal re-show MID-FLIGHT (attrs already red, flag still 0 - measured
 * f=582 against the f=571 refusal). That record is the legitimate re-show,
 * not residue: excluding frames at/after attempt-2's first I/O event
 * (pab!=0) separates it from the residue window BY CONSTRUCTION rather
 * than by frame-count slack.
 *
 * Second measured artifact class (2480, f=554/555): hide()'s drawcolor
 * restores the three pane rows in one yield-free loop, yet the sampler
 * caught it mid-pass - row 20 healed one sample before rows 21-22.
 * js99er samples at the refresh instant, which can overlap a long
 * synchronous chain; the ROM code has no yield point there. The test
 * therefore tolerates AT MOST ONE deviating record, and only as the
 * window's FIRST record, while requiring the window-CLOSING record to
 * sit at the baseline (real residue never self-heals - pre-fix the whole
 * window deviates and closes red).
 */
function loadTracedTat(m, name, timeout = 9000) {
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
    const states = [];
    const errEpisodes = [];
    let lastVis = null;
    let lastSig = null;
    let lastKey = '';
    for (let f = 0; f < timeout; f++) {
        m.run(1);
        const vis = m.peek16(ADDR.vis);
        const probe = paneTatProbe(m);
        const sig = probe ? probe.sig : null;
        if (vis !== lastVis || sig !== lastSig) {
            states.push({frame: f, vis, sig, red: probe ? probe.red : null,
                         pab: m.peek16(ADDR.pabstat)});
            lastVis = vis;
            lastSig = sig;
        }
        if ((f & 3) === 0) {
            const errs = errLines(m);
            const key = JSON.stringify(errs);
            if (key !== lastKey) { errEpisodes.push({frame: f, lines: errs}); lastKey = key; }
            if (errs.some((l) => /Failed loading file/i.test(l))) {
                m.run(60); // let the terminal message finish drawing
                return {ok: false, reason: 'terminal-error', frames: f, states, errEpisodes};
            }
            if (topContent(m).toUpperCase().startsWith(wanted)) {
                m.run(40);
                return {ok: true, reason: 'loaded', frames: f, states, errEpisodes};
            }
        }
    }
    return {ok: false, reason: 'timeout', frames: timeout, states, errEpisodes};
}

test('red-residue: the repair block restores the pane TAT rows; the failure terminal stays honest and the next load heals', () => {
    const BIGA = mkLines(400, 78, 'A');
    const TINY = ['T0001', 'T0002', 'T0003'];
    const BIGB = mkLines(400, 78, 'B');
    const MED = mkLines(300, 78, 'M');
    const HEAL = mkLines(5, 40, 'H');
    const m = boot({BIGA, TINY, BIGB, MED, HEAL});
    assertLedger(m, 'boot');

    // E1-class geometry through user-producible ops only (same recipe as the
    // E1/indicator cases above): two 400-line buffers straddling a freed hole.
    for (const n of ['DSK1.BIGA', 'DSK1.TINY', 'DSK1.BIGB']) {
        const r = tryLoad(m, n);
        assert.ok(r.ok, `staging load ${n} must succeed: ${JSON.stringify(r.reason)}`);
    }
    closeSlotByNumber(m, 2); // TINY (#2) - frees its mid-pool hole
    assertLedger(m, 'after closing TINY');

    // Idle baseline: the settled steady-state editor AFTER every staging
    // dialog has run and closed - exactly the state the residue bug would
    // leave the user staring at (minus the red rows). NO extra esc here:
    // closeSlotByNumber already closes with one, and a further esc in the
    // settled editor wedges the NEXT open dialog (measured - the affair
    // never starts; the committed cases go straight from closeSlotByNumber
    // into their traced load).
    m.run(60);
    const base = paneTatProbe(m);
    const colorReachable = base !== null;
    if (!colorReachable) {
        console.log(`samsgc red-residue: mode ${mode} - the emulated VDP colour table cannot reach the pane rows; TAT discrimination pins SKIPPED (disclosed), shape/honesty/heal legs still run`);
    } else {
        assert.ok(!base.red, 'the idle baseline must not carry the error red (premise check)');
    }
    const bodyBase = colorReachable ? tatBodySig(m) : null;

    // -- THE AFFAIR: MED dies at the producer wall, compaction runs, attempt
    // 2 is refused by the reopen defect (code 7) - the same R1 terminal the
    // E1 case pins; this test colours that exact affair.
    const rMed = loadTracedTat(m, 'DSK1.MED', 9000);
    assert.ok(!rMed.ok && rMed.reason === 'terminal-error',
              `MED must reach the honest fioerr terminal while the reopen defect stands: ${JSON.stringify(rMed.reason)}`);
    assert.ok(rMed.errEpisodes.some((e) => e.lines.some((l) => /Index full/i.test(l))),
              `attempt-1 must die at the producer wall with "Index full.": ${JSON.stringify(rMed.errEpisodes.slice(0, 3))}`);
    const term = rMed.errEpisodes.find((e) => e.lines.some((l) => /Failed loading file/i.test(l)));
    assert.ok(term, `the terminal must be the loader's own fioerr report (R1): ${JSON.stringify(rMed.errEpisodes.slice(-3))}`);
    assert.ok(term.lines.some((l) => /I\/O error code: 7/i.test(l)),
              `the true DSR code must surface: ${JSON.stringify(term.lines)}`);
    assert.equal(m.peek16(ADDR.pabstat), 7,
                 'fh.pabstat must carry io.err.file_error(7) from the refused auto-retry open');

    if (colorReachable) {
        // -- THE FIX PIN (the red-green carrier): between the red paint and
        // attempt-2's first I/O event there is a window where
        // tv.error.visible==0 (the repair chain's errpane.init/hide cleared
        // it) and pabstat==0. PRE-FIX the pane TAT rows still held >00f6
        // there for the WHOLE window - the residue mechanism itself
        // (diagnostic f=564-580 smoking gun, ~24 contiguous frames). POST-
        // FIX the repair block's hide() (compact-success edge, ahead of
        // prepare's silent flag-clear) restores them to the idle baseline
        // for the whole window, so no such frame may deviate. Frames at/
        // after the refusal (pab!=0) are excluded by construction: there the
        // terminal re-show legitimately repaints red, and its mid-flight
        // records (attrs stored before the flag - see loadTracedTat banner)
        // must not be mistaken for residue.
        const firstRed = rMed.states.find((s) => s.red === true);
        assert.ok(firstRed,
                  `attempt-1's memfull callback must paint the pane red (per-frame TAT trace): ${JSON.stringify(rMed.states.slice(0, 6))}`);
        const windowRecs = rMed.states.filter(
            (s) => s.frame > firstRed.frame && s.frame <= term.frame && s.vis === 0 && s.pab === 0);
        assert.ok(windowRecs.length > 0,
                  `the post-repair window (tv.error.visible==0, pabstat==0, attempt 2 running) must be observable for the pin to bite: ${JSON.stringify(rMed.states)}`);
        // Window CLOSURE must sit at the baseline: real residue persists to
        // the refusal and never self-heals (PRE-FIX this fails - the whole
        // window holds >f6 and closes red).
        assert.equal(windowRecs[windowRecs.length - 1].sig, base.sig,
            'the pane TAT rows must sit at the idle baseline when the window closes - red here IS the owner\'s residue');
        // One deviating record is tolerated ONLY as the window's first: the
        // measured mid-hide drawcolor sampling transient (see the tracer
        // banner). Anything else - a persistent block, a late republish -
        // fails.
        const viol = windowRecs.filter((s) => s.sig !== base.sig);
        assert.ok(viol.length === 0 || (viol.length === 1 && viol[0] === windowRecs[0]),
            `at most one mid-chain sampling transient, at the window start only: ${JSON.stringify(viol.map((s) => ({frame: s.frame})))} of ${windowRecs.length} window records`);

        // -- FAILURE-SHAPE TERMINAL COHERENCE (never-residue-on-failure):
        // the terminal RE-SHOWS the pane (fioerr), so red rows there are the
        // honest message backing, not residue - and the deviation must stay
        // REGION-LOCAL: every non-pane colour row equals the idle baseline.
        m.run(300);
        const fin = paneTatProbe(m);
        assert.ok(fin.red,
              'the failure-shaped terminal must show the pane (fioerr re-showed it - red is the honest backing, R1 unchanged)');
        assert.equal(tatBodySig(m), bodyBase,
              'locality: the affair must deviate from the idle baseline ONLY on the pane rows (diagnostic §2.3 census)');
    }

    // -- HEAL-AFTER-SCHEME-ACTION (public op, diagnostic Phase E verbatim):
    // a fresh successful load runs the head idiom - clear the flag FIRST,
    // then pane.colorscheme.load repaints - and must land the pane rows back
    // at the idle baseline. (On the defect-present tree this also proves the
    // failed-load terminal does not poison subsequent loads.)
    const rHeal = tryLoad(m, 'DSK1.HEAL');
    assert.ok(rHeal.ok, `the heal load must succeed after the failed affair: ${JSON.stringify(rHeal.reason ?? rHeal)}`);
    m.run(120);
    if (colorReachable) {
        assert.equal(paneTatProbe(m).sig, base.sig,
              'a successful load must heal the pane TAT rows back to the idle baseline');
    }
    assert.equal(m.peek16(ADDR.temp3), 0, '@fh.temp3 must stay consumed - the healing load arms no marker');
    assert.doesNotMatch(m.text(), /crash/i, 'no CPU crash in the red-residue affair');
    m.press('esc').run(30);
});
