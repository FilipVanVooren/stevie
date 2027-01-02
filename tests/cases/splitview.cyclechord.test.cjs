'use strict';
// Split-view CYCLE-CHORD pins — the split-gated ^N contextual binding.
// Owner ruling Jan 2: cycling revives as a CTRL+N binding intercepted ONLY
// while the split is engaged (contextual/state-gated). Canonical lineage:
// FCTN+N engage -> switch-on-second-press superseded by toggle-close (Jan-1
// amendment; PR #193) -> cycling revived as split-gated ^N contextual
// binding (Jan-2 owner trial feedback + ratification, fast-follow on #193).
// Companion facts pinned here: FCTN+N keeps its OPEN/CLOSE toggle role; the
// editor ^N gutter-toggle gesture is DISPLACED while split-open-no-dialog
// (accepted WITH disclosure — the under-split gutter is an unratified
// provisional-hide surface anyway); the replace-dialog ^N skip-match SURVIVES
// (dialog-scope precedence — T2 proves it, never assumes it).
//
// Implementation shape being pinned (adjudicated from source, see lane log):
// the editor-map ^N record (data.keymap.actions.asm, fb-scope, AFTER the
// leading replace-confirm block) is repointed to a bank-9-side contextual
// dispatcher; the dispatcher gates on tv.split.mode!=0 AND no dialog/error
// pane active, then consumes the dormant-but-wired switch machinery through
// its balanced engage-shape epilogue; on any gate miss it tail-calls the
// ORIGINAL edk.act.toggle.linenum so the legacy gutter role is preserved
// byte-for-byte outside split (T3). Layer order: the replace-confirm ^N
// record sits FIRST in the editor map and matches on dialog scope while the
// prompt walks (focus stays fb during the walk — keymap table comment), so
// skip-match wins over any later ^N entry structurally; T2 makes that
// guarantee executable instead of assumed.
//
// RED/GREEN expectations AT THE PRE-IMPLEMENTATION COMPOSITE (disclosed per
// house precedent — splitview.stage3c's ceiling nets were green-by-design):
//   T1 / T1b / T1c / T3-under-split legs: RED expected (the feature is
//   absent; base behaviour routes engaged-state ^N to the gutter toggle —
//   the WIP §16.8-era disclosed corner).
//   T2 precedence legs: GREEN BY DESIGN at base (table precedence already
//   structural) and MUST STAY green through implementation (regression net).
//   T3 mode-0 legs: GREEN BY DESIGN (today's behaviour preserved = the
//   non-displacement guard itself).
//
// House rules: user-producible states only; white-box peeks observe, never
// fabricate; bounded settles; live-tenant attrs derived (never hardcoded);
// NO memory pokes anywhere in this file.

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

const EXTRA = {slotNum: 'edb.slot.num', tvLinenumVisible: 'tv.linenum.visible'};
let addrCache = null;
function addrs() {
    if (!addrCache) {
        const extra = {};
        for (const [key, sym] of Object.entries(EXTRA)) {
            const a = symbolAddress(sym);
            if (a === null) throw new Error(`splitview.cyclechord: symbol ${sym} missing from build/list`);
            extra[key] = a;
        }
        addrCache = {...sv.resolveGuarded(), ...extra};
    }
    return addrCache;
}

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

/** Engage the split (fresh FCTN+N press) and settle. */
function engage(machine) {
    machine.combo('fctn+n').run(40);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged baseline for the cycle pins');
    return st;
}

/** The replace prompt is armed when its keys own the bottom status line
 *  (replace.test.cjs producer idiom, verbatim regex). */
const ARMED = /F9 Done\s+\^R Replace\s+\^N Skip\s+\^A All/;

// ---------------------------------------------------------------------------

