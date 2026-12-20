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

/** Boot with a settings file plus the DIS/VAR 80 files a case can open. */
function bootWithFiles(settings = [], files = {}) {
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles({STEVCFG: settings, ...files})}});
}

/** Is the editor buffer read-only right now? (@edb.locked, not a setting) */
function locked(machine) {
    const address = symbolAddress('edb.locked');
    assert.notEqual(address, null, 'edb.locked is not in build/list.');
    return machine.peek16(address) !== 0;
}

/** Boot with nothing on the cartridge menu but a bare console (no disk). */
function bootWithoutSettings(options = {}) {
    return bootStevie({mode, ...options});
}

/** The option values Stevie starts with when no file overrides them. */
const DEFAULTS = {
    autoinsert: false, lineLength: false, clock: false, ruler: false,
    autoUnpack: false, autoLock: false, lineNum: false, resume: false,
    font: 1, colorScheme: 1, lineTerm: 0x000d, files: 10,
    device: 'TIPI.', clipboard: 'DSK1.CLIP', printer: 'PI.PIO',
    history: true, histFile: 'DSK1.STEVHIST'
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
        'autolock = off',
        'font = 2',
        'colorscheme = 5',
        'lineterm = 10',
        'device = DSK2.',
        'clipboard = DSK1.CLIPZ',
        'printer = PGM2'
    ]);

    assertOptions(machine, {
        autoinsert: true, lineLength: true, ruler: true,
        autoUnpack: false, autoLock: false, font: 2, colorScheme: 5, lineTerm: 0xff0a,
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

test('FILES sets the open-file cap, clamped to 1-15', () => {
    // edb.table.limit: the runtime cap on simultaneously open files. Seeded to
    // edb.table.limit.def (10) at boot by sams.pool.init; the FILES option in
    // STEVCFG overrides it, clamped by cfg.apply.number to 1..edb.table.max.
    const raised = bootWithSettings(['files = 12']);
    assert.equal(raised.option('files'), 12,
                 'FILES = 12 should raise the open-file cap to 12.');

    const top = bootWithSettings(['files = 15']);   // edb.table.max itself
    assert.equal(top.option('files'), 15, 'FILES = 15 (the maximum) is accepted.');

    const above = bootWithSettings(['files = 20']); // above edb.table.max
    assert.equal(above.option('files'), DEFAULTS.files,
                 'FILES above edb.table.max keeps the default cap.');

    const below = bootWithSettings(['files = 0']);  // below one
    assert.equal(below.option('files'), DEFAULTS.files,
                 'FILES below one keeps the default cap.');
});

test('AUTOLOCK = ON loads a file read-only', () => {
    const machine = bootWithFiles(['autolock = on'], {AAA: ['FIRST LINE']});

    machine.openFile('DSK1.AAA');
    assert.equal(locked(machine), true,
                 assertions.describe(machine, 'AUTOLOCK = ON must lock a loaded file.'));

    // Typing is refused, with a message instead of characters.
    machine.type('abc');
    machine.waitForText('Editor locked', {timeout: 60});
    assert.doesNotMatch(machine.screen()[1], /ABC/i,
                        assertions.describe(machine, 'A locked editor must not take text.'));

    // The main menu says "Unlock", and its key restores editing.
    machine.press('f9');
    machine.waitForText(/Unlock/, {timeout: 60});
    machine.type('u').run(10);
    assert.equal(locked(machine), false,
                 'The main menu must unlock a file the AUTOLOCK option locked.');
    machine.type('abc').run(10);
    assert.match(machine.screen()[1], /ABC/i,
                 assertions.describe(machine, 'After unlocking, typing has to work again.'));
});

test('AUTOLOCK = OFF leaves a loaded file editable', () => {
    const machine = bootWithFiles(['autolock = off'], {AAA: ['FIRST LINE']});

    machine.openFile('DSK1.AAA');
    assert.equal(machine.option('autoLock'), false, 'AUTOLOCK = OFF should be off.');
    assert.equal(locked(machine), false,
                 assertions.describe(machine, 'With AUTOLOCK off a loaded file stays editable.'));

    machine.type('abc').run(10);
    assert.match(machine.screen()[1], /ABC/i,
                 assertions.describe(machine, 'Typing in a file loaded with AUTOLOCK off works.'));
});

test('a loaded file stays editable when the settings file says nothing about it', () => {
    // AUTOLOCK defaults to off: what Stevie did before the option existed was
    // to lock every file it loaded, now that is a choice of the settings file.
    const machine = bootWithFiles(['# no autolock line'], {AAA: ['FIRST LINE']});
    assert.equal(machine.option('autoLock'), false, 'AUTOLOCK should default to off.');

    machine.openFile('DSK1.AAA');
    assert.equal(locked(machine), false,
                 assertions.describe(machine,
                                     'Without an AUTOLOCK line a loaded file stays editable.'));

    machine.type('abc').run(10);
    assert.match(machine.screen()[1], /ABC/i,
                 assertions.describe(machine, 'A file loaded by default can be typed in.'));
});

test('menu Options writes the options back to DSK1.STEVCFG', () => {
    const machine = bootWithSettings([
        '# STEVIE SETTINGS FILE (DSK1.STEVCFG)',
        'autolock = on',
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
    const indexOf = (key) => saved.findIndex((line) => line.trimStart().startsWith(key));

    assert.match(saved[0], /^# STEVIE SETTINGS FILE/, 'The file should start with remarks.');

    // --- layout of the file -------------------------------------------------
    // "KEY = VALUE" is padded to cfg.rem.width so that every remark starts in
    // the same column; a blank line separates the remarks on top from the first
    // option. Options whose value is a device or filename can be 60 characters
    // long, so a blank line and their remark go above the key, the remark
    // starting in column 1. Those keys keep a single blank around the "="
    // instead of the padded key column, so their line reads "KEY = VALUE".
    const REMARK_COLUMN = 25;                       // cfg.rem.width in equ.asm
    const short = ['AUTOINSERT', 'LINELEN', 'CLOCK', 'RULER', 'LINENUM', 'AUTOUNPACK', 'AUTOLOCK',
                   'HISTORY', 'RESUME', 'PREVIEW', 'FONT', 'COLORSCHEME', 'LINETERM', 'FILES'];
    const long = ['DEVICE', 'CLIPBOARD', 'PRINTER', 'HISTFILE', 'FAVORITES'];

    const optionLines = saved.filter((line) => /^[A-Z]+ +=/.test(line));
    const first = saved.indexOf(optionLines[0]);
    assert.equal(saved[first - 1].trim(), '', 'A blank line precedes the first option.');
    assert.match(saved[first - 2], /^#/, 'Above that blank line end the remarks on top.');

    // A new entry of the settings table has to be classified below as well.
    assert.deepEqual(optionLines.map((line) => line.split(/\s/)[0]).sort(),
                     [...short, ...long].sort(),
                     `One line per option, each short or long:\n${saved.join('\n')}`);

    for (const key of short) {
        const line = find(key);
        assert.equal(line.indexOf('#'), REMARK_COLUMN,
                     `"${line.trimEnd()}" should pad to ${REMARK_COLUMN} characters before "#".`);
    }
    for (const key of long) {
        const at = indexOf(key);
        assert.ok(at >= 0, `expected a ${key} line in:\n${saved.join('\n')}`);
        assert.ok(saved[at].startsWith(`${key} = `),
                  `${key} carries its remark above the key, so its line must keep a single ` +
                  `blank around "="; found "${saved[at].trimEnd()}".`);
        assert.equal(saved[at].indexOf('#'), -1,
                     `${key} holds a long value; its remark must not share the line.`);
        assert.equal(saved[at - 1].indexOf('#'), 0,
                     `The remark of ${key} belongs on the line above its key, in column 1:` +
                     `\n${saved.slice(at - 3, at + 1).join('\n')}`);
        assert.match(saved[at - 1], /^# [A-Z]/,
                     `The remark above ${key} must be a remark of its own.`);
        assert.equal(saved[at - 2].trim(), '',
                     `A blank line must separate the remark of ${key} from what precedes it:` +
                     `\n${saved.slice(at - 3, at + 1).join('\n')}`);
    }

    // --- values -------------------------------------------------------------
    for (const [key, value] of [['AUTOINSERT', 'OFF'], ['LINELEN', 'ON'], ['CLOCK', 'OFF'],
                                ['RULER', 'OFF'], ['AUTOUNPACK', 'OFF'], ['AUTOLOCK', 'ON'],
                                ['FONT', '2'], ['COLORSCHEME', '4'], ['LINETERM', '10'],
                                ['FILES', '10'],
                                ['DEVICE', 'DSK2.'], ['CLIPBOARD', 'DSK1.CLIP'],
                                ['PRINTER', 'PGM2'], ['HISTORY', 'ON'], ['RESUME', 'OFF'],
                                ['HISTFILE', 'DSK1.STEVHIST'],
                                ['FAVORITES', 'DSK1.STEVFAVS']]) {
        const line = find(key);
        assert.ok(line, `expected a ${key} line in:\n${saved.join('\n')}`);
        // The columns are padded ("KEY<blanks>= VALUE<blanks># remark"), so
        // compare the two fields loosely instead of spelling out the blanks.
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
