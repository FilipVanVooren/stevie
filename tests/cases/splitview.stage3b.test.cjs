'use strict';
// Split-view S1 stage 3b — the mirror-image band pipeline: pane B's band
// must render ITS OWN buffer content, typing under pane-B focus must land
// in pane B's band at coordinate-correct positions, and the refusal-hint
// paths must fire honestly.
//
// What this stage ships (WIP-split-view.md §16.6/§16.8):
//   - image = permanent layout mirror: the frame-buffer image holds BOTH
//     panes' text at their layout rows; @fb.top.ptr carries the engine's
//     lens shift so every window-relative consumer (calc.pointer family,
//     unpack, refresh) addresses the ACTIVE pane's band automatically.
//   - the three machinery hunks (cursor TAT row offset, dumpdirty dst row
//     offset staged across the farjump, fb.refresh bounded render) plus
//     the engine staging/unstaging in split.paint.
//   - engage hides the line-number gutter D4-style (provisional engineering
//     call: the gutter composite cannot number pane-B band rows correctly
//     while the mirror offset exists; ruler precedent D4; owner ratification
//     pending — flagged in the stage report).
//
// CARRY-FORWARD STATUS (updated at the stage-3c landing): the cursor/band
// bound clamping class is CLOSED by splitview.stage3c.test.cjs (edge-of-band
// walks both directions, type-at-floor mirror integrity, jump-key landings,
// page math — all three modes, red-green proven). The errpane/special-file
// coexistence transitions remain open until the §7-proper / auto-collapse
// packages land (WIP §16.9). Pins below keep the cursor mid-band by choice,
// not by necessity.
//
// Refusal-hint coverage note: the need2 hint path gets a committed pin
// below; the room hint is unreachable by construction at every mode (max
// deduction 5 < the refuse threshold headroom — see WIP §16.8), and the
// pane/spec hint producers are not cheaply user-producible in emulation
// tonight — disclosed in the stage report + hardware-smoke checklist.
// Wording constants are PROVISIONAL module-local stria: they pin that the
// hint PATH fired; an owner wording change updates split.msg.* and this
// constant together.
//
// User-producible states only (house rule); white-box peeks assert, they
// never fabricate. Runs per mode via STEVIE_TEST_MODE like the family.
// Frame discipline: every settle/run stays far below the ~600-frame
// waitFor ceiling (night lesson); polling loops, where used, are bounded.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, typeLines} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const sv = require('./splitview.lib.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const geom = sv.GEOM[mode];
assert.ok(geom, `splitview.lib GEOM has no entry for mode ${mode}`);

// PROVISIONAL wording (owner review point) — mirrors split.msg.need2.
const MSG_NEED2 = 'Split needs two open buffers.';

const ONE = Array.from({length: 30}, (_, i) => `AAA ${String(i + 1).padStart(2, '0')}`);
const TWO = Array.from({length: 30}, (_, i) => `BBB ${String(i + 1).padStart(2, '0')}`);

