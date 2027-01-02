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

test("typing under pane-B focus lands in pane B's band and leaves pane A intact", async () => {
    // Flips the stage-3 KNOWN INTERIM ("B-active typing renders at
    // single-view coordinates"): after the switch chord the lens is pane
    // B and typed characters must appear INSIDE pane B's band rows, with
    // pane A's band and both strips untouched.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    machine.combo('fctn+n').run(30);          // switch -> pane B active
    const post = sv.readSplitState(machine);
    assert.equal(post.active, 1, 'pane B owns focus');

    machine.alphaLock(true).type('ZZ').run(20);
    assertNoCrash(machine, 'after B-active typing');
    const rows = sv.rows(machine);
    const bandB = rows.slice(st.posA + 2, geom.botrow);
    assert.ok(bandB.some(r => r.includes('ZZ')),
              `ZZ must land inside pane B's band (${JSON.stringify(bandB.map(r => r.slice(0, 10)))})`);
    const bandA = rows.slice(1, st.posA + 1);
    assert.ok(!bandA.some(r => r.includes('ZZ')),
              "pane A's band must NOT receive pane-B keystrokes");
    assert.ok(bandA.some(r => r.includes(contentOfSlot(st.aSlot))), 'pane A band still shows its buffer');
    assert.ok(rows[0].startsWith(`#${st.aSlot + 1}`), 'strip A intact through B editing');
    assert.ok(rows[st.posA + 1].startsWith(`#${st.bSlot + 1}`), 'strip B intact through B editing');
});

test("multi-line typing stays inside pane B's band (row machinery under the mirror)", async () => {
    // ENTER between lines exercises fb.insert.line + the pack/refresh
    // family against the shifted base: inserted rows must extend pane
    // B's band downward without dragging pane A's mirror rows or the
    // strips. Cursor stays mid-band (top clamp carry-forward excluded).
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    machine.combo('fctn+n').run(30);          // -> pane B

    // Move to a mid-band row first (down x3 from the parked position),
    // then type three ENTER-separated lines there.
    machine.press('down').run(4);
    machine.press('down').run(4);
    machine.press('down').run(4);
    typeLines(machine, ['CCC 01', 'CCC 02', 'CCC 03']).run(30);
    assertNoCrash(machine, 'after multi-line B typing');

    const rows = sv.rows(machine);
    const bandB = rows.slice(st.posA + 2, geom.botrow);
    for (const needle of ['CCC 01', 'CCC 02', 'CCC 03']) {
        assert.ok(bandB.some(r => r.includes(needle)),
                  `${needle} must live inside pane B's band (${JSON.stringify(bandB.map(r => r.slice(0, 10)))})`);
    }
    const bandA = rows.slice(1, st.posA + 1);
    assert.ok(!bandA.some(r => r.includes('CCC')), "inserted lines must not leak into pane A's band");
    assert.ok(bandA.some(r => r.includes(contentOfSlot(st.aSlot))), 'pane A band still shows its buffer');
    assert.ok(rows[0].startsWith(`#${st.aSlot + 1}`), 'strip A intact');
    assert.ok(rows[st.posA + 1].startsWith(`#${st.bSlot + 1}`), 'strip B intact');
});

test('switch round-trip keeps pane-A typing live (liveness regression net)', async () => {
    // Regression net for the stage-3 crash/dead-pipeline class through
    // the new staging: engage -> B -> back to A -> type must land in
    // pane A's band with no crash.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    machine.combo('fctn+n').run(30);          // -> B
    machine.combo('fctn+n').run(30);          // -> A
    const st = sv.readSplitState(machine);
    assert.equal(st.active, 0, 'focus returned to pane A');
    machine.alphaLock(true).type('QQ').run(20);
    assertNoCrash(machine, 'after the round-trip typing');
    const rows = sv.rows(machine);
    const bandA = rows.slice(1, st.posA + 1);
    assert.ok(bandA.some(r => r.includes('QQ')),
              `QQ must land inside pane A's band after the round trip (${JSON.stringify(bandA.map(r => r.slice(0, 10)))})`);
});

test('single-buffer refusal fires the need2 hint path and stays alive', async () => {
    // Refusal-hint coverage (previously untested): the need2 guard's
    // info-pane hint must actually reach the screen. Wording is
    // PROVISIONAL stria — see the header note. Mechanics re-asserted
    // here independently of the stage-3 suite (family redundancy is
    // deliberate: different assertion target — hint TEXT vs state words).
    const machine = await bootFixture({ONE});
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 0, 'engagement refused with a single buffer');
    assert.equal(st.aSlot, sv.SENTINEL_UNBOUND, 'no binding committed on refusal');
    assert.ok(machine.text().includes(MSG_NEED2),
              `the need2 hint must be visible (provisional wording) — screen tail:\n${machine.text().split('\n').slice(-8).join('\n')}`);
    assertNoCrash(machine, 'after the hinted refusal');
    machine.alphaLock(true).type('QQ').run(20);
    const rows = sv.rows(machine);
    assert.ok(rows.slice(1, geom.scrrowsMax).some(r => r.includes('QQ')),
              'the editor must still accept typing after a hinted refusal');
});
test('paint stages the mirror geometry words per lens (white-box, peek-only)', async () => {
    // The staging contract between split.paint and the three machinery
    // hunks: lens A -> zeroed offsets + budlim = budA; lens B ->
    // wxyoff = imgoff<<8, dstoff = imgoff*colrow, budlim = budB with
    // imgoff = posa+1. Peek-only assertions on resident words (house
    // rule: states produced through public UI operations only).
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    const {budA, budB} = budgetsFor(geom);
    assert.equal(st.budlim, budA, 'engage ends on lens A: budlim = budA');
    assert.equal(st.wxyoff, 0, 'lens A: cursor-TAT offset zero');
    assert.equal(st.dstoff, 0, 'lens A: dumpdirty dst offset zero');

    machine.combo('fctn+n').run(30);   // switch -> lens B
    const imgoff = st.posA + 1;
    const post = sv.readSplitState(machine);
    assert.equal(post.active, 1, 'pane B active');
    assert.equal(post.budlim, budB, 'lens B: budlim = budB (slack absorbed)');
    assert.equal(post.wxyoff, (imgoff << 8) & 0xffff, 'lens B: wxyoff = imgoff << 8');
    assert.equal(post.dstoff, imgoff * 80, 'lens B: dstoff = imgoff * colrow');

    machine.combo('fctn+n').run(30);   // back -> lens A re-zeroes
    const back = sv.readSplitState(machine);
    assert.equal(back.budlim, budA, 'round trip re-stages lens A');
    assert.equal(back.wxyoff, 0, 'round trip zeroes wxyoff');
    assert.equal(back.dstoff, 0, 'round trip zeroes dstoff');
    assertNoCrash(machine, 'through the staging round trip');
});
