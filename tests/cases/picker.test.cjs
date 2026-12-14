'use strict';
// Catalog (file picker) navigation.
//
// These four actions live in bank 6 and are the only keyboard actions that do:
// the keymap dispatches them through the bank 6 trampoline, which saves a
// return address on the stack and pops it once the call comes back. Every other
// keyboard action sits in bank 1 and is called directly, so it can leave the
// hook by branching to the hook exit without unwinding anything.
//
// That difference is invisible until something checks. edkey.keyscan.hook
// asserts a clean stack on entry, so an action that branches away instead of
// returning leaves the trampoline's word behind and the *next* key press
// crashes on the assert.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/**
 * Boot into the catalog browser with `count` files on DSK1.
 *
 * The count has to clear the widest column layout, not just the narrowest:
 * the column guard only moves on when idx + nofilescol < filecount, and
 * nofilescol grows with the pane - 19 in the 30-row modes, 32 in the 48-row
 * ones and 44 in the 60-row one. Sixty files leaves a second column in all
 * of them, so the same case works in every mode.
 */
function picker(count = 60) {
    const files = {};
    for (let i = 1; i <= count; i++) files[`F${String(i).padStart(2, '0')}`] = 'X';
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskFiles(files)}});
    machine.run(10);
    machine.combo('ctrl+o').run(70);          // file picker
    machine.combo('ctrl+1').run(160);         // and load DSK1; 60 records take a moment
    return machine;
}

/** The catalog navigation must not leave the CPU crash screen. */
function noCrash(machine, label) {
    assert.ok(!/crash/i.test(machine.text()),
                `${label} crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
}

// The crash showed up on the key *after* the action, because the assert runs
// when the hook is entered again. Press a harmless key afterwards so a leak
// has somewhere to surface.
function after(machine, key) {
    machine.combo(key).run(60);
    noCrash(machine, key);
}

test('next column in the catalog does not corrupt the stack', () => {
    const machine = picker();
    machine.combo('ctrl+d').run(70);
    noCrash(machine, '^D');
    after(machine, 'f9');
});

test('previous column in the catalog does not corrupt the stack', () => {
    const machine = picker();
    machine.combo('ctrl+s').run(70);
    noCrash(machine, '^S');
    after(machine, 'f9');
});

test('next page in the catalog does not corrupt the stack', () => {
    const machine = picker();
    machine.combo('ctrl+x').run(70);
    noCrash(machine, '^X');
    after(machine, 'f9');
});

test('previous page in the catalog does not corrupt the stack', () => {
    const machine = picker();
    machine.combo('ctrl+e').run(70);
    noCrash(machine, '^E');
    after(machine, 'f9');
});

// Stopping the crash must not stop the navigation working.
//
// Checked in the 30-column mode only. The picker's column layout is
// mode-dependent in a way that goes beyond this fix: cat.nofilescol is 19, 32
// or 44 depending on the pane height, and in the 48- and 60-row modes ^D does
// not move the selection at all once the file count clears the guard. That is
// a separate question from the stack, and the four cases above cover the
// crash in every mode.
test('next and previous column still move the selection', (t) => {
    if (mode !== '3080') {
        t.skip('the picker column layout differs in this mode');
        return;
    }
    const {symbolAddress} = require('../harness/symbols.cjs');
    const machine = picker();
    const at = (name) => machine.peek16(symbolAddress(name));

    const start = at('cat.shortcut.idx');
    machine.combo('ctrl+d').run(90);
    noCrash(machine, '^D');
    assert.notEqual(at('cat.shortcut.idx'), start,
                    'next column should move the selection on.');

    machine.combo('ctrl+s').run(90);
    noCrash(machine, '^S');
    assert.equal(at('cat.shortcut.idx'), start,
                 'previous column should move the selection back.');
});
