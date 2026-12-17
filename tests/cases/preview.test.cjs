'use strict';
// File preview in the catalog browser.
//
// ^V (pane.focus.cmdb scope) flips the browser into a single-column
// layout with a preview pane on the right half. The selected file's
// records are rendered by a deferred TMGR task (slot 6), so the key
// path never touches the disk; DIS/VAR and DIS/FIX files preview,
// everything else gets a hint.
//
// The toggle is a bank 6 keyboard action reached through the bank 6
// trampoline - the same stack discipline the picker's column actions
// in picker.test.cjs rely on: the action returns through the
// trampoline, and the next key press crashes if it left the stack
// dirty. Every case here therefore presses a harmless key after the
// action and watches for the crash screen.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot into the catalog browser with the given DSK1 files. */
function picker(files) {
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskFiles(files)}});
    machine.run(10);
    machine.combo('ctrl+o').run(70);          // file picker
    machine.combo('ctrl+1').run(160);         // and load DSK1
    // The 48- and 60-row modes are still digesting the catalog when
    // run(160) ends and swallow the first key press - a pre-existing
    // quirk of the tall modes (picker.test.cjs skips its column case
    // there for the same reason). Let the load settle before the
    // case starts pressing keys.
    if (mode === '4880' || mode === '6080') machine.run(400);
    return machine;
}

function at(machine, name) {
    return machine.peek16(symbolAddress(name));
}

function noCrash(machine, label) {
    assert.ok(!/crash/i.test(machine.text()),
                `${label} crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
}

// A harmless key after the action: the hook's stack-clean assert runs
// on the *next* key press, so a leak has somewhere to surface. The
// cursor-down key is inert in every scope the preview tests end in;
// F9 would open the main menu and block a later toggle's redraw.
function after(machine, key = 'down') {
    machine.combo(key).run(60);
    noCrash(machine, key);
}

test('^V swaps the catalog for a single column with a preview pane', () => {
    const files = {};
    for (let i = 1; i <= 60; i++) files[`F${String(i).padStart(2, '0')}`] = ['x'];
    const machine = picker(files);
    assert.equal(at(machine, 'pv.on'), 0, 'preview starts off');
    // The tall modes never list the second column (pre-existing),
    // so only the short modes can show the three-column baseline.
    if (mode === '2480' || mode === '3080') {
        assert.match(machine.text(), /F20/, 'three columns list the second column');
    }

    machine.combo('ctrl+v').run(120);
    noCrash(machine, '^V');
    assert.equal(at(machine, 'pv.on'), 0xffff, '^V turns preview on');
    assert.match(machine.text(), /Preview/, 'the preview pane carries its header');
    // Single column: page one holds at most 44 files (the 60-row
    // mode), so a file past that is never listed - in no mode.
    assert.doesNotMatch(machine.text(), /F45/, 'no second column in preview mode');

    machine.combo('ctrl+v').run(120);
    noCrash(machine, '^V');
    assert.equal(at(machine, 'pv.on'), 0, '^V turns preview off');
    assert.doesNotMatch(machine.text(), /Preview/, 'the header is gone');
    after(machine);
});

test('the preview shows the selected file and follows the cursor', () => {
    const machine = picker({F01: ['FIRST FILE'], F02: ['SECOND FILE'], F03: ['THIRD FILE']});
    machine.combo('ctrl+v').run(120);
    assert.match(machine.text(), /FIRST FILE/, 'the first file previews');

    machine.combo('fctn+x').run(120);         // next file
    noCrash(machine, 'fctn+x');
    assert.match(machine.text(), /SECOND FILE/, 'the preview follows the selection');

    machine.combo('fctn+e').run(120);         // back up
    noCrash(machine, 'fctn+e');
    assert.match(machine.text(), /FIRST FILE/, 'and follows it back');
    after(machine);
});

test('a file type without a preview gets a hint', () => {
    const machine = picker({
        APROG: {lines: ['PROGRAM CONTENT'], flags: 0x01},   // PRG
    });
    machine.combo('ctrl+v').run(120);
    assert.match(machine.text(), /No preview available\./,
                 'a PRG file previews as a hint, not as text');
    assert.doesNotMatch(machine.text(), /PROGRAM CONTENT/, 'the file is not read');
    after(machine);
});

test('DIS/FIX 80 files preview like DIS/VAR ones', () => {
    const machine = picker({
        AFIX: {lines: ['FIXED RECORD'], flags: 0x00},       // DIS/FIX 80
    });
    machine.combo('ctrl+v').run(120);
    assert.match(machine.text(), /FIXED RECORD/, 'a DF80 file previews');
    after(machine);
});

test('a long file clips at the pane bottom and leaves the command line alone', () => {
    const lines = [];
    for (let i = 1; i <= 40; i++) lines.push(`LINE ${String(i).padStart(2, '0')}`);
    const machine = picker({BIG: lines, OTHER: ['x']});
    machine.combo('ctrl+v').run(150);
    const text = machine.text();
    assert.match(text, /LINE 01/, 'the first line previews');
    assert.doesNotMatch(text, /LINE 40/, 'the preview clips at the pane bottom');
    // The preview must not paint over the dialog's command line -
    // however full the file, the "Open file" prompt stays intact.
    assert.match(text, /Open file/, 'the command line survives a long preview');
    noCrash(machine, 'long preview');
    after(machine);
});

test('^S and ^D are no-ops while the preview is on', () => {
    const files = {};
    for (let i = 1; i <= 60; i++) files[`F${String(i).padStart(2, '0')}`] = ['x'];
    const machine = picker(files);
    machine.combo('ctrl+v').run(120);
    const idx = at(machine, 'cat.shortcut.idx');

    machine.combo('ctrl+d').run(60);
    assert.equal(at(machine, 'cat.shortcut.idx'), idx, '^D does not move the selection');
    machine.combo('ctrl+s').run(60);
    assert.equal(at(machine, 'cat.shortcut.idx'), idx, '^S does not move the selection');
    noCrash(machine, '^S/^D');
    after(machine);
});

test('PREVIEW = ON in the settings file turns the preview on at boot', () => {
    const machine = bootStevie({mode, disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({STEVCFG: ['PREVIEW = ON'], F01: ['HELLO']})}});
    machine.run(30);
    assert.equal(at(machine, 'pv.on'), 0xffff, 'the setting is read at boot');

    machine.combo('ctrl+o').run(70);
    machine.combo('ctrl+1').run(120);
    const text = machine.text();
    assert.match(text, /Preview/, 'the browser opens in preview mode');
    assert.match(text, /HELLO/, 'and previews immediately');
    noCrash(machine, 'settings boot');
});

test('^V outside the browser flips the flag without drawing', () => {
    const machine = picker({F01: ['ONE']});
    machine.press('f9').run(40);             // main menu over the browser
    machine.combo('ctrl+v').run(60);
    assert.equal(at(machine, 'pv.on'), 0xffff, 'the flag still flips');
    assert.match(machine.text(), /Main Menu/, 'the menu stays up');
    noCrash(machine, '^V in menu');
    after(machine);
});
