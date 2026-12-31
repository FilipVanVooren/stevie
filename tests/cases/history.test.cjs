'use strict';
// The file history: HISTORY switches tracking on (on by default), HISTFILE
// says which file holds it (DSK1.STEVHIST by default). Stevie records every
// file it loads or saves, most recent first, and mirrors the RAM list in that
// file so the list survives a reboot. With HISTORY off nothing is read,
// recorded or written.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');
const {cellColors} = require('../harness/screen.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const HEADER = 2;                       // Remark records on top of the file
// The picker lists start on the shared golden geometry (dialog.list.first,
// equ.asm - owner directive): two rows of margin, column header, rule,
// then the entries. Was row 2 before the placement fix.
const LIST_FIRST = 4;

// cmdb.dialog (cmdb.struct >a700 + 30) and cmdb.dialog.var (+32) - the
// picker's dialog ID and selected row. Both pickers are pure pickers now
// (owner directive: no input prompt field), so the selection is observed
// through the RAM word instead of through a command line on screen.
const CMDB_DIALOG = 0xa71e;
const CMDB_DIALOG_VAR = 0xa720;
const ID_DIALOG_HIST = 35;    // id.dialog.hist

// cmdb.cmd (cmdb.struct >a700 + 51) - the command-line buffer. The pickers
// still populate it internally so ENTER can load the selection; peeked to
// prove hammered keys never reach it and dropped paths never linger.
const CMDB_CMD = 0xa733;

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

/** The path in the command line of the dialog pane, or null when absent. */
function commandLine(machine) {
    const match = machine.screen().join('\n').match(/^\S\s>(.*)$/m);
    if (!match) return null;
    return match[1].replace(/\s*\u00b7\s*$/, '').trimEnd();   // drop the pane border
}

/** Open the recent-files picker through the File menu (H). */
function picker(machine) {
    machine.press('f9').run(10).type('f').run(10).type('h').run(40);
    return machine;
}

/** Rows of the list: margin, header, rule, then one path per row. */
function listed(machine, rows = 10) {
    return machine.screen().slice(LIST_FIRST, LIST_FIRST + rows)
                  .map((line) => line.trimEnd().trimStart())
                  .filter((line) => line !== '');
}

test('history is on by default and records files without a settings line', () => {
    const machine = boot({settings: ['linelen = on'], files: {AAA: ['FIRST']}});
    assert.equal(machine.option('history'), true, 'HISTORY defaults to on.');
    assert.equal(machine.option('histFile'), 'DSK1.STEVHIST',
                 'The default history file is DSK1.STEVHIST.');

    machine.openFile('DSK1.AAA');
    disk.flushWrites(machine);

    assert.deepEqual(machine.history(), ['DSK1.AAA'],
                     'The file just loaded is recorded by default.');
    assert.ok(disk.hasFile(machine, 'STEVHIST'),
              assertions.describe(machine, 'The history file is written by default.'));
});

test('HISTORY = off writes nothing', () => {
    const machine = boot({settings: ['history = off'], files: {AAA: ['FIRST']}});
    assert.equal(machine.option('history'), false, 'HISTORY = off should be applied.');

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
    // The multi-file model keeps at most ten files open at once (edb.table.limit
    // defaults to 10), so the eleven files cannot all be opened. Seed the ten
    // earlier entries through the history file and open the eleventh - the list
    // must still trim to the ten most recent, dropping the least recent one.
    const files = {STEVHIST: []};
    for (let i = 10; i >= 1; i--) files.STEVHIST.push(`DSK1.F${String(i).padStart(3, '0')}`);
    files.F011 = ['content'];
    const machine = boot({settings: ['history = on'], files});

    machine.openFile('DSK1.F011');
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

test('menu Recent files lists the recorded files, most recent first', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);

    picker(machine);

    assert.ok(machine.screen().join('\n').includes('Recent files'),
              assertions.describe(machine, 'The dialog header should read "Recent files".'));
    assert.deepEqual(listed(machine), ['DSK1.CCC', 'DSK1.BBB', 'DSK1.AAA'],
                     assertions.describe(machine, 'The list should be most recent first.'));
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'The most recent file should be the selected row.'));
});

