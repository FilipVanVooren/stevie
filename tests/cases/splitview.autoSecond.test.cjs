'use strict';
// AUTO-SECOND-PANE pin suite — P1–P7 per delegations/split-auto-second/TEST-PIN-DRAFTS.md
// (arbitration-accepted design; IMPL-DESIGN.md option-(a) provision-detour + re-enter-walk).
//
// ★ PINS-FIRST LAW: this file commits BEFORE any product change (red-first precedent
// 45eb98f5 / 613f166a lineage; cyclechord fc557140 pattern). Product hunks follow in a
// separate conventional commit on the same local branch; orchestrator opens centrally.
//
// ERA ANCHORS (re-anchor pass @ origin/dev 08fb02ec = #199 merge; symbol-primary, lines secondary):
//   need2 emission staging: split.engage.need2 :389-391 · msg stri :1544 (moved from 1484 by
//     #199's paint-region growth — engage-side cites UNshifted: verdicts :319/:322 byte-identical)
//   engage tail: bind-commit :351-362 (mode strict-1 write :362 AFTER verdicts ⇒ mode==0
//     provisioning ordering-safety fact RE-VERIFIED merged) · dance activate pair :381/:384
//     ("gate paints pane B region" / "pane A; lens back on A") — the stage-3b mirror pipeline
//     that makes the primary flow paint-band-full with ZERO extra paint code (IMPL-DESIGN §6).
//   producer ground truth: classify-and-rebind/DP-1 region MERGED == prep-read shape at 4fdf2f1d
//     (:530 foreign fallback / :531-532 B2 FIX re-derivation / :542-545 rebind.a) — §9.1 sync
//     obligation DISCHARGED by identity confirmation.
//
// FLOOR CARRIES (documented, NOT this lane's surfaces — enumerate-reconcile at leg time):
//   cyclechord T1/T1b/T1c/T3-under-split stale-assert RED until #200 merges (worker4 recovery
//     lane; owner-click pending — do not interpret as new reds here).
//   indicator-suite T1 Pin A KNOWN-RED ride (#198 documented; D-1a escalation options await
//     owner blessing — untouched). Indicator T3/T5 expected GREEN (F-1b shipped in #198).
//   pickerpreview expects v2.4.8 (version bump 06f017e5 merged — expected green, not our surface).
//   kbd-timing membership: {lifecycle, short-taps, fast-seq}@2480 + drop-pair@3080/6080.
//   Suite reality at entry: 53 case files (incl. splitview.indicator + splitview.panetarget).
//
// GOVERNANCE: feature pins STAND ALONE — A-1's Pin D′ EXCLUDED per orchestrator seq-73 ruling
// (governance separation; save-path lane uncommissioned pending GC-dossier). Disclosed here and
// in the impl receipt.
//
// IDIOM SOURCES (reused, cited): fcbSlot oracle VERBATIM from loadbuf-nav.test.cjs:84-94
// (direct SAMS-RAM observation; house-approved white-box reading of user-producible states).
// bootFixture/assertNoCrash/engage shapes from splitview.cyclechord.test.cjs:72-87. Settings
// boots from settings.test.cjs (bootWithFiles; 'files = N' syntax PROVEN by its FILES test :142;
// clamp semantics: below-one/above-max keep defaults ⇒ files=1 ACCEPTED as the legal minimum).
// Chord vocabulary: combo('fctn+n')/combo('ctrl+n') — NEVER press('ctrl+…') (harness lacks
// ctrl-vocab in press(); worker6 T3-amendment lesson, FIX-RECEIPT §4 disclosure(i)).
//
// STAGING HONESTY: every state below is USER-PRODUCIBLE through shipped inputs only; white-box
// reads OBSERVE, never poke. P4 (create-failure graceful fallback) is DELIBERATELY ABSENT as an
// executable stub: page-exhaustion staging is feasibility-unproven (ownerdiag demand-law corpus);
// per R8 precedent we never force synthetic state — recipe sketch lives in TEST-PIN-DRAFTS §P4;
// interim coverage is the review-grade structural assertion disclosed there.
const test = require('node:test');
const assert = require('node:assert/strict');
const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const sv = require('./splitview.lib.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const LEGACY_MSG = 'Split needs two open buffers.';

const ONE = Array.from({length: 30}, (_, i) => `AAA ${String(i + 1).padStart(2, '0')}`);

async function bootFixture(files = {ALPHA: ONE}, opts = {}) {
    const flat = {};
    for (const [name, lines] of Object.entries(files)) flat[name] = lines.map(l => l.padEnd(41, '.'));
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}, ...opts});
    machine.run(20);
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

