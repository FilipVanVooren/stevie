'use strict';
// Split-view DEFECT-FIX pins (WIP §16.10; fix-splitview-strips lane).
// Two owner-authorized fixes from the hands-on triage of draft #184
// (diagnosis REPORT §§1.3/1.5 and 3.3/3.5), each red-green pinned here.
// This is the family's FIRST attribute-colour assertion class: the committed
// suites asserted SIT TEXT only, structurally blind to both defects
// (diagnosis §6 surprise 1).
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
// FIX D2 — @wyx park/restore around strip rendering (same suite, second
//   class): split.render.strips parks @wyx on entry and restores it on exit
//   (the pane.topline.asm :19/:233 invariant its consumers rely on), so the
//   drawn cursor block sits at the LOGICAL cursor cell after engage /
//   switch×N / navigate-after-switch / event-pass repaints, and @wyx never
//   carries strip residue (the 6080 wxyoff double-count lands the block on
//   the shared bottom chrome row pre-fix — covered explicitly by the
//   switch-cycle leg at 6080).
//
// User-producible states only (house rule); white-box peeks observe, they
// never fabricate. Runs per mode via STEVIE_TEST_MODE like the family.
// Frame discipline: settles stay far below the waitFor ceiling; blink
// sampling is bounded (6 single frames).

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
// ===========================================================================
// FIX D2 class — @wyx park/restore around strip rendering (§3.5 pin sketch)
//
// Mechanism pinned: split.render.strips parks @wyx on entry and restores it
// on exit (pane.topline.asm :19/:233 invariant), so after EVERY activate-family
// op and event-pass repaint @wyx still holds the LOGICAL window-relative
// cursor YX — never strip-segment residue. Two assertion layers per state
// (scrape leads; both numbers ride every failure message):
//   A. USER-VISIBLE SCRAPE (deterministic): the EXPECTED cell must BLINK —
//      its VRAM attribute alternates block/background as the cursor task
//      redraws there (measured half-period ~15 frames; bounded 48-frame
//      poll). Pre-fix measured signatures this replaces: blocks drawn at
//      (12,4)/(15,4)/(30,4) instead of the engage-settle cell; after switch
//      (23,72)/(29,72)/(59,72) — the 6080 case IS the owner's bottom-row
//      signature (residue row ALREADY image-absolute + wxyoff double-count
//      => shared bottom chrome row); in the navigate/type states the residue
//      drew OFF the attribute grid entirely (cursor invisible) and the
//      expected cell simply never blinks. A full-grid frame-diff locator was
//      tried first and REJECTED: concurrent attribute writers (dump passes
//      carrying mirror-image attrs) race the sampling window and miss the
//      cell outright (measured NONE-found flakiness post-fix).
//   B. WHITE-BOX invariant (deterministic, every state): @wyx ==
//      (fb.row<<8)|fb.column. Justification per §9 probes-vs-committed
//      rules: the render happens MID-op and is not user-observable at that
//      instant, but the end state is user-producible (chords) and the family's
//      established practice is peek-only observation of resident words
//      (stage-3b staging pin precedent).
// ===========================================================================

function assertCursorIntegrity(machine, st, tag) {
    const addr = sv.resolveFix();
    // Gather both layers up front so every failure message is self-contained.
    const wyx = machine.peek16(addr.wyx);
    const logical = sv.logicalCursorYX(machine, addr);
    const exp = sv.expectedDrawnCell(machine, st, addr);
    // Derivation sanity: the expected cell must sit inside the screen and
    // OFF the shared bottom chrome row — the 6080 double-count sub-case's
    // landing zone (pre-fix measured (59,72) = botrow).
    assert.ok(exp.row >= 1 && exp.row < geom.botrow && exp.col >= 0 && exp.col < 80,
        `${tag}: expected-cell derivation out of bounds (row ${exp.row}, col ${exp.col}, botrow ${geom.botrow})`);
    // Layer A — the user-visible consequence FIRST (owner-facing signature):
    // the drawn cursor block must BLINK at the logical cell.
    const blink = sv.cellBlinks(machine, exp.row, exp.col);
    assert.ok(blink.values.length >= 2,
        `${tag}: the drawn cursor block must blink at the logical cell ` +
        `(${exp.row},${exp.col}) — the cell held only ${blink.values.join('/')} over ` +
        `${blink.frames} polled frames (wyx=>${wyx.toString(16)} logical=>${logical.toString(16)})`);
    // Layer B — the mechanism invariant (white-box; catches the states where
    // a polluted base draws off-grid or ghosts: no on-screen signal but
    // @wyx still lying — navigate/type legs pre-fix).
    assert.equal(wyx, logical,
        `${tag}: @wyx must hold the logical window-relative cursor YX after ` +
        `strip rendering (park/restore), got >${wyx.toString(16)} vs >${logical.toString(16)}`);
}

test('engage leaves @wyx and the drawn cursor cell on the logical position (residue-free)', async () => {
    const machine = await bootFixture();
    // Mode-0 net (GREEN pre-fix by design — the pane.topline era kept this
    // invariant; it anchors what "pre-render value" means for the chord below).
    const stPre = sv.readSplitState(machine);
    assertCursorIntegrity(machine, stPre, 'pre-engage');

    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');
    assertCursorIntegrity(machine, st, 'engage settle');
    assertNoCrash(machine, 'after engage with the wyx park/restore');
});

test('switch x2: drawn cell tracks the logical cursor across lens flips (6080 bottom-row class explicit)', async () => {
    // The 6080 leg IS the owner's "background cursor on bottom row" signature:
    // pre-fix the switch residue carried the image-absolute strip row AND the
    // wxyoff mirror offset re-added it => the block landed on the shared
    // bottom chrome row (59,72) measured. Post-fix every switch ends with the
    // block on the freshly activated band's logical cell.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);          // engage
    for (let i = 1; i <= 2; i++) {
        machine.combo('fctn+n').run(30);      // switch -> B, then back -> A
        const st = sv.readSplitState(machine);
        assertCursorIntegrity(machine, st, `switch #${i}`);
    }
    assertNoCrash(machine, 'after the switch cycle');
});

test('navigate-after-switch: movement keys keep the drawn cell on the logical cursor', async () => {
    // Relative-move idiom safety: movement keys increment @wyx FROM its
    // current value — pre-fix that base was strip residue, so every move
    // carried the offset (diag: column stuck at 72, blocks deep in the wrong
    // band or off-grid entirely). Post-fix the base is the logical YX.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);          // engage
    machine.combo('fctn+n').run(30);          // switch -> pane B
    machine.press('down').run(6);
    machine.press('down').run(6);
    machine.press('down').run(6);
    let st = sv.readSplitState(machine);
    assertCursorIntegrity(machine, st, 'B: down x3');
    machine.press('up').run(6);
    st = sv.readSplitState(machine);
    assertCursorIntegrity(machine, st, 'B: up x1');
    assertNoCrash(machine, 'after navigate-after-switch');
});

test('typing under split leaves @wyx unpolluted through the event-pass strip repaint', async () => {
    // Event-pass caller coverage: typing frames reach the statlines gate,
    // whose pane.topline hop repaints the strips through split.strip.task
    // -> render.strips. The typing/insert path advances @wyx RELATIVE to its
    // current value, so a polluted base drags the logical cursor with it
    // (pre-fix measured: logical >302 vs @wyx >e4a after B-typing).
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);          // engage (pane A active)
    machine.alphaLock(true).type('QQ').run(20);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'still engaged');
    assertCursorIntegrity(machine, st, 'A: type QQ');
    assertNoCrash(machine, 'after typing under the engaged split');
});
