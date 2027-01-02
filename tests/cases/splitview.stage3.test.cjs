'use strict';
// Split-view S1 stage 3 — the FCTN+N SWITCH behind G1', flap guard,
// honest single-buffer refusal, and the input-pipeline liveness net.
//
// What this stage ships (WIP-split-view.md §16.5):
//   - G1' switch: FCTN+N while engaged toggles tv.split.active and
//     dances the lens onto the newly active pane through the real
//     edb.file.activate path (FCB snapshot round-trip, strips follow).
//   - Trigger home: top of edkey.key.repeat (bank 8) with TWO measured
//     necessities baked in: (1) an r11 FRAME-WRAP around the hop — an
//     unframed rom.farjump from key-handling context corrupts the key
//     pipeline silently (emit stuck >ffff, repeat engine dead, no
//     recovery; measured for both candidate homes); (2) a kb.repeat.key
//     dedup test — the intercept runs once per FRAME while held, which
//     would flap the toggle; the engine's own first-decoded-key memory
//     admits exactly one frame per physical press.
//   - G0 focus gate moved into the engine (bank-1 bytes were the
//     original constraint; the dispatcher home itself measured toxic).
//   - G4 occupancy walk rewritten NATIVE: map the FCB table page
//     (sams.gc _gc.ton/_gc.toff idiom) and apply edb.file.bufrow's own
//     eligibility test (raw state == >ffff = in use). Measured why: the
//     cross-bank slotsDirty hop from engage's nested-farjump context
//     returns CORRUPTED results (value 1 for a slot the ^K list shows
//     as FREE), binding phantom slots that crash the dance on first
//     edit — deterministically reproducible on single-file fixtures.
//   - G5 ruler wart fixed: the budget-refusal path restores the ruler
//     flag as found (parm7 carrier).
//
// RESOLVED (stage 3b): the KNOWN INTERIM noted here at stage 3 ("B-active
// typing renders at single-view coordinates until the mirror-image band
// pipeline lands") is closed by the 3b mirror pipeline; B-active coordinate
// correctness carries its own pins in splitview.stage3b.test.cjs. This file
// keeps the switch/flap/liveness/net coverage below unchanged.
//
// User-producible states only (house rule); white-box peeks assert, they
// never fabricate. Runs per mode via STEVIE_TEST_MODE like the family.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const sv = require('./splitview.lib.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const geom = sv.GEOM[mode];
assert.ok(geom, `splitview.lib GEOM has no entry for mode ${mode}`);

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

test('CLOSE arrival pin: one chord from clean engaged state reaches the toggle-close path', async () => {
    // P5 carried-forward obligation (f) PRESERVED: positive behavioural
    // arrival evidence that an engaged-state FCTN+N press reaches the
    // engine — now against the RATIFIED toggle-close contract (owner
    // ruling Jan 1: FCTN+N = OPEN/CLOSE; switch-on-second-press superseded;
    // cycling revived as a split-gated ^N contextual binding (Jan-2 owner
    // ruling; fast-follow lane post-green) — arrival-pin duty for
    // focus-flips transfers to that lane).
    // Behavioural by necessity — keycode1 peeks read 0 post-release in
    // the emulator; hardware smoke remains recommended at acceptance.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const pre = sv.readSplitState(machine);
    assert.equal(pre.mode, 1, 'engaged baseline for the pin');
    assert.equal(pre.active, 0, 'pane A owns focus after engage');

    machine.combo('fctn+n').run(30);
    const post = sv.readSplitState(machine);
    assert.equal(post.mode, 0,
        'ARRIVAL PIN: the chord reached split.detach.user (mode cleared)');
    assertNoCrash(machine, 'after the close chord');
});

