'use strict';
// Open-into-buffer prompt machinery + skip-by-default open flow
// (open-flow-autoslot lane; supersedes the stage-2b two-step default,
// WIP §6 shape ii - the user-approved spec promotes the skip from
// "ENTER inside step 2" to "no step 2 by default").
//
// Contract under test:
//   - ENTER at step 1 (id.dialog.open) ALWAYS chains straight into the
//     >ffff auto load (dedupe + first-free carve) - the "Load into
//     buffer" picker never raises on this path, pristine or not. The
//     D2 confirm-replace machinery is unreachable here BY CONSTRUCTION:
//     parm7 >ffff is canonicalised by fm.loadfile.slot before prepare's
//     0z, and _edb.file.claim (the only writer of a specific slot state)
//     sits behind prepare's explicit-target branch, which the normal
//     flow never takes; edb.table.alloc scans for state==0 only.
//   - FCTN/B inside the Open dialog raises the picker EXPLICITLY
//     (edk.act.cmdb.load.pick -> bank-9 raise). Everything past the
//     raise is unchanged stage-2b machinery:
//       bare ENTER      -> auto target (spec §6: dedupe + first-free;
//                          never confirms by definition)
//       digit 1-9 / 0   -> explicit slot (#10 for '0'), parsed via the
//                          resident tv.uint16.pack (goto precedent)
//       occupied target -> "Buffer in use" confirm; ENTER is a TRUE
//                          same-slot replace (owner ruling): the target
//                          is released FIRST through the M2.4 teardown,
//                          then the file loads INTO the freed slot - the
//                          proven takeover shape, now unconditional on
//                          table fullness (the old not-full beside-load
//                          landed beside and freed the target afterwards;
//                          wip-loadbufdiag REPORT.md §4.1)
//       F9              -> cancel everything, editor untouched
//       invalid char    -> error-stay: prompt survives for a correction
//   - Full-table routing (owner decision, option A - the deferred T1
//     follow-up lane): when the configured cap (edb.table.limit,
//     STEVCFG FILES; boot default edb.table.max) is reached, every
//     entry flow that funnels through edb.file.prepare's fail.noslot
//     (Open-dialog bare ENTER, Recent-files pick, Favorites pick) is
//     ROUTED INTO THIS PICKER with the picked file staged, instead of
//     the dead-end 'Too many files.' pane:
//       fresh open under a full table -> the prompt raises (the same
//         staging+raise plumbing edk.act.cmdb.load.pick uses);
//       digit -> occupied slot -> confirm -> ENTER under a full table
//         completes as a SAME-SLOT TAKEOVER (release the outgoing slot
//         first via the M2.4 teardown, then load into it - a beside
//         load needs a free slot to coexist and there is none);
//       bare ENTER (auto) under a full table -> error-stay: the prompt
//         SURVIVES with an honest message (no silent re-raise loop);
//       F9 cancels cleanly, pending RAM stays clean.
//     'Index full.' (SAMS-pool exhaustion, fail.out) is a DIFFERENT
//     failure and keeps its own path untouched.
// Observables: the resident mirror edb.slot.num (>ada4), the top status
// line, Ctrl+digit buffer jumps, the white-box FCB slot states, and the
// absence of the CPU crash screen.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
const DELTA = ['DELTA LINE ONE', 'DELTA LINE TWO'];

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

/** Resident mirror of the active slot number (edb.slot.num, >ada4). */
function slotNum(machine) {
    const address = symbolAddress('edb.slot.num');
    assert.notEqual(address, null, 'edb.slot.num is not in build/list.');
    return machine.peek16(address);
}

/** The Load-into-Buffer selection word (Item A default-select lane pin). */
function selVar(machine) {
    const address = symbolAddress('cmdb.dialog.var');
    assert.notEqual(address, null, 'cmdb.dialog.var is not in build/list.');
    return machine.peek16(address);
}

/** White-box: number of in-use FCB slots (SAMS page >1f, state >ffff).
 *  Same idiom as the multifile suite's countInUse. Used instead of the
 *  Ctrl+digit chord for coexistence checks: post-prompt-load chord jumps
 *  currently misreport the FIRST buffer's identity ("[New file]"), a
 *  documented v1 gap - the table itself stays intact. */
