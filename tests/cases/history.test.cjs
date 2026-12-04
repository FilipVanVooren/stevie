'use strict';
// The file history: HISTORY switches tracking on, HISTFILE says which file
// holds it (DSK1.STEVHIST by default). Stevie records every file it loads or
// saves, most recent first, and mirrors the RAM list in that file so the list
// survives a reboot. With HISTORY off nothing is read, recorded or written.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const HEADER = 2;                       // Remark records on top of the file

/** Boot with DSK1 holding a settings file plus the files a case can open. */
function boot(options) {
    const {settings = [], files = {}, ...rest} = options;
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles({STEVCFG: settings, ...files})}, ...rest});
}

/** The paths of a history file on DSK1, without the remark records. */
function saved(machine, name = 'STEVHIST') {
    const records = disk.records(machine, name);
    return records && records.slice(HEADER).map((line) => line.trimEnd());
}

/** Read what Stevie wrote back and boot again from the same disk. */
function reboot(machine, settings) {
    disk.flushWrites(machine);
    const image = disk.snapshot(machine);
    const again = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: image}, ...settings});
    return again;
}

test('history is off and nothing is written unless the file asks for it', () => {
    const machine = boot({settings: ['linelen = on'], files: {AAA: ['FIRST']}});
    assert.equal(machine.option('history'), false, 'HISTORY defaults to off.');
    assert.equal(machine.option('histFile'), 'DSK1.STEVHIST',
                 'The default history file is DSK1.STEVHIST.');

    machine.openFile('DSK1.AAA');
    disk.flushWrites(machine);

    assert.equal(disk.hasFile(machine, 'STEVHIST'), false,
                 assertions.describe(machine, 'A disabled history must not create a file.'));
    assert.deepEqual(machine.history(), [], 'Nothing is recorded while HISTORY is off.');
});

test('HISTORY = ON records the files that were loaded', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND']}});
    assert.equal(machine.option('history'), true, 'HISTORY = ON should be applied.');

    machine.openFile('DSK1.AAA');
    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), ['DSK1.AAA'], 'The file just loaded is the history.');

    machine.openFile('DSK1.BBB');
    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), ['DSK1.BBB', 'DSK1.AAA'],
                     'The most recent file comes first.');
});

test('opening a file again moves it to the front instead of listing it twice', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);
    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), ['DSK1.CCC', 'DSK1.BBB', 'DSK1.AAA']);

    machine.openFile('DSK1.AAA');           // The oldest entry is opened again
    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), ['DSK1.AAA', 'DSK1.CCC', 'DSK1.BBB'],
                     'A file that was already listed should move to the front.');
});

test('only the ten most recent files are kept', () => {
    const files = {};
    for (let i = 1; i <= 11; i++) files[`F${String(i).padStart(3, '0')}`] = ['content'];
    const machine = boot({settings: ['history = on'], files});

    for (let i = 1; i <= 11; i++) machine.openFile(`DSK1.F${String(i).padStart(3, '0')}`);
    disk.flushWrites(machine);

    const expected = [];
    for (let i = 11; i >= 2; i--) expected.push(`DSK1.F${String(i).padStart(3, '0')}`);
    assert.deepEqual(saved(machine), expected,
                     'The eleventh file should push out the least recent one.');
});

test('a file that could not be loaded is not recorded', () => {
    const machine = boot({settings: ['history = on'], files: {AAA: ['FIRST']}});

    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type('DSK1.NOPE').run(5).press('enter');
    machine.waitForText('Failed loading file', {timeout: 400});
    machine.run(40);
    disk.flushWrites(machine);

    assert.equal(disk.hasFile(machine, 'STEVHIST'), false,
                 assertions.describe(machine, 'A failed load must not create a history.'));
});

test('HISTFILE picks another device and filename for the history', () => {
    const machine = boot({settings: ['history = on', 'histfile = DSK1.MYHIST'],
                          files: {AAA: ['FIRST']}});
    assert.equal(machine.option('histFile'), 'DSK1.MYHIST', 'HISTFILE should be applied.');

    machine.openFile('DSK1.AAA');
    disk.flushWrites(machine);

    assert.deepEqual(saved(machine, 'MYHIST'), ['DSK1.AAA'], 'History goes to HISTFILE.');
    assert.equal(disk.hasFile(machine, 'STEVHIST'), false,
                 'The default file must not be written once HISTFILE names another.');
});

test('the history survives a reboot', () => {
    const first = boot({settings: ['history = on'],
                        files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB']) first.openFile(name);
    disk.flushWrites(first);
    assert.deepEqual(saved(first), ['DSK1.BBB', 'DSK1.AAA']);

    const again = reboot(first, {});
    assert.deepEqual(again.history(), ['DSK1.BBB', 'DSK1.AAA'],
                     'Stevie should read its history file back at startup.');

    again.openFile('DSK1.CCC');
    disk.flushWrites(again);
    assert.deepEqual(saved(again), ['DSK1.CCC', 'DSK1.BBB', 'DSK1.AAA'],
                     'A new file is added in front of the ones from the previous session.');
});

test('a hand written history file is read tolerantly', () => {
    const machine = boot({settings: ['history = on'],
                          files: {STEVHIST: ['# A remark line is skipped',
                                            '',
                                            '   DSK1.AAA',
                                            'DSK1.BBB']}});
    assert.deepEqual(machine.history(), ['DSK1.AAA', 'DSK1.BBB'],
                     'Remarks, blank lines and the blanks around a path are dropped.');
});

test('menu Options writes HISTORY and HISTFILE to the settings file', () => {
    const machine = boot({settings: ['history = on', 'histfile = DSK1.MYHIST'],
                          files: {MYHIST: ['# empty history to start with']}});

    machine.press('f9').type('o').type('s');       // menu → Options → Save settings
    machine.waitForText('Settings saved', {timeout: 120});
    disk.flushWrites(machine);

    const saved = disk.records(machine, 'STEVCFG') || [];
    const find = (key) => saved.find((line) => line.trimStart().startsWith(key));
    for (const [key, value] of [['HISTORY', 'ON'], ['HISTFILE', 'DSK1.MYHIST']]) {
        const line = find(key);
        assert.ok(line, `expected a ${key} line in:\n${saved.join('\n')}`);
        assert.match(line.replace(/\s+/g, ' '), new RegExp(`^${key} = ${value}(\\s|$)`),
                     `${key} should read "${key} = ${value}", found "${line.trimEnd()}".`);
    }
});