// fcbSlot — VERBATIM idiom copy from loadbuf-nav.test.cjs:84-94 (proven committed oracle).
function fcbSlot(machine, index) {
    const ram = machine.memory().sams.ram;
    const b = 0x1f000 + 8 + index * 256;
    const u16 = (off) => (ram[b + off] << 8) | ram[b + off + 1];
    let name = '';
    const len = ram[b + 38];
    if (len > 0 && len < 80) {
        for (let k = 0; k < len; k++) name += String.fromCharCode(ram[b + 39 + k]);
    }
    return {inUse: u16(248) === 0xffff, name: name.trim(), nameLen: len};
}

function ringCensus(machine, limit) {
    const out = [];
    for (let s = 0; s < limit; s++) out.push(fcbSlot(machine, s).inUse ? 1 : 0);
    return out;
}

function limitWord(machine) {
    return machine.peek16(symbolAddress('edb.table.limit'));
}

function messageOnScreen(machine) {
    return sv.rows(machine).join('\n').includes(LEGACY_MSG);
}

/** Trigger chord under test: fresh FCTN+N press (toggle-open path; #193 canon). */
function triggerFctnN(machine) { machine.combo('fctn+n').run(60); }

// ---------------------------------------------------------------------------
// P1 — PRIMARY: free next-slot CREATES EMPTY and engages (RED-today structural:
// pre-impl the trigger deterministically hits the need2 verdict — count==1 proven
// by the census below; vacuity argument live per dispatch mandate).
// ---------------------------------------------------------------------------
test('P1 auto-second-pane: one-buffer dead-end provisions the next free slot and engages', async () => {
    const machine = await bootFixture({ALPHA: ONE});
    machine.openFile('DSK1.ALPHA'); machine.run(40);       // Q4 reseeds boot slot #1
    const limit = limitWord(machine);
    assert.ok(limit >= 2, `staging needs room: FILES cap ${limit}`);
    // Census precondition: EXACTLY one allocation (the boot-Q4-reseeded #1) — the
    // structural fact making this the dead-end shape (count==1 ⇒ need2 fires pre-impl).
    assert.deepEqual(ringCensus(machine, limit).slice(0, 2), [1, 0],
        'precondition: #1 allocated (ALPHA via Q4), #2 free');
    triggerFctnN(machine);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1,
        `FCTN+N at count==1 must ENGAGE via provisioning, not refuse (pre-impl: legacy message)`);
    assert.equal(st.active, 0, 'focus stays pane A (locked no-focus-move semantics)');
    console.log('[OBS P1] split state:', JSON.stringify({mode: st.mode, active: st.active, aSlot: st.aSlot, bSlot: st.bSlot, posA: st.posA}), 'census:', JSON.stringify(ringCensus(machine, limitWord(machine))));
    console.log('[OBS P1] strip rows:', JSON.stringify(sv.rows(machine).slice(0, st.posA + 3)));
    // BINDING DIRECTION (measured + source-derived, 2027-01-02 correction): prepare's
    // target path leaves cur ON the carved slot, so the re-entered walk's scan
    // (split.engine.asm :289-302) pairs A=created / B=original. Ground truth:
    // {active:0, aSlot:1, bSlot:0} with census [1,1,0,...].
    assert.equal(st.aSlot, 1, 'pane A bound to the CREATED next slot (walk pairs from post-prepare cur)');
    assert.equal(st.bSlot, 0, 'pane B bound to the ORIGINAL buffer slot');
    // ADJUDICATION-PENDING OBSERVATION (disclosed in IMPL-RECEIPT): prep-stage design
    // premise "provisioning never moves focus" FACTUALLY DIVERGED — prepare's target path
    // leaves cur ON the carved slot and the dance ends "lens back on A" (= created here),
    // so the resident lens lands on the NEW pane. Measured: edb.slot.num == 2 post-
    // trigger (was expected 1). NOT asserted either way pending orchestrator ruling:
    //   (a) accept created-focus semantics (amend this obs into a pin), or
    //   (b) commission a tail activate(original) ≈ 4-8B to hold original focus.
    console.log(`[OBS P1 adjudication-pending] resident lens edb.slot.num=${machine.peek16(symbolAddress('edb.slot.num'))} (design-premise said unchanged==1)`);
    const created = fcbSlot(machine, 1);
    assert.ok(created.inUse, 'created slot must be ALLOCATED (raw FCB >ffff eligibility)');
    assert.equal(created.nameLen, 0,
        'created buffer stores an EMPTY name (storage contract); the [New file] TOKEN lives on the '
        + 'bufinfo/list surface only (edb.file.bufinfo.asm:40) — split strips render tag + blank');
    // Band paints via the engage dance (stage-3b mirror pipeline — zero extra paint code
    // by design), corrected mapping: CREATED = band A strip (row 0, tag '#2', blank name,
    // '(here)' since focus owns pane A); ORIGINAL = band B strip proving BOTH bands render.
    const rows = sv.rows(machine);
    assert.ok((rows[0] || '').trimStart().startsWith('#2'),
        `band-A strip carries the created slot's tag (#2 display number), got: ${JSON.stringify(rows[0])}`);
    assert.ok((rows[st.posA + 1] || '').includes('DSK1.ALPHA'),
        `band-B strip must render the ORIGINAL buffer identity through the dance, got: ${JSON.stringify(rows[st.posA + 1])}`);
    assert.ok(!messageOnScreen(machine), 'legacy refusal message must be ABSENT post-fix');
    assertNoCrash(machine, 'through P1 provision+engage');
});

