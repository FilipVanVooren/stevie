'use strict';
// Split-view S1 stage 4c (§7 coexistence proper) — error/info-pane transition
// pins + the D5 shrink-eats-B-first clamp policy accounting.
//
// What this suite pins (WIP-split-view.md §16.9.2):
//   C1  The pane-RISE transition under an engaged split stays honest and
//       stable: save-all (FCTN+M) raises the info pane without collapsing,
//       crashing or re-staging — the staged geometry stays FROZEN until the
//       next bound activate (the measured lazy model; the rise itself
//       bypasses paint/switch by construction — see the audit in §16.9.2).
//   C2  POOL-SHRINK ACCOUNTING (the D5 policy pin): with the pane still up,
//       a dialog-free bound activate (the ^1/^2 buffer-access chords ->
//       edk.act.buf.jump -> edb.file.activate; NO dialog clears the pane)
//       re-stages through split.calc.budget, and the ratified policy fires:
//       shrink eats pane B FIRST — pane A stays anchored at the committed
//       posA, pane B absorbs the deduction down to the floor side. Expected
//       per mode (T' = scrrows.max + 1 - error.rows(3) - strips(2)):
//         2480: A=10 (anchored) B=8   | 3080: A=13 B=11 | 6080: A=28 B=26.
//       PRE-policy the same re-stage re-derived half-split halves of T'
//       (9/9 at 2480) AND left posa/budlim inconsistent (strip positions
//       derive from posa=10 while band A rendered 9 rows) — both classes
//       are red-proven here before the policy lands.
//   C3  RECOVERY net: the dialog route dismisses the pane (f9), and the
//       next re-stage restores the nominal budgets exactly (green pre- and
//       post-policy by design — the deduction term exits cleanly).
//
// Disclosed artifacts pinned ON PURPOSE as current-behavior (stage-1 P1-net
// precedent — they fail on purpose if the morning changes the semantics):
//   - tv.split.active does NOT follow a buf.jump lens move (focus ownership
//     and resident lens diverge; the '(here)' strip keeps claiming the old
//     pane). The rebind-active-pane seam is stage-4a/PKG-4 analysis territory;
//     this pin records the divergence so a fix surfaces as a legible mismatch.
//   - errVis reads >ffff right after show and normalizes to 1 after the next
//     recompute (§7/S0): asserted NONZERO, never ==1.
//
// User-producible states only; peeks observe, never fabricate. Frame
// discipline: the fctn+m settle mirrors the errpane/stage1 suite idiom
// (run(150)); no waitFor exceeds the ~600-frame ceiling.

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
    const flat = {};
    for (const [name, lines] of Object.entries({ONE, TWO})) flat[name] = lines.map(l => l.padEnd(41, '.'));
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    machine.openFile('DSK1.ONE'); machine.run(30);
    machine.openFile('DSK1.TWO'); machine.run(30);
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

// Binding reality (measured): pane A = the CURRENT slot (last opened = TWO),
// pane B = the first other occupied slot (ONE). Derive from state words.
function contentOfSlot(slot) {
    assert.ok(slot === 0 || slot === 1, `fixture occupies slots 0..1 (got ${slot})`);
    return slot === 0 ? 'AAA' : 'BBB';
}

// Ratified layout math: pool = scrrows.max + 1 - strips; nominal halves (B
// absorbs slack); D5 shrunk pool = base pool - tv.error.rows (3, measured in
// every mode by the stage-1 geometry pin).
function budgetsFor(g, errRows = 0) {
    const pool = g.scrrowsMax + 1 - sv.SPLIT_STRIPS - errRows;
    const budA = Math.floor(pool / 2);
    return {pool, budA, budB: pool - budA};
}
// D5 anchored policy: A stays at the committed posa (nominal engage-time
// half), B absorbs the whole deduction; upper clamp A <= pool-floor keeps
// both floors once the deduction is heavy enough to force it.
function d5For(g, nominalA) {
    const {pool} = budgetsFor(g, 3);
    const a = Math.min(nominalA, pool - sv.SPLIT_FLOOR);
    return {budA: a, budB: pool - a};
}

test('C1 the info-pane rise under an engaged split stays honest and stable (transition-audit pin)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');
    const {budA} = budgetsFor(geom);
    assert.equal(st.posA, budA, 'nominalposa committed at engage');
    assert.equal(st.budlim, budA, 'lens A staged: budlim = budA');

    // Dirty the resident buffer, then save-all -> the info pane rises.
    machine.alphaLock(true).type('X').run(15);
    machine.combo('fctn+m').run(150);

    const shown = sv.readSplitState(machine);
    assert.equal(shown.mode, 1, 'the split SURVIVES the pane rise (no collapse, no crash)');
    assert.notEqual(shown.errorVisible, 0, 'the info pane must be visible (>ffff or 1 — §7 nonzero rule)');
    // TRANSITION AUDIT (measured, §16.9.2): the rise bypasses paint/switch —
    // G1' silently skips FCTN+N while the pane is up, and the save-all walk
    // leaves the staged geometry untouched. Freeze pins record the lazy model.
    assert.equal(shown.posA, st.posA, 'posA frozen across the rise (re-stage anchor stable)');
    assert.equal(shown.budlim, st.budlim, 'staged geometry frozen until the next bound activate');
    assertNoCrash(machine, 'after the pane rise under an engaged split');

    // MEASURED transient window (refines §16.8's same-frame self-heal claim):
    // while save-all's one-shot "Save done" overlay owns the screen, the
    // pane.topline gate (mode!=0 AND cmdb.visible==0, pane.topline.asm:32-39)
    // withholds strip ownership — row 0 wears the message (the identity row
    // doubles as the message row in mode=0 too; pre-existing class) and any
    // full-dump smear over the strip-B image row persists UNTIL THE NEXT
    // EDITOR EVENT retires the overlay. Probes: probe-row0.cjs / inline node
    // runs logged in scratch/splitview-s1/. The steady state below is what
    // the user actually keeps; the heal is pinned as a regression net.
    machine.alphaLock(true).type('Y').run(40);
    const rows = sv.rows(machine);
    assert.ok(rows[0].startsWith(`#${st.aSlot + 1}`), 'strip A identity restored by the next event');
    assert.ok(rows[st.posA + 1].startsWith(`#${st.bSlot + 1}`), 'strip B restored by the next event (smear healed)');
    assert.ok(rows.slice(1, st.posA + 1).some(r => r.includes(contentOfSlot(st.aSlot))),
              'pane A band content intact through the pane-rise cycle');
    assertNoCrash(machine, 'after the heal event under the pane');
});

