'use strict';
// Split-view DETACH lane — FCTN+N OPEN/CLOSE toggle pins (RED-FIRST against base b2ac9102).
//
// What this file pins (the owner's Jan-1-evening rulings of record, see
// scratch/splitview-detach/LANE-PREP.md §0 for the full design + supersession log):
//   T1  mode!=0 fresh press COLLAPSES the split (mode->0, strips gone, single-pane
//       geometry restored, survivor buffer == the focused slot). TODAY'S BASE fails
//       this leg by construction: the second press SWITCHES panes (stage-3 G1',
//       split.engine.asm:163-167) — mode stays 1 and active flips 0->1. That failure
//       IS the red receipt; it must flip green only on the retarget hunk.
//   T2  survivor-mechanism white-box: the expected survivor is DERIVED from the value
//       of tv.split.active read before the closing press (generic flag-driven
//       activation), not hardcoded to a slot identity. DEGENERACY DISCLOSURE (owner
//       ruling 3(b)): engage seeds active=0 and the cycle chord is deferred, so focus
//       can never leave pane A today — 'focused survives' is behaviourally identical
//       to 'A-slot survives'. This leg's dynamic proof is therefore STRUCTURAL: the
//       expectation would track a nonzero flag if one ever existed, and it catches an
//       any-hardcode-B (or hardcode-wrong-slot) implementation even under degeneracy.
//       The vacuous part (flag-always-0 equivalence class) is disclosed per house law
//       honesty rule rather than papered over.
//   T3  hold-flap guard across the engage/close boundary: raw keyboard-cell capture
//       (keyboard().columns idiom, input.cjs precedent) with PER-FRAME polling — a
//       hold must fire EXACTLY ONCE (fresh-press-only is structural via the bank-8
//       kb.repeat.key dedup, edk.key.repeat.asm:53-64). Frame-polling counts actual
//       transitions, so a broken dedup is caught deterministically mid-hold instead
//       of by end-parity luck. NEVER machine.press/combo on this leg (brief law:
//       press() hides event processing).
//   T4  refusal-interaction sanity: engage refusals (G4 single-buffer here) stay
//       honest and unchanged; toggle parity holds across three fresh presses
//       (close-from-engaged is ALWAYS legal, no new guards); and the close-under-
//       info-pane leg encodes the lane's ADVISORY LEAN (split.engine.asm G1' silent
//       skip applies to SWITCH semantics only; close is the escape hatch and WORKS
//       under the info/error pane — LANE-PREP.md §5 deviation disclosure). If the
//       orchestrator rules the other way, ONLY test T4e gets rewritten.
//
// House-rule compliance: user-producible states ONLY (fixtures ONE/TWO via the family's
// bootDisk idiom; info pane raised through the real save-all chord fctn+m per the
// errpane.test.cjs:189 producer). White-box reads assert, they never fabricate — zero
// memory pokes anywhere in this file. Bounded settle windows throughout (blink half-
// period ~15 frames measured; settles here are 30-40 frames, waits capped in frames).
//
// EXECUTION GATE: authored during the code-freeze prep phase; runs ONLY after the
// orchestrator's CODE-GO + harness GATE-CLEAR (arbitration position 3). Red-first
// expectations above describe CURRENT-base behaviour; run receipts come in code phase.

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

