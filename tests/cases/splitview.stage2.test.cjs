'use strict';
// Split-view S1 stage 2 — FCTN+N engage: state binding, dual identity
// strips (D7), the honest blank band, lens preservation, idempotence.
//
// What this stage ships (WIP-split-view.md §10/S1 plan):
//   - edk.key.repeat intercept: FCTN+N with editor focus farjumps to
//     split.engage (bank 9, registry slot 18). CHORD ARRIVAL (P5) is
//     pinned BEHAVIOURALLY — the emulator's keycode1 peeks read 0
//     post-release, so the mode-word flip below is the arrival
//     evidence; a hardware smoke remains recommended at acceptance.
//   - engage guards G1-G6 (idempotence / pane-up / special-file /
//     occupancy walk / ruler-off D4 / budget P1), bind commit into
//     tv.split.*, and the two-step activate dance that round-trips
//     the lens back to pane A through the real FCB snapshot path
//     (no duplicated swap logic, no stale pointers — R2 GO verdict).
//   - edb.file.activate mode gate (bank 8) -> split.paint (slot 19):
//     bound activates repaint strips + cursor; foreign activates fall
//     back to the standard fb.restore full repaint (interim until the
//     stage-3 routing layer).
//   - Dual strips: '#N' tag + buffer name + '(here)' on the active
//     pane (column map documented on split.render.strips). Pane B's
//     TEXT BAND IS BLANKED, not rendered: the both-halves content
//     repaint pipeline is WIP §7's "full redraw of both halves" and
//     lands at stage 3 (measured: copy.pane's fb-image premise was
//     false — fb.top.ptr is the single work row). Refusal paths
//     (G2-G6 hints) and the FCTN+N switch are stage-3/4 scope; this
//     suite pins the happy path across all three modes.
//
// User-producible states only (house rule); white-box peeks assert,
// they never fabricate. Runs per mode via STEVIE_TEST_MODE like the
// rest of the family.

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

// Nominal half per D5/§9: the pool minus the two strips, floored —
// pane A takes the floor side, pane B absorbs any slack row.
const NOMINAL_POS_A = Math.floor((geom.poolBase - sv.SPLIT_STRIPS) / 2);

const ONE = Array.from({length: 30}, (_, i) => `AAA ${String(i + 1).padStart(2, '0')}`);
const TWO = Array.from({length: 30}, (_, i) => `BBB ${String(i + 1).padStart(2, '0')}`);

async function bootFixture() {
    const machine = await bootStevie({mode, disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({ONE: ONE.map(l => l.padEnd(41, '.')),
                                      TWO: TWO.map(l => l.padEnd(41, '.'))})}});
    machine.openFile('DSK1.ONE');
    machine.run(30);
    machine.openFile('DSK1.TWO');
    machine.run(30);
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

test('FCTN+N engages the split: bindings, strips, honest band, lens preserved', async () => {
    const machine = await bootFixture();
    const addr = sv.resolveGuarded();

    // Pre-state: nothing bound (stage-1 contract, re-pinned here).
    const pre = sv.readSplitState(machine, addr);
    assert.equal(pre.mode, 0, 'split must be off before the chord');
    assert.equal(pre.aSlot, sv.SENTINEL_UNBOUND);
    assert.equal(pre.bSlot, sv.SENTINEL_UNBOUND);

    const lensBefore = machine.peek16(symbolAddress('edb.slot.num'));

    machine.combo('fctn+n').run(30);      // P5 arrival pin: behavioural
    assertNoCrash(machine, 'after the engage chord');

    const st = sv.readSplitState(machine, addr);
    assert.equal(st.mode, 1, 'tv.split.mode must read split.mode.stack (1) after engage');
    assert.equal(st.active, 0, 'pane A owns focus at engage (§9)');
    assert.notEqual(st.aSlot, sv.SENTINEL_UNBOUND, 'pane A must bind to the current lens');
    assert.equal(st.aSlot, lensBefore - 1, 'pane A binds to edb.slot.num-1');
    assert.notEqual(st.bSlot, sv.SENTINEL_UNBOUND, 'pane B must bind to another occupied slot');
    assert.notEqual(st.bSlot, st.aSlot, 'panes must be distinct buffers');
    assert.equal(st.posA, NOMINAL_POS_A,
                 `posa must hold the nominal half (${NOMINAL_POS_A}) for mode ${mode}`);
    assert.equal(st.rulerVisible, 0, 'D4: engage hides the ruler (flag cleared)');

    // Lens round-trip: the dance ends with the ORIGINAL buffer resident.
    assert.equal(machine.peek16(symbolAddress('edb.slot.num')), lensBefore,
                 'the activate dance must return the lens to pane A');

    // Dual strips (D7): tag + name per pane; '(here)' on the active one.
    const rows = sv.rows(machine);
    const stripA = rows[0];
    const stripB = rows[st.posA + 1];
    assert.ok(stripA.startsWith(`#${st.aSlot + 1}`),
              `pane A strip leads with its slot tag #${st.aSlot + 1} (got ${JSON.stringify(stripA.slice(0, 8))})`);
    assert.ok(stripB.startsWith(`#${st.bSlot + 1}`),
              `pane B strip leads with its slot tag #${st.bSlot + 1} (got ${JSON.stringify(stripB.slice(0, 8))})`);
    assert.ok(stripA.includes('DSK1.TWO'), 'pane A strip carries the resident buffer name');
    assert.ok(stripB.includes('DSK1.ONE'), 'pane B strip carries the bound buffer name');
    assert.ok(stripA.includes('(here)'), 'the active pane strip marks (here) at column 70');
    assert.ok(!stripB.includes('(here)'), 'the inactive pane strip carries no (here) (v1)');

    // Honest band: pane B's text region shows blanks — never stale
    // single-view rows disguised as content (stage-3 renders it).
    const band = rows.slice(st.posA + 2, geom.botrow);
    for (const [i, row] of band.entries()) {
        assert.equal(row.trim(), '',
                     `pane B band row ${st.posA + 2 + i} must be blank in stage 2 (got ${JSON.stringify(row.slice(0, 24))})`);
    }
});

test('the engage chord is idempotent while the split is up', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const first = sv.readSplitState(machine);
    const screenFirst = machine.text();

    machine.combo('fctn+n').run(20);      // G1: silent no-op, key types nothing
    assertNoCrash(machine, 'after the second engage chord');
    const second = sv.readSplitState(machine);
    assert.deepEqual(second, first, 'state words must be untouched by a repeat engage');
    assert.equal(machine.text(), screenFirst, 'and the screen must not repaint behind our back');
});

test('post-engage editing keeps the layout honest (band stays blank, strips stand)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);

    machine.alphaLock(true).type('XYZ').run(20);   // edit inside pane A's view
    assertNoCrash(machine, 'after typing post-engage');

    const rows = sv.rows(machine);
    assert.ok(rows[0].startsWith(`#${st.aSlot + 1}`), 'pane A strip survives editing');
    const band = rows.slice(st.posA + 2, geom.botrow);
    for (const row of band) {
        assert.equal(row.trim(), '', 'pane B band must not resurrect stale rows after edits');
    }
    const stAfter = sv.readSplitState(machine);
    assert.equal(stAfter.mode, 1, 'still engaged');
    assert.equal(stAfter.posA, st.posA, 'budget anchor unchanged by editing');
});