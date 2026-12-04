'use strict';
// The settings file DSK1.STEVCFG: read at startup, written by menu "Options".
//
// Stevie boots with or without the file, so a missing (or unreadable) file must
// never hold up the editor - which is what the inverted DSR status checks used
// to do. Options are checked where Stevie keeps them (harness OPTIONS); what an
// option is worth on screen is checked in the status line too.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, OPTIONS} = require('../harness/stevie.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot with DSK1 holding a DIS/VAR 80 STEVCFG made of `lines`. */
function bootWithSettings(lines, options = {}) {
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskImage('STEVCFG', lines)}, ...options});
}

/** Boot with nothing on the cartridge menu but a bare console (no disk). */
function bootWithoutSettings(options = {}) {
    return bootStevie({mode, ...options});
}

/** The option values Stevie starts with when no file overrides them. */
const DEFAULTS = {
    autoinsert: false, lineLength: false, clock: false, ruler: false,
    autoUnpack: false, locked: false,
    font: 1, colorScheme: 1, lineTerm: 0x000d,
    device: 'TIPI.', clipboard: 'DSK1.CLIP', printer: 'PI.PIO',
    history: false, histFile: 'DSK1.STEVHIST'
};

function assertOptions(machine, expected, message) {
    for (const [name, value] of Object.entries(expected)) {
        assert.deepEqual(machine.option(name), value,
                         `${message}\n${name} should be ${JSON.stringify(value)}, found ${
                             JSON.stringify(machine.option(name))}`);
    }
}

test('the option addresses still match the assembler listing', () => {
    for (const [name, entry] of Object.entries(OPTIONS)) {
        const listed = symbolAddress(entry.symbol);
        assert.notEqual(listed, null, `${entry.symbol} is not in build/list.`);
        assert.equal(entry.address, listed,
                     `harness OPTIONS has ${name} at >${entry.address.toString(16)} but ` +
                     `${entry.symbol} assembled to >${listed.toString(16)}.`);
    }
});

test('Stevie boots normally when there is no settings file', () => {
    // No disk controller at all: opening DSK1.STEVCFG fails outright. This used
    // to lock up on startup because a failed open was read as a success.
    const machine = bootWithoutSettings();
    assertions.screenContains(machine, '[New file]');
    assertOptions(machine, DEFAULTS, 'A missing settings file keeps the defaults.');
});

test('an empty DSK1 without STEVCFG also boots', () => {
    const machine = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.emptyDiskImage()}});
    assertions.screenContains(machine, '[New file]');
    assertOptions(machine, DEFAULTS, 'A disk without STEVCFG keeps the defaults.');
});

test('a settings file sets every kind of option', () => {
    const machine = bootWithSettings([
        '# STEVIE SETTINGS FILE (DSK1.STEVCFG)',
        '',
        'autoinsert = on',
        'linelen = ON            # flags accept any case',
        'RULER = 1',
        'autounpack = off',
        'font = 2',
        'colorscheme = 5',
        'lineterm = 10',
        'device = DSK2.',
        'clipboard = DSK1.CLIPZ',
        'printer = PGM2'
    ]);

    assertOptions(machine, {
        autoinsert: true, lineLength: true, ruler: true,
        autoUnpack: false, font: 2, colorScheme: 5, lineTerm: 0xff0a,
        device: 'DSK2.', clipboard: 'DSK1.CLIPZ', printer: 'PGM2'
    }, 'Every option in the file should be applied.');

    // Auto-Indent shows up in the status line, so the file is visible on screen.
    assert.match(machine.statusLine(), /INS\+/,
                 assertions.describe(machine, 'AUTOINSERT = ON should show as INS+.'));
});

