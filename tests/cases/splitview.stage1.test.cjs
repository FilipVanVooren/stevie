'use strict';
// Split-view S1 stage 1 — state allocation, geometry locks, P1 regression nets.
//
// What this stage ships (WIP-split-view.md §10/S1 stage plan):
//   - tv.split.mode/active/aSlot/bSlot/posA allocated in the audited unused
//     tail of tv.struct (>a2e8..>, five WORD fields — SAMS page #04 drops
//     MOVB, so word-stored at even offsets), tv.free advanced to +242.
//   - split.calc.budget hosted in bank 9 (the ram.resident chain CRASHED THE
//     BOOT with any addition — measured twice; see stevie_b9.asm banner).
//     Nothing calls it yet: registry wiring rides with the first external
//     caller (stage 2), so its functional validation lands there too.
//   - tv.reset seeds the words on every reset path (power-on-garbage
//     rationale, same as the rowdirty block).
//   - mode=0 behavioral byte-compat: proven by golden-output identity vs the
//     pre-change capture (scratch/splitview-s1/) plus the suites staying
//     green; no consumer reads the words yet, so no behavior can differ.
//
// User-producible states only (house rule); white-box peeks assert, they
// never fabricate.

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

const FIXTURE = Array.from({length: 60}, (_, i) => `LINE ${String(i + 1).padStart(2, '0')}`);

function bootFixture() {
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskFiles({FIX: FIXTURE.map(l => l.padEnd(41, '.'))})}});
    machine.run(20);
    return machine;
}

test('the split state words exist at the audited addresses and boot clean', () => {
    // resolveGuarded throws loudly if equ.asm and build/list disagree.
    const addr = sv.resolveGuarded();
    const machine = bootFixture();
    const st = sv.readSplitState(machine, addr);
    assert.equal(st.mode, 0, 'tv.split.mode must read 0 (off) after boot — byte-compatible default');
    assert.equal(st.active, 0, 'tv.split.active must read 0 (pane A) after boot');
    assert.equal(st.aSlot, sv.SENTINEL_UNBOUND, 'tv.split.aslot must read the unbound sentinel');
    assert.equal(st.bSlot, sv.SENTINEL_UNBOUND, 'tv.split.bslot must read the unbound sentinel');
    assert.equal(st.posA, 0, 'tv.split.posa stays 0 until an engagement writes it (§9)');
});

test('the physical row geometry the budgets derive from is locked', () => {
    // P1 constant lock: split.calc.budget derives pools from fb.scrrows.max;
    // these are the S0-measured values (WIP §15.2). A mode-geometry change
    // must trip here, not silently skew every budget downstream.
    const machine = bootFixture();
    const st = sv.readSplitState(machine);
    assert.equal(st.scrrowsMax, geom.scrrowsMax,
                 `fb.scrrows.max must be ${geom.scrrowsMax} in mode ${mode}`);
    const rowCount = machine.text().split('\n').length;
    assert.ok(rowCount >= geom.rows - 2,
          `screen exposes ~${geom.rows} rows in mode ${mode} (got ${rowCount})`);
    assert.equal(st.errorRows, 3, 'tv.error.rows must read 3 (the measured pane height)');
});

test('P1 net: the error/info-pane scrrows shrink is LAZY — pins the quirk the calculator designs around', () => {
    // The S0 discovery (WIP §15.2): pane.errline.show computes scrrows BEFORE
    // raising tv.error.visible, so fb.scrrows lags reality while a pane is up.
    // split.calc.budget therefore DERIVES from scrrows.max and never reads
    // fb.scrrows. If someone fixes the show-path ordering, this pin fails on
    // purpose — update it together with a re-verification of the derivation.
    const machine = bootFixture();
    machine.openFile('DSK1.FIX');
    machine.run(20);
    machine.alphaLock(true).type('X').run(10);          // dirty it
    machine.combo('fctn+m').run(150);                   // save-all -> info pane
    const shown = sv.readSplitState(machine);
    assert.notEqual(shown.errorVisible, 0, 'the info pane must be visible after save-all');
    assert.equal(shown.scrrows, shown.scrrowsMax,
                 'PIN (current behavior): fb.scrrows has NOT shrunk yet while the pane displays');
    machine.alphaLock(true).type('Y').run(30);          // an editing action recomputes
    const afterEdit = sv.readSplitState(machine);
    assert.equal(afterEdit.scrrows, afterEdit.scrrowsMax - afterEdit.errorRows,
                 'after the recompute the shrink lands: scrrows = max - error.rows');
});

test('mode=0 smoke: ordinary editing still behaves (byte-compat contract)', () => {
    // Stage 1 adds unreachable code + inert state; the editor must behave
    // exactly as before. Light local smoke — the full suites carry the depth.
    const machine = bootFixture();
    machine.openFile('DSK1.FIX');
    machine.run(20);
    const before = machine.text();
    machine.alphaLock(true).type('Z').run(20);
    machine.combo('fctn+x').run(10);                    // cursor down
    machine.combo('ctrl+e').run(20);                    // page up
    const after = machine.text();
    assert.notEqual(after, before, 'editing/movement must still paint');
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 0, 'and nothing may have armed the split behind our back');
});