// Extra symbols this file resolves beyond the shared lib's split words.
const EXTRA = {
    fbTop: 'fb.top',
    fbTopPtr: 'fb.top.ptr',
    slotNum: 'edb.slot.num',
};
let addrCache = null;
function addrs() {
    if (!addrCache) {
        const extra = {};
        for (const [key, sym] of Object.entries(EXTRA)) {
            const a = symbolAddress(sym);
            if (a === null) throw new Error(`splitview.detach: symbol ${sym} missing from build/list`);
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

/** Fresh FCTN+N press through the standard chord driver (release gap included). */
function pressToggle(machine) {
    machine.combo('fctn+n').run(30);
}

function lensSlot(machine) {
    return machine.peek16(addrs().slotNum) - 1;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

/** Strip-tag/name extraction from a rendered strip row ('#N  NAME...'). */
function stripTag(rowText) {
    const m = /^\s*#\d+\s+(\S+)/.exec(rowText);
    return m ? m[1] : null;
}

// ---------------------------------------------------------------------------
// Raw keyboard-cell helpers (input.cjs setCell idiom, local per the file-isolation
// rule). Used ONLY by the frame-precision hold legs (T3): cells stay down across
// caller-driven run() calls, giving per-frame observation the press/combo wrappers
// hide behind their internal hold/release/gap choreography.
// ---------------------------------------------------------------------------
function fctnNCells(machine) {
    const {TIKey} = machine;
    return [TIKey.Fctn, TIKey.KeyN];
}
function cellsDown(machine, keys, down) {
    const columns = machine.keyboard().columns;
    for (const k of keys) columns[k.col][k.row] = down;
}
/** Hold the chord, poll mode+active EVERY frame for maxFrames; release at the end.
 *  Returns {states, transitions} — one state sample per polled frame plus the count
 *  of mode-value changes observed (the exactly-once evidence). */
function holdAndPoll(machine, maxFrames = 80) {
    const keys = fctnNCells(machine);
    const a = addrs();
    cellsDown(machine, keys, true);
    const states = [];
    let prevMode = machine.peek16(a.mode);
    let transitions = 0;
    for (let f = 0; f < maxFrames; f++) {
        machine.run(1);
        const cur = machine.peek16(a.mode);
        states.push({frame: f, mode: cur, active: machine.peek16(a.active)});
        if (cur !== prevMode) { transitions++; prevMode = cur; }
    }
    cellsDown(machine, keys, false);
    machine.run(20); // release settle (bounded)
    return {states, transitions};
}

// ---------------------------------------------------------------------------

test('T1 detach arrival: second fresh press collapses (mode=0, strips gone, single-pane restored)', async () => {
    const machine = await bootFixture();
    pressToggle(machine);                                   // ENGAGE
    const pre = sv.readSplitState(machine);
    assert.equal(pre.mode, 1, 'engaged baseline for the detach pin');
    assert.equal(pre.active, 0, 'pane A owns focus after engage (ruling seed)');
    const survivorExpected = pre.active === 0 ? pre.aSlot : pre.bSlot;
    assert.ok(rowsHaveStrip(machine, 0), 'strip A present while engaged');

    pressToggle(machine);                                   // CLOSE (red today: switches)
    const post = sv.readSplitState(machine);

    assert.equal(post.mode, 0,
        'RED RECEIPT (base): today the second press SWITCHES (mode stays 1, active flips) ' +
        '— the owner ruling turns FCTN+N into open/close, so mode MUST clear');
    assert.equal(post.errorVisible, pre.errorVisible, 'close raises no hint of its own');

    // Strips gone: row 0 carries no split tag and no '(here)' marker any more.
    const rows = sv.rows(machine);
    assert.ok(!rows[0].includes('(here)'), 'no (here) marker survives the collapse');
    // A2-precedent instrument correction (worker6 green mission, Jan 2):
    // ORIGINAL assert preserved below — it was MIS-SPECIFIED: it forbade
    // /^\s*#\d+\s/ on row 0, but the CLASSIC mode-0 top line WEARS exactly
    // that tenant ('#N DSK1.NAME' + right-zone count — diag-1 REPORT §1.2;
    // measured post-fix row 0: '#2 DSK1.TWO ... 30'). The corrected
    // instrument asserts the POSITIVE classic tenant for the survivor,
    // keeping vacuity: strip residue still fails the '(here)' check above;
    // a wrong-survivor view fails the name check here; the leg's remaining
    // asserts (geometry words, survivor slot, content, no-crash) unchanged.
    // ORIGINAL: assert.ok(!/^\s*#\d+\s/.test(rows[0]),
    //   `row 0 must be classic chrome again, got ${JSON.stringify(rows[0])}`);
    assert.ok(/#\d+\s+DSK1\.TWO/.test(rows[0]),
        `row 0 must wear the CLASSIC top-line tenant for the survivor (#N DSK1.TWO), got ${JSON.stringify(rows[0])}`);

    // Single-pane geometry restored (mirror fully unstaged — unstage contract).
    assert.equal(post.wxyoff, 0, 'cursor-TAT mirror offset unstaged');
    assert.equal(post.dstoff, 0, 'dump-dst mirror offset unstaged');
    assert.equal(post.budlim, post.scrrows, 'render bound back to the plain window');
    // A2-precedent instrument correction #2 (worker6 green mission, Jan 2):
    // ORIGINAL compare preserved below — MIS-SPECIFIED: fb.top is the EQUATE
    // >d000 (equ.asm:1024 'Frame buffer'), NOT a RAM word; peeking it as an
    // address compares apples to oranges (measured even on clean pre-engage
    // boot: the two never match). The TRUE unstage contract: fb.top.ptr (the
    // fb.struct head word, equ.asm:443) holds the frame-buffer pointer again
    // (>d000) after collapse — while STAGED it legitimately carries the
    // engine lens shift (stage3b header), so this equality IS the unstage
    // proof. Vacuity kept: any residual staging/leftover pointer fails here.
    // ORIGINAL: assert.equal(machine.peek16(addrs().fbTopPtr), machine.peek16(addrs().fbTop),
    //              'image base pointer back at fb.top');
    assert.equal(machine.peek16(addrs().fbTopPtr), 0xd000,
                 'image base pointer back at the frame buffer (>d000, equ.asm:1024)');

    // Survivor buffer == the focused slot's buffer, still resident and painted.
    assert.equal(lensSlot(machine), survivorExpected, 'lens rests on the survivor slot');
    assert.ok(rows.some(r => r.includes('AAA') || r.includes('BBB')),
              'survivor buffer content visible after the collapse');
    assertNoCrash(machine, 'after the collapse chord');
});

function rowsHaveStrip(machine, row) {
    const r = sv.rows(machine)[row];
    return typeof r === 'string' && (/^\s*#\d+\s/.test(r) || r.includes('(here)'));
}

test('T2 survivor mechanism: expected survivor derived from tv.split.active, generically', async () => {
    // White-box derivation leg (NOT a poke): read the flag, compute the survivor the
    // ENGINE is ruled to activate, then verify lens + screen landed there. Under
    // today's degeneracy (cycle chord deferred, active pinned 0) the derivation
    // collapses to the A slot — disclosed vacuity above; the leg still kills any
    // wrong-slot/hardcode-B implementation because today's switch moves the lens to
    // bSlot while the flag-derived expectation stays on aSlot.
    const machine = await bootFixture();
    pressToggle(machine);                                   // ENGAGE
    const pre = sv.readSplitState(machine);
    assert.equal(pre.mode, 1);
    assert.equal(pre.active, 0, 'degeneracy precondition: focus seeded on pane A');

    const preRows = sv.rows(machine);
    const activeName = stripTag(preRows[0]);                // '#N  NAME' on strip A
    const otherName = stripTag(preRows[pre.posA + 1]);      // strip B
    assert.ok(activeName, `strip A must render a name, got ${JSON.stringify(preRows[0])}`);
    assert.ok(otherName, `strip B must render a name, got ${JSON.stringify(preRows[pre.posA + 1])}`);
    assert.notEqual(activeName, otherName, 'two distinct fixtures bound');

    const expectedSurvivor = pre.active === 0 ? pre.aSlot : pre.bSlot;

    pressToggle(machine);                                   // CLOSE
    const post = sv.readSplitState(machine);
    assert.equal(post.mode, 0, 'collapse happened (shared red receipt with T1)');
    assert.equal(lensSlot(machine), expectedSurvivor,
        'survivor == the slot the tv.split.active VALUE selects (flag-driven, generic)');

    // Screen-level survivor proof keyed to the RENDERED names, never to slot numbers:
    // the survivor's fixture name persists; the torn-down pane's content is gone.
    const rows = sv.rows(machine);
    const text = rows.join('\n');
    assert.ok(text.includes(activeName),
              `survivor buffer (${activeName}) must remain on screen after close`);
    assert.ok(!text.includes(otherName),
              `torn-down pane's buffer (${otherName}) must NOT occupy the single view`);
    assertNoCrash(machine, 'through the survivor check');
});

test('T3 hold-flap guard: held N across the engage/close boundary fires exactly once per press', async () => {
    // Frame-accurate raw-cell capture (NEVER combo/press on this leg). Polling counts
    // ACTUAL mode transitions: engage fires on the first processed frame of hold #1
    // and every subsequent held frame must be swallowed by the kb.repeat.key dedup;
    // same contract for the collapse on hold #2. A flapping engine shows transition
    // counts > 1 deterministically here — no parity luck involved.
    const machine = await bootFixture();

    // Hold #1 from clean state: exactly one 0->1 transition (engage), then quiet.
    const hold1 = holdAndPoll(machine);
    assert.equal(hold1.transitions, 1,
                 `hold #1 must fire exactly once (got ${hold1.transitions} mode ` +
                 `transitions: ${JSON.stringify(hold1.states.filter(s => s.frame < 5))}...)`);
    assert.equal(hold1.states[hold1.states.length - 1].mode, 1, 'still engaged after hold #1');
    assert.equal(sv.readSplitState(machine).active, 0, 'no flap moved focus');

    // Hold #2 from engaged state: exactly one 1->0 transition (collapse), then quiet.
    const hold2 = holdAndPoll(machine);
    assert.equal(hold2.transitions, 1,
                 `hold #2 must fire exactly once across the close branch (got ` +
                 `${hold2.transitions} transitions)`);
    assert.equal(hold2.states[hold2.states.length - 1].mode, 0, 'collapsed once, stayed collapsed');

    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 0);
    assert.equal(st.wxyoff, 0, 'geometry unstaged after the held-cycle close');
    assertNoCrash(machine, 'through both held chords');
});

test('T4 refusal interaction: single-buffer dead-end REPLACED BY PROVISIONING; close always legal; toggle parity', async () => {
    // (a) AMENDED under the owner-commissioned AUTO-SECOND-PANE feature
    // (delegations/split-auto-second/, merged spine incl. splitview.autoSecond suite):
    // the G4 single-buffer dead-end refusal is exactly what the commission REMOVES —
    // one buffer + any free ring slot now provisions and engages. The refusal surface
    // itself survives STRUCTURALLY for the truly-stuck class (limit reached / all
    // slots allocated), pinned in splitview.autoSecond P3 (FILES=1). This block is
    // the coexistence witness: provisioning leaves the editor fully usable.
    {
        const machine = await bootFixture({ONE});
        pressToggle(machine);
        const st = sv.readSplitState(machine);
        assert.equal(st.mode, 1, 'single-buffer disk now provisions the next free slot and engages');
        assert.ok(rowsHaveStrip(machine, 0), 'split strips stand after auto-provisioning');
        machine.alphaLock(true).type('QQ').run(20);
        assert.ok(sv.rows(machine).slice(1, geom.scrrowsMax).some(r => r.includes('QQ')),
                  'editor still accepts typing after auto-provisioning');
        assertNoCrash(machine, 'after the provisioning chord');
    }

    // (b) Toggle parity matrix: three fresh presses from clean state = engage,
    // close, engage. Close-from-engaged is ALWAYS legal (no new guards ride the
    // retarget), and quick re-presses pass the release-clear dedup by construction.
    {
        const machine = await bootFixture();
        pressToggle(machine);
        assert.equal(sv.readSplitState(machine).mode, 1, 'press 1 engages');
        pressToggle(machine);
        assert.equal(sv.readSplitState(machine).mode, 0, 'press 2 closes');
        pressToggle(machine);
        const st = sv.readSplitState(machine);
        assert.equal(st.mode, 1, 'press 3 re-engages (toggle semantics intact)');
        assert.equal(st.active, 0, 're-engage reseeds focus on pane A');
        assert.ok(rowsHaveStrip(machine, 0), 'strips stand again after the re-engage');
        assertNoCrash(machine, 'through the three-press parity matrix');
    }

    // (c) T4e — close UNDER the info pane. Producer: save-all chord fctn+m raises the
    // info pane (errpane.test.cjs:189 idiom, user-producible). THIS LEG ENCODES THE
    // LANE'S ADVISORY LEAN (LANE-PREP.md §5): the ratified G1' silent skip guarded
    // SWITCH semantics; the owner's close is the escape hatch and must WORK under the
    // pane. It fails red on base (silent skip leaves mode 1). If the orchestrator
    // rules symmetric-silent instead, rewrite ONLY this block.
    {
        const machine = await bootFixture();
        pressToggle(machine);                               // engage FIRST
        assert.equal(sv.readSplitState(machine).mode, 1, 'engaged baseline');
        machine.combo('fctn+m').run(150);                   // save-all -> info pane up
        const paneUp = sv.readSplitState(machine);
        assert.notEqual(paneUp.errorVisible, 0, 'info pane raised by the save-all chord');
        assert.equal(paneUp.mode, 1, 'save-all does not disturb the split');

        pressToggle(machine);                               // close under the pane
        const post = sv.readSplitState(machine);
        assert.equal(post.mode, 0,
            'ADVISORY-LEAN LEG: close must work under the info pane (escape hatch) — ' +
            'base silently skips (G1\' error gate)');
        assert.equal(post.wxyoff, 0, 'mirror unstaged even when closed under the pane');
        assert.equal(post.dstoff, 0, 'mirror unstaged even when closed under the pane');
        assertNoCrash(machine, 'closing under the info pane');
    }
});