test('the picker list starts on the File Buffers golden list-origin row', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND']}});
    machine.openFile('DSK1.AAA');
    machine.openFile('DSK1.BBB');

    // Golden reference (#165 cross-check technique): open the File Buffers
    // switcher (^K) live and read where ITS list starts - the picker family
    // must place its entries on the same screen row (owner directive; the
    // pickers used to render from the very top).
    machine.combo('ctrl+k').run(60);
    let golden = -1;
    for (const [r, line] of machine.screen().entries()) {
        if (/^ {2}#\d+\s/.test(line)) { golden = r; break; }
    }
    assert.ok(golden >= 0, 'the File Buffers list was not found on screen');
    machine.press('esc').run(60);               // F9 back to the editor

    machine.combo('ctrl+y').run(80);            // the Recent files picker
    let origin = -1;
    for (const [r, line] of machine.screen().entries()) {
        if (/^ {2}DSK1\./.test(line)) { origin = r; break; }
    }
    assert.ok(origin >= 0, 'the picker list was not found on screen');
    assert.equal(origin, golden,
                 assertions.describe(machine, `Recent files origin ${origin} != File Buffers origin ${golden}`));
});

test('^y in the editor opens the history picker', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);

    machine.combo('ctrl+y').run(40);

    assert.ok(machine.screen().join('\n').includes('Recent files'),
              assertions.describe(machine, '^Y should open the "Recent files" dialog.'));
    assert.deepEqual(listed(machine), ['DSK1.CCC', 'DSK1.BBB', 'DSK1.AAA'],
                     assertions.describe(machine, 'The list should be most recent first.'));
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'The most recent file should be the selected row.'));

    // The dialog closes back into the editor like any other dialog.
    machine.press('f9').run(60);
    assert.doesNotMatch(machine.screen().join('\n'), /Recent files/,
                        assertions.describe(machine, 'F9 should close the picker again.'));
});

test('the history picker opens straight away from a dirty buffer', () => {
    const machine = boot({settings: ['history = on'], files: {AAA: ['FIRST']}});
    machine.openFile('DSK1.AAA');

    machine.type('X').run(20);                   // make the buffer dirty
    machine.combo('ctrl+y').run(60);

    // Multi-file (WIP §3.5): the picker no longer warns - a switch from
    // a dirty buffer preserves the edits (edb.file.flushrow + the FCB
    // snapshot), so there is nothing destructive to confirm.
    assert.doesNotMatch(machine.screen().join('\n'), /Unsaved changes/,
                 assertions.describe(machine, 'The picker should open without a warning.'));
    assert.match(machine.screen().join('\n'), /Recent files/,
                 assertions.describe(machine, 'The picker should be up.'));
});

test('FE/X moves the selection', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);

    picker(machine);
    const bar = (row) => cellColors(machine, row, 4);
    assert.notDeepEqual(bar(LIST_FIRST), bar(LIST_FIRST + 1),
                        assertions.describe(machine, 'The selected path should be highlighted.'));

    machine.press('down').run(60);
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 1,
                 assertions.describe(machine, 'One row down should select the second file.'));
    assert.notDeepEqual(bar(LIST_FIRST + 1), bar(LIST_FIRST), 'The highlight should follow the selection.');
    assert.deepEqual(bar(LIST_FIRST), cellColors(machine, LIST_FIRST + 2, 4),
                     'The row left behind should look like an unselected row again.');

    machine.press('up').run(60).press('up').run(60);
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 2,
                 assertions.describe(machine, 'Above the first entry the list should wrap to the last one.'));
});

test('the color bar covers the first column when moving the selection', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);
    picker(machine);

    const cell = (row, col) => cellColors(machine, row, col);
    const bar = cell(LIST_FIRST, 4);               // selected row (first entry)
    const plain = cell(LIST_FIRST + 1, 4);         // an unselected row

    // Opening the dialog bars the selected row from column 1 on.
    assert.deepEqual(cell(LIST_FIRST, 1), bar,
                     assertions.describe(machine, 'Column 1 of the selected row should be barred.'));

    // Regression: moving down used to repaint the first cell of the new row in
    // the normal colour - the picker left @wyx on the selected row, and the key
    // action trampoline handed it to the FB cursor code, which recorded it as
    // the cursor position and overwrote the first barred cell on the next move.
    machine.press('down').run(60);
    for (const col of [1, 2, 3]) {
        assert.deepEqual(cell(LIST_FIRST + 1, col), bar,
                         assertions.describe(machine, `Column ${col} of the selected row should be barred.`));
    }
    assert.deepEqual(cell(LIST_FIRST, 1), plain,
                     assertions.describe(machine, 'The deselected row should be normal again.'));

    machine.press('up').run(60);
    assert.deepEqual(cell(LIST_FIRST, 1), bar,
                     assertions.describe(machine, 'Column 1 should stay barred after moving up.'));
    assert.deepEqual(cell(LIST_FIRST + 1, 1), plain,
                     assertions.describe(machine, 'The deselected row should be normal again.'));
});

