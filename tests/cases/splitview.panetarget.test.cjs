'use strict';
// Split-view STAGE-4A pane-retarget pins (T1-T7) — red-first artifact.
//
// Ratified owner contract: with the split engaged, ^K / digit activation
// ACTS INTO THE FOCUSED PANE without dropping the split; ONE binding word
// moves per operation ("never auto-rebind both panes"); evicted buffers stay
// alive in their old slots. Design + byte accounting: delegations/stage4a/
// SEAM-ANALYSIS.md (§2 hook point, §3 class taxonomy, §4 Option 1).
//
// Today's build degrades to single-view on foreign activates (split.paint
// MISMATCH branch commits nothing): T1/T2/T3 are the RED receipts against
// that baseline (structural-red predictions in TEST-PIN-DRAFTS.md §3); they
// flip green when the engine hunk lands. T4-T7 are guard/net pins.
//
// House idioms (family conventions, verified on dev):
//   - user-producible states only; peeks observe, never fabricate;
//   - settle-then-scrape; the in-dialog digit settle mirrors the committed
//     multifile idiom (type('1').run(120), multifile.test.cjs:325);
//   - expectations DERIVED from resident words (binding-reality lesson);
//   - no hardcoded colors anywhere in this suite (attribute helpers live
//     in the fixes-family suites; these pins assert TEXT + STATE WORDS).
//
// Draft-assumption ledger (TEST-PIN-DRAFTS.md §4) — resolved at B1:
//   1. Digit keyroute RESOLVED: js99er KeyMapper tiKeysByKey carries bare
//      "0".."9" (key-mapper.ts), and the committed multifile suite already
//      types dialog digits (type('1') jump-to-#1). type('2') is valid.
//   2. Loadbuf raise sequence RESOLVED from the committed loadbuf family:
//      ctrl+o -> f3 -> type(name) -> fctn+b raises the prompt
//      (loadbuf-nav.test.cjs raisePicker verbatim shape); prompt/confirm
//      detection reuses their /Load into buffer/ + /Buffer in use/ text
//      probes. ADJUSTED (disclosed): the whole-episode byte-equality screen
//      check is softened to signature-presence — the open-dialog cycle
//      redraws chrome rows we cannot prove stable without an emulator leg.
//   3. Strip-name assertions: substring on scraped rows (col-stable facts
//     from diag-2), not column-exact.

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

const mkLines = (tag) => Array.from({length: 30}, (_, i) => `${tag} ${String(i + 1).padStart(2, '0')}`);
const ONE = mkLines('AAA');
const TWO = mkLines('BBB');
const THREE = mkLines('CCC');
const FOUR = mkLines('DDD');
const EXTRA = mkLines('EEE');   // disk-only file for the loadbuf prompt (never opened as a buffer)

async function bootFixture(files) {
    const flat = {};
    for (const [name, lines] of Object.entries(files)) flat[name] = lines.map(l => l.padEnd(41, '.'));
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    for (const name of Object.keys(files)) { machine.openFile(`DSK1.${name}`); machine.run(30); }
    return machine;
}

// 3-buffer fixture: sits on #3 (slot 2); engage binds aslot=2 (#3), bslot=0 (#1)
// per the F3 ratified v1 rule (first in-use != current, lowest-numbered) —
// asserted below, never assumed.
async function bootThree() {
    return bootFixture({ONE, TWO, THREE});
}