test('C2 pool-shrink accounting: the next bound re-stage with the pane up eats pane B first (D5)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    const nominal = budgetsFor(geom);
    machine.alphaLock(true).type('X').run(15);
    machine.combo('fctn+m').run(150);
    const up = sv.readSplitState(machine);
    assert.notEqual(up.errorVisible, 0, 'precondition: pane up');

    const d5 = d5For(geom, nominal.budA);
    const imgoff = st.posA + 1;

    // ctrl+1 = buffer #1 = slot 0 = pane B's slot (binding reality above):
    // a dialog-FREE bound activate — the only live re-stage trigger while
    // the pane owns the screen (G1' blocks the switch chord).
    machine.combo('ctrl+1').run(60);
    const lensB = sv.readSplitState(machine);
    assert.equal(lensB.mode, 1, 'still engaged through the re-stage');
    assert.equal(lensB.posA, nominal.budA,
        'D5 ANCHOR: pane A stays at the committed posa — the shrink eats B first');
    assert.equal(lensB.budlim, d5.budB,
        `pane B absorbs the deduction: budlim must be T'-A = ${d5.budB} ` +
        `(pre-policy the half-split re-derives ${budgetsFor(geom, 3).budB} and drifts from posA)`);
    assert.equal(lensB.wxyoff, (imgoff << 8) & 0xffff, 'lens B cursor-TAT offset re-staged');
    assert.equal(lensB.dstoff, imgoff * 80, 'lens B dump-dst offset re-staged');
    // PIN (current behavior, fails on purpose if 4a gives buf.jump rebind semantics):
    // the focus owner does not follow a buf.jump lens move — disclosed artifact.
    assert.equal(lensB.active, 0,
        'PIN (current behavior): tv.split.active does not follow the buf.jump lens (4a seam)');
    assertNoCrash(machine, 'after the pane-up re-stage to lens B');

    // ctrl+2 = back to pane A's slot: the anchored side must come back EXACTLY
    // consistent with posA (the pre-policy drift class: half-split re-derived
    // budA < posA while strips kept rendering at posA).
    machine.combo('ctrl+2').run(60);
    const lensA = sv.readSplitState(machine);
    assert.equal(lensA.posA, nominal.budA, 'anchor stable through the round trip');
    assert.equal(lensA.budlim, d5.budA,
        `lens A re-stage must equal the anchor (${d5.budA}); pre-policy it drifts to ${budgetsFor(geom, 3).budA}`);
    assert.equal(lensA.wxyoff, 0, 'lens A zeroes the cursor-TAT offset');
    assert.equal(lensA.dstoff, 0, 'lens A zeroes the dump-dst offset');

    // Mirror integrity through the shrunken re-stages: both bands still show
    // their own buffers (screen-level honesty; the pane overlaps the bottom
    // physical rows until the next recompute — §15.2 lazy-shrink disclosure).
    const rows = sv.rows(machine);
    const all = rows.join('\n');
    assert.ok(all.includes(contentOfSlot(st.aSlot)), "pane A's buffer content still on screen");
    assert.ok(all.includes(contentOfSlot(st.bSlot)), "pane B's buffer content still on screen");
    assertNoCrash(machine, 'after the D5 round trip');
});

test('C3 dismissal recovers the nominal budgets on the next re-stage (recovery net)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    const nominal = budgetsFor(geom);
    machine.alphaLock(true).type('X').run(15);
    machine.combo('fctn+m').run(150);
    assert.notEqual(sv.readSplitState(machine).errorVisible, 0, 'precondition: pane up');

    // The dialog route dismisses the pane exactly like the error pane
    // (errpane.test.cjs: any dialog hide; f9 raises/closes the menu).
    machine.press('f9').run(40);
    machine.press('f9').run(40);
    machine.run(30);
    const down = sv.readSplitState(machine);
    assert.equal(down.errorVisible, 0, 'the dialog route dismissed the pane');

    machine.combo('ctrl+1').run(60);   // bound re-stage, deduction gone
    const recB = sv.readSplitState(machine);
    assert.equal(recB.budlim, nominal.budB,
        'the nominal budget returns once the deduction exits (B absorbs the slack again)');
    assert.equal(recB.posA, nominal.budA, 'the anchor was never touched');

    machine.combo('ctrl+2').run(60);
    const recA = sv.readSplitState(machine);
    assert.equal(recA.budlim, nominal.budA, 'lens A re-stage = nominal half');
    assert.equal(recA.mode, 1, 'still engaged throughout the cycle');
    assertNoCrash(machine, 'after the dismiss-recover cycle');
});