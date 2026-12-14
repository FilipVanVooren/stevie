'use strict';
// Line numbers in the editor pane: the gutter shows the line number of every
// row, right aligned in five digits plus a blank, and the text starts at
// column six. The gutter toggles with ^N in the editor or with 'T' (Gutter)
// in the "Shortcuts" menu, and the setting survives a reboot through LINENUM
// in DSK1.STEVCFG.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, OPTIONS} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/**
 * The VDP cursor position (@wyx), which is where the cursor actually blinks.
 * Distinct from the buffer cursor the status line reports: a toggle that
 * leaves @wyx stale shows the cursor on the wrong row while typing still
 * lands in the right one.
 */
function vdpCursor(machine) {
    const yx = machine.peek16(0x832a);
    return {row: yx >> 8, col: yx & 0xff};
}

/** Boot an editor with `lines` typed into the buffer. */
function prepare(lines = ['ALPHA BETA']) {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type(lines.join('\n'));
    machine.run(4);
    machine.press('home').run(4);
    machine.run(4);
    return machine;
}

/** Open the shortcuts menu through the main menu. */
function openShortcuts(machine) {
    machine.press('f9').run(10);
    machine.waitForText('Main Menu', {timeout: 200});
    machine.type('s').run(10);
    machine.waitForText(/Colors\s+Find\/Replace/, {timeout: 200});
    return machine;
}

/** Toggle the line numbers and wait for the menu to close. */
function toggle(machine) {
    openShortcuts(machine);
    machine.type('t').run(20);
    machine.waitFor((m) => !/Colors\s+Find/.test(m.text()), {timeout: 200,
                                                             message: 'the menu to close'});
    return machine;
}

test('the gutter is off by default', () => {
    const machine = prepare();
    assertions.lineEquals(machine, 1, 'ALPHA BETA');
    assert.equal(machine.option('lineNum'), false,
                 'A missing LINENUM setting keeps the gutter off.');
});

test('^N toggles the gutter straight from the editor', () => {
    const machine = prepare();
    machine.combo('ctrl+n').run(20);
    assertions.screenContains(machine, /1 ALPHA BETA/);
    machine.combo('ctrl+n').run(20);
    assertions.lineEquals(machine, 1, 'ALPHA BETA');
});

test('^N leaves the cursor on the row it was on', () => {
    // Toggling refreshes the pane through the command path, which parks the
    // VDP cursor at the saved editor position. Without saving @wyx around it
    // the cursor lands on a stale row, so it blinks near the top of the screen
    // while typing keeps going on the real one.
    const machine = bootStevie({mode});
    machine.alphaLock(true).type(
        Array.from({length: 25}, (_, i) => `Line ${i + 1}`).join('\n'));
    machine.run(8);
    // Which row the cursor sits on depends on the mode's pane size (the 24 row
    // modes scroll); all that matters is that it is not the first one.
    const before = vdpCursor(machine);
    assert.ok(before.row > 1,
              `the cursor should sit below the first row, not row ${before.row}`);

    // The refresh settles over a few frames, so let it before reading @wyx.
    machine.combo('ctrl+n').run(40);
    assertions.screenContains(machine, /25 LINE 25/);
    assert.equal(vdpCursor(machine).row, before.row,
                 'turning the gutter on must not move the cursor to another row');

    machine.combo('ctrl+n').run(40);
    assert.equal(vdpCursor(machine).row, before.row,
                 'turning the gutter off must not move the cursor to another row');
});

test('the gutter numbers every row', () => {
    const machine = prepare(['ALPHA BETA', 'GAMMA']);
    toggle(machine);
    assert.equal(machine.option('lineNum'), true);
    assertions.lineEquals(machine, 1, '    1 ALPHA BETA');
    assertions.lineEquals(machine, 2, '    2 GAMMA');
});

test('empty rows get a number too, rows below the buffer stay blank', () => {
    const machine = prepare(['ALPHA', '', 'GAMMA']);
    toggle(machine);
    assertions.lineEquals(machine, 1, '    1 ALPHA');
    assertions.lineEquals(machine, 2, '    2');            // the empty row
    assertions.lineEquals(machine, 3, '    3 GAMMA');
    // Below the last line the gutter is blank, not stale numbers.
    assertions.screenLacks(machine, /^ {4}4/m);
});

