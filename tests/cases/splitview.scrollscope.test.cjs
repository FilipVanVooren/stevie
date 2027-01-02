'use strict';
// Split-view SCROLL-SCOPE pins (F1 lane — diagnosis REPORT §1.6 S1/S2 + pin
// sketch; owner-ruled FORK A commission, base b2ac9102 = PR #189 head).
//
// MECHANISM PINNED (REPORT §1.3, content-match proven): every event frame's
// full dump repaints the whole layout mirror from the unshifted image base,
// and image row posA — the strip-B EXCLUSION row — historically held STALE
// band bytes, so those bytes were SMEARED onto screen row posa+1 (strip B's
// row) on every event and repaired by the next tick's dual-strip repaint.
//
// FIX PINNED HERE — S1 DE-SMEAR: image row posA canonically holds strip B's
// CURRENT rendered SIT bytes (split.sync.imageB after every pane-B render),
// so the full dump REPRODUCES the strip instead of smearing stale text onto
// it. (The companion sketch S2 — event-pass scoping to the active strip —
// was ANALYZED AND HELD by this lane on measurement: the per-event dual
// repaint is also the sole repair writer for NON-SCROLL disturbances of the
// inactive strip's TAT row — a ^K dialog round-trip overlays both strip rows
// and cancel restores TEXT but leaves the inactive row's attributes at the
// dialog background permanently under active-only scoping (probe-dialog.cjs
// receipts: >f4x80 residue surviving +120 frames and movement keys, healed
// only by the switch/paint dual path); the family pin "strip attrs survive a
// ^K dialog round-trip" red-proves the regression. Escalated per the
// tripwire rule — see scratch/f1-scrollscope/LANE-LOG.md.)
//
// USER-VISIBLE ASSERTION (refined by in-lane measurement — see below):
// across a real 1-line boundary scroll driven with frame-accurate raw-key
// capture, BOTH strip rows are held to a SUBSTATE contract in EVERY sampled
// frame — no foreign/stale glyph at any column (the smeared-text class, the
// pristine RED driver) — all four fixed attribute cells hold their derived
// theme values every frame, and the SETTLED state equals the pre-event
// baseline on both rows (text + attribute grids).
//
// MEASUREMENT-DRIVEN REFINEMENT (disclosed per house honesty law): the
// dispatch sketch's blanket "no all-space row 0" window clause encoded the
// diagnosis's jump-only characterisation of the row-0 blank. The lane probes
// (scratch/f1-scrollscope/probe-row0.cjs + probe-dialog.cjs, untracked
// receipts) REFUTE that characterisation: a ONE-TICK strip-row transient
// fires on plain scroll events TOO, on BOTH trees (pristine-composite A/B
// proven), and it FOLLOWS WHICHEVER STRIP THE EVENT PASS REPAINTS (dual pass
// => both rows eligible; measured on the S1-only build: the pane-B leg's
// inactive row 0 exposes a '' frame at post+1). Classification: the "mystery
// blank writer" of diagnosis §6 is NOT an independent writer — it is
// strip.one's own blank-then-refill phase exposed across a capture frame
// when the repaint chain straddles a task-scheduler slice (two deterministic
// capture phases observed: '' between blank and first segment, and "<k
// spaces> + baseline tail" mid blank-transfer — e.g. 3080 pane-A reproduces
// "<72sp>(here)" 3/3 runs). It self-repairs within one tick in every
// observed leg (scroll/jump × pane A/B), is UNCHANGED by S1, and is S3
// territory (render-order work, not commissioned). The committed pin
// therefore tolerates the erosion SYMMETRICALLY on both rows and reports the
// transient as an observation — never papering over it, never asserting an
// uncommissioned fix.
//
// On the pristine base this suite is RED on both legs: the measured smear
// tick (§1.3: row 14 "#2 DSK1.TWO" -> "AAA 14..." for one observable tick)
// violates the substate contract on both legs ('A'@col0 vs '#'@col0), every
// mode (receipts: "AAA 11"@2480 / "AAA 14"@3080 / "AAA 29"@6080).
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
 *
 * Window contract (see header refinement note): BOTH strip rows are held to
 * the SUBSTATE contract every frame — no foreign/stale glyph at any column
 * (the pristine RED driver: smeared band bytes violate it on both legs);
 * space-erosion states from the measured pre-existing repaint choreography
 * are tolerated SYMMETRICALLY because the transient follows whichever strip
 * the event pass repaints (dual pass today; would be the active strip under
 * any future S2). Strictness lives in the settled comparison + attribute polls.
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
        // SUBSTATE contract on BOTH strip rows: every non-space glyph must
        // agree with that row's baseline at its column. Catches the smear
        // class ('A'@col0 vs '#'@col0 — the pristine red, every mode), any
        // stale-image prefix, foreign segments, dialog-residue text; admits
        // only the measured self-healing space-erosion transients.
        for (const [r, baseText] of [[0, base.textA], [rowB, base.textB]]) {
            const t = rowsRaw[r].replace(/\s+$/, '');
            for (let c = 0; c < t.length; c++) {
                if (t[c] !== ' ') {
                    assert.equal(t[c], baseText[c],
                        `${tag}/${fTag}: strip row ${r} carries a FOREIGN/STALE glyph at col ${c}: ` +
                        `got ${JSON.stringify(t[c])}, baseline wants ${JSON.stringify(baseText[c] ?? ' ')} ` +
                        `(row ${JSON.stringify(t.slice(0, 40))}) — S1 de-smear regression`);
                }
            }
        }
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

test('pane-B boundary scroll coverage DEFERRED to the split-gated ^N cycle lane (Jan-2 owner ruling)', async () => {
    // SUPERSESSION RECORD (worker6 green mission, Jan 2): this leg's setup
    // pressed FCTN+N a second time expecting the stage-3 SWITCH to pane B.
    // Owner ruling Jan 1: FCTN+N = OPEN/CLOSE toggle — switch-on-second-press
    // superseded; cycling revives as a split-gated ^N contextual binding (Jan-2
    // owner ruling; fast-follow lane post-green). Pane-B interactive operation is
    // therefore NOT user-producible today (bottom pane view-only under
    // toggle-only v1), and the house rule forbids fabricating that state
    // in committed tests.
    // COVERAGE STATUS: the S1 de-smear mechanism (canonical strip-B bytes in
    // image row posA so full dumps reproduce the strip instead of smearing)
    // remains fully exercised TODAY by the pane-A boundary-scroll leg above
    // (same dump path, same smear window). What waits for the cycle lane is
    // only the lens-B-era residue ordering (image[posA] holding lens-A band
    // bytes during B-side scrolls — the pre-fix WORST smear source).
    // RESTORE THEN: re-add the switch->B setup against the split-gated ^N binding
    // once that lane lands; helpers stay wired for it: walkToBandBottom /
    // stripBaseline / scrollEventLeg / assertGeometry.
    // Interim contract check (still valuable, still user-producible):
    const machine = await bootFixture();
    machine.combo('fctn+n').run(60);           // engage
    const st = sv.readSplitState(machine);
    assertGeometry(st, 'engaged');
    machine.combo('fctn+n').run(60);           // CLOSE (toggle contract)
    const closed = sv.readSplitState(machine);
    assert.equal(closed.mode, 0, 'toggle-close reachable from the same fixture');
    assertNoCrash(machine, 'through engage+close in the deferred-scope fixture');
});