test('T1 ^N cycles panes while split engaged (binding-word, lens, strips, attrs)', async () => {
    // Vacuity: wrong routing (legacy gutter instead of cycle) leaves
    // active/mode/lens indistinguishable -> first flips fail; a broken seam
    // frame corrupts words or crashes -> latch checks fail; stale identity
    // language after cycling fails the strip/attr legs.
    const machine = await bootFixture();
    const st0 = engage(machine);
    const theme = sv.themeAttr(machine);
    const lensAddr = addrs().slotNum;
    const lensSlot = () => machine.peek16(lensAddr) - 1;

    assert.equal(st0.active, 0, 'focus seeded on pane A');
    assert.equal(lensSlot(), st0.aSlot, 'lens rests on pane A at engage');
    let rows = sv.rows(machine);
    assert.ok(rows[0].includes('(here)'), 'strip A marked while focused on A');

    machine.combo('ctrl+n').run(40);                     // CYCLE -> pane B
    const st1 = sv.readSplitState(machine);
    assert.equal(st1.mode, 1, 'still engaged after the cycle (cycle != close)');
    assert.equal(st1.active, 1, 'CYCLE: focus owner flipped to pane B');
    assert.equal(lensSlot(), st1.bSlot, 'CYCLE: lens followed to pane B');
    assert.equal(st1.aSlot, st0.aSlot, 'bindings untouched by the cycle');
    assert.equal(st1.bSlot, st0.bSlot, 'bindings untouched by the cycle');

    rows = sv.rows(machine);
    assert.ok(!rows[0].includes('(here)'), 'strip A lost (here) after cycling');
    assert.ok(rows[st1.posA + 1].includes('(here)'), 'strip B carries (here) after cycling');

    // Inversion language tracks the new focus owner (D7, live tenants).
    const inv = sv.invertAttr(theme);
    const rowA = sv.attrRow(machine, 0);
    const rowB = sv.attrRow(machine, st1.posA + 1);
    assert.equal(rowB.filter(b => b === inv).length, 80,
        `strip B (now ACTIVE) must carry the inverted tenant — got ${sv.attrHist(rowB)}`);
    assert.equal(rowA.filter(b => b === theme).length, 80,
        `strip A (now INACTIVE) must carry the plain tenant — got ${sv.attrHist(rowA)}`);

    // Mirror-pipeline content invariant: both bands keep their own buffers.
    assert.ok(rows.some(r => r.includes('AAA')) && rows.some(r => r.includes('BBB')),
        'both bands still render their own buffers after the cycle');

    // Parity: a second cycle returns focus/lens/markings to pane A.
    machine.combo('ctrl+n').run(40);
    const st2 = sv.readSplitState(machine);
    assert.equal(st2.active, 0, 'second cycle restores pane-A focus (parity)');
    assert.equal(lensSlot(), st2.aSlot, 'second cycle restores the lens (parity)');
    rows = sv.rows(machine);
    assert.ok(rows[0].includes('(here)'), 'strip A re-marked after the parity cycle');
    assertNoCrash(machine, 'through the full cycle + parity legs');
});

test('T1b cross-contract: cycle then FCTN+N closes with the FOCUSED pane surviving', async () => {
    // Integration of BOTH ratified rulings: after cycling to B, the toggle-
    // close role (Jan-1 amendment, PR #193) must apply the survivor rule to
    // the NEW focus owner (Jan-1 ruling #2: survivor = tv.split.active).
    // Vacuity: a survivor hardcode-to-A or a close-that-ignores-focus fails
    // the lens/content assertions here.
    const machine = await bootFixture();
    const st0 = engage(machine);
    machine.combo('ctrl+n').run(40);                     // CYCLE -> B focuses
    const mid = sv.readSplitState(machine);
    assert.equal(mid.active, 1, 'cycled to pane B');
    assert.equal(mid.mode, 1, 'still engaged pre-close');

    // Instrument correction (diagnostic-proven twice, disclosed): the
    // fixture's file->pane-slot mapping is NOT safe to hardcode (probe:
    // pane B bound to DSK1.ONE while the test assumed TWO), AND the
    // engaged screen renders BOTH buffer families at once (dual panes),
    // so neither a global-unique nor an ordered-first token works. Derive
    // from REGIONAL dominance instead: pre-close, the LOWER half of the
    // screen is pane B's region — whichever family dominates there is
    // the survivor's content; require that same family post-close.
    // Vacuity holds: a close that kept showing A's buffer fails the
    // positive check (regions carry different families by fixture).
    const rowsMid = sv.rows(machine);
    const lowHalf = rowsMid.slice(Math.floor(rowsMid.length / 2)).join('\n');
    const aaaLow = (lowHalf.match(/AAA/g) || []).length;
    const bbbLow = (lowHalf.match(/BBB/g) || []).length;
    assert.notEqual(aaaLow, bbbLow,
        `pane-B region carries one dominant family pre-close (got AAA=${aaaLow} BBB=${bbbLow})`);
    const bToken = aaaLow > bbbLow ? 'AAA' : 'BBB';

    machine.combo('fctn+n').run(40);                     // TOGGLE-CLOSE
    const post = sv.readSplitState(machine);
    assert.equal(post.mode, 0, 'FCTN+N closed after the cycle (role intact)');
    assert.equal(machine.peek16(addrs().slotNum) - 1, mid.bSlot,
        'survivor = the FOCUSED pane (B) after cycle-then-close');
    const rows = sv.rows(machine);
    assert.ok(rows.some(r => r.includes(bToken)),
        `survivor B content (${bToken}) visible post-close`);
    assert.ok(!rows.some(r => r.includes('(here)')), 'no split residue post-close');
    assertNoCrash(machine, 'through cycle-then-close');
    // st0 retained for ledger clarity (bindings were committed at engage).
    assert.equal(st0.mode, 1, 'engage snapshot consistent');
});

