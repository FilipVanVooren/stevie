'use strict';
// Split-view SCROLL-SCOPE pins (F1 lane — diagnosis REPORT §1.6 S1/S2 + pin
// sketch; owner-ruled FORK A commission, base b2ac9102 = PR #189 head).
//
// MECHANISM PINNED (REPORT §1.3, content-match proven): every event frame's
// full dump repaints the whole layout mirror from the unshifted image base,
// and image row posA — the strip-B EXCLUSION row — historically held STALE
// band bytes, so those bytes were SMEARED onto screen row posa+1 (strip B's
// row) on every event and repaired by the next tick's dual-strip repaint.
// Jump-family events additionally blanked strip-A row 0 for one tick (writer
// NOT instruction-attributed — S3, deliberately NOT asserted here; measured
// separately by the lane's observation probe and reported, not pinned).
//
// FIXES PINNED HERE (S1 de-smear + S2 event-pass scoping):
//   S1 — image row posA canonically holds strip B's CURRENT rendered SIT
//     bytes (split.sync.imageB after every pane-B render), so the full dump
//     REPRODUCES the strip instead of smearing stale text onto it.
//   S2 — the EVENT pass (split.strip.task) repaints ONLY the ACTIVE strip;
//     engage/paint/switch keep the dual render.strips. Provably sufficient
//     for pure scrolls by the §1.4 invariance argument (a strip row's pixels
//     depend only on tag/name/active-flag/star/'(here)' — none of which a
//     scroll changes); minimal correct scope for a pure scroll is ZERO strip
//     repaints, and S1 makes the untouched inactive row dump-stable.
//
// USER-VISIBLE ASSERTION: across a real 1-line boundary scroll driven with
// frame-accurate raw-key capture, NEITHER strip row may show ANY disturbance
// in ANY sampled frame — no all-space row, no stale-image prefix ('AAA'
// band text) at row posa+1, no text churn at all — and the settled state
// must equal the pre-event baseline on both rows (text + attribute grids).
// On the pristine base this suite is RED: the measured smear tick (§1.3:
// row 14 "#2 DSK1.TWO" -> "AAA 14..." for one observable tick) trips the
// per-frame equality.
//
// DISCIPLINE (fix-lane incident classes honoured):
//   - Event-precision leg via input.holdKey + manual run(1) captures —
//     machine.press() hides its processing inside internal hold/gap runs
//     (diag v1 blind-window bug) and is used ONLY for setup walks.
//   - Window sampling = bounded single-cell attribute polls (four FIXED
//     cells: col 0 + col 72 of each strip row) + strip-row TEXT equality.
//     NEVER a full-grid phase-diff scrape (recorded NONE-found flakiness
//     incident class: dump passes race mirror-image attribute writes).
//   - Attr expectations COMPUTED from the live tenant word (themeAttr /
//     invertAttr — never hardcoded); baseline histograms captured, not
//     assumed; blink-free settles only (no drawn-block cell is sampled:
//     the block lives in-band, strip rows carry no blink phase).
//   - Vacuity guards: live tenant non-zero, walk reaches the band bottom,
//     fb.topline provably advances during the event (a real scroll), and
//     the two strips' baselines differ (an all-equal world cannot pass).

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const input = require('../harness/input.cjs');
const sv = require('./splitview.lib.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const geom = sv.GEOM[mode];
assert.ok(geom, `splitview.lib GEOM has no entry for mode ${mode}`);

const ONE = Array.from({length: 30}, (_, i) => `AAA ${String(i + 1).padStart(2, '0')}`);
const TWO = Array.from({length: 30}, (_, i) => `BBB ${String(i + 1).padStart(2, '0')}`);

const HOLD_FRAMES = 3;    // sampled frames while the key is held (census: flag
                          // rises at held+2 — the smear lands inside this span)
const WINDOW_FRAMES = 6;  // bounded post-release sampling window (brief §b)

async function bootFixture() {
    const flat = {ONE: ONE.map(l => l.padEnd(41, '.')), TWO: TWO.map(l => l.padEnd(41, '.'))};
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    machine.openFile('DSK1.ONE'); machine.run(30);
    machine.openFile('DSK1.TWO'); machine.run(30);
    machine.combo('ctrl+1').run(30);      // ^1 activate (spec-sanctioned seq:
                                          // binds pane A = buffer ONE deterministically)
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

/** Geometry sanity: posa must match the locked §16.2 derivation for the mode. */
function assertGeometry(st, tag) {
    assert.equal(st.mode, 1, `${tag}: split engaged`);
    assert.equal(st.posA, Math.floor((geom.poolBase - 2) / 2),
        `${tag}: posA ${st.posA} != locked geometry >${Math.floor((geom.poolBase - 2) / 2)}`);
    assert.ok(st.budlim >= 2, `${tag}: sane band bound`);
}

/** Setup walk (press-based, NOT event-precision): bring the cursor to the
 *  band-bottom row so the NEXT down-key takes the scroll branch. */
function walkToBandBottom(machine, st, tag) {
    const fbRow = symbolAddress('fb.row');
    let presses = 0;
    while (machine.peek16(fbRow) < st.budlim - 1 && presses <= st.budlim + 2) {
        machine.press('down').run(4);
        presses++;
    }
    assert.equal(machine.peek16(fbRow), st.budlim - 1,
        `${tag}: walk did not reach the band-bottom row (got ${machine.peek16(fbRow)}, want ${st.budlim - 1})`);
    machine.run(30);   // settle the walk's own event churn before baselining
}

/** Baseline capture: both strip rows' SIT text + full attribute rows, with
 *  the expected attr bytes DERIVED from the live tenant word (never hardcoded). */
function stripBaseline(machine, st, tag) {
    const theme = sv.themeAttr(machine);
    assert.ok(theme !== 0,
        `${tag}: live top-line tenant dead: tv.color & >00ff == 0 would make the strip assertions vacuous`);
    const rowsRaw = machine.text({trim: false}).split('\n');
    const base = {
        theme,
        expActive: sv.invertAttr(theme),
        expPlain: theme,
        textA: rowsRaw[0].replace(/\s+$/, ''),
        textB: rowsRaw[st.posA + 1].replace(/\s+$/, ''),
        attrA: sv.attrRow(machine, 0),
        attrB: sv.attrRow(machine, st.posA + 1),
    };
    // Vacuity: the two strips must genuinely differ (tag + '(here)' + inversion),
    // otherwise an "everything equals baseline" world would pass meaningless.
    assert.notEqual(base.textA, base.textB, `${tag}: strip baselines identical — fixture/binding anomaly`);
    return base;
}

/**
 * The event-precision leg + bounded disturbance window + settled comparison.
 * activeScreenRow: 0 when pane A owns focus, st.posA+1 when pane B does —
 * decides which strip row carries the inverted attribute + '(here)'.
 */
function scrollEventLeg(machine, st, base, activeScreenRow, tag) {
    const vdp = machine.vdp();
    const rowB = st.posA + 1;
    const fbTopline = symbolAddress('fb.topline');
    const toplineBefore = machine.peek16(fbTopline);

    const attrOf = (r) => (r === activeScreenRow ? base.expActive : base.expPlain);
    const cellAttr = (r, c) => machine.peekVdp8(vdp.colorTable + r * 80 + c);

    const checkFrame = (fTag) => {
        const rowsRaw = machine.text({trim: false}).split('\n');
        const tA = rowsRaw[0].replace(/\s+$/, '');
        const tB = rowsRaw[rowB].replace(/\s+$/,'');
        // All-space signatures (the jump-blank class on row 0; the
        // clear+rewrite churn class on row posa+1) — forbidden every frame.
        assert.notEqual(tA, '', `${tag}/${fTag}: strip-A row went ALL-SPACE`);
        assert.notEqual(tB, '', `${tag}/${fTag}: strip-B row went ALL-SPACE`);
        // Text equality against the settled baseline: catches the smear
        // (stale image[posA] band bytes 'AAA..' landing on row posa+1) and
        // any other per-event strip churn, in any sampled frame.
        assert.equal(tA, base.textA,
            `${tag}/${fTag}: strip-A text disturbed during the event window (pre-fix churn class: blank+repaint)`);
        assert.equal(tB, base.textB,
            `${tag}/${fTag}: strip-B text disturbed during the event window — SMEAR signature ` +
            `(image[posA] stale bytes dumped onto the strip-B row; got "${tB.slice(0, 24)}")`);
        // Bounded single-cell attribute polls — four FIXED cells only.
        for (const [r, c] of [[0, 0], [0, 72], [rowB, 0], [rowB, 72]]) {
            assert.equal(cellAttr(r, c), attrOf(r),
                `${tag}/${fTag}: strip attr cell (${r},${c}) disturbed — got >${cellAttr(r, c).toString(16)}, ` +
                `want >${attrOf(r).toString(16)}`);
        }
    };

    // Frame-accurate capture: hold the key raw, sample EVERY frame.
    const keys = input.holdKey(machine, 'down');
    for (let f = 0; f < HOLD_FRAMES; f++) {
        machine.run(1);
        checkFrame(`held+${f}`);
    }
    input.releaseKeys(machine, keys);          // includes run(2) internally
    for (let f = 0; f < WINDOW_FRAMES; f++) {
        machine.run(1);
        checkFrame(`post+${f}`);
    }

    // Settled comparison (assertion (a)): both strip rows back to baseline.
    machine.run(60);
    const rowsRaw = machine.text({trim: false}).split('\n');
    assert.equal(rowsRaw[0].replace(/\s+$/, ''), base.textA, `${tag}/settled: strip-A text != baseline`);
    assert.equal(rowsRaw[rowB].replace(/\s+$/, ''), base.textB, `${tag}/settled: strip-B text != baseline`);
    const finA = sv.attrRow(machine, 0);
    const finB = sv.attrRow(machine, rowB);
    assert.equal(sv.attrHist(finA), sv.attrHist(base.attrA),
        `${tag}/settled: strip-A attr grid drifted (was ${sv.attrHist(base.attrA)}, now ${sv.attrHist(finA)})`);
    assert.equal(sv.attrHist(finB), sv.attrHist(base.attrB),
        `${tag}/settled: strip-B attr grid drifted (was ${sv.attrHist(base.attrB)}, now ${sv.attrHist(finB)})`);

    // Vacuity: a REAL scroll must have happened (topline advanced) — without
    // this the equality assertions could pass on a no-op key.
    const stAfter = sv.readSplitState(machine);
    assert.equal(stAfter.mode, 1, `${tag}: still engaged after the event`);
    assert.ok(machine.peek16(fbTopline) > toplineBefore,
        `${tag}: NO SCROLL HAPPENED (topline stuck at ${toplineBefore}) — the leg would be vacuous`);
}

test('pane-A boundary scroll leaves BOTH strip rows undisturbed (S1 de-smear + S2 event scope)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(60);           // engage (pane A active)
    const st = sv.readSplitState(machine);
    assertGeometry(st, 'engage');
    assert.equal(st.active, 0, 'binding reality: pane A owns focus at engage');

    walkToBandBottom(machine, st, 'A walk');
    const base = stripBaseline(machine, st, 'A baseline');
    scrollEventLeg(machine, st, base, 0, 'A scroll');
    assertNoCrash(machine, 'after the pane-A boundary scroll');
});

test('pane-B boundary scroll leaves BOTH strip rows undisturbed (stale lens-A residue in image[posA])', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(60);           // engage
    machine.combo('fctn+n').run(60);           // switch -> pane B
    const st = sv.readSplitState(machine);
    assertGeometry(st, 'switch');
    assert.equal(st.active, 1, 'pane B owns focus after the switch');

    // Pre-fix this is the WORST smear source: image row posA still holds the
    // lens-A-era band residue ("AAA nn"), never rewritten by the B-side band
    // renders (rows posa+1..), so every B-scroll event dumps 'AAA..' onto
    // strip B's row. Post-S1 the canonical copy tracks the B render itself.
    walkToBandBottom(machine, st, 'B walk');
    const base = stripBaseline(machine, st, 'B baseline');
    scrollEventLeg(machine, st, base, st.posA + 1, 'B scroll');
    assertNoCrash(machine, 'after the pane-B boundary scroll');
});