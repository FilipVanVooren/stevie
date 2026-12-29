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
//       occupied target -> "Buffer in use" confirm; ENTER loads beside
//                          the outgoing buffer and closes it AFTERWARDS
//                          (V-LTC: close-before-load is dead in every
//                          nested shape; the freed slot keeps its index)
//       F9              -> cancel everything, editor untouched
//       invalid char    -> error-stay: prompt survives for a correction
//   - Conditional failure-surface (T1 table-full -> picker instead of
//     'Too many files.') is DEFERRED to a follow-up lane paired with
//     same-slot replace semantics (orchestrator ruling option (a));
//     full-table opens keep their honest error.
// Observables: the resident mirror edb.slot.num (>ada4), the top status
// line, Ctrl+digit buffer jumps, and the absence of the CPU crash screen.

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

test('a digit at an occupied slot confirms; ENTER replaces via deferred close', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('1').run(5);            // buffer #1 = where ALPHA sits
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'an occupied target must raise the confirm');
    machine.press('enter').run(30);      // discard-and-proceed
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.ok(!/ALPHA LINE/.test(machine.text()),
              'the confirmed outgoing buffer must be gone');
    assert.match(topLineContent(machine), /BETA/,
                 'the view must show the incoming buffer after the replace');
    noCrash(machine, 'confirm-replace (deferred close)');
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