test('a hand-edited file is read tolerantly and junk is skipped', () => {
    const machine = bootWithSettings([
        '   LINELEN = on      # indented, mixed case, trailing remark',
        '  RULER=ON',
        'UNKNOWN = 5',
        '= no key',
        'NO SEPARATOR HERE',
        'FONT = 99          # out of range, keeps font one',
        'COLORSCHEME = 0    # below the first scheme',
        'LINETERM = ABC     # not a number',
        'DEVICE =           # empty value',
        'AUTOINSERT = MAYBE',
        'X'.repeat(120),                       // longer than a DIS/VAR 80 record
        'garbage'
    ]);

    assertOptions(machine, {
        lineLength: true,                      // indented and mixed case still match
        ruler: true,                           // no blanks around the separator
        font: DEFAULTS.font,                   // out of range
        colorScheme: DEFAULTS.colorScheme,     // below the minimum
        lineTerm: DEFAULTS.lineTerm,           // not a number
        device: DEFAULTS.device,               // empty value keeps the default
        autoinsert: false                      // not ON/OFF/1/0
    }, 'Only the lines Stevie understands may change an option.');

    assertions.screenContains(machine, '[New file]');
});

test('LOCKED = ON boots with a read-only editor', () => {
    const machine = bootWithSettings(['locked = on']);
    assert.equal(machine.option('locked'), true,
                 assertions.describe(machine, 'LOCKED = ON should lock the editor.'));

    // Typing is refused, with a message instead of characters.
    machine.type('abc');
    machine.waitForText('Editor locked', {timeout: 60});
    assert.equal(machine.screen()[1].trim(), '',
                 assertions.describe(machine, 'A locked editor must not take text.'));

    // The main menu says "Unlock", and its key restores editing.
    machine.press('f9');
    machine.waitForText(/Unlock/, {timeout: 60});
    machine.type('u').run(10);
    assert.equal(machine.option('locked'), false,
                 'The main menu must unlock an editor the settings file locked.');
    machine.type('abc').run(10);
    assert.match(machine.screen()[1], /ABC/,
                 assertions.describe(machine, 'After unlocking, typing has to work again.'));
});

test('menu Options writes the options back to DSK1.STEVCFG', () => {
    const machine = bootWithSettings([
        '# STEVIE SETTINGS FILE (DSK1.STEVCFG)',
        'locked = on',
        'linelen = on',
        'font = 2',
        'colorscheme = 4',
        'lineterm = 10',
        'device = DSK2.',
        'printer = PGM2'
    ]);

    machine.press('f9').type('o').type('s');   // menu → Options → Save settings
    machine.waitForText('Settings saved', {timeout: 120});
    disk.flushWrites(machine);

    const saved = disk.records(machine, 'STEVCFG');
    assert.ok(saved, 'expected Stevie to write DSK1.STEVCFG');
    const find = (key) => saved.find((line) => line.trimStart().startsWith(key));

    assert.match(saved[0], /^# STEVIE SETTINGS FILE/, 'The file should start with remarks.');
    // One line per option of the settings table - a new or dropped entry belongs here too.
    for (const [key, value] of [['AUTOINSERT', 'OFF'], ['LINELEN', 'ON'], ['CLOCK', 'OFF'],
                                ['RULER', 'OFF'], ['AUTOUNPACK', 'OFF'], ['LOCKED', 'ON'],
                                ['FONT', '2'], ['COLORSCHEME', '4'], ['LINETERM', '10'],
                                ['DEVICE', 'DSK2.'], ['CLIPBOARD', 'DSK1.CLIP'],
                                ['PRINTER', 'PGM2'], ['HISTORY', 'OFF'],
                                ['HISTFILE', 'DSK1.STEVHIST']]) {
        const line = find(key);
        assert.ok(line, `expected a ${key} line in:\n${saved.join('\n')}`);
        // The columns are padded ("KEY<blanks>= VALUE   # remark"), so compare the
        // two fields loosely instead of spelling out the blanks.
        const quoted = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        assert.match(line.replace(/\s+/g, ' '),
                     new RegExp(`^${quoted(key)} = ${quoted(value)}(\\s|$)`),
                     `${key} should read "${key} = ${value}", found "${line.trimEnd()}".`);
    }

    // What Stevie writes must be what Stevie reads.
    const again = bootWithSettings(saved.map((line) => line.trimEnd()));
    for (const name of Object.keys(OPTIONS)) {
        assert.deepEqual(again.option(name), machine.option(name),
                         `Saving and reloading should keep ${name} at ${
                             JSON.stringify(machine.option(name))}, found ${
                             JSON.stringify(again.option(name))}.`);
    }
});