function slotsInUse(machine) {
    const ram = machine.memory().sams.ram;
    let n = 0;
    for (let i = 0; i < 10; i++) {
        const b = 0x1f000 + 8 + i * 256;
        if (((ram[b + 248] << 8) | ram[b + 249]) === 0xffff) n++;
    }
    return n;
}

/** The catalog navigation must not leave the CPU crash screen. */
function noCrash(machine, label) {
    assert.ok(!/crash/i.test(machine.text()),
                `${label} crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
}

function promptUp(machine) {
    return /Load into buffer/.test(machine.text());
}

function confirmUp(machine) {
    return /Buffer in use/.test(machine.text());
}

/** Type a filename into the Open dialog and submit with ENTER. Under
 *  skip-by-default this straight-loads: the picker must NOT raise. */
function submitStraight(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    machine.run(60);
    return machine;
}

/** Type a filename, then raise the picker EXPLICITLY with the FCTN/B
 *  chord (the opt-in inverse of the straight-load). Returns once the
 *  raise has settled. */
function raisePicker(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.combo('fctn+b').run(60);
    return machine;
}

/** Poll until the top status line starts with the loaded file's name. */
function waitLoaded(machine, name, {timeout = 6000} = {}) {
    const wanted = String(name).toUpperCase();
    const deadline = Date.now() + timeout;
    for (;;) {
        if (topLineContent(machine).toUpperCase().startsWith(wanted)) return machine;
        assert.ok(Date.now() < deadline,
                  `loading ${name} timed out; screen:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
        machine.run(10);
    }
}

/** Open a file through the default (ENTER) path and REQUIRE that no
 *  prompt raised - the skip-by-default core assertion. */
