'use strict';
// Load-into-Buffer digit-target mapping pins (loadbuffix lane, Bug B-2 -
// wip-loadbufdiag REPORT.md §4.2).
//
// Contract under test:
//   The hint promises 'ENTER=#1(auto) 1-9,0=slot': digits 1-9 target slots
//   #1..#9 and a LONE '0' targets buffer #10 (slot index 9). Pre-fix,
//   edy_loadbuf_slot_ten stored slot 9 and then FELL THROUGH into
//   edy_loadbuf_auto_slot1, whose seto clobbered pending.slot back to
//   >ffff (auto) - the diagnostic byte-census proved cmd held a correct
//   >30 and tv.uint16.pack returned {0, OK}, yet the measured outcome was
//   auto-into-first-free and buffer #10 was unreachable by any keystroke.
//   These pins lock the mapping from the user side:
//     - lone '0' with the first free slot deliberately NOT #10 (so an
//       auto landing cannot masquerade as a hit) must land in #10;
//     - digits 2..9 each map one-to-one onto their own slot (the sweep);
//       digit '1' rides the occupied-gate path - its landing is pinned by
//       the same-slot-replace suite (loadbuf-replace.test.cjs) and the
//       committed loadbuf suite;
//     - the two-digit string "10" parses as ten > 9 = invalid: the v1
//       SILENT error-stay documented behavior stays exactly that
//       (regression pin, green before AND after the fix).
//   Staging is user-producible throughout; the cap precondition is read,
//   never poked (boot default FILES cap = edb.table.max = 10).
// Observables: the resident mirror edb.slot.num, the top status line,
// Ctrl+digit buffer jumps, white-box FCB slot states/names, crash screen.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const {screenRows} = require('../harness/screen.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const SWEEP = {};
for (let i = 1; i <= 9; i++) SWEEP[`F${String(i).padStart(2, '0')}`] = [`FILE ${i} CONTENT`];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

/** Resident mirror of the active slot number (edb.slot.num). */
function slotNum(machine) {
    const address = symbolAddress('edb.slot.num');
    assert.notEqual(address, null, 'edb.slot.num is not in build/list.');
    return machine.peek16(address);
}

/** White-box FCB record reader (SAMS page >1f; loadbuf/multifile idiom).
 *  state-aware: a freed slot keeps stale name bytes, so '(free)' marks
 *  anything whose state word is not >ffff. */
function fcbSlot(machine, index) {
    const ram = machine.memory().sams.ram;
    const b = 0x1f000 + 8 + index * 256;
    const u16 = (off) => (ram[b + off] << 8) | ram[b + off + 1];
    let name = '';
    const len = ram[b + 38];
    if (len > 0 && len < 80) {
        for (let k = 0; k < len; k++) name += String.fromCharCode(ram[b + 39 + k]);
    }
    return {inUse: u16(248) === 0xffff, name: name.trim()};
}
function fcbName(machine, index) {
    const s = fcbSlot(machine, index);
    return s.inUse ? s.name : '(free)';
}

