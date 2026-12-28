'use strict';
// Open-into-buffer post-pick prompt (WIP stage-2b, shape ii seq 33).
//
// After a catalog pick submits, the bank-1 load gate hands control to the
// bank-8 pristine probe (rom.farjump triple). Boot-pristine state (Q4:
// cur==0 && count==1 && !dirty && name==[New file]) straight-loads exactly
// as before; any other state raises the "Load into buffer" prompt whose
// machinery lives in bank 9 (moved there by ruling seq 33c - bank 8 could
// not fit it under its ceiling). The prompt:
//   - bare ENTER      -> auto target #1 (through the occupied gate)
//   - digit 1-9 / 0   -> explicit slot (#10 for '0'), buffered then parsed
//   - occupied target -> "Buffer in use" confirm; ENTER closes the outgoing
//                        buffer and loads (D2: clean slots confirm too)
//   - F9              -> cancel everything, editor untouched
//   - invalid char    -> error-stay: prompt survives for a correction (v1)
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

/**
 * Drive the picker to submission and stop at the stage-2b prompt.
 * Returns once the raise (or the pristine straight-load) has settled.
 */
function openToPrompt(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    machine.run(60);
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

/** Load a file through the pristine straight path (first open of a boot). */
function openFirst(machine, name) {
    openToPrompt(machine, name);
    assert.ok(!promptUp(machine),
              `the first open of a fresh boot must straight-load, prompt raised:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
    return waitLoaded(machine, name);
}

test('a pristine boot straight-loads without raising the prompt', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openFirst(machine, 'DSK1.ALPHA');
    machine.waitForText('ALPHA LINE ONE', {timeout: 1000});
    noCrash(machine, 'pristine straight-load');
});

test('the second open raises the prompt; ENTER lands through the occupied gate', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openFirst(machine, 'DSK1.ALPHA');
    const firstSlot = slotNum(machine);

    openToPrompt(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine), 'non-pristine open must raise the prompt');

    machine.press('enter').run(30);
    // Auto target #1 is where ALPHA sits -> the D2 confirm-replace gate.
    if (confirmUp(machine)) machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), firstSlot,
                 'the replace must land in the same (confirmed) slot');
    noCrash(machine, 'confirm-replace');
});

test('a digit targets a free slot and both files stay open', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openFirst(machine, 'DSK1.ALPHA');

    openToPrompt(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('2').run(5);
    machine.press('enter').run(30);
    assert.ok(!confirmUp(machine), 'a free slot must not raise the confirm');
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), 2, 'the digit must target slot #2');

    // Coexistence: the Ctrl+digit chord jumps back to buffer #1 (ALPHA).
    machine.combo('ctrl+1').run(60);
    assert.match(topLineContent(machine), /ALPHA/,
                 'ALPHA must survive alongside BETA');
    noCrash(machine, 'digit targeting');
});

test('F9 cancels: prompt gone, editor keeps its file, pending RAM stays clean', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openFirst(machine, 'DSK1.ALPHA');
    const heldSlot = slotNum(machine);

    openToPrompt(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine), 'F9 must dismiss the prompt');
    assert.ok(!confirmUp(machine));
    assert.match(topLineContent(machine), /ALPHA/, 'the cancel must leave the editor untouched');
    assert.equal(slotNum(machine), heldSlot);
    noCrash(machine, 'F9 cancel');

    // State hygiene: init-on-entry means a LATER prompt still parses cleanly.
    openToPrompt(machine, 'DSK1.GAMMA');
    assert.ok(promptUp(machine), 'a later open must still raise the prompt');
    machine.type('3').run(5);
    machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.GAMMA');
    machine.waitForText('GAMMA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), 3);
    noCrash(machine, 'post-cancel prompt hygiene');
});

test('invalid input keeps the prompt alive (error-stay v1)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openFirst(machine, 'DSK1.ALPHA');

    openToPrompt(machine, 'DSK1.BETA');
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
    openToPrompt(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('2').run(5);
    machine.press('enter').run(30);
    waitLoaded(machine, 'DSK1.BETA');
    noCrash(machine, 'recovery after invalid input');
});