async function bootFixture(files = {ONE, TWO}) {
    const flat = {};
    for (const [name, lines] of Object.entries(files)) flat[name] = lines.map(l => l.padEnd(41, '.'));
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    if (files.ONE) { machine.openFile('DSK1.ONE'); machine.run(30); }
    if (files.TWO) { machine.openFile('DSK1.TWO'); machine.run(30); }
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

// Binding reality (measured, matches the stage-2 suite's strip pins): the
// engage dance binds pane A = the CURRENT slot (the LAST opened file =
// TWO/'BBB') and pane B = the first other occupied slot (ONE/'AAA'). Tests
// derive expectations from the state words instead of hardcoding bands, so
// a future binding-rule change surfaces as a legible mismatch, not a ghost.
function contentOfSlot(slot) {
    assert.ok(slot === 0 || slot === 1, `fixture occupies slots 0..1 (got ${slot})`);
    return slot === 0 ? 'AAA' : 'BBB';
}

// Per-mode budget expectations derived from the ratified layout math
// (P1: pool = scrrows.max + 1 identity row - 2 strip rows; nominal halves,
// pane B absorbs the slack). Must track split.calc.budget exactly.
function budgetsFor(g) {
    const pool = g.scrrowsMax + 1 - sv.SPLIT_STRIPS;
    const budA = Math.floor(pool / 2);
    return {budA, budB: pool - budA};
}

test('engage paints both bands from their OWN buffers (mirror pipeline)', async () => {
    // The marquee pin: pane A's band shows the lens buffer (ONE), pane
    // B's band shows the OTHER buffer (TWO) — each under its own identity
    // strip. Pre-3b the B band was honestly BLANK (stage-2 interim); this
    // pin is the behaviour class the mirror pipeline exists for.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');
    const {budA} = budgetsFor(geom);
    assert.equal(st.posA, budA, 'posa = nominal half (layout anchor)');

    const rows = sv.rows(machine);
    const bandA = rows.slice(1, st.posA + 1);
    assert.ok(bandA.some(r => r.includes(contentOfSlot(st.aSlot))),
              `pane A band must show its own buffer (${JSON.stringify(bandA.map(r => r.slice(0, 10)))})`);
    assert.ok(rows[0].startsWith(`#${st.aSlot + 1}`), 'strip A identity survives');
    assert.ok(rows[st.posA + 1].startsWith(`#${st.bSlot + 1}`), 'strip B identity sits between the bands');
    const bandB = rows.slice(st.posA + 2, geom.botrow);
    assert.ok(bandB.some(r => r.includes(contentOfSlot(st.bSlot))),
              `pane B band must show the OTHER buffer's content, not blank/stale (${JSON.stringify(bandB.map(r => r.slice(0, 10)))})`);
    assertNoCrash(machine, 'after engage with the mirror pipeline');
});

test("typing after user-close lands in the classic view with zero split residue (pane-B-focus original deferred to the ^N lane)", async () => {
    // SUPERSESSION RECORD (worker6 green mission, Jan 2): the original shape
    // typed under pane-B FOCUS reached via the stage-3 SWITCH second-press.
    // Lineage: FCTN+N engage -> switch-on-second-press superseded by
    // toggle-close (Jan-1 amendment) -> cycling revived as split-gated ^N
    // contextual binding (Jan-2 owner ruling, fast-follow lane post-green).
    // RESTORE THEN: re-add the B-focus typing + coordinate-correct placement
    // + A-integrity/strip asserts against the ^N binding once landed.
    // INTERIM VALUE: the same liveness/landing net now guards the CLOSE
    // path — typing after teardown must land in the classic view with no
    // crash and no split residue anywhere (the dead-pipeline class this
    // suite pioneered stays pinned through the new transition).
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);          // engage
    machine.combo('fctn+n').run(30);          // CLOSE (toggle contract)
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 0, 'closed baseline');

    machine.alphaLock(true).type('ZZ').run(20);
    assertNoCrash(machine, 'after post-close typing');
    const rows = sv.rows(machine);
    assert.ok(rows.some(r => r.includes('ZZ')),
              `ZZ must land in the classic view (${JSON.stringify(rows.map(r => r.slice(0, 10)))})`);
    assert.ok(!rows.some(r => r.includes('(here)')),
              'no strip identity residue anywhere after close');
});

test("multi-line typing after close extends the classic view correctly (pane-B insert-machinery walk deferred to the ^N lane)", async () => {
    // SUPERSESSION RECORD + lineage (canonical): FCTN+N engage ->
    // switch-on-second-press superseded by toggle-close (Jan-1 amendment)
    // -> cycling revived as split-gated ^N contextual binding (Jan-2 owner
    // ruling, fast-follow lane post-green). Original: ENTER-between-lines
    // under lens-B staging exercised fb.insert.line + the pack/refresh
    // family against the SHIFTED base. RESTORE THEN against the ^N binding
    // (typeLines stays wired; bandB/bandA slice asserts reusable). INTERIM
    // VALUE: the same row-machinery net now guards the UNSTAGED (classic)
    // geometry through the close path — inserted rows extend the window
    // without resurrecting any split structure.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    machine.combo('fctn+n').run(30);          // CLOSE (toggle contract)

    // Move to a mid-view row first (down x3 from the parked position),
    // then type three ENTER-separated lines there.
    machine.press('down').run(4);
    machine.press('down').run(4);
    machine.press('down').run(4);
    typeLines(machine, ['CCC 01', 'CCC 02', 'CCC 03']).run(30);
    assertNoCrash(machine, 'after post-close multi-line typing');

    const rows = sv.rows(machine);
    for (const needle of ['CCC 01', 'CCC 02', 'CCC 03']) {
        assert.ok(rows.some(r => r.includes(needle)),
                  `${needle} must live in the classic view (${JSON.stringify(rows.map(r => r.slice(0, 10)))})`);
    }
    assert.ok(!rows.some(r => r.includes('(here)')),
              'no strip residue after the inserts');
    assert.equal(sv.readSplitState(machine).mode, 0,
                 'still closed — inserts do not resurrect split state');
});

