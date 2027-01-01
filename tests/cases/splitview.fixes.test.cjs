'use strict';
// Split-view DEFECT-FIX pins (WIP §16.10; fix-splitview-strips lane).
// This commit lands FIX D1 from the hands-on triage of draft #184
// (diagnosis REPORT §§1.3/1.5); FIX D2 (§§3.3/3.5) joins the same suite
// in the follow-up commit. This is the family's FIRST attribute-colour
// assertion class: the committed suites asserted SIT TEXT only,
// structurally blind to both defects (diagnosis §6 surprise 1).
//
// FIX D1 — strip colour tenant: split.strip.one read the DEAD WORD
//   tv.topcolor (no writer anywhere in the tree; measured >0) instead of the
//   LIVE top-line tenant tv.color & >00ff (the mode-0 pane.colorscheme.topline
//   idiom; measured >1e on fixtures) -> VRAM attribute rows filled >00 ->
//   black-on-black strips ("the header line disappears"). Fix is reader-side
//   only; expectations below are COMPUTED from the resident tv.color word
//   (read + derive, no hardcoded constant — §1.5 pin sketch).
//   Semantics pinned: BOTH strips themed; the ACTIVE strip carries the D7
//   inverted-video pair (F18A nibble swap), the inactive strip the plain
//   byte; holds at engage, after switch, and after a dialog round-trip.
//
// User-producible states only (house rule); white-box peeks observe, they
// never fabricate. Runs per mode via STEVIE_TEST_MODE like the family.
// Frame discipline: settles stay far below the waitFor ceiling.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const sv = require('./splitview.lib.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const geom = sv.GEOM[mode];
assert.ok(geom, `splitview.lib GEOM has no entry for mode ${mode}`);

const ONE = Array.from({length: 30}, (_, i) => `AAA ${String(i + 1).padStart(2, '0')}`);
const TWO = Array.from({length: 30}, (_, i) => `BBB ${String(i + 1).padStart(2, '0')}`);

async function bootFixture() {
    const flat = {ONE: ONE.map(l => l.padEnd(41, '.')), TWO: TWO.map(l => l.padEnd(41, '.'))};
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    machine.openFile('DSK1.ONE'); machine.run(30);
    machine.openFile('DSK1.TWO'); machine.run(30);
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

// ===========================================================================
// FIX D1 class — strip TAT rows carry the live theme colour (§1.5 pin sketch)
// ===========================================================================

test('engage paints both strip TAT rows with the live theme colour (active strip inverted)', async () => {
    // Vacuity guard first: the live tenant must be non-zero, otherwise the
    // equality assertions could pass vacuously on a >00 world — the exact
    // pre-fix defect state measured >00 x80 on BOTH strip rows (black on
    // black; diagnosis §1.2 raw-attribute forensics).
    const machine = await bootFixture();
    const theme = sv.themeAttr(machine);
    assert.ok(theme !== 0,
        'live top-line tenant dead: tv.color & >00ff == 0 would reproduce the black-on-black strips');

    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');
    assert.equal(st.active, 0, 'binding reality: focus-owner pane A at engage');

    const expActive = sv.invertAttr(theme);
    const rowA = sv.attrRow(machine, 0);
    const rowB = sv.attrRow(machine, st.posA + 1);
    assert.equal(rowA.filter(b => b === expActive).length, 80,
        `strip A (ACTIVE) must carry the inverted theme byte >${expActive.toString(16)} across all 80 cells — got ${sv.attrHist(rowA)}`);
    assert.equal(rowB.filter(b => b === theme).length, 80,
        `strip B (inactive) must carry the plain theme byte >${theme.toString(16)} across all 80 cells — got ${sv.attrHist(rowB)}`);
    assertNoCrash(machine, 'after engage with themed strips');
});

test('switch moves the inverted-video indicator to the newly active strip (D7 language)', async () => {
    // The inversion is the PRIMARY active-pane indicator (§16.2 column map):
    // after FCTN+N the OTHER strip must be themed plain and the now-active
    // one inverted — both derived from the same live tenant word.
    const machine = await bootFixture();
    const theme = sv.themeAttr(machine);
    machine.combo('fctn+n').run(30);          // engage
    machine.combo('fctn+n').run(30);          // switch -> pane B
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'still engaged');
    assert.equal(st.active, 1, 'pane B owns focus after the switch');

    const expActive = sv.invertAttr(theme);
    const rowA = sv.attrRow(machine, 0);
    const rowB = sv.attrRow(machine, st.posA + 1);
    assert.equal(rowA.filter(b => b === theme).length, 80,
        `strip A (now INACTIVE) must carry the plain theme byte >${theme.toString(16)} — got ${sv.attrHist(rowA)}`);
    assert.equal(rowB.filter(b => b === expActive).length, 80,
        `strip B (now ACTIVE) must carry the inverted theme byte >${expActive.toString(16)} — got ${sv.attrHist(rowB)}`);
    assertNoCrash(machine, 'after the switch with re-inverted strips');
});

test('strip attrs survive a ^K dialog round-trip (event-pass repaint keeps the tenant)', async () => {
    // §1.5 pin sketch closes with "repeat post-switch and post-dialog-cancel":
    // a dialog open/cancel cycle repaints through the event passes; the strip
    // rows must come out themed, not zeroed or stale.
    const machine = await bootFixture();
    const theme = sv.themeAttr(machine);
    machine.combo('fctn+n').run(30);          // engage (pane A active)
    machine.combo('ctrl+k').run(60);          // buffer-list dialog up
    machine.press('esc').run(40);             // cancel back into the editor
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'dialog round-trip leaves the split engaged');

    const expActive = sv.invertAttr(theme);
    const rowA = sv.attrRow(machine, 0);
    const rowB = sv.attrRow(machine, st.posA + 1);
    assert.equal(rowA.filter(b => b === expActive).length, 80,
        `strip A after dialog cancel must carry >${expActive.toString(16)} — got ${sv.attrHist(rowA)}`);
    assert.equal(rowB.filter(b => b === theme).length, 80,
        `strip B after dialog cancel must carry >${theme.toString(16)} — got ${sv.attrHist(rowB)}`);
    assertNoCrash(machine, 'after the dialog round-trip');
});