test('typing with the gutter on keeps numbers and text in sync', () => {
    const machine = prepare(['ALPHA BETA']);
    toggle(machine);
    machine.press('end').run(6);
    machine.type('!').run(10);
    assertions.lineEquals(machine, 1, '    1 ALPHA BETA!');
    // The number of the row did not move.
    assertions.screenContains(machine, /^ {4}1 /m);
});

test('END stops at the last visible column of a full line', () => {
    const machine = prepare(['A'.repeat(80)]);
    toggle(machine);
    machine.press('end').run(10);
    // Column 74 (1 based) is the last visible one: 80 - gutter width.
    assert.equal(machine.cursor().col, 80 - 6,
                 'END should stop right of the text window, not in the hidden part.');
});

test('the numbers follow the view window to the end of the file', () => {
    // 65 lines overflow even the tallest mode (6080 = 60 rows), so the
    // window must scroll in every mode. Records are padded to 41 chars for
    // the same reason as in fileio.test.cjs: js99er's DSR loses end-of-file
    // on some record/sector layouts and Stevie then reads past the file.
    const lines = Array.from({length: 65}, (_, i) => `LINE ${i + 1}`.padEnd(41, '.'));
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskFiles({BIG: lines})}});
    machine.run(4);
    machine.openFile('DSK1.BIG');
    machine.run(20);
    toggle(machine);
    machine.combo('ctrl+b').run(20);                       // to the bottom of the file
    machine.run(10);
    // The last rows carry their own numbers, the first rows left the window.
    assertions.screenContains(machine, /^ {3}65 LINE 65/m);
    assertions.screenLacks(machine, /^ {4}1 LINE 1/m);
});

test('the gutter and the ruler coexist', () => {
    const machine = prepare(['ALPHA BETA']);
    toggle(machine);
    openShortcuts(machine);
    machine.type('u').run(20);                             // ruler on as well
    machine.waitFor((m) => !/Colors\s+Find/.test(m.text()), {timeout: 200,
                                                             message: 'the menu to close'});
    assertions.screenContains(machine, /1 ALPHA BETA/);
    // The ruler row sits above the numbered text.
    assertions.screenContains(machine, /\.{5,}/);
});

test('LINENUM in the settings file turns the gutter on at startup', () => {
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskImage('STEVCFG', ['LINENUM = ON'])}});
    machine.run(10);
    assert.equal(machine.option('lineNum'), true,
                 'LINENUM = ON should set the flag at startup.');
    machine.alphaLock(true).type('ALPHA BETA').run(6);
    machine.press('home').run(4);
    machine.run(4);
    assertions.screenContains(machine, /^ {4}1 ALPHA BETA/m);
});

test('the toggle survives a reboot through the settings file', () => {
    // The settings save needs a DSK1 to write DSK1.STEVCFG to.
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.emptyDiskImage()}});
    machine.alphaLock(true).type('ALPHA BETA').run(4);
    machine.press('home').run(4);
    machine.run(4);
    toggle(machine);
    machine.press('f9').run(10);
    machine.waitForText('Main Menu', {timeout: 200});
    machine.type('o').run(10);                             // Options
    machine.type('s').run(20);                             // Save settings
    machine.waitForText('Settings saved', {timeout: 200});
    disk.flushWrites(machine);
    const saved = disk.records(machine, 'STEVCFG');
    assert.ok(saved, 'expected Stevie to write DSK1.STEVCFG');

    const machine2 = bootStevie({mode, disk: 'TIFDC',
                                 disks: {DSK1: disk.diskFiles({STEVCFG: saved})}});
    machine2.run(10);
    assert.equal(machine2.option('lineNum'), true,
                 'The saved LINENUM should come back at startup.');
    machine2.alphaLock(true).type('ALPHA BETA').run(6);
    machine2.press('home').run(4);
    machine2.run(4);
    assertions.screenContains(machine2, /^ {4}1 ALPHA BETA/m);
});