test('toggle round-trip keeps typing live after re-engage (liveness regression net)', async () => {
    // Regression net for the stage-3 crash/dead-pipeline class through the
    // staging machinery — PRESERVED under the ratified contract: engage ->
    // CLOSE -> re-engage -> type must land with no crash. (Original shape
    // walked switch->B->back-to-A; lineage: FCTN+N engage ->
    // switch-on-second-press superseded by toggle-close (Jan-1 amendment)
    // -> cycling revived as split-gated ^N contextual binding (Jan-2 owner
    // ruling, fast-follow lane post-green) — extend the B-leg here THEN.)
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);          // engage
    machine.combo('fctn+n').run(30);          // CLOSE
    machine.combo('fctn+n').run(30);          // re-engage
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 're-engaged after the round trip');
    assert.equal(st.active, 0, 'focus owner seeded on pane A');
    machine.alphaLock(true).type('QQ').run(20);
    assertNoCrash(machine, 'after the round-trip typing');
    const rows = sv.rows(machine);
    const bandA = rows.slice(1, st.posA + 1);
    assert.ok(bandA.some(r => r.includes('QQ')),
              `QQ must land inside pane A's band after the round trip (${JSON.stringify(bandA.map(r => r.slice(0, 10)))})`);
});

test('single-buffer no longer fires need2 (auto-second-pane commission); hint coverage rides autoSecond P3', async () => {
    // AMENDED under the owner-commissioned AUTO-SECOND-PANE feature
    // (delegations/split-auto-second/): with one buffer the need2 guard no
    // longer refuses when a free ring slot exists — it provisions. The
    // MSG_NEED2 hint-text leg keeps its committed coverage in
    // splitview.autoSecond.test.cjs P3 (FILES=1 truly-stuck staging, which
    // is now the ONLY user-producible producer of the hint), so family
    // coverage is preserved, not lost. This block witnesses the transition.
    const machine = await bootFixture({ONE});
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'single buffer provisions and engages (dead-end removed)');
    assert.ok(!machine.text().includes(MSG_NEED2),
              'the need2 hint must NOT fire on the provisioned path (wording constant retained: '
              + 'autoSecond P3 owns the true-stuck producer)');
    assertNoCrash(machine, 'after auto-provisioning');
    machine.alphaLock(true).type('QQ').run(20);
    const rows = sv.rows(machine);
    assert.ok(rows.slice(1, geom.scrrowsMax).some(r => r.includes('QQ')),
              'the editor must still accept typing after auto-provisioning');
});
test('paint stages the mirror geometry words per lens (lens-A half LIVE; lens-B half deferred to the ^N lane)', async () => {
    // The staging contract between split.paint and the three machinery
    // hunks: lens A -> zeroed offsets + budlim = budA (LIVE half below);
    // lens B -> wxyoff = imgoff<<8, dstoff = imgoff*colrow, budlim = budB
    // with imgoff = posa+1 (DEFERRED half — record below). Peek-only
    // assertions on resident words (house rule: states produced through
    // public UI operations only).
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    const {budA} = budgetsFor(geom);
    assert.equal(st.budlim, budA, 'engage ends on lens A: budlim = budA');
    assert.equal(st.wxyoff, 0, 'lens A: cursor-TAT offset zero');
    assert.equal(st.dstoff, 0, 'lens A: dumpdirty dst offset zero');

    // LENS-B STAGING ASSERTS — DEFERRED to the split-gated ^N cycle lane.
    // Supersession lineage: FCTN+N engage -> switch-on-second-press
    // superseded by toggle-close (Jan-1 amendment) -> cycling revived as
    // split-gated ^N contextual binding (Jan-2 owner ruling, fast-follow
    // lane post-green). RESTORE THEN: the post-switch block (active==1,
    // budlim==budB slack-absorbed, wxyoff==imgoff<<8, dstoff==imgoff*colrow;
    // imgoff = posa+1) plus the re-stage-back-to-A trip, against the ^N
    // binding once landed.
    // INTERIM VALUE: the close path's unstage contract is now pinned here —
    // every mirror word back to its classic zero/window state.
    machine.combo('fctn+n').run(30);   // CLOSE (toggle contract)
    const post = sv.readSplitState(machine);
    assert.equal(post.mode, 0, 'closed: mode cleared');
    assert.equal(post.wxyoff, 0, 'close unstages the cursor-TAT offset');
    assert.equal(post.dstoff, 0, 'close unstages the dump-dst offset');
    assert.equal(post.budlim, post.scrrows, 'close restores the plain-window bound');
    assertNoCrash(machine, 'through the staging teardown');
});
