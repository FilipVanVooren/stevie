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

test('SWITCH arrival pin: one chord from clean engaged state flips tv.split.active', async () => {
    // P5 carried-forward obligation (f): engage-intercept arrival was
    // evidenced in stage 2; this is the SWITCH-behind-G1 arrival pin.
    // Behavioural by necessity — keycode1 peeks read 0 post-release in
    // the emulator; hardware smoke remains recommended at acceptance.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const pre = sv.readSplitState(machine);
    assert.equal(pre.mode, 1, 'engaged baseline for the pin');
    assert.equal(pre.active, 0, 'pane A owns focus after engage');

    machine.combo('fctn+n').run(30);
    const post = sv.readSplitState(machine);
    assert.equal(post.mode, 1, 'the chord must NOT re-engage or detach');
    assert.equal(post.active, 1, 'ARRIVAL PIN: tv.split.active flipped 0 -> 1');
    assertNoCrash(machine, 'after the switch chord');
});

test('switch follows the lens and moves (here) between strips', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    const lensAddr = symbolAddress('edb.slot.num');
    const lensOf = (slot) => machine.peek16(lensAddr) === slot + 1;

    assert.ok(lensOf(st.aSlot), 'engaged: lens rests on pane A');
    let rows = sv.rows(machine);
    assert.ok(rows[0].includes('(here)'), 'pane A strip marked before the switch');

    machine.combo('fctn+n').run(30);      // -> pane B
    assert.ok(lensOf(st.bSlot), 'switched: lens followed to pane B');
    rows = sv.rows(machine);
    assert.ok(!rows[0].includes('(here)'), 'pane A strip lost (here)');
    assert.ok(rows[st.posA + 1].includes('(here)'), 'pane B strip carries (here) now');

    machine.combo('fctn+n').run(30);      // -> back to pane A
    assert.ok(lensOf(st.aSlot), 'switched back: lens returned to pane A');
    rows = sv.rows(machine);
    assert.ok(rows[0].includes('(here)'), 'pane A strip carries (here) again');
    assertNoCrash(machine, 'through the full switch cycle');
});

test('a held chord toggles exactly once (flap guard)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const base = sv.readSplitState(machine);

    machine.combo('fctn+n', {hold: 40, gap: 4});   // 40-frame hold
    const held = sv.readSplitState(machine);
    assert.equal(held.mode, 1, 'still engaged through the hold');
    assert.notEqual(held.active, base.active, 'the hold toggled at least once');
    // Exactly-once proof: a second identical hold must land back on the
    // original owner (even-flap bugs would leave parity wrong or crash).
    machine.combo('fctn+n', {hold: 40, gap: 4});
    const held2 = sv.readSplitState(machine);
    assert.equal(held2.active, base.active, 'two holds = two toggles = original owner');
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

test('single-buffer disk refuses engagement honestly and stays alive', async () => {
    // Native-scan walk consequence: with only ONE genuinely open buffer
    // the need2 guard refuses (no phantom bindings, no crash) and the
    // editor keeps working afterwards. Hint wording is provisional
    // module-local stria (owner review point) — not asserted here.
    const machine = await bootFixture({ONE});
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 0, 'engagement must refuse with a single buffer');
    assert.equal(st.aSlot, sv.SENTINEL_UNBOUND, 'no binding may be committed on refusal');
    assert.equal(st.bSlot, sv.SENTINEL_UNBOUND, 'no binding may be committed on refusal');
    assertNoCrash(machine, 'after the refused chord');

    machine.alphaLock(true).type('QQ').run(20);
    assertNoCrash(machine, 'after typing post-refusal');
    const rows = sv.rows(machine);
    assert.ok(rows.slice(1, geom.scrrowsMax).some(r => r.includes('QQ')),
              'the editor must still accept typing after a refusal');
});