function openAuto(machine, name) {
    submitStraight(machine, name);
    assert.ok(!promptUp(machine),
              `skip-by-default violated: opening ${name} raised the prompt:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
    return waitLoaded(machine, name);
}

test('a pristine boot straight-loads without raising the prompt', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    machine.waitForText('ALPHA LINE ONE', {timeout: 1000});
    noCrash(machine, 'pristine straight-load');
});

test('skip-by-default: a non-pristine open ALSO straight-loads; ENTER never raises the picker', () => {
    // Deliberate flip of the old stage-2b expectation ("the second open
    // raises the prompt"): the user-approved spec makes the second step
    // optional, so a plain ENTER from any state chains into the >ffff
    // auto load - dedupe + first-free carve, no prompt, no confirm.
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    const firstSlot = slotNum(machine);

    openAuto(machine, 'DSK1.BETA');
    assert.ok(!confirmUp(machine), 'the auto target is free by definition - no confirm can arise');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.notEqual(slotNum(machine), firstSlot,
                    'auto must carve a distinct slot, not clobber #1');
    assert.equal(slotsInUse(machine), 2,
                 'ALPHA and BETA must both stay allocated (white-box)');
    machine.combo('ctrl+1').run(60);
    assert.match(topLineContent(machine), /ALPHA/,
                 'the Ctrl+digit chord must reach buffer #1 (ALPHA)');
    noCrash(machine, 'skip-by-default straight-load');
});

test('FCTN/B raises the picker; bare ENTER inside it auto-carves alongside', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    const firstSlot = slotNum(machine);

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine), 'the explicit chord must raise the prompt');

    machine.press('enter').run(30);
    // Spec §6 (unchanged inside the prompt): bare ENTER = auto (dedupe
    // + first-free). The first free slot is #2 here, so no confirm can
    // arise - and both files live on.
    assert.ok(!confirmUp(machine), 'an auto target is free by definition');
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.notEqual(slotNum(machine), firstSlot,
                    'auto must carve a distinct slot, not clobber #1');
    assert.equal(slotsInUse(machine), 2,
                 'ALPHA and BETA must both stay allocated (white-box)');
    machine.combo('ctrl+1').run(60);
    assert.match(topLineContent(machine), /ALPHA/,
                 'the Ctrl+digit chord must reach buffer #1 (ALPHA)');
    noCrash(machine, 'chord raise + bare-ENTER auto-carve');
});

test('a digit at an occupied slot confirms; ENTER replaces in the SAME slot', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('1').run(5);            // buffer #1 = where ALPHA sits
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'an occupied target must raise the confirm');
    machine.press('enter').run(30);      // discard-and-proceed (true replace)
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.ok(!/ALPHA LINE/.test(machine.text()),
              'the confirmed outgoing buffer must be gone');
    assert.match(topLineContent(machine), /BETA/,
                 'the view must show the incoming buffer after the replace');
    // True same-slot replace (owner ruling): the landing IS the target.
    assert.equal(slotNum(machine), 1,
                 'the confirmed replace must land in the targeted slot #1');
    assert.equal(slotsInUse(machine), 1,
                 'replace semantics: ALPHA released, BETA claimed its slot - no growth');
    noCrash(machine, 'confirm-replace (same-slot)');
});

test('a digit targets a free slot and both files stay open', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('2').run(5);
    machine.press('enter').run(30);
    assert.ok(!confirmUp(machine), 'a free slot must not raise the confirm');
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), 2, 'the digit must target slot #2');

    // Coexistence: both buffers stay allocated (white-box), and the
    // Ctrl+digit chord still reaches buffer #1 - the deferred-close
    // sentinel fix keeps slot 0 intact on every proceed path.
    assert.equal(slotsInUse(machine), 2,
                 'ALPHA and BETA must both stay allocated (white-box)');
    machine.combo('ctrl+1').run(60);
    assert.match(topLineContent(machine), /ALPHA/,
                 'ALPHA must survive alongside BETA');
    noCrash(machine, 'digit targeting');
});

test('F9 cancels: prompt gone, editor keeps its file, pending RAM stays clean', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    const heldSlot = slotNum(machine);

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine), 'F9 must dismiss the prompt');
    assert.ok(!confirmUp(machine));
    assert.match(topLineContent(machine), /ALPHA/, 'the cancel must leave the editor untouched');
    assert.equal(slotNum(machine), heldSlot);
    noCrash(machine, 'F9 cancel');

    // State hygiene: init-on-entry means a LATER prompt still parses
    // cleanly. (The later raise comes through the chord - the plain
    // ENTER path now straight-loads by design.)
    raisePicker(machine, 'DSK1.GAMMA');
    assert.ok(promptUp(machine), 'a later chord must still raise the prompt');
    machine.type('3').run(5);
    machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.GAMMA');
    machine.waitForText('GAMMA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), 3);
    noCrash(machine, 'post-cancel prompt hygiene');
});

test('invalid input keeps the prompt alive (error-stay v1)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('x').run(5);
    machine.press('enter').run(30);
    assert.ok(promptUp(machine), 'an invalid character must not dismiss the prompt');
    assert.ok(!/loaded|BETA LINE/i.test(topLineContent(machine)),
              'invalid input must not load anything');
    noCrash(machine, 'invalid-input error-stay');

    // Recovery: cancel and reopen works (pending state never corrupted).
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine));
    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('2').run(5);
    machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.BETA');
    noCrash(machine, 'recovery after invalid input');
});

// ===================================================================
// Full-table routing (owner decision, option A): the configured cap is
// reached -> choosing/opening a file routes into the Load-into-buffer
// picker instead of the dead-end 'Too many files.' pane. The cap is
// config-driven (STEVCFG FILES -> edb.table.limit, boot default
// edb.table.max); these tests LOWER the runtime cap by poking the
// resident word so the table fills fast, and read the cap back rather
// than hardcoding any count.
// ===================================================================

const LIMIT_ADDR_CACHE = {};
function limitAddress() {
    if (!LIMIT_ADDR_CACHE.addr) {
        LIMIT_ADDR_CACHE.addr = symbolAddress('edb.table.limit');
        assert.notEqual(LIMIT_ADDR_CACHE.addr, null,
                        'edb.table.limit is not in build/list.');
    }
    return LIMIT_ADDR_CACHE.addr;
}

/** Lower the runtime cap (edb.table.limit) so the table fills fast.
 *  The word is seeded at boot from the config; poking it afterwards
 *  overrides the seed for this session only. */
function setTableCap(machine, n) {
    machine.poke16(limitAddress(), n);
    assert.equal(machine.peek16(limitAddress()), n, 'the cap poke must stick');
}

/** White-box: the filename staged for the prompt. loadbuf.pending.desc
 *  points at heap.top, which carries the [len][path] descriptor copied
 *  from the command line by both edk.act.cmdb.load and
 *  edk.act.cmdb.load.pick. Null when no session is pending. */
function stagedName(machine) {
    const descAddr = symbolAddress('loadbuf.pending.desc');
    assert.notEqual(descAddr, null, 'loadbuf.pending.desc is not in build/list.');
    const p = machine.peek16(descAddr);
    if (!p) return null;
    const len = machine.peek8(p);
    let s = '';
    for (let i = 1; i <= len; i++) s += String.fromCharCode(machine.peek8(p + i));
    return s;
}

/** Fill the table to the current cap: each distinct file straight-loads
 *  until every slot below the cap is in use. (The first open may ride
 *  the Q4 [New file] reuse; the count still climbs per distinct file.) */
function fillToCap(machine, files) {
    const cap = machine.peek16(limitAddress());
    for (const f of files) {
        submitStraight(machine, f);
        waitLoaded(machine, f);
    }
    assert.equal(slotsInUse(machine), cap,
                 `fill: expected the cap (${cap}) of slots in use`);
    return machine;
}

test('full table: Open bare-ENTER routes into the picker with the file staged', () => {
    const machine = boot({ALPHA, BETA, GAMMA, DELTA});
    setTableCap(machine, 3);
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);

    // Regression guard inside the setup: the auto-chain carved WITHOUT
    // the picker while slots remained (contract line 1).
    // Today's behaviour (red baseline): the >ffff auto load dies in
    // prepare's fail.noslot with the bare 'Too many files.' pane.
    submitStraight(machine, 'DSK1.DELTA');
    assert.ok(promptUp(machine),
              `full-table open must route into the picker, not the error pane:\n${machine.text().split('\n').slice(0, 10).join('\n')}`);
    assert.equal(stagedName(machine), 'DSK1.DELTA',
                 'the routed picker must stage the picked file');
    assert.equal(slotsInUse(machine), 3, 'the failed open must allocate nothing');
    noCrash(machine, 'full-table reroute (Open ENTER)');
});

test('full table: digit->occupied->confirm completes as a same-slot takeover', () => {
    const machine = boot({ALPHA, BETA, GAMMA, DELTA});
    setTableCap(machine, 3);
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);
    // Slot layout after the fill: #1 ALPHA (Q4-reused boot slot 0),
    // #2 BETA, #3 GAMMA - all occupied, table at the cap.

    submitStraight(machine, 'DSK1.DELTA');
    assert.ok(promptUp(machine), 'the routed picker must be up');
    machine.type('1').run(5);            // buffer #1 = ALPHA (occupied)
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'an occupied target must raise the confirm');
    machine.press('enter').run(30);      // discard-and-proceed

    // Crux outcome (ii): under a FULL table the beside-load has no free
    // slot to coexist in, so the replace must take over the target slot
    // itself - release it first (M2.4 teardown), then load into it.
    waitLoaded(machine, 'DSK1.DELTA');
    machine.waitForText('DELTA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), 1,
                 'the takeover must land in the digit-targeted slot #1');
    assert.ok(!/ALPHA LINE/.test(machine.text()),
              'the confirmed outgoing buffer must be gone');
    assert.equal(slotsInUse(machine), 3,
                 'the slot count must stay stable at the cap (takeover, not growth)');
    // Editability smoke: the replaced buffer accepts typing.
    machine.type('ZZZ').run(20);
    assert.match(machine.text(), /ZZZ/, 'the takeover buffer must be editable');
    noCrash(machine, 'full-table same-slot takeover');
});

// Owner-hardware repro (decayed into the matrix as the mandatory case):
// FCTN-B chord -> digit at an occupied (here DIRTY) slot -> confirm ENTER.
// Pre-fix, under a full table this left the user with BOTH a cleared slot
// AND the 'Too many files.' pane (the deferred close ran after the failed
// beside-load; with the target active, close case B also jumped the editor
// to the next in-use slot). Post-fix the same-slot takeover must complete:
// activation lands on the TRUE target, nothing errors, count stays at cap.
test('full table: chord + dirty occupied target + confirm completes the takeover (owner repro)', () => {
    const machine = boot({ALPHA, BETA, GAMMA, DELTA});
    setTableCap(machine, 3);

    // Seed a DIRTY buffer: load ALPHA (Q4-reuses boot slot #1) and type.
    submitStraight(machine, 'DSK1.ALPHA');
    waitLoaded(machine, 'DSK1.ALPHA');
    machine.type('EDITME').run(20);

    // Fill to the cap (the opens snapshot the dirty row - edits preserved).
    submitStraight(machine, 'DSK1.BETA');
    waitLoaded(machine, 'DSK1.BETA');
    submitStraight(machine, 'DSK1.GAMMA');
    waitLoaded(machine, 'DSK1.GAMMA');
    assert.equal(slotsInUse(machine), 3, 'the table must be at the cap');

    // The owner's exact shape: explicit chord raise (works under a full
    // table today and after the fix), digit at the occupied dirty #1,
    // confirm ENTER.
    raisePicker(machine, 'DSK1.DELTA');
    assert.ok(promptUp(machine), 'the chord must raise the picker under a full table');
    machine.type('1').run(5);              // #1 = ALPHA (occupied, was dirty)
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine),
              'the occupied target must raise the confirm (D2 gates clean AND dirty)');
    machine.press('enter').run(60);        // discard-and-proceed

    // The takeover must COMPLETE: DELTA lands in the true target #1, the
    // confirmed-outgoing content is gone, no dead-end error survives, and
    // the count stays stable at the cap.
    waitLoaded(machine, 'DSK1.DELTA');
    machine.waitForText('DELTA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), 1,
                 'activation must land on the TRUE target slot, not the next in-use one');
    assert.ok(!/ALPHA LINE|EDITME/.test(machine.text()),
              'the confirmed outgoing buffer (and its edits) must be gone');
    assert.ok(!/Too many files/i.test(machine.text()),
              'a completed replace must not leave the dead-end error pane');
    assert.equal(slotsInUse(machine), 3,
                 'the slot count must stay stable at the cap (takeover, not growth)');
    noCrash(machine, 'owner-repro takeover (chord, dirty target, full table)');
});

test('full table: F9 cancels the routed prompt cleanly and state recovers', () => {
    const machine = boot({ALPHA, BETA, GAMMA, DELTA});
    setTableCap(machine, 3);
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);
    const heldSlot = slotNum(machine);

    submitStraight(machine, 'DSK1.DELTA');
    assert.ok(promptUp(machine), 'the routed picker must be up');
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine), 'F9 must dismiss the routed prompt');
    assert.ok(!confirmUp(machine));
    assert.match(topLineContent(machine), /GAMMA/, 'the cancel must leave the editor untouched');
    assert.equal(slotNum(machine), heldSlot);
    assert.equal(slotsInUse(machine), 3, 'the cancel must allocate/release nothing');
    const inflightAddr = symbolAddress('loadbuf.inflight');
    if (inflightAddr) {
        assert.equal(machine.peek16(inflightAddr), 0,
                     'a cancelled session must leave no in-flight marker');
    }
    assert.equal(stagedName(machine), null, 'cancel must clear the staged descriptor');

    // Recovery: a LATER routed open still works through clean state.
    submitStraight(machine, 'DSK1.DELTA');
    assert.ok(promptUp(machine), 'a later full-table open must still route');
    machine.press('f9').run(30);
    noCrash(machine, 'full-table F9 cancel + recovery');
});

// Contract history (Item A / default-select lane rewrite): this test used
// to pin the sentinel-era flow - bare ENTER on a full table staged the
// AUTO (>ffff) target, prepare failed noslot, and the fail_full tail kept
// the prompt alive with the honest 'No free buffers' hint (txt.hint.
// loadbuf3). Under the owner's default-select ruling a fresh raise ALWAYS
// carries a highlight - with every slot occupied the fallback is row #1 -
// and ENTER FOLLOWS THE HIGHLIGHT through the occupancy gate, so bare
// ENTER now reaches the D2 confirm-replace instead. Disposition of the
// old route: fail_full / txt.hint.loadbuf3 become DEFENCE-ONLY (they can
// no longer arise on any user-producible path through this dialog; the
// string-wording decision rides the C1 pass in data.dialogs.asm).
// Digit-target gating under a full table keeps its own coverage in
// freeAHistoryEntryViaTakeover below - the old test's trailing digit leg
// is retired here, not lost.
test('full table: bare ENTER follows the default highlight into the D2 confirm-replace', () => {
    const machine = boot({ALPHA, BETA, GAMMA, DELTA});
    setTableCap(machine, 3);
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);

    submitStraight(machine, 'DSK1.DELTA');
    assert.ok(promptUp(machine), 'the routed picker must be up');

    // Item A: every slot occupied -> the fresh raise pre-highlights row #1.
    assert.equal(selVar(machine), 0,
                 'a full table must pre-highlight row #1 (owner default-select ruling)');

    // Nothing happens before the user answers - no silent allocation, no
    // load, no loop (the old test's anti-silent-loop intent survives):
    assert.ok(!confirmUp(machine), 'the confirm may only arise from an explicit ENTER');
    assert.equal(slotsInUse(machine), 3);
    assert.ok(!/DELTA/i.test(topLineContent(machine)),
              'nothing may load while the prompt waits for the answer');

    // Bare ENTER follows the highlighted occupied row #1 through the
    // occupancy gate -> the D2 confirm appears; the prompt survives up to
    // the answer (no silent re-route).
    machine.press('enter').run(40);
    assert.ok(promptUp(machine),
              `the prompt must SURVIVE up to the confirm answer:\n${machine.text().split('\n').slice(0, 10).join('\n')}`);
    assert.ok(confirmUp(machine), 'the highlighted occupied row must raise the D2 confirm');

    // Confirm ENTER: the #179 same-slot replace consumes the target - the
    // outgoing buffer is released and DELTA lands IN slot #1 itself.
    machine.press('enter').run(60);
    waitLoaded(machine, 'DSK1.DELTA');
    machine.run(120);
    assert.ok(!promptUp(machine) && !confirmUp(machine), 'the confirmed replace must dismiss both panes');
    assert.equal(slotsInUse(machine), 3, 'replace semantics: the slot count stays at the cap');
    assert.equal(slotNum(machine), 1, 'the replaced buffer becomes active slot #1');
    // White-box: slot #0 itself holds DELTA (true same-slot replace).
    const ram = machine.memory().sams.ram;
    const b = 0x1f000 + 8;
    const len = ram[b + 38];
    let name0 = '';
    for (let k = 0; k < len && k < 80; k++) name0 += String.fromCharCode(ram[b + 39 + k]);
    assert.match(name0.trim(), /DELTA/, 'FCB slot 0 must hold the incoming file after the replace');
    noCrash(machine, 'full-table default-highlight confirm-replace');
});

// Shared setup for the picker-routing tests: fill the table to the cap,
// then route DELTA in as a SAME-SLOT takeover of #3 (GAMMA). GAMMA leaves
// the table but stays in the history (cfg.hist.add records every successful
// load); the slot count stays at the cap. The result: a genuine
// not-open-in-memory history entry (GAMMA) while the table stays full -
// picking it must hit fail.noslot and route, not the dedupe switch.
// (A save-based seeding does NOT work: saving renames the resident buffer,
// so the history entry stays open under its new name and dedupes.)
function freeAHistoryEntryViaTakeover(machine) {
    submitStraight(machine, 'DSK1.DELTA');
    assert.ok(promptUp(machine), 'the routed picker must be up');
    machine.type('3').run(5);              // #3 = GAMMA
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'an occupied target must raise the confirm');
    machine.press('enter').run(60);
    waitLoaded(machine, 'DSK1.DELTA');
    assert.equal(slotsInUse(machine), 3, 'the takeover keeps the table at the cap');
}

test('full table: the Recent-files picker selection routes identically', () => {
    const machine = boot({ALPHA, BETA, GAMMA, DELTA});
    setTableCap(machine, 3);
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);
    freeAHistoryEntryViaTakeover(machine);

    // ^Y opens Recent files; the list runs most-recent-first:
    // DELTA (just loaded, still open -> would dedupe-switch), GAMMA
    // (closed by the takeover, NOT open), ... One 'down' lands on GAMMA.
    // ENTER goes through edk.act.cmdb.load - the same shared chain the
    // Open dialog uses - so the full table must route it into the picker.
    machine.combo('ctrl+y').run(60);
    machine.press('down').run(30);         // selection: DELTA -> GAMMA
    machine.press('enter').run(90);
    assert.ok(promptUp(machine),
              `a full-table Recent pick must route into the picker:\n${machine.text().split('\n').slice(0, 10).join('\n')}`);
    const staged = stagedName(machine);
    assert.ok(staged && /GAMMA/i.test(staged),
              `the picker must stage the recent pick (got ${JSON.stringify(staged)})`);
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine));
    assert.equal(slotsInUse(machine), 3);
    assert.match(topLineContent(machine), /DELTA/, 'the cancel leaves the editor on DELTA');
    noCrash(machine, 'full-table Recent-files routing');
});

test('full table: the Favorites picker selection routes identically', () => {
    const machine = boot({ALPHA, BETA, GAMMA, DELTA});
    setTableCap(machine, 3);
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);
    freeAHistoryEntryViaTakeover(machine);

    // White-box seeding: the interactive flag flow (^K on a catalog pick)
    // needs catalog-browsing choreography; the ROUTING under test is the
    // dialog's ENTER -> edk.act.cmdb.load chain, which is identical to the
    // Recent-files binding (data.keymap.actions.asm: id.dialog.fav ENTER).
    // Seed cfg.fav's RAM list directly: one 62-byte entry, [len][path].
    const favCount = symbolAddress('cfg.fav.count');
    const favList = symbolAddress('cfg.fav.list');
    assert.notEqual(favCount, null, 'cfg.fav.count is not in build/list.');
    assert.notEqual(favList, null, 'cfg.fav.list is not in build/list.');
    const path = 'DSK1.GAMMA';
    machine.poke8(favList, path.length);
    for (let i = 0; i < path.length; i++) machine.poke8(favList + 1 + i, path.charCodeAt(i));
    machine.poke16(favCount, 1);

    // FCTN-Y opens Favorites; the single entry is the selection; ENTER
    // must route through the same central reroute.
    machine.combo('fctn+y').run(60);
    machine.press('enter').run(90);
    assert.ok(promptUp(machine),
              `a full-table Favorites pick must route into the picker:\n${machine.text().split('\n').slice(0, 10).join('\n')}`);
    const staged = stagedName(machine);
    assert.ok(staged && /GAMMA/i.test(staged),
              `the picker must stage the favorite pick (got ${JSON.stringify(staged)})`);
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine));
    assert.equal(slotsInUse(machine), 3);
    assert.match(topLineContent(machine), /DELTA/, 'the cancel leaves the editor on DELTA');
    noCrash(machine, 'full-table Favorites routing');
});

test('the chord with an empty command line raises nothing and keeps the dialog alive', () => {
    // Guard for edk.act.cmdb.load.pick's zero-length branch: FCTN/B on
    // a cleared line must exit cleanly (parity with the load path's
    // length check), leaving the Open dialog usable.
    const machine = boot({ALPHA, BETA, GAMMA});
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.combo('fctn+b').run(30);
    assert.ok(!promptUp(machine), 'an empty command line must not raise the picker');
    assert.ok(!confirmUp(machine));
    noCrash(machine, 'empty-line chord guard');

    // The dialog still works afterwards: type + ENTER straight-loads.
    openAuto(machine, 'DSK1.ALPHA');
    machine.waitForText('ALPHA LINE ONE', {timeout: 1000});
    noCrash(machine, 'empty-line chord guard recovery');
});