test('T1c held ^N fires the cycle exactly once (no repeat arm, no flap)', async () => {
    // Repeat discipline: the contextual action is NOT listed in
    // keymap_repeat.actions, so a hold must fire ONCE (process-entry clears
    // kb.repeat.allow; the engine arms repeats only for listed classes).
    // Vacuity: a flap/double-fire lands parity back on A (caught); repeat
    // arming would multi-cycle (caught by the same parity check).
    const machine = await bootFixture();
    engage(machine);
    machine.combo('ctrl+n', {hold: 40, gap: 4});         // 40-frame hold
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'still engaged through the hold');
    assert.equal(st.active, 1,
        'the hold fired the cycle EXACTLY once (parity would show 0)');
    machine.combo('ctrl+n').run(40);                     // fresh press: parity
    assert.equal(sv.readSplitState(machine).active, 0, 'fresh press restores parity');
    assertNoCrash(machine, 'through held + fresh cycle chords');
});

test('T2 replace-dialog ^N skip-match SURVIVES while split engaged (layer-order proof)', async () => {
    // LOAD-BEARING PIN (orchestrator emphasis triad #1). Structural claim
    // under test: the replace-confirm ^N record sits FIRST in the editor map
    // and matches on dialog scope while the prompt walks (focus stays fb),
    // so skip-match wins over the later fb-scope cycle record REGARDLESS of
    // split state. Proven end-to-end here, never assumed.
    // Green-by-design at base (precedence predates the lane; confirmed by
    // the pre-impl diagnostic trace: post-^N armed persisted, dialog word
    // 0x70 = id.dialog.replace.confirm, split words untouched, offer walked
    // on) and MUST STAY green through implementation.
    // Fixture design note (diagnostic-driven correction, disclosed): the
    // walk brings offered matches to the TOP OF VIEW, so on a 30-line buffer
    // screen-windowing confounds content-count assertions. This leg uses a
    // SMALL fully-visible two-buffer fixture (identical contents — required
    // so the shared engage needle shows in BOTH panes) and the proven
    // skip-then-^A-then-dismiss shape of replace.test.cjs ('skipping a match
    // keeps it out of ^A') — deterministic line-level assertions, no window
    // dependence. Vacuity: any scoping mistake letting the cycle record win
    // under the prompt fails the mode/active invariants or the walk evidence.
    const SML = Array.from({length: 5}, (_, i) => `BBB ${String(i + 1).padStart(2, '0')}`);
    const machine = await bootFixture({ONE: SML, TWO: [...SML]});
    engage(machine);
    const stPre = sv.readSplitState(machine);

    // Arm the replace prompt on the current buffer (five 'BBB 0x' matches,
    // all visible). Producer idiom: replace.test.cjs.
    machine.combo('ctrl+r').run(20);
    machine.waitForText(/Enter text to replace/, {timeout: 200});
    machine.type('BBB 0').press('enter').run(20);
    machine.waitForText(/Enter replacement text/, {timeout: 200});
    machine.type('ZZZ').press('enter').run(60);
    machine.waitForText(ARMED, {timeout: 400});

    const firstOffer = sv.rows(machine).find(r => /BBB \d\d/.test(r));
    assert.ok(firstOffer && /BBB 0\d/.test(firstOffer),
        `an BBB 0x match is offered while armed, got ${JSON.stringify((firstOffer||'').slice(0,20))}`);
    const firstNeedle = /BBB 0\d/.exec(firstOffer)[0];   // the skipped match's identity

    machine.combo('ctrl+n').run(30);                     // SKIP under split
    assert.ok(ARMED.test(machine.text()),
        'prompt still armed after ^N (skip walked on; not consumed elsewhere)');
    const stPost = sv.readSplitState(machine);
    assert.equal(stPost.mode, 1,
        'LAYER ORDER: split STILL engaged — ^N skipped, it did not close');
    assert.equal(stPost.active, stPre.active,
        'LAYER ORDER: focus untouched — ^N skipped, it did not cycle');

    // Walk-advance behavioural proof via the ^A terminator (proven shape):
    // everything EXCEPT the skipped first match gets replaced.
    machine.combo('ctrl+a').run(60);                     // replace all remaining
    machine.press('f9').run(30);                         // dismiss the walk cleanly
    machine.waitFor((mm) => !ARMED.test(mm.text()), {timeout: 400,
        message: 'the replace prompt to close after ^A+dismiss'});
    const rows = sv.rows(machine);
    const zzz = rows.filter(r => r.includes('ZZZ'));
    assert.equal(zzz.length, 4,
        `exactly the four post-skip matches replaced (got ${zzz.length})`);
    assert.ok(rows.some(r => r.includes(firstNeedle)),
        `the skipped first match ${firstNeedle} survived unreplaced`);
    assert.ok(!rows.some(r => r.includes(firstNeedle) && r.includes('ZZZ')),
        'skip and replace never touched the same match');

    const stEnd = sv.readSplitState(machine);
    assert.equal(stEnd.mode, 1, 'split survives the whole replace interaction');
    assertNoCrash(machine, 'through skip+^A under an engaged split');
});