test('close tears the identity language down: (here) leaves every strip', async () => {
    // Strip-identity coverage PRESERVED in its currently-producible half:
    // engage marks pane A ('(here)' row 0); the ratified toggle-close
    // (owner ruling Jan 1 — switch-on-second-press superseded) must tear
    // the whole identity language down: no '(here)' anywhere, strip-B row
    // loses its split tag, classic chrome owns the screen. Cycling revives
    // as a split-gated ^N contextual binding (Jan-2 owner ruling;
    // fast-follow lane post-green) — when that lane lands, restore the
    // lens-follow / '(here)-moves-between-strips' legs THERE (the dormant
    // switch machinery stays DORMANT-BUT-WIRED as its routing target).
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    let rows = sv.rows(machine);
    assert.ok(rows[0].includes('(here)'), 'pane A strip marked while engaged');

    machine.combo('fctn+n').run(30);      // -> CLOSE (toggle contract)
    rows = sv.rows(machine);
    assert.ok(!rows.some(r => r.includes('(here)')),
        'no strip keeps (here) after close');
    assert.ok(!/^\s*#\d+\s/.test(rows[st.posA + 1]),
        `strip-B row torn down (no split tag at posa+1), got ${JSON.stringify((rows[st.posA + 1] || '').slice(0, 40))}`);
    assertNoCrash(machine, 'through the close chord');
});

test('a held chord fires the toggle exactly once (flap guard)', async () => {
    // Flap-guard PROTECTION PRESERVED under the ratified toggle contract
    // (owner ruling Jan 1; the Jan-2 split-gated ^N contextual binding —
    // fast-follow lane post-green — may extend hold-parity coverage to
    // focus-flips when it lands).
    // Exactly-once evidence, strengthened shape: a double-fire within one
    // hold would visibly RE-ENGAGE (mode back to 1), so mode-after-hold is
    // a direct single-transition proof; the second cycle pins parity.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const base = sv.readSplitState(machine);
    assert.equal(base.mode, 1, 'engaged baseline');

    machine.combo('fctn+n', {hold: 40, gap: 4});   // 40-frame hold
    const held = sv.readSplitState(machine);
    assert.equal(held.mode, 0,
        'the hold fired CLOSE exactly once (a double-fire would re-engage)');
    assert.equal(held.active, base.active, 'focus owner untouched by close');

    // Parity across cycles: fresh press re-engages; another hold closes once.
    machine.combo('fctn+n').run(30);
    assert.equal(sv.readSplitState(machine).mode, 1, 'fresh press re-engages (parity)');
    machine.combo('fctn+n', {hold: 40, gap: 4});
    const held2 = sv.readSplitState(machine);
    assert.equal(held2.mode, 0, 'second hold closes exactly once (parity holds)');
    assertNoCrash(machine, 'through held chords');
});

test('typing after engage lands in pane A (input-pipeline liveness)', async () => {
    // Regression net for the measured stage-3 bug class: cross-bank hops
    // from key-handling context once killed the pipeline silently AND
    // bound phantom slots that crashed on first edit. Both failure modes
    // surface here as "text did not land" or a crash dump.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);

    machine.alphaLock(true).type('QQ').run(20);
    assertNoCrash(machine, 'after post-engage typing');
    const rows = sv.rows(machine);
    const band = rows.slice(1, st.posA + 1);
    assert.ok(band.some(r => r.includes('QQ')),
              `QQ must land inside pane A's visible band (${JSON.stringify(band.map(r => r.slice(0, 10)))})`);
});

test('single-buffer disk provisions instead of refusing (auto-second-pane commission)', async () => {
    // AMENDED under the owner-commissioned AUTO-SECOND-PANE feature
    // (delegations/split-auto-second/): the G4 single-buffer dead-end this
    // pin encoded is exactly what the commission REMOVES. One buffer + any
    // free ring slot now provisions and engages; the refusal surface survives
    // STRUCTURALLY for the truly-stuck class — pinned in splitview.autoSecond
    // P3 (FILES=1 honest refusal, incl. the hint-text leg this file used to
    // carry behaviorally). This block is the coexistence witness.
    const machine = await bootFixture({ONE});
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'single buffer now provisions the next free slot and engages');
    assert.notEqual(st.aSlot, sv.SENTINEL_UNBOUND, 'a binding is committed by provisioning');
    assertNoCrash(machine, 'after the provisioning chord');

    machine.alphaLock(true).type('QQ').run(20);
    assertNoCrash(machine, 'after typing post-provisioning');
    const rows = sv.rows(machine);
    assert.ok(rows.slice(1, geom.scrrowsMax).some(r => r.includes('QQ')),
              'the editor must still accept typing after auto-provisioning');
});