// 4-buffer variant for the focused-B leg: sitting on #4 (slot 3) engages
// aslot=3 (#4), bslot=0 (#1); with only three buffers every in-use slot is
// bound, so a focused-B FOREIGN target needs the fourth.
async function bootFour() {
    return bootFixture({ONE, TWO, THREE, FOUR});
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

// Shared battery for a focused-pane rebind onto foreign slot `target`.
function assertRebound(st, pre, target, pane) {
    assert.equal(st.mode, 1, 'still engaged — no degradation, no detach');
    if (pane === 'A') {
        assert.equal(st.aSlot, target, 'ARRIVAL: focused pane A rebound to the target slot');
        assert.equal(st.bSlot, pre.bSlot, 'pane B binding NEVER moves (one-word rule)');
    } else {
        assert.equal(st.bSlot, target, 'ARRIVAL: focused pane B rebound to the target slot');
        assert.equal(st.aSlot, pre.aSlot, 'pane A binding NEVER moves (one-word rule)');
    }
    assert.equal(st.active, pre.active, 'focus ownership unchanged by a same-pane rebind');
}

test('T1 ctrl+digit foreign activate rebinds the focused pane (RED receipt)', async () => {
    const machine = await bootThree();
    machine.combo('fctn+n').run(30);                       // engage: #3 vs #1, focus A
    const pre = sv.readSplitState(machine);
    assert.equal(pre.mode, 1, 'engaged baseline');
    assert.equal(pre.aSlot, 2, 'F3 rule derivation: pane A = current slot (#3)');
    assert.equal(pre.bSlot, 0, 'F3 rule derivation: pane B = lowest occupied != current (#1)');

    machine.combo('ctrl+2').run(60);                       // buffer #2 = slot 1, foreign
    const st = sv.readSplitState(machine);
    assertRebound(st, pre, 1, 'A');

    // Screen honesty: incoming content in pane A's band; other pane intact.
    const rows = sv.rows(machine);
    const bandA = rows.slice(1, st.posA + 1);
    const bandB = rows.slice(st.posA + 2);
    assert.ok(bandA.some(r => r.includes('BBB')),
              `#2 content must render inside pane A's band (${JSON.stringify(bandA.slice(0, 3))})`);
    assert.ok(bandB.some(r => r.includes('AAA')),
              "pane B must STILL show #1 (untouched other-pane promise)");
    assert.ok(rows[0].includes('(here)'), 'active strip keeps (here) through the rebind');
    assertNoCrash(machine, 'after the foreign ctrl+digit rebind');
});

test('T2 ^K picker digit acts into the focused pane (RED receipt)', async () => {
    const machine = await bootThree();
    machine.combo('fctn+n').run(30);
    const pre = sv.readSplitState(machine);

    machine.combo('ctrl+k').run(60);
    machine.type('2').run(120);                            // digit acts immediately
                                                           // (multifile settle idiom)
    const st = sv.readSplitState(machine);
    assertRebound(st, pre, 1, 'A');
    const rows = sv.rows(machine);
    assert.ok(rows.slice(1, st.posA + 1).some(r => r.includes('BBB')),
              '#2 content inside pane A band via the picker route');
    assertNoCrash(machine, 'after the ^K-digit rebind');
});

test('T3 rebind routes through tv.split.active BY VALUE (focused-B leg, RED receipt)', async () => {
    const machine = await bootFour();
    machine.combo('fctn+n').run(30);                       // engage: #4 vs #1 (aslot=3, bslot=0)
    const eng = sv.readSplitState(machine);
    assert.equal(eng.aSlot, 3, '4-buffer derivation: pane A = #4');
    assert.equal(eng.bSlot, 0, '4-buffer derivation: pane B = #1');

    // ROUTE CORRECTION (B2 test-accounting, fwdel precedent, disclosed):
    // this leg originally pressed FCTN+N a second time expecting stage-3
    // SWITCH semantics (draft note N1 deliberately avoided any toggle
    // dependency while the detach lineage was unmerged). #193 MERGED and
    // ratified toggle-close: a second FCTN+N now CLOSES the split, which
    // made this precondition drift on every post-#193 spine (measured: the
    // leg failed here with active 0!=1 BEFORE any rebind assertion ran).
    // The current user-producible A->B focus-move mechanism IS the ^N
    // contextual cycle chord (#196, cycle-chord fast-follow lane) -- same
    // engine dance, same tv.split.active flip, ratified surface.
    // PREDICTIONS LOCKED PRE-RUN (fwdel falsifiability law):
    //   pins-only composite : leg STILL RED -- the ^N hop succeeds (active
    //                         flips to 1) but the rebind machinery does not
    //                         exist yet, so the failure moves DOWN to the
    //                         ARRIVAL-B binding assert (bSlot stays 0);
    //   impl-state composite: leg fully GREEN.
    machine.combo('ctrl+n').run(40);                       // CYCLE focus -> pane B (#1)
    const sw = sv.readSplitState(machine);
    assert.equal(sw.active, 1, 'focus moved to pane B (^N contextual cycle; #193-era contract, ' +
                               'route corrected from the superseded second-FCTN+N switch)');

    machine.combo('ctrl+2').run(60);                       // #2 = slot 1, foreign
    const st = sv.readSplitState(machine);
    assertRebound(st, sw, 1, 'B');
    const rows = sv.rows(machine);
    assert.ok(rows.slice(eng.posA + 2).some(r => r.includes('BBB')),
              '#2 content inside pane B band (the FOCUSED pane)');
    assert.ok(rows.slice(1, eng.posA + 1).some(r => r.includes('DDD')),
              "pane A must STILL show #4");
    assert.ok(rows[eng.posA + 1].includes('(here)'), '(here) follows the focused B strip');
    assertNoCrash(machine, 'after the focused-B rebind');
});

test('T4 evicted buffer stays alive and listed across a rebind (guard)', async () => {
    const machine = await bootThree();
    machine.combo('fctn+n').run(30);
    machine.combo('ctrl+2').run(60);                       // rebind A := slot 1; #3 evicted, alive
    machine.combo('ctrl+k').run(60);                       // browse the list
    const rows = sv.rows(machine);
    // Row format fact (committed multifile suite, :243): '#N  DSK1.NAME'.
    assert.ok(rows.some(r => r.includes('DSK1.THREE')),
              'the evicted buffer (#3) must still be LISTED (alive in its old slot)');
    machine.press('f9').run(30);                           // leave the dialog
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'browsing the list changed nothing about engagement');
    assert.equal(st.aSlot, 1, 'rebind survived the browse');
    assertNoCrash(machine, 'through the evicted-liveness browse');
});

