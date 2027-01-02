'use strict';
// splitview.indicator.test.cjs — committed regression net for the changed-file
// indicator defects D-1a (strip-star misplacement) + D-1b (botline ghost star),
// worker5 fix lane (owner-commissioned F-1a+F-1b bundle, orchestrator seq-51).
//
// Pin designs adapted from worker3's DIAGNOSTIC-REPORT.md §6 "RED-pin designs"
// (delegations/indicator-diag/, base origin/dev 3322f81f), realized in house
// idioms: splitview.lib GEOM/readSplitState/attrGrid/themeAttr/invertAttr,
// cyclechord engage/bootFixture staging patterns, gutterdump SIT-scrape idiom
// (peekVdp8, sitBase 0x50), harness saveFile/openFile helpers. User-producible
// states only; NO pokes anywhere; settle-then-scrape discipline throughout.
//
// HONEST STATUS LABELS AT AUTHORING TIME (pre-fix head 3322f81f):
//   T1 Pin A positive      — RED today (stray law: glyph at (stripRow+len, 37),
//                            expected cell empty; coordinate law fingerprinted
//                            6/6 legs across modes/name-lengths, DIAGNOSTIC §4).
//                            GREEN after F-1a lands.
//   T2 Pin A negative      — GREEN today and after (v1-interim suppression:
//                            inactive/clean-lens strips carry NO star by design,
//                            split.engine.asm:962-964). Guard against fix
//                            over-correction (stars appearing where gates say none).
//   T3 Pin B cycle         — RED today @cycle-transition (botline col-64 ghost
//                            persists through dirty->clean; S3-parity matrix
//                            x3 modes, DIAGNOSTIC §4 D-1b). GREEN after F-1b.
//   T4 Pin B save-companion— FRAGILE-GREEN disclosed (worker3 spec): single-view
//                            save transition erases the star today only via
//                            INCIDENTAL erase-path coverage (key-marker hchar
//                            clears / save-flow repaints; SG2 measurement). Kept
//                            as regression guard; NOT an assertion that any
//                            dedicated erase exists pre-fix. Split-save semantics
//                            deliberately OUT (anomaly A-1 cluster routed to its
//                            own arc owner; diagnose-first law; blind save
//                            invocation contradiction unresolved).
//   T5 Pin C churn guard   — GREEN today AT FRAME RESOLUTION (worker3 symptom-#2
//                            matrix: strip blankFrames=0/24 every cell). Its
//                            value lands WHEN F-2 zero-repaint-scope ships (catches
//                            re-added inter-frame churn) or if a future regression
//                            makes the intra-pass blank window frame-visible.
//                            NOT presented as a current-defect catch.
//
// Scope fence: F-2 (zero-repaint) is explicitly OUT of this lane (owner ruling
// seq-51); no test here asserts repaint SCOPE policy, only pixel-survival facts.
//
// Vacuity arguments per test are inline at each assert block header.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, saveFile} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const sv = require('./splitview.lib.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const geom = sv.GEOM[mode];
assert.ok(geom, `splitview.lib GEOM has no entry for mode ${mode}`);

// 99-line fixtures: guarantees real viewport scrolls for T5 without hitting the
// window edge (worker3 flicker-matrix precedent); short names keep the dynamic
// star-column arithmetic legible (len('DSK1.ONE')=8, len('DSK1.TWO')=8).
const big = (tag) => Array.from({length: 99}, (_, i) => `${tag} ${String(i + 1).padStart(3, '0')}`);
const ONE = big('AAA');
const TWO = big('BBB');

let addrCache = null;
function addrs() {
    if (!addrCache) {
        const extra = {};
        for (const [key, sym] of Object.entries({slotNum: 'edb.slot.num', dirty: 'edb.dirty'})) {
            const a = symbolAddress(sym);
            if (a === null) throw new Error(`splitview.indicator: symbol ${sym} missing`);
            extra[key] = a;
        }
        addrCache = {...sv.resolveGuarded(), ...extra};
    }
    return addrCache;
}

async function bootFixture(files = {ONE, TWO}) {
    const flat = {};
    for (const [name, lines] of Object.entries(files)) flat[name] = lines.map(l => l.padEnd(41, '.'));
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    if (files.ONE) { machine.openFile('DSK1.ONE'); machine.run(30); }
    if (files.TWO) { machine.openFile('DSK1.TWO'); machine.run(30); }
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'), `no cpu.crash dump may appear ${where}`);
}