/** White-box: number of in-use FCB slots (loadbuf.test.cjs idiom). */
function slotsInUse(machine) {
    let n = 0;
    for (let i = 0; i < 10; i++) if (fcbSlot(machine, i).inUse) n++;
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

/** Type a filename into the Open dialog and submit with ENTER (straight-load). */
function openAuto(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    machine.run(60);
    return machine;
}

/** Type a filename, then raise the picker EXPLICITLY with the FCTN/B chord. */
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
                  `loading ${name} timed out;\nscreen:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
        machine.run(10);
    }
}

// ----------------------------------------------------------------------------

test("a lone '0' lands in buffer #10 - slot ten is reachable", () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    // Precondition: the runtime cap must actually reach slot ten
    // (boot default = edb.table.max = 10; fm.loadfile.slot canonicalises
    // out-of-range targets to auto, which would fake a pass).
    const limitAddr = symbolAddress('edb.table.limit');
    assert.notEqual(limitAddr, null, 'edb.table.limit is not in build/list.');
    assert.ok(machine.peek16(limitAddr) >= 10,
              `precondition: FILES cap must be >= 10 for the #10 promise (got ${machine.peek16(limitAddr)})`);

    // Stage TWO buffers so the FIRST-FREE slot is #3 - decisively NOT #10.
    // A clobber-to-auto landing (#3) therefore cannot masquerade as a hit.
    // waitLoaded between opens: raising chords straight after a load can
    // outrun the 6080 mode's slower repaint (slotpanel suite note).
    openAuto(machine, 'DSK1.ALPHA');       // #1 (rides the boot [New file] slot)
    waitLoaded(machine, 'DSK1.ALPHA');
    openAuto(machine, 'DSK1.GAMMA');       // first-free -> #2
    waitLoaded(machine, 'DSK1.GAMMA');
    assert.equal(slotsInUse(machine), 2, 'setup: two buffers staged');

    raisePicker(machine, 'DSK1.BETA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine), 'the explicit chord must raise the prompt');
    machine.type('0').run(5);
    machine.press('enter').run(30);
    assert.ok(!confirmUp(machine), 'slot #10 is free - the occupancy gate must pass straight through');

    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), 10,
                 "a lone '0' must land in buffer #10 (slot index 9), not the first-free slot");
    assert.match(fcbName(machine, 9), /BETA/, 'the incoming file must sit in FCB slot 9');
    assert.equal(slotsInUse(machine), 3, 'ALPHA + GAMMA + BETA coexist; nothing was freed');
    // The original buffers stay reachable where they were.
    machine.combo('ctrl+1').run(60);
    assert.match(topLineContent(machine), /ALPHA/, 'buffer #1 must still hold ALPHA');
    machine.combo('ctrl+2').run(60);
    assert.match(topLineContent(machine), /GAMMA/, 'buffer #2 must still hold GAMMA');
    noCrash(machine, "lone-'0' slot-ten targeting");
});

test('digits 2..9 each map one-to-one onto their own slot (mapping sweep)', () => {
    const machine = boot(SWEEP);
    // Digit '1' is deliberately absent here: at boot slot #1 holds the
    // [New file] buffer (occupied), so '1' rides the confirm gate - its
    // landing belongs to the replace-semantics suite, not this sweep.
    for (let n = 2; n <= 9; n++) {
        const name = `DSK1.F${String(n).padStart(2, '0')}`;
        raisePicker(machine, name);
        for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
        assert.ok(promptUp(machine), `the chord must raise the prompt for digit ${n}`);
        machine.type(String(n)).run(5);
        machine.press('enter').run(30);
        assert.ok(!confirmUp(machine), `slot #${n} must be free when digit ${n} is typed`);
        waitLoaded(machine, name);
        assert.equal(slotNum(machine), n, `digit ${n} must land in buffer #${n}`);
    }
    // Eight distinct slots filled; boot slot #1 ([New file]) untouched.
    assert.equal(slotsInUse(machine), 9, 'eight swept slots + the boot slot must all be allocated');
    for (let n = 2; n <= 9; n++) {
        assert.match(fcbName(machine, n - 1), new RegExp(`F${String(n).padStart(2, '0')}`),
                     `FCB slot ${n - 1} must hold F${String(n).padStart(2, '0')}`);
    }
    noCrash(machine, 'digit mapping sweep 2..9');
});

test("two-digit '10' stays the documented silent error-stay (regression pin)", () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    waitLoaded(machine, 'DSK1.ALPHA');
    raisePicker(machine, 'DSK1.BETA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));

    // "10" parses as ten > 9 = invalid; v1 design ignores invalid input
    // silently (edy_loadbuf_invalid_error) - the prompt survives, nothing
    // loads. This pin records the DOCUMENTED behavior on both sides of
    // the slot-ten fix (green before AND after).
    machine.type('10').run(5);
    machine.press('enter').run(30);
    assert.ok(promptUp(machine), "an invalid two-digit target must keep the prompt alive");
    assert.ok(!/BETA LINE/i.test(topLineContent(machine)),
              "an invalid target must not load anything");
    assert.equal(slotsInUse(machine), 1, 'nothing may allocate on an invalid target');
    noCrash(machine, 'two-digit error-stay');

    // Recovery: F9 then a clean digit retry works (pending state intact).
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine));
    raisePicker(machine, 'DSK1.BETA');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    machine.type('2').run(5);
    machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.BETA');
    assert.equal(slotNum(machine), 2);
    noCrash(machine, 'two-digit error-stay recovery');});