test('T2b conservatism: ^N under the info/error pane does not cycle (gate companion)', async () => {
    // Design note (disclosed refinement of "no-dialog-active"): the gate
    // ALSO suppresses cycling while the error/info pane is up — the stage-2/3
    // G1' lineage kept lens swaps out from beneath that overlay, and the
    // cycle is a lens swap. The conservative fallback preserves whatever the
    // legacy ^N role did there (not asserted — pre-existing corner behaviour;
    // only the invariants are pinned).
    // Vacuity: a gate missing the error-pane leg cycles under the pane ->
    // active flips -> caught.
    const machine = await bootFixture();
    engage(machine);
    machine.combo('fctn+m').run(40);                     // save-all message / info pane
    const stPre = sv.readSplitState(machine);
    machine.combo('ctrl+n').run(40);
    const stPost = sv.readSplitState(machine);
    assert.equal(stPost.mode, stPre.mode, 'no close under the pane (gate conservatism)');
    assert.equal(stPost.active, stPre.active,
        'NO cycle under the info/error pane (gate conservatism leg)');
    assertNoCrash(machine, 'under the info/error pane chord');
});

test('T3 ^N still toggles the gutter when split NOT engaged; displaced while engaged', async () => {
    // Two halves, two expectation classes (header disclosure):
    //  (a) mode-0 legs GREEN BY DESIGN at base — the non-displacement guard:
    //      outside split, ^N keeps its exact legacy gutter role.
    //  (b) under-split leg RED at base (base toggles the gutter there — the
    //      WIP-disclosed corner); GREEN post-impl: the gesture is DISPLACED
    //      (cycling takes over; the gutter word stays put).
    // Vacuity: double-dispatch leaking cycles into mode 0 fails the flip
    // count; a missing displacement fails the under-split invariance.
    const machine = await bootFixture();
    const lv = addrs().tvLinenumVisible;
    const vis0 = machine.peek16(lv);

    machine.combo('ctrl+n').run(30);                     // legacy role outside split
    // House boolean idiom measured (diagnostic trace): 0 <-> >ffff, NOT 0/1.
    assert.notEqual(machine.peek16(lv), vis0,
        'mode 0: ^N toggles the gutter (non-displacement guard)');
    machine.combo('ctrl+n').run(30);
    assert.equal(machine.peek16(lv), vis0, 'mode 0: second press restores (toggle parity)');

    const st = engage(machine);                          // engaged: displaced role
    const visUnder = machine.peek16(lv);
    machine.combo('ctrl+n').run(40);
    assert.equal(machine.peek16(lv), visUnder,
        'under split (no dialog): ^N no longer toggles the gutter (displacement)');
    assert.equal(sv.readSplitState(machine).active, 1,
        'under split: the displaced press cycles instead (T1 overlap by design)');
    assertNoCrash(machine, 'through the gutter-role legs');
});