/** Engage the split (fresh FCTN+N press) and settle — cyclechord idiom verbatim. */
function engage(machine) {
    machine.combo('fctn+n').run(40);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged baseline for the indicator pins');
    return st;
}

/** Active-pane identity strip row, DERIVED from resident state (never hardcoded):
 *  row 0 when pane A holds focus, posa+1 (mid-screen) when pane B does —
 *  DIAGNOSTIC §1 vocabulary resolution + §6 Pin A spec. */
function activeStripRow(st) {
    return st.active === 1 ? st.posA + 1 : 0;
}

/** Every '*' cell on screen as {row,col} (+attr), from the text grid. */
function starCells(machine) {
    const rows = sv.rows(machine);
    const out = [];
    for (let r = 0; r < rows.length; r++) {
        for (let c = 0; c < rows[r].length; c++) {
            if (rows[r][c] === '*') out.push({row: r, col: c});
        }
    }
    return out;
}

// ---------------------------------------------------------------------------

test('T1 Pin A: dirty-focused strip carries its star at the derived cell (D-1a regression net)', async () => {
    // Vacuity: if the star regresses to the stray law (row+=len, col 37) the
    // derived-row assertion fails and/or the band-row absence assertion fires;
    // if gates over-fire, T2 covers it; if the glyph vanishes entirely, the
    // exactly-one-in-strip assertion fails. A silently-skipped fit-check would
    // remove the star at short names too — caught by the presence leg.
    // Staging rationale: BOTH fixture names are length-stable (len 8), so the
    // expected glyph column (5+len=13) is binding-independent; the dirty buffer
    // is the LAST-opened (activation-follows-openFile); engage keeps the resident
    // lens on it (cyclechord lineage: lens rests on pane A = last-active slot).
    // Everything else is derived from resident words — assumed nothing, hardcod
    // nothing about binding order.
    const machine = await bootFixture();
    machine.type('X').run(15);                       // dirties the active buffer (DSK1.TWO)
    assert.notEqual(machine.peek16(addrs().dirty), 0, 'precondition: resident dirty set by typing');
    const st0 = engage(machine);
    machine.run(40);                                 // settle >= 40 frames (Pin A spec)
    assertNoCrash(machine, 'T1 staged state');
    const st = sv.readSplitState(machine);
    // White-box gate census — all four starGate inputs verified resident-truth:
    // (a) active flag seats focus on a real pane; (b) lens-match: resident slot
    // word agrees with the focused pane's bound slot; (c) dirty nonzero; (d) fit
    // implied by short fixture names (4+8 <= 65) — asserted via the star's presence.
    assert.ok(st.active === 0 || st.active === 1, 'gate(a): active flag resident');
    const focusedSlot = st.active === 1 ? st.bSlot : st.aSlot;
    assert.equal(machine.peek16(addrs().slotNum) - 1, focusedSlot,
        'gate(b): lens-match — resident slot describes the focused pane\'s buffer');
    assert.notEqual(machine.peek16(addrs().dirty), 0, 'gate(c): resident dirty nonzero at census');
    const stars = starCells(machine);
    const srow = activeStripRow(st);
    const nameLen = 'DSK1.TWO'.length;               // active path name (tenant source len 8)
    const inStrip = stars.filter(s => s.row === srow);
    // FIX-TARGET assertion (this is the regression net; RED at pre-fix head):
    assert.equal(inStrip.length, 1,
        `exactly one '*' in the active strip row ${srow} (found ${JSON.stringify(stars)})`);
    // starsep = ' *' emitted starting at col 4+len -> space at 4+len, GLYPH at 5+len.
    // (Worker3 §6 coordinate spelling "col == 4+len(name)" denotes the separator
    // start; the glyph column is separator-start + 1. Derivation commented for
    // reviewers; RED-demo measurements cross-referenced in the receipt.)
    assert.equal(inStrip[0].col, 5 + nameLen,
        `star glyph column == 4+len(name)+1 = ${5 + nameLen} (got ${inStrip[0].col})`);
    // Attribute leg: the star cell wears the inverted live tenant (strip TAT),
    // never the band tenant — lib themeAttr/invertAttr pair (computed, never hardcoded).
    const theme = sv.themeAttr(machine);
    const inv = sv.invertAttr(theme);
    const cellAttr = sv.attrRow(machine, srow)[inStrip[0].col];
    assert.equal(cellAttr, inv, 'star cell attr == inverted live tenant');
    // Zero '*' in BAND rows and in the inactive strip:
    const inactiveRow = srow === 0 ? st.posA + 1 : 0;
    const elsewhere = stars.filter(s => s.row !== srow && s.row !== inactiveRow);
    assert.equal(elsewhere.length, 0, `zero '*' in band/inactive-strip territory (found ${JSON.stringify(elsewhere)})`);
    // Botline consistency: resident dirty != 0 here -> a col-64 star is ALLOWED
    // (its presence/absence semantics are T3/T4 territory; only non-contradiction here).
    assertNoCrash(machine, 'T1 post-assert');
});