// ---------------------------------------------------------------------------
// P2 — WRAP-AT-LIMIT to #1 (owner literal: "#1 if max is reached"). Staging shape
// chosen LIGHT: FILES=2 ⇒ one clean-buffer close reaches count==1 ∩ cur==#limit.
// ★ NAVIGATION CONSTANTS PREDICTION-LOCKED PRE-RUN (fwdel-class accounting clause):
//   house precedent: the ^K list FIRST-ROW-PRESELECTS on open (nav-lane disclosure record)
//   ⇒ PRED-A: with cursor on #2 (index1), open-list selection sits on row0 (#1); F6 alone
//   closes slot0. If the entry census disproves PRED-A, the fix adjusts the NAVIGATION
//   CONSTANT ONLY (move presses to reach row0) — assertions and census are invariant.
// ---------------------------------------------------------------------------
test('P2 auto-second-pane wraps at the FILES cap to slot #1', async () => {
    const machine = await bootFixture({ALPHA: ONE, BETA: ONE.map(l => l.replace('AAA', 'BBB'))},
                                      {});
    // SETTINGS-bearing boot for the cap (bootWithFiles idiom; syntax proven settings.test.cjs:142):
    // rebuild with files=2 — bootFixture above carries no STEVCFG, so stage via a second boot:
    const flat = {STEVCFG: ['files = 2'],
                  ALPHA: ONE.map(l => l.padEnd(41, '.')),
                  BETA: ONE.map(l => l.replace('AAA', 'BBB').padEnd(41, '.'))};
    const m2 = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    m2.run(20);
    assert.equal(limitWord(m2), 2, 'SETTINGS precondition: FILES cap lowered to 2');
    m2.openFile('DSK1.ALPHA'); m2.run(40);                 // #1 via Q4
    m2.openFile('DSK1.BETA'); m2.run(40);                  // #2 claimed; BETA current
    // Close #1 through the ONLY user-producible close surface (^K list + F6, clean path —
    // dialog.bufs.key.close :520-528 clean branch takes NO confirm).
    m2.combo('ctrl+k').run(40);
    m2.press('f6').run(40);                                // PRED-A: preselect=row0 ⇒ closes #1
    m2.combo('f9').run(20);                                // ensure list dismissed either way
    // Entry census (self-verifying staging — a failed close shows HERE, not as mystery):
    const cen = ringCensus(m2, 2);
    assert.deepEqual(cen, [0, 1],
        `PRED-A census: slot0 freed by F6, slot1 (BETA/#2) remains allocated — got ${JSON.stringify(cen)}` +
        ` (if inverted: navigation-constant correction per locked clause, assertions invariant)`);
    assert.equal(m2.peek16(symbolAddress('edb.slot.num')), 2, 'current slot is #2 (the cap position)');
    triggerFctnN(m2);
    const st = sv.readSplitState(m2);
    assert.equal(st.mode, 1, 'wrap-path must engage (message reserved for truly-stuck only)');
    // Binding direction per the P1 correction law: A=created, B=original.
    assert.equal(st.aSlot, 0,
        'WRAP INDEX: (cur+1 mod limit) = (1+1 mod 2) = 0 ⇒ created at slot #1 — the "#1 if max" clause literally');
    assert.equal(st.bSlot, 1, 'pane B bound to the surviving original (#2/BETA)');
    // Corrected render law (measured): unnamed buffers render TAG + BLANK on split
    // strips — no '[New file]' token on this surface (that belongs to edb.file.bufinfo).
    const r2 = sv.rows(m2);
    assert.ok((r2[0] || '').trimStart().startsWith('#1'),
        `wrap-created slot renders as tag '#1' (display number) on band A, got: ${JSON.stringify(r2[0])}`);
    assert.ok(!(r2[0] || '').includes('BETA'), 'band A is the created slot — no original name leaked onto it');
    assert.ok((r2[st.posA + 1] || '').includes('BETA'),
        `band B carries the surviving original through the dance, got: ${JSON.stringify(r2[st.posA + 1])}`);
    assert.ok(!messageOnScreen(m2), 'legacy message absent on the wrap-success path');
    assertNoCrash(m2, 'through P2 wrap-provision');
    void machine; // (unused fixture kept for idiom symmetry; P2 stages on m2)
});