test('ENTER loads the highlighted file and records it as most recent', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);

    picker(machine);
    machine.press('down').run(60);
    machine.press('enter').run(90);

    // topLineContent strips the leading "#N" slot-tag field off the status line.
    assert.equal(topLineContent(machine).split(' ')[0], 'DSK1.BBB',
                 assertions.describe(machine, 'ENTER should open the highlighted file.'));
    assert.match(machine.screen()[1], /^SECOND/,
                 assertions.describe(machine, 'The buffer should hold the opened file.'));

    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), ['DSK1.BBB', 'DSK1.CCC', 'DSK1.AAA'],
                     'A file picked from the history becomes the most recent one.');
});

test('FCTN/1 drops the selected file from the list and from the file', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);

    picker(machine);
    machine.press('del').run(60);

    assert.deepEqual(machine.history(), ['DSK1.BBB', 'DSK1.AAA'],
                     assertions.describe(machine, 'FCTN/1 should drop the selected (most recent) file.'));
    assert.deepEqual(listed(machine), ['DSK1.BBB', 'DSK1.AAA'],
                     assertions.describe(machine, 'The list should be redrawn without the dropped file.'));
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'The selection should move to the file below.'));

    // The file write is deferred to task.hist.save and lands after the key
    // is released; wait for the effect instead of counting frames.
    machine.waitFor((m) => {
        disk.flushWrites(m);
        return JSON.stringify(saved(m)) === JSON.stringify(['DSK1.BBB', 'DSK1.AAA']);
    }, {timeout: 300, message: 'the deferred history write to land'});
    assert.deepEqual(saved(machine), ['DSK1.BBB', 'DSK1.AAA'],
                     'The history file should be rewritten without the dropped file.');
});

test('holding FCTN/1 in the picker drops one entry - the deferred write ends the re-fire cycle', () => {
    // The same re-fire the favorites flag had: the drop used to write the
    // history file synchronously inside the key action, blocking TMGR for
    // ~30 frames; a key still held when the block ended was re-delivered
    // as a fresh press, dropping another entry (found while fixing the
    // favorites double-fire - WIP-favorites.md). The write is deferred to
    // task.hist.save now, and the task postpones it while the key is held.
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);

    picker(machine);
    machine.press('del', {hold: 90, gap: 10});    // a deliberate, long press

    assert.deepEqual(machine.history(), ['DSK1.BBB', 'DSK1.AAA'],
                     'One press drops one entry, however long the key is held.');
    machine.waitFor((m) => {
        disk.flushWrites(m);
        return JSON.stringify(saved(m)) === JSON.stringify(['DSK1.BBB', 'DSK1.AAA']);
    }, {timeout: 300, message: 'the deferred history write to land'});
});

test('dropping the last row keeps a valid selection', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(name);

    picker(machine);
    machine.press('down').run(60).press('down').run(60);   // Select the least recent file
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 2);
    machine.press('del').run(60);

    assert.deepEqual(machine.history(), ['DSK1.CCC', 'DSK1.BBB'],
                     assertions.describe(machine, 'The selected (least recent) file should be gone.'));
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 1,
                 assertions.describe(machine, 'With the last row dropped the selection should move up.'));
});