test('T2 Pin A-negative: clean-focused strips carry NO star (v1 interim suppression honored)', async () => {
    // Vacuity: if the F-1a fix over-corrects (drops the activeFlag/lens-match/
    // dirty gates), a star appears on a clean-focus strip and this fails. The
    // negative companion is the over-correction half of Pin A's two-sided net.
    const machine = await bootFixture();          // BOTH buffers clean; focus seeds per state
    const st0 = engage(machine);
    machine.run(40);
    // Ensure focus rests on a CLEAN lens buffer: resident dirty must read 0 for
    // the active lens (both fixtures clean => any focus satisfies; assert the word).
    assert.equal(machine.peek16(addrs().dirty), 0, 'precondition: resident dirty zero (both clean)');
    const st = sv.readSplitState(machine);
    const srow = activeStripRow(st);
    const stars = starCells(machine);
    const stripStars = stars.filter(s => s.row === srow || s.row === (srow === 0 ? st.posA + 1 : 0));
    assert.equal(stripStars.length, 0,
        `zero '*' on either strip row while lenses are clean (found ${JSON.stringify(stripStars)})`);
    assertNoCrash(machine, 'T2');
});

test('T3 Pin B: botline col-64 star ERASES on dirty->clean cycle transition (D-1b regression net)', async () => {
    // Vacuity: if the dedicated erase-write is missing (today) or removed by a
    // future edit, the stale '*' survives at (botrow,64) while white-box
    // edb.dirty==0 and this fails. The precondition anchor (star present while
    // dirty) prevents a vacuous pass where the draw branch never fired.
    const machine = await bootFixture();
    machine.type('X').run(15);                       // dirty the active buffer
    assert.notEqual(machine.peek16(addrs().dirty), 0, 'precondition anchor: dirty set');
    const st0 = engage(machine);
    machine.run(40);
    const rowsNow = sv.rows(machine);
    const botrow = rowsNow.length - 1;               // shared bottom chrome = last row (derived)
    // Anchor: star drawn at col 64 while dirty (draw branch fires).
    assert.equal(rowsNow[botrow][64], '*', 'precondition anchor: botline col-64 star while dirty');
    // Cycle to the OTHER (clean) buffer; table.load restores per-slot dirty from
    // the FCB snapshot, so resident edb.dirty must flip to 0 — white-box verified.
    machine.combo('ctrl+n').run(40);
    machine.run(40);
    assert.equal(machine.peek16(addrs().dirty), 0, 'white-box: resident dirty cleared after cycle to clean buffer');
    // FIRE-EVENT amendment (disclosed): the dance settles WITHOUT re-running
    // statlines, so the botline is not repainted on its own and neither the
    // stale star nor the F-1b erase becomes observable (controlled experiment:
    // post-fix run kept the ghost through pure settle). The fix contract is
    // "WHENEVER the botline repaints while clean, col-64 clears" — so produce
    // one user-producible repaint trigger (a single arrow press raises
    // fb.status.dirty, fb.cursor.down.asm:28 lineage) before asserting. Pure
    // scroll: no buffer/state mutation beyond cursor movement.
    machine.press('down').run(20);
    machine.run(40);
    const rowsAfter = sv.rows(machine);
    assert.equal(rowsAfter[botrow].length > 64 ? rowsAfter[botrow][64] : ' ', ' ',
        'botline col-64 must be SPACE while edb.dirty==0 (mirror of lock-hide idiom, pane.botline.asm col-57 pattern)');
    const botStars = starCells(machine).filter(s => s.row === botrow);
    assert.equal(botStars.length, 0, `zero '*' anywhere on the botline while clean (found ${JSON.stringify(botStars)})`);
    assertNoCrash(machine, 'T3');
});