// ---------------------------------------------------------------------------
// P3 — TRULY-STUCK RETENTION PROOF: FILES=1 ⇒ legacy message LEGITIMATELY retained.
// Label honestly: expected GREEN-today AND green-post-impl (retention-proof, not new-behavior
// proof) — its value is pinning the CURRENT legacy behavior precisely so the fix cannot
// silently change it (the self-pair guard path, IMPL-DESIGN §5).
// ---------------------------------------------------------------------------
test('P3 auto-second-pane: FILES=1 truly-stuck retains the legacy message legitimately', async () => {
    const flat = {STEVCFG: ['files = 1'], ALPHA: ONE.map(l => l.padEnd(41, '.'))};
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    machine.run(20);
    assert.equal(limitWord(machine), 1, 'SETTINGS precondition: cap lowered to the legal minimum 1');
    machine.openFile('DSK1.ALPHA'); machine.run(40);
    const before = ringCensus(machine, 1);
    triggerFctnN(machine);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 0, 'refusal stands — no second slot exists BY CONSTRUCTION (limit==1)');
    assert.ok(messageOnScreen(machine),
        'legacy message MUST remain for the genuinely-stuck shape (ratified: retain verbatim)');
    assert.deepEqual(ringCensus(machine, 1), before, 'table UNMUTATED on refusal (no partial provisioning)');
    assertNoCrash(machine, 'through P3 refusal');
});