test('the picker survives dropping every entry', () => {
    const machine = boot({settings: ['history = on'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND']}});
    for (const name of ['DSK1.AAA', 'DSK1.BBB']) machine.openFile(name);

    picker(machine);
    machine.press('del').run(60);
    machine.press('del').run(60);

    assert.deepEqual(machine.history(), [],
                     assertions.describe(machine, 'Both entries should be dropped.'));
    assert.match(machine.screen()[LIST_FIRST], /Nothing recorded yet/,
                 assertions.describe(machine, 'An emptied list should explain itself.'));
    assert.equal(commandLine(machine), null,
                 assertions.describe(machine, 'The picker renders no prompt field at all.'));
    assert.equal(machine.peek8(CMDB_CMD), 0,
                 assertions.describe(machine, 'The command buffer must not still hold a dropped path.'));

    machine.press('enter').run(60);
    const screen = machine.screen().join('\n');
    assert.match(screen, /Recent files/,
                 assertions.describe(machine, 'ENTER on the emptied list should keep the dialog open.'));
    assert.doesNotMatch(screen, /crashed/i,
                        assertions.describe(machine, 'Dropping every entry must not crash.'));

    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), [],
                     'The history file should end up without any path.');
});

test('the picker says so when nothing was recorded', () => {
    const machine = boot({settings: ['history = off', 'linelen = on'], files: {AAA: ['FIRST']}});
    machine.openFile('DSK1.AAA');

    picker(machine);

    assert.match(machine.screen()[LIST_FIRST], /Nothing recorded yet/,
                 assertions.describe(machine, 'With HISTORY off the list is empty and should say why.'));
    machine.press('enter').run(60);
    const screen = machine.screen().join('\n');
    assert.match(screen, /Recent files/,
                 assertions.describe(machine, 'ENTER on an empty list should keep the dialog open.'));
    assert.doesNotMatch(screen, /crashed/i,
                        assertions.describe(machine, 'ENTER on an empty list must not crash.'));
});

test('the Recent files picker shows no input prompt field', () => {
    // Owner directive: the prompt field comes off both pickers. The
    // selection stays internal (ENTER still loads it) but the pane never
    // renders a command line, list empty or populated.
    const machine = boot({settings: ['history = on'],
                          files: {STEVHIST: ['# remark', 'DSK1.AAA', 'DSK1.BBB'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});

    picker(machine);

    assert.ok(machine.screen().join('\n').includes('Recent files'),
              assertions.describe(machine, 'The dialog header should read "Recent files".'));
    assert.deepEqual(listed(machine), ['DSK1.AAA', 'DSK1.BBB'],
                     assertions.describe(machine, 'The seeded list should still render.'));
    assert.equal(commandLine(machine), null,
                 assertions.describe(machine, 'The picker must not render an input prompt field.'));
    assert.doesNotMatch(machine.screen().join('\n'), /^\S\s>/m,
                 assertions.describe(machine, 'No ">" prompt glyph anywhere on screen.'));
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'The first entry should be the selected row.'));
});

test('key hammering in the Recent files picker leaves the machine alive and the line untouched', () => {
    // The picker swallows unbound keys whole (the dialog-ID gate in
    // edkey.key.process): printable keys must not reach the command-line
    // buffer while it is up. The selection still populates cmdb.cmd
    // internally so ENTER can load it - that internal copy is the
    // invariant pinned here: snapshot it, hammer, compare. Only printable
    // keys are hammered: FE/X, F1 and ENTER have real jobs on a populated
    // list and would legitimately change the selection or the buffer.
    const machine = boot({settings: ['history = on'],
                          files: {STEVHIST: ['# remark', 'DSK1.AAA', 'DSK1.BBB'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});

    picker(machine);

    const snapshot = Array.from({length: 16}, (_, i) => machine.peek8(CMDB_CMD + i));
    machine.type('ABCDEFGHIJ'.repeat(12)).run(120);   // 120 printable keys

    assert.equal(machine.peek16(CMDB_DIALOG), ID_DIALOG_HIST,
                 assertions.describe(machine, 'The picker should still be up after the hammering.'));
    assert.deepEqual(Array.from({length: 16}, (_, i) => machine.peek8(CMDB_CMD + i)), snapshot,
                     assertions.describe(machine, 'Hammered keys must not reach the command buffer.'));
    assert.equal(commandLine(machine), null,
                 assertions.describe(machine, 'Still no prompt field after the hammering.'));
    assert.match(machine.screen()[LIST_FIRST], /DSK1\.AAA/,
                 assertions.describe(machine, 'The list should be untouched.'));
    assert.doesNotMatch(machine.text(), /crashed/i,
                 assertions.describe(machine, 'Key hammering must not crash Stevie.'));
});