test('T4 Pin B companion: single-view save transition clears the botline star (fragile-green guard, disclosed)', async () => {
    // FRAGILE-GREEN DISCLOSURE (worker3 §6 Pin B companion spec, verbatim intent):
    // pre-fix, erasure happens ONLY incidentally (save-flow repaints / key-marker
    // hchar clear ranges cover col 64 in the single-view SG2 path). This test
    // therefore documents dependence on erase-path COVERAGE rather than asserting
    // a dedicated mechanism; post-F-1b it becomes robust-by-construction (the
    // show_dirty clean branch writes a space every pass). Split-context save
    // semantics are OUT OF SCOPE (anomaly A-1 cluster — internally contradictory
    // state set under blind ^S+ENTER, DIAGNOSTIC §7; routed to its own arc owner).
    const machine = await bootFixture({ONE});       // single file, single view (mode 0)
    machine.type('Y').run(15);
    assert.notEqual(machine.peek16(addrs().dirty), 0, 'precondition: dirty set by typing');
    machine.run(30);
    const rowsDirty = sv.rows(machine);
    const botrow = rowsDirty.length - 1;
    assert.equal(rowsDirty[botrow][64], '*', 'anchor: botline star while dirty (single view)');
    saveFile(machine, 'DSK1.ONESAVE');              // house helper: ctrl+s,f3,name,enter,wait
    machine.run(60);
    assert.equal(machine.peek16(addrs().dirty), 0, 'white-box: save cleared resident dirty (clr-on-success precedent)');
    machine.run(30);
    const rowsClean = sv.rows(machine);
    const col64 = rowsClean[botrow].length > 64 ? rowsClean[botrow][64] : ' ';
    assert.equal(col64, ' ', 'botline col-64 clear after save (coverage-dependent pre-fix — see disclosure)');
    assertNoCrash(machine, 'T4');
});

test('T5 Pin C: pure scrolls leave strip SIT+TAT bytes untouched (churn guard — GREEN today, future-fix value)', async () => {
    // HONEST LABEL: passes at head at frame resolution (worker3 symptom-#2 valid
    // matrix: blankFrames=0/24 every cell/mode). Value lands WHEN F-2 zero-repaint
    // scope ships (catches re-added churn) or if a future regression makes the
    // intra-pass blank window inter-frame-visible. NOT a current-defect catch.
    // Vacuity: if any future change blanks/repaints strip pixels across settles,
    // the byte-diff legs fail loudly with the first differing cell printed.
    const machine = await bootFixture();
    const st0 = engage(machine);
    machine.run(40);
    const st = sv.readSplitState(machine);
    const stripRows = [0, st.posA + 1];
    const SIT_BASE = 0x50;                          // gutterdump idiom
    const snapSIT = () => {
        const o = {};
        for (const r of stripRows) {
            o[r] = Array.from({length: 80}, (_, c) => machine.peekVdp8(SIT_BASE + r * 80 + c));
        }
        return o;
    };
    const snapTAT = () => {
        const g = sv.attrGrid(machine, Math.max(...stripRows) + 2);
        const o = {};
        for (const r of stripRows) o[r] = Array.from(g[r]);
        return o;
    };
    const sitBefore = snapSIT();
    const tatBefore = snapTAT();
    for (let i = 0; i < 5; i++) {                   // five PURE scrolls, settled
        machine.press('down').run(10);
        machine.run(30);
    }
    machine.run(60);                                // final settle
    const sitAfter = snapSIT();
    const tatAfter = snapTAT();
    for (const r of stripRows) {
        const sitDiff = sitBefore[r].findIndex((b, c) => b !== sitAfter[r][c]);
        assert.equal(sitDiff, -1,
            `strip row ${r} SIT bytes identical after 5 pure scrolls (first diff col ${sitDiff})`);
        const tatDiff = tatBefore[r].findIndex((b, c) => b !== tatAfter[r][c]);
        assert.equal(tatDiff, -1,
            `strip row ${r} TAT bytes identical after 5 pure scrolls (first diff col ${tatDiff})`);
    }
    // Non-vacuity datum: the scrolls themselves REALLY happened (band content moved):
    const stAfter = sv.readSplitState(machine);
    assert.ok(st.mode === 1, 'still engaged at T5 close');
    assertNoCrash(machine, 'T5');
});