test('T5 F9-cancel-mid-confirm leaves the split fully intact (guard)', async () => {
    // Raise chain resolved from the committed loadbuf family (loadbuf-nav
    // raisePicker verbatim shape) + keymap data.keymap.actions.asm:425
    // (id.dialog.open FCTN/B -> edk.act.cmdb.load.pick -> bank-9 prompt).
    const flat = {};
    for (const [name, lines] of Object.entries({ONE, TWO, THREE, EXTRA})) {
        flat[name] = lines.map(l => l.padEnd(41, '.'));
    }
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    for (const name of ['ONE', 'TWO', 'THREE']) { machine.openFile(`DSK1.${name}`); machine.run(30); }
    machine.combo('fctn+n').run(30);                       // engage: #3 vs #1
    const pre = sv.readSplitState(machine);
    assert.equal(pre.mode, 1, 'engaged baseline for the confirm episode');

    // Raise the open-into-buffer prompt over the frozen split layout.
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type('EXTRA').run(5);
    machine.combo('fctn+b').run(60);
    let up = false;
    for (let f = 0; f < 200 && !up; f++) { machine.run(1); up = /Load into buffer/.test(machine.text()); }
    assert.ok(up, 'the prompt must raise over the split');

    // Type an OCCUPIED target (#1 = slot 0 — typed digits win over the
    // highlight) -> the D2 confirm arms ('Buffer in use' hint swap).
    machine.type('1').run(10);
    machine.press('enter');
    let confirmed = false;
    for (let f = 0; f < 200 && !confirmed; f++) { machine.run(1); confirmed = /Buffer in use/.test(machine.text()); }
    assert.ok(confirmed, 'the occupied-target confirm must arm mid-split');
    assert.notEqual(machine.peek16(symbolAddress('loadbuf.confirm')), 0,
                    '@loadbuf.confirm pending (white-box observation)');

    // F9 cancels (swallow-all-except-ENTER/F9 discipline).
    machine.press('f9').run(60);
    assert.ok(!/Load into buffer/.test(machine.text()) && !/Buffer in use/.test(machine.text()),
              'F9 must dismiss prompt + confirm');
    assert.equal(machine.peek16(symbolAddress('loadbuf.confirm')), 0, 'confirm flag cleared');

    // The split survives the whole episode: state words exact, both bands'
    // signatures still on screen. (ADJUSTED from the draft's byte-equality
    // check — the open-dialog cycle redraws chrome we cannot prove stable
    // without an emulator leg; disclosed in TEST-PIN-DRAFTS.md §4.)
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, pre.mode, 'engagement intact after cancel');
    assert.equal(st.aSlot, pre.aSlot, 'bindings intact after cancel');
    assert.equal(st.bSlot, pre.bSlot, 'bindings intact after cancel');
    assert.equal(st.active, pre.active, 'focus intact after cancel');
    const all = machine.text();
    assert.ok(all.includes('CCC') && all.includes('AAA'),
              'both pane signatures still visible after the cancelled episode');
    assertNoCrash(machine, 'after the cancelled-confirm episode');
});

test('T6 bound-target activate does NOT rebind (Class-C preservation net)', async () => {
    const machine = await bootFixture({ONE, TWO});
    machine.combo('fctn+n').run(30);                       // #2 vs #1: aslot=1, bslot=0
    const pre = sv.readSplitState(machine);
    assert.equal(pre.aSlot, 1, 'two-buffer derivation: pane A = #2');
    assert.equal(pre.bSlot, 0, 'two-buffer derivation: pane B = #1');

    machine.combo('ctrl+1').run(60);                       // slot 0 = bslot: BOUND target
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'still engaged');
    assert.equal(st.aSlot, pre.aSlot, 'bound-target activate moves NO binding');
    assert.equal(st.bSlot, pre.bSlot, 'bound-target activate moves NO binding');
    assert.equal(st.active, pre.active, 'focus ownership follows the existing C2 artifact');
    // Staging DID follow the lens (mirror-integrity leg, stage4c C2 family):
    assert.notEqual(st.wxyoff, 0, 'lens-B staging re-applied on the bound target');
    assertNoCrash(machine, 'after the bound-target activate');
});

test('T7 window hygiene after a rebind (R1 red-team leg)', async () => {
    const machine = await bootThree();
    machine.combo('fctn+n').run(30);
    machine.combo('ctrl+2').run(60);                       // rebind + table-window episode
    // Exercise the mapped-window consumers that corrupt on a stuck window:
    machine.press('down').press('down').run(20);           // movement inside band A
    machine.combo('fctn+b').run(30);                       // cursor-to-botrow (the band-bound
                                                           // clamp family: fb.cursor.bot/botscr
                                                           // read tv.split.mode directly)
    machine.alphaLock(true).type('Z').run(30);             // an edit leg post-rebind
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engagement survives the hygiene legs');
    const all = sv.rows(machine).join('\n');
    assert.ok(all.includes('BBB'), 'incoming content still honest');
    assert.ok(all.includes('AAA'), 'other pane content still honest');
    assertNoCrash(machine, 'after the window-hygiene legs');
});