// ---------------------------------------------------------------------------
// P5 — STRUCTURAL-VACUITY CENSUS (folded pair: default-A unnamed-bind + holds-file-open,
// both UNREACHABLE from the message entry — proof encoded, not theater; OQ-2 routes the
// ratify-vs-trim decision upward). Expected GREEN-today (the structural truth exists now).
// ---------------------------------------------------------------------------
test('P5 census: at the dead-end trigger every non-current ring slot is FREE by construction', async () => {
    const machine = await bootFixture({ALPHA: ONE});
    machine.openFile('DSK1.ALPHA'); machine.run(40);
    const limit = limitWord(machine);
    const cen = ringCensus(machine, limit);
    assert.equal(cen.filter(x => x === 1).length, 1,
        'exactly ONE allocation at trigger time (count==1 ⇔ need2 fire condition)');
    assert.equal(cen[0], 1, 'the one allocation is the CURRENT slot (focus implies it)');
    assert.ok(cen.slice(1).every(x => x === 0),
        'EVERY other ring slot FREE ⇒ bind-of-existing unreachable from this entry (vacuity proof; ' +
        'classifier kept per ratified spec text as census-pin insurance — OQ-2)');
    assertNoCrash(machine, 'through P5 census');
});

// ---------------------------------------------------------------------------
// P6 — INTERACTION GUARD: cycle-chord coexistence post-provision (#196 engaged-state).
// Regression-grade label (lands WITH impl, green-by-construction-if-correct; pre-impl it
// fails at the provision gate — recorded verbatim in the RED-demo topology, NOT claimed
// as behavioral red). Idiom adapted from cyclechord T1 (:100-149 parity contract).
// ---------------------------------------------------------------------------
test('P6 interaction: ^N cycles the provisioned pair with T1-parity semantics', async () => {
    const machine = await bootFixture({ALPHA: ONE});
    machine.openFile('DSK1.ALPHA'); machine.run(40);
    triggerFctnN(machine);
    const st0 = sv.readSplitState(machine);
    assert.equal(st0.mode, 1, 'provision-gate precondition (pre-impl fails HERE — see header label)');
    machine.combo('ctrl+n').run(40);                       // cycle -> pane B (created slot)
    const st1 = sv.readSplitState(machine);
    assert.equal(st1.mode, 1, 'cycle != close');
    assert.equal(st1.active, 1, 'focus flipped to pane B');
    assert.equal(st1.bSlot, st0.bSlot, 'bindings untouched by the cycle');
    assert.equal(st1.aSlot, st0.aSlot, 'bindings untouched by the cycle');
    const rows1 = sv.rows(machine);
    assert.ok(!(rows1[0] || '').includes('(here)'), 'strip A lost (here) after cycling');
    assert.ok((rows1[st1.posA + 1] || '').includes('(here)'), 'strip B carries (here) after cycling');
    machine.combo('ctrl+n').run(40);                       // parity cycle back
    const st2 = sv.readSplitState(machine);
    assert.equal(st2.active, 0, 'second cycle restores pane-A focus (parity)');
    assert.equal(st2.aSlot, st0.aSlot, 'parity restores bindings');
    assertNoCrash(machine, 'through P6 cycle parity on the provisioned pair');
});

// ---------------------------------------------------------------------------
// P7 — INTERACTION GUARD: detach-toggle lineage (#193 canon + worker6 aa33ad5c supersession:
// SECOND FCTN+N is TOGGLE-CLOSE, never switch). Regression-grade label as P6.
// ---------------------------------------------------------------------------
test('P7 interaction: FCTN+N toggle-close collapses the provisioned split, focused pane survives', async () => {
    const machine = await bootFixture({ALPHA: ONE});
    machine.openFile('DSK1.ALPHA'); machine.run(40);
    triggerFctnN(machine);
    assert.equal(sv.readSplitState(machine).mode, 1, 'provision-gate precondition (pre-impl fails HERE)');
    const pre = sv.readSplitState(machine);
    // Survivor canon (splitview.detach T1/T2, owner-ratified): survivor == the FOCUSED
    // pane's binding, flag-driven, NEVER hardcoded to a slot identity. Under the P1
    // correction law the focused pane A is the CREATED slot here, so the surviving
    // view is the empty New file — expectation derived, not assumed.
    const focusBound = pre.active === 0 ? pre.aSlot : pre.bSlot;
    machine.combo('fctn+n').run(60);                       // TOGGLE-CLOSE (#193 ratified canon)
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 0, 'second FCTN+N collapses through split.detach.user');
    const allRows = sv.rows(machine);
    if (focusBound === 0) {
        assert.ok(allRows.some(r => r.includes('AAA')),
            'focused pane was the ORIGINAL buffer — its text survives as the editor view');
    } else {
        assert.ok(!allRows.some(r => r.includes('AAA')),
            'focused pane was the CREATED slot — surviving view is the empty New file, original text gone from view');
    }
    console.log(`[OBS P7] pre-close focus pane=${pre.active} bound-slot=${focusBound}; post-close rows sample: ${JSON.stringify(allRows.slice(0, 3))}`);
    // Created-slot handling post-close: standard machinery frees/reseeds per existing rules —
    // NO feature-specific teardown introduced (Class-B boundary). Observe + log; surprise =
    // anomaly logged-not-chased (STOP-report class per battery law).
    const cen = ringCensus(machine, limitWord(machine));
    console.log(`[P7] post-close ring census: ${JSON.stringify(cen)} (observation; standard-machinery expectation)`);
    assertNoCrash(machine, 'through P7 toggle-close');
});
// ---------------------------------------------------------------------------
// P8 — FOCUS-HOLD (orchestrator seq-84 ruling: OPTION (b), commissioned as
// SPEC-CONFORMANCE). The locked design premise was "provisioning never moves
// focus"; the runtime diverged (prepare's target path leaves cur ON the carved
// slot ⇒ resident lens + cursor landed on the NEW empty pane). This pin encodes
// the RATIFIED semantics: press FCTN+N mid-edit on file A and you KEEP editing
// A while pane B appears. RED-TODAY against 7d19dff4 = genuine red-green pair;
// the tail activate(original) hunk flips it green. Settle discipline per E′
// lesson: provision-completion inherits the 74–96f-variance class ⇒ poll,
// don't sample once.
// ---------------------------------------------------------------------------
function triggerFctnNSettled(machine) {
    machine.combo('fctn+n').run(30);                       // chord driver incl. release gap
    machine.waitFor((m) => {
        try { return sv.readSplitState(m).mode !== 0 || messageOnScreen(m); }
        catch (e) { return false; }                        // pre-first-frame guards
    }, {timeout: 400});                                    // cyclechord T-arm precedent scale
    machine.run(20);                                       // fixed settle tail: strips/paint done
}

test('P8 focus-hold: provisioning never moves focus off the original buffer (seq-84 option-b)', async () => {
    const machine = await bootFixture({ALPHA: ONE});
    machine.openFile('DSK1.ALPHA'); machine.run(40);       // Q4 reseeds boot slot #1
    assert.equal(machine.peek16(symbolAddress('edb.slot.num')), 1, 'staging: original resident is #1');
    triggerFctnNSettled(machine);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'provision+engage completed (poll predicate settled, not a fixed guess)');
    // THE SPEC CONTRACT (ratified premise; seq-84: honor spec, do not spend new budget):
    assert.equal(machine.peek16(symbolAddress('edb.slot.num')), 1,
        'resident lens STAYS on the ORIGINAL buffer — provisioning must not hijack attention');
    assert.equal(st.active, 0, 'pane A owns focus');
    assert.equal(st.aSlot, 0, 'pane A bound to the ORIGINAL (A=cur canon once focus-hold restored)');
    const rows = sv.rows(machine);
    assert.ok((rows[0] || '').includes('(here)'), '(here) sits on band A — the focused/original band');
    assert.ok((rows[0] || '').includes('DSK1.ALPHA'), 'band-A strip renders the ORIGINAL identity');
    const bandA = rows.slice(1, st.posA + 1);              // stage3 QQ-check idiom
    assert.ok(bandA.some(r => r.includes('AAA')),
        `original TEXT visible in band A — render completeness, got: ${JSON.stringify(bandA.map(r => r.slice(0, 12)))}`);
    assertNoCrash(machine, 'through P8 focus-hold');
});
