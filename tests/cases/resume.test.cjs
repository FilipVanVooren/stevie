'use strict';
// RESUME: the settings-file option that loads the most recent file of the
// file history at startup. It only does something while HISTORY is on - the
// list is read then, and the most recent entry is what Stevie opens. OFF by
// default: the option changes what the editor shows when it boots, so it is
// a choice the settings file has to make.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const HEADER = 2;                       // Remark records on top of the history file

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

/** A history file with the remark records Stevie writes on top of it. */
const HISTORY_FILE = ['# STEVIE FILE HISTORY - THE LAST FILES LOADED OR SAVED',
                      '# MOST RECENT FIRST; A HASH SIGN STARTS A REMARK LINE'];

test('RESUME = ON loads the most recent file at startup', () => {
    const machine = boot({settings: ['resume = on', 'history = on'],
                          files: {STEVHIST: [...HISTORY_FILE, 'DSK1.BBB', 'DSK1.AAA'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});
    assert.equal(machine.option('resume'), true, 'RESUME = ON should be applied.');

    // The file is loaded before the editor draws itself, so the first screen
    // already carries it: the top line shows the name, the buffer the content.
    // (topLineContent strips the leading "#N" slot-tag field.)
    assert.equal(topLineContent(machine).split(' ')[0], 'DSK1.BBB',
                 assertions.describe(machine, 'RESUME should open the most recent file.'));
    assert.match(machine.screen()[1], /^SECOND/,
                 assertions.describe(machine, 'The buffer should hold the resumed file.'));
});

test('a space bar held while Stevie boots skips the resume', () => {
    const machine = boot({settings: ['resume = on', 'history = on'],
                          files: {STEVHIST: [...HISTORY_FILE, 'DSK1.BBB', 'DSK1.AAA'],
                                  AAA: ['FIRST'], BBB: ['SECOND']},
                          holdKey: 'space'});

    // The held key is what Stevie's boot scan sees: it starts empty instead.
    assertions.screenContains(machine, '[New file]');
    assert.deepEqual(machine.history(), ['DSK1.BBB', 'DSK1.AAA'],
                     'Skipping the resume leaves the history as it was.');
    // The held space must not leak into the editor as a keypress: the cursor
    // stays at the top of the empty buffer.
    assert.deepEqual(machine.cursor(), {line: 1, col: 1},
                     assertions.describe(machine, 'A space held to skip the resume must not be typed.'));

    // The editor is fully usable after the skipped resume.
    machine.openFile('DSK1.BBB');
    assert.match(machine.screen()[1], /^SECOND/,
                 assertions.describe(machine, 'Files must still open after a skipped resume.'));
});

test('holding another key while Stevie boots does not skip the resume', () => {
    const machine = boot({settings: ['resume = on', 'history = on'],
                          files: {STEVHIST: [...HISTORY_FILE, 'DSK1.BBB', 'DSK1.AAA'],
                                  AAA: ['FIRST'], BBB: ['SECOND']},
                          holdKey: 'down'});

    // Only the space bar skips the resume; a held cursor-down key changes
    // nothing about the boot. (The key itself is an ordinary press as far as
    // the editor is concerned once it runs - it is the skip that is special.)
    assert.equal(topLineContent(machine).split(' ')[0], 'DSK1.BBB',
                 assertions.describe(machine, 'A key other than the space bar must not skip RESUME.'));
    assert.match(machine.screen()[1], /^SECOND/,
                 assertions.describe(machine, 'The buffer should hold the resumed file.'));
});

test('without RESUME the editor starts with an empty buffer', () => {
    const machine = boot({settings: ['history = on'],
                          files: {STEVHIST: [...HISTORY_FILE, 'DSK1.BBB', 'DSK1.AAA'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});
    assert.equal(machine.option('resume'), false, 'RESUME defaults to off.');
    assertions.screenContains(machine, '[New file]');
    assert.deepEqual(machine.history(), ['DSK1.BBB', 'DSK1.AAA'],
                     'The history is still read, it is just not resumed.');
});

test('RESUME = ON with HISTORY = OFF starts with an empty buffer', () => {
    const machine = boot({settings: ['resume = on', 'history = off'],
                          files: {STEVHIST: [...HISTORY_FILE, 'DSK1.BBB'], BBB: ['SECOND']}});
    assert.equal(machine.option('resume'), true, 'RESUME = ON should be applied.');
    assert.equal(machine.option('history'), false, 'HISTORY = OFF should be applied.');
    assertions.screenContains(machine, '[New file]');
    assert.deepEqual(machine.history(), [],
                     'With HISTORY off the list is never read, so there is nothing to resume.');
});

test('RESUME = ON with no history file starts with an empty buffer', () => {
    const machine = boot({settings: ['resume = on'], files: {AAA: ['FIRST']}});
    assertions.screenContains(machine, '[New file]');

    // The editor is fully usable: the file can still be opened by hand.
    machine.openFile('DSK1.AAA');
    assert.match(machine.screen()[1], /^FIRST/,
                 assertions.describe(machine, 'A missing history must not hold up the editor.'));
});

test('RESUME = ON with a file that is gone reports the error and boots', () => {
    const machine = boot({settings: ['resume = on'],
                          files: {STEVHIST: [...HISTORY_FILE, 'DSK1.GONE'], AAA: ['FIRST']}});

    // The failed load leaves its message on screen, and Stevie still boots
    // into an empty editor that can open files by hand.
    const failure = machine.ioFailure();
    assert.ok(failure && /Failed loading file/i.test(failure),
              assertions.describe(machine, `A missing file should report its I/O error, found: ${failure}`));
    assertions.screenContains(machine, '[New file]');

    machine.openFile('DSK1.AAA');
    assert.match(machine.screen()[1], /^FIRST/,
                 assertions.describe(machine, 'The editor must stay usable after a failed resume.'));
});

test('the resumed file stays the most recent in the history', () => {
    const machine = boot({settings: ['resume = on'],
                          files: {STEVHIST: [...HISTORY_FILE, 'DSK1.BBB', 'DSK1.AAA'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});
    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), ['DSK1.BBB', 'DSK1.AAA'],
                     'Resuming records the file again but keeps the list as it was.');
});

test('menu Options writes RESUME back to the settings file', () => {
    const machine = boot({settings: ['resume = on'], files: {AAA: ['FIRST']}});

    machine.press('f9').type('o').type('s');       // menu → Options → Save settings
    machine.waitForText('Settings saved', {timeout: 120});
    disk.flushWrites(machine);

    const settings = disk.records(machine, 'STEVCFG') || [];
    const line = settings.find((l) => l.trimStart().startsWith('RESUME'));
    assert.ok(line, `expected a RESUME line in:\n${settings.join('\n')}`);
    assert.match(line.replace(/\s+/g, ' '), /^RESUME = ON(\s|$)/,
                 `RESUME should read "RESUME = ON", found "${line.trimEnd()}".`);
});