// ----------------------------------------------------------------------------
// Chained-raise routing (loadbuffix lane, inflight-residue defect found
// mid-lane; supervisor ruling option (a)): loadbuf.inflight marks "a
// loadbuf-routed load is IN FLIGHT" and used to SURVIVE a successful
// routed load - the next explicit FCTN/B chord then arrived at the bank-9
// entry with the marker set and misrouted into the fail_full error-stay
// branch instead of a fresh raise: cmdb.cmd survived uncleared (the staged
// filename lingered), the wrong hint showed, typed digits appended to the
// stale name -> silent invalid parse, dead prompt. Measured chain: boot ->
// FCTN/B+'2'+ENTER loads F02 (#2, inflight stays >ffff) -> ctrl+o, type
// DSK1.F03, FCTN/B -> prompt "raises" via fail_full with cmdlen=8 -> typing
// '3' yields "DSK1.F033" -> invalid. Fix: clr @loadbuf.inflight right after
// fm.loadfile.slot returns (session end; success AND fail.noslot-divert both
// resume there - carve.asm farjump returns to its continuation). No
// committed test chains two digit-loads (interleaved straight-opens and F9
// cancels always cleared the marker), which is why the suite stayed green.
// ----------------------------------------------------------------------------

/** Per-mode pane hint row (slotpanel.test.cjs geometry map). */
const HINT_ROW = {'2480': 21, '3080': 27, '6080': 57}[mode];

test('a chord raise after a digit-load routes FRESH: cmd cleared, normal hint, digits parse', () => {
    const machine = boot(SWEEP);

    // First routed load: digit '2' -> #2. Leaves the residue pre-fix.
    raisePicker(machine, 'DSK1.F02');
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    machine.type('2').run(5);
    machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.F02');
    machine.waitForText('FILE 2 CONTENT', {timeout: 1000});
    assert.equal(slotNum(machine), 2, 'setup: the first digit-load landed in #2');

    // The second explicit chord raise - THE defect moment.
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type('DSK1.F03').run(5);
    machine.combo('fctn+b').run(60);
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine), 'the chord must raise the prompt');
    machine.run(20);

    // FRESH-raise verdicts: init-on-entry ran (cmd cleared - the staged
    // filename must NOT linger) and the NORMAL hint shows (fail_full would
    // have swapped in the full-table variant).
    const cmdlenAddr = symbolAddress('cmdb.cmdlen');
    assert.notEqual(cmdlenAddr, null, 'cmdb.cmdlen is not in build/list.');
    assert.equal(machine.peek8(cmdlenAddr), 0,
                 'a fresh raise must clear the command line (stale staged filename = fail_full misroute)');
    const hintRow = screenRows(machine, {trim: false})[HINT_ROW] || '';
    // Nav-lane wording: the NORMAL hint carries the auto disclosure
    // ('#1 auto if none'); the fail_full variant ('No free buffers ...')
    // never does - 'auto' stays the discriminator between the two.
    assert.ok(hintRow.includes('auto'),
              `the normal hint must render at row ${HINT_ROW}: ${JSON.stringify(hintRow)}`);

    // Digits now parse against the EMPTY prompt: '3' -> #3.
    machine.type('3').run(5);
    machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.F03');
    machine.waitForText('FILE 3 CONTENT', {timeout: 1000});
    assert.equal(slotNum(machine), 3, "the chained raise must route fresh: '3' targets #3");
    assert.match(fcbName(machine, 2), /F03/, 'FCB slot 2 must hold the chained load');
    assert.equal(slotsInUse(machine), 3, 'both buffers coexist; nothing freed');
    noCrash(machine, 'chained digit-raise fresh routing');
});
