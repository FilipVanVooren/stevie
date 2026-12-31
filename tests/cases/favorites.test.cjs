'use strict';
// The favorites list: paths the user flags with ^K in the Open dialog, kept
// in RAM (cfg.fav.struct), mirrored in DSK1.STEVFAVS (DIS/VAR 80, two remark
// records on top, one path per record) and read back at startup. The FAVORITES
// option redirects the file; menu File → Recent/Favorites (F) opens the picker, which
// shares its dialog code with the file history (dialog.hist).
//
// Two regression guards live here:
// - d7384815: the favorites list is read at startup even when NO STEVCFG
//   exists, so several cases boot with a STEVFAVS and no settings file.
// - 15805f26: the overlay messages ('Added to favorites' and friends)
//   pick their text after hchar and at overwrote tmp0; the messages are
//   asserted on screen below.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
// The picker lists start on the shared golden geometry (dialog.list.first,
// equ.asm - owner directive): two rows of margin, column header, rule,
// then the entries. Was row 2 before the placement fix.
const LIST_FIRST = 4;
const HEADER = 2;                       // Remark records on top of the file

// The favorites list in RAM - cfg.fav.struct in src/modules/equ.asm. The
// harness only reads cfg.fav.fname (machine.option('favorites')), so the
// count and the entries are peeked here, like harness HISTORY is for history.
const FAV = {count: 0xfa00, list: 0xfa40, entrySize: 62, max: 20};

// cmdb.dialog - the dialog ID word (cmdb.struct >a700 + 30). The directory
// handover case peeks it directly: the bug it guards against is exactly a
// dialog ID that was not switched.
const CMDB_DIALOG = 0xa71e;
const ID_DIALOG_OPEN = 10;   // id.dialog.open
const ID_DIALOG_FAV = 36;    // id.dialog.fav

// cmdb.dialog.var (cmdb.struct >a700 + 32) - the picker's selected row. The
// Favorites picker is a pure picker without an input prompt (user directive:
// "make sure there is no prompt field"), so the selection is observed here
// instead of through the command line the way the Recent files picker shows it.
const CMDB_DIALOG_VAR = 0xa720;

// cmdb.cmd (cmdb.struct >a700 + 51) - the command-line buffer. Peeked to
// prove the picker never fills it from an uninitialized list slot.
const CMDB_CMD = 0xa733;

// edb.dirty (edb.struct >a500 + 6) - the buffer's modified flag.
const EDB_DIRTY = 0xa506;

/** The paths of the favorites list in RAM, in the order they were flagged. */
function favorites(machine) {
    const count = machine.peek16(FAV.count);
    const entries = [];
    for (let i = 0; i < count; i++) {
        const address = FAV.list + i * FAV.entrySize;
        const length = machine.peek8(address);
        let text = '';
        for (let k = 0; k < length; k++) text += String.fromCharCode(machine.peek8(address + 1 + k));
        entries.push(text);
    }
    return entries;
}

/**
 * Boot with DSK1 holding a settings file plus the files a case can open.
 * Pass `settings: null` for a disk without STEVCFG at all.
 */
function boot({settings = [], files = {}, ...rest} = {}) {
    const onDisk = settings === null ? {...files} : {STEVCFG: settings, ...files};
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(onDisk)}, ...rest});
}

/** The paths of a favorites file on DSK1, without the remark records. */
function saved(machine, name = 'STEVFAVS') {
    const records = disk.records(machine, name);
    return records && records.slice(HEADER).map((line) => line.trimEnd());
}

/** The path in the command line of the dialog pane, or null when absent. */
function commandLine(machine) {
    const match = machine.screen().join('\n').match(/^\S\s>(.*)$/m);
    if (!match) return null;
    return match[1].replace(/\s*\u00b7\s*$/, '').trimEnd();   // drop the pane border
}

/** Open the Favorites picker through menu File → Recent/Favorites (F). */
function favPicker(machine) {
    machine.press('f9').run(10).type('f').run(10).type('f').run(40);
    return machine;
}

/** Rows of the list: the pane starts with a header, a rule, then one path. */
function listed(machine, rows = 10) {
    return machine.screen().slice(LIST_FIRST, LIST_FIRST + rows)
                  .map((line) => line.trimEnd().trimStart())
                  .filter((line) => line !== '');
}

/** Open the Open dialog and load the DSK1 catalog into it. */
function openCatalog(machine) {
    // The buffer is clean at boot; the open flow no longer gates on
    // edb.dirty anyway (multi-file, WIP §3.5).
    machine.combo('ctrl+o').run(40);      // the Open dialog
    machine.combo('ctrl+1').run(100);     // and the DSK1 catalog; the first
    return machine;                       // entry is selected and offered
}

/** The overlay messages F1 in the Open dialog can show. */
const FAV_MESSAGES = /Added to favorites|Favorite removed|Favorite list full/;

/** Wait until a one-shot task has cleared the overlay message again. */
function messageGone(machine) {
    machine.waitFor((m) => !FAV_MESSAGES.test(m.text()),
                    {timeout: 300, message: 'the favorites overlay message to clear'});
}

/** Read what Stevie wrote back and boot again from the same disk. */
function reboot(machine) {
    disk.flushWrites(machine);
    const image = disk.snapshot(machine);
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: image}});
}

// --------------------------------------------------------------------------
// The FAVORITES option
// --------------------------------------------------------------------------

test('the favorites file defaults to DSK1.STEVFAVS', () => {
    const machine = boot({settings: ['linelen = on'], files: {AAA: ['FIRST']}});
    assert.equal(machine.option('favorites'), 'DSK1.STEVFAVS',
                 'A settings file without a FAVORITES line keeps the default file.');
});

test('FAVORITES = DSK1.MYFAVS redirects the file the list is read from', () => {
    const machine = boot({settings: ['favorites = DSK1.MYFAVS'],
                          files: {MYFAVS: ['# seeded list', 'DSK1.AAA'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});
    assert.equal(machine.option('favorites'), 'DSK1.MYFAVS', 'The FAVORITES option should be applied.');

    favPicker(machine);
    assert.deepEqual(listed(machine), ['DSK1.AAA'],
                     assertions.describe(machine, 'The picker should read the redirected file.'));
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'The seeded path should be the selected row.'));
});

test('FAVORITES = DSK1.MYFAVS redirects the file the list is written to', () => {
    const machine = boot({settings: ['favorites = DSK1.MYFAVS'],
                          files: {AAA: ['FIRST'], BBB: ['SECOND']}});
    openCatalog(machine);
    const path = commandLine(machine);
    assert.match(path, /^DSK1\./,
                 assertions.describe(machine, 'The DSK1 catalog should be loaded with a selection.'));

    machine.combo('ctrl+k').run(10);
    machine.waitForText('Added to favorites', {timeout: 120});

    assert.deepEqual(favorites(machine), [path], 'The flagged path is in the RAM list.');
    // The file write is deferred to task.fav.save and lands after the key
    // is released; the overlay message clears only after that write.
    messageGone(machine);
    disk.flushWrites(machine);
    assert.ok(disk.hasFile(machine, 'MYFAVS'),
              assertions.describe(machine, 'A flagged path should be written to the redirected file.'));
    assert.equal(disk.hasFile(machine, 'STEVFAVS'), false,
                 'The default file must not be written once FAVORITES names another.');

    const records = disk.records(machine, 'MYFAVS');
    assert.equal(records.length, HEADER + 1, 'The file should hold the remarks and the one path.');
    assert.equal(records[HEADER].trimEnd(), path, 'The flagged path is the first record after the remarks.');
});

test('menu Options writes FAVORITES back and the setting survives a reload', () => {
    const machine = boot({settings: ['favorites = DSK1.MYFAVS'], files: {AAA: ['FIRST']}});

    machine.press('f9').type('o').type('s');       // menu → Options → Save settings
    machine.waitForText('Settings saved', {timeout: 120});
    disk.flushWrites(machine);

    const settingsFile = disk.records(machine, 'STEVCFG') || [];
    const line = settingsFile.find((entry) => entry.trimStart().startsWith('FAVORITES'));
    assert.ok(line, `expected a FAVORITES line in:\n${settingsFile.join('\n')}`);
    assert.match(line.replace(/\s+/g, ' '), /^FAVORITES = DSK1\.MYFAVS(\s|$)/,
                 `FAVORITES should read "FAVORITES = DSK1.MYFAVS", found "${line.trimEnd()}".`);

    // What Stevie writes must be what Stevie reads.
    const again = boot({settings: settingsFile.map((entry) => entry.trimEnd()),
                        files: {AAA: ['FIRST']}});
    assert.equal(again.option('favorites'), 'DSK1.MYFAVS',
                 'Saving and reloading should keep the redirected favorites file.');
});

// --------------------------------------------------------------------------
// ^K in the Open dialog
// --------------------------------------------------------------------------

test('^K in the Open dialog flags and unflags the selected file', () => {
    const machine = boot({settings: null, files: {AAA: ['FIRST'], BBB: ['SECOND']}});
    openCatalog(machine);

    // The command line offers exactly the path F1 flags (cat.fullfname);
    // which of the two files the catalog lists first is not asserted here.
    const path = commandLine(machine);
    assert.match(path, /^DSK1\./,
                 assertions.describe(machine, 'The DSK1 catalog should be loaded with a selection.'));

    machine.combo('ctrl+k').run(10);
    machine.waitForText('Added to favorites', {timeout: 120});
    messageGone(machine);

    assert.deepEqual(favorites(machine), [path], 'The flagged path is in the RAM list.');
    disk.flushWrites(machine);
    assert.ok(disk.hasFile(machine, 'STEVFAVS'),
              assertions.describe(machine, 'Flagging a file should create DSK1.STEVFAVS.'));
    const records = disk.records(machine, 'STEVFAVS');
    assert.match(records[0], /^# STEVIE FAVORITES/, 'The file starts with the remark about the feature.');
    assert.match(records[1], /^# ONE PATH PER RECORD/, 'The file carries the remark about the format.');
    assert.equal(records[HEADER].trimEnd(), path, 'The flagged path is the first record after the remarks.');

    // Unflag: ^K on the same selection toggles it out of the list and the file.
    machine.combo('ctrl+k').run(10);
    machine.waitForText('Favorite removed', {timeout: 120});
    messageGone(machine);
    assert.deepEqual(favorites(machine), [], 'Unflagging empties the RAM list again.');
    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), [], 'The file is rewritten without the dropped path.');

    // F1 is a toggle, so flagging the same path twice ends with one entry
    // only after the third press; the round trip must leave exactly that
    // one entry - a drop that corrupts the list would show up as a
    // duplicate or a hole in it.
    machine.combo('ctrl+k').run(10);
    machine.waitForText('Added to favorites', {timeout: 120});
    messageGone(machine);
    assert.deepEqual(favorites(machine), [path], 'Flagging the same path again keeps one entry.');
    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), [path], 'The file holds the one entry again.');
});

test('holding ^K flags the file once - the deferred write ends the re-fire cycle', () => {
    // The flag action used to rewrite the favorites file synchronously,
    // inside the keyboard hook - which runs inside TMGR. The write blocked
    // TMGR for its duration (~30 frames), and a key still held when the
    // block ended was re-delivered as a fresh press: one press showed
    // "Added to favorites" and then immediately "Favorite removed" (found
    // in manual verification of the feature). The write is deferred to
    // task.fav.save now, and the task postpones it while the key is held,
    // so a press toggles once however long it lasts.
    const machine = boot({settings: null, files: {AAA: ['FIRST'], BBB: ['SECOND']}});
    openCatalog(machine);

    const path = commandLine(machine);
    assert.match(path, /^DSK1\./,
                 assertions.describe(machine, 'The DSK1 catalog should be loaded with a selection.'));

    machine.combo('ctrl+k', {hold: 90, gap: 10});   // a deliberate, long press
    // The overlay message is gone by now (the long press outlasts the
    // one-shot that clears it), so the list itself is the assertion.
    assert.deepEqual(favorites(machine), [path],
                     'One press flags once, however long the key is held.');
    // A long press postpones the write until the key is released, so the
    // write can start at the same moment the overlay message clears; wait
    // for the file itself instead of the message.
    machine.waitFor((m) => {
        disk.flushWrites(m);
        return JSON.stringify(saved(m)) === JSON.stringify([path]);
    }, {timeout: 300, message: 'the deferred favorites write to land'});
    assert.deepEqual(saved(machine), [path],
                     'The deferred write lands after the key is released.');
});

test('F1 in the Open dialog is the delete-character key, not the flag key', () => {
    // FCTN/1 is the delete-character key of the filename field (the
    // pane.focus.cmdb entry in keymap_actions.cmdb). The favorites flag
    // moved to ^K so F1 keeps that job in the dialog too; a dialog-scope
    // binding on F1 would shadow the character delete here.
    const machine = boot({settings: null, files: {AAA: ['FIRST']}});
    openCatalog(machine);

    const path = commandLine(machine);
    assert.match(path, /^DSK1\./,
                 assertions.describe(machine, 'The DSK1 catalog should be loaded with a selection.'));

    machine.press('f1').run(10);        // delete-character at the append position, not flag

    assert.equal(commandLine(machine), path.slice(0, -1),
                 'F1 should delete the last character of the filename.');
    assert.deepEqual(favorites(machine), [],
                     'F1 must not flag anything - that is ^K now.');
});

test('the twenty-first flag reports that the list is full', () => {
    // 20 favorites that are not on the catalog, so the flag below cannot be
    // a toggle of an entry that is already listed.
    const seeded = Array.from({length: 20}, (_, i) => `DSK2.F${String(i + 1).padStart(2, '0')}`);
    const machine = boot({settings: null,
                          files: {STEVFAVS: ['# STEVIE FAVORITES - FILES AND DIRECTORIES FLAGGED BY THE USER',
                                             '# ONE PATH PER RECORD; A HASH SIGN STARTS A REMARK LINE',
                                             ...seeded],
                                  AAA: ['FIRST']}});

    openCatalog(machine);
    machine.combo('ctrl+k').run(10);
    machine.waitForText('Favorite list full', {timeout: 120});

    assert.deepEqual(favorites(machine), seeded, 'A full list keeps its 20 entries.');
    disk.flushWrites(machine);
    assert.deepEqual(saved(machine), seeded, 'The file must not be rewritten when the list is full.');
});

// --------------------------------------------------------------------------
// The Favorites picker (menu File → Recent/Favorites, F)
// --------------------------------------------------------------------------

test('the Favorites picker explains an empty list and F9 closes it', () => {
    const machine = boot({settings: null, files: {AAA: ['FIRST']}});

    favPicker(machine);

    assert.ok(machine.screen().join('\n').includes('Favorites'),
              assertions.describe(machine, 'The dialog header should read "Favorites".'));
    assert.match(machine.screen()[LIST_FIRST], /No favorites yet - flag one with \^K in the Open dialog/,
                 assertions.describe(machine, 'An empty list should explain how to fill it.'));
    assert.match(machine.text(), /F9 Menu\s+ENTER Open\s+FE\/X Select\s+F1 Remove/,
                 assertions.describe(machine, 'The key line should list the picker keys.'));

    machine.press('f9');
    machine.waitFor((m) => /Main Menu/.test(m.text()),
                    {timeout: 300, message: 'F9 to close the picker back to the main menu'});
    // The frame buffer dump that restores the editor is suspended while a
    // dialog pane is visible - a full-screen dialog owns the editor rows
    // while it is open - so the picker's rows stay visible above the menu.
    // Closing the menu hides the pane, and cmdb.dialog.close marks the
    // frame buffer dirty (as does opening the menu), so the editor is
    // dumped over whatever the picker drew.
    machine.press('f9');
    machine.waitFor((m) => !/No favorites yet/.test(m.text()) && /\[New file\]/.test(m.text()),
                    {timeout: 300, message: 'the editor to be dumped over the picker'});
});

test('the Favorites picker lists a seeded list and FE/X moves the selection', () => {
    const machine = boot({settings: null,
                          files: {STEVFAVS: ['# remark', 'DSK1.AAA', 'DSK1.BBB'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});

    favPicker(machine);

    assert.deepEqual(listed(machine), ['DSK1.AAA', 'DSK1.BBB'],
                     assertions.describe(machine, 'The list should show the seeded paths in order.'));
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'The first path should be the selected row.'));

    machine.press('down').run(60);            // FE/X moves the selection
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 1,
                 assertions.describe(machine, 'One row down should select the second path.'));

    machine.press('up').run(60);
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'One row up should select the first path again.'));
});

test('ENTER in the Favorites picker opens the highlighted file', () => {
    const machine = boot({settings: null, files: {STEVFAVS: ['DSK1.AAA'], AAA: ['FIRST']}});

    favPicker(machine);
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'The only path should be the selected row.'));

    machine.press('enter');
    machine.waitFor((m) => topLineContent(m).toUpperCase().startsWith('DSK1.AAA'),
                    {timeout: 600, message: 'the picker to load DSK1.AAA'});
    machine.run(20);
    assert.match(machine.screen()[1], /^FIRST/,
                 assertions.describe(machine, 'ENTER should open the highlighted file.'));
});

test('FCTN-Y in the editor opens the Favorites picker', () => {
    const machine = boot({settings: null, files: {STEVFAVS: ['DSK1.AAA'], AAA: ['FIRST']}});

    machine.combo('fctn+y').run(60);

    assert.equal(machine.peek16(CMDB_DIALOG), ID_DIALOG_FAV,
                 assertions.describe(machine, 'FCTN-Y should open the favorites picker.'));
    assert.deepEqual(listed(machine), ['DSK1.AAA'],
                     'The picker should list the favorites.');
});

test('the Favorites list starts on the File Buffers golden list-origin row', () => {
    const machine = boot({settings: null, files: {STEVFAVS: ['DSK1.AAA'], AAA: ['FIRST']}});

    // Golden reference (#165 cross-check technique): the live File Buffers
    // switcher (^K) - its slot rows carry the same two-space column prefix
    // as the picker entries, and both must start on the same screen row
    // (owner directive; the pickers used to render from the very top).
    machine.combo('ctrl+k').run(60);
    let golden = -1;
    for (const [r, line] of machine.screen().entries()) {
        if (/^ {2}#\d+\s/.test(line)) { golden = r; break; }
    }
    assert.ok(golden >= 0, 'the File Buffers list was not found on screen');
    machine.press('esc').run(60);               // F9 back to the editor

    machine.combo('fctn+y').run(80);            // the Favorites picker
    let origin = -1;
    for (const [r, line] of machine.screen().entries()) {
        if (/^ {2}DSK1\./.test(line)) { origin = r; break; }
    }
    assert.ok(origin >= 0, 'the favorites list was not found on screen');
    assert.equal(origin, golden,
                 assertions.describe(machine, `Favorites origin ${origin} != File Buffers origin ${golden}`));
});

test('FCTN-Y stays out of the way inside another dialog', () => {
    const machine = boot({settings: null, files: {STEVFAVS: ['DSK1.AAA'], AAA: ['FIRST']}});

    machine.combo('ctrl+o').run(40);       // The Open dialog
    machine.combo('fctn+y').run(40);       // editor-only scope: ignored

    assert.equal(machine.peek16(CMDB_DIALOG), ID_DIALOG_OPEN,
                 assertions.describe(machine, 'FCTN-Y should not re-enter the picker from the Open dialog.'));
});

test('the picker opens straight away from a dirty buffer', () => {
    const machine = boot({settings: null, files: {STEVFAVS: ['DSK1.AAA'], AAA: ['FIRST']}});

    machine.type('X').run(20);                   // make the buffer dirty
    machine.combo('fctn+y').run(60);

    // Multi-file (WIP §3.5): the picker no longer warns - a switch from
    // a dirty buffer preserves the edits (edb.file.flushrow + the FCB
    // snapshot), so there is nothing destructive to confirm.
    assert.doesNotMatch(machine.screen().join('\n'), /Unsaved changes/,
                 assertions.describe(machine, 'The picker should open without a warning.'));
    assert.match(machine.screen().join('\n'), /Favorites/,
                 assertions.describe(machine, 'The picker should be up.'));
});

test('backing out of the picker keeps the editor and the changes', () => {
    const machine = boot({settings: null, files: {STEVFAVS: ['DSK1.AAA'], AAA: ['FIRST']}});

    machine.type('X').run(20);
    machine.combo('fctn+y').run(60);             // picker opens straight away
    machine.press('esc').run(60);                // F9 back

    assert.doesNotMatch(machine.screen().join('\n'), /Unsaved changes/,
                        'The picker should never have raised a warning.');
    assert.notEqual(machine.peek8(EDB_DIRTY), 0,
                    'Backing out should keep the buffer dirty.');
});

test('the help lists FCTN-Y next to Recent files', () => {
    const machine = boot({settings: null, files: {AAA: ['FIRST']}});

    machine.combo('ctrl+h').run(60);       // The help dialog, first page

    const text = machine.screen().join('\n');
    assert.match(text, /ctrl y\s+\^y\s+Recent files/, 'The help should list the recent-files shortcut.');
    // The favorites line lives on the first help page everywhere except
    // 24x80, whose columns are slot-limited and carry it on page 2 - so
    // page through exactly like a reader would instead of pinning page 1.
    let found = /fctn y\s+Favorite files/.test(text);
    for (let page = 0; !found && page < 2; page++) {
        machine.press('space').run(60);
        found = /fctn y\s+Favorite files/.test(machine.screen().join('\n'));
    }
    assert.ok(found, 'The help should list the FCTN-Y favorites shortcut on some page.');
});

test('ENTER on a directory favorite browses it in the Open dialog', () => {
    // js99er's TIFDC has no subdirectories, so the case uses the root
    // catalog "DSK1." as the directory favorite - the handover does not
    // care which directory path it is. Before the fix the picker kept the
    // dialog ID, so FE/X moved the favorites list instead of the catalog
    // and the picker chrome stayed on screen over the catalog.
    const machine = boot({settings: null,
                          files: {STEVFAVS: ['DSK1.', 'DSK1.BBB'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});

    favPicker(machine);
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 'The directory path should be the first favorite.');

    machine.press('enter');
    machine.waitFor((m) => /Volume: DSK1/.test(m.screen()[0]),
                    {timeout: 600, message: 'the directory catalog to load'});
    machine.run(20);

    assert.equal(machine.peek16(CMDB_DIALOG), ID_DIALOG_OPEN,
                 assertions.describe(machine, 'The catalog should be handed over to the Open dialog.'));
    assert.match(machine.screen().join('\n'), /Open file/,
                 assertions.describe(machine, 'The picker chrome should give way to the file dialog.'));

    // FE/X now moves the catalog selection, not the favorites list.
    machine.press('down').run(60);
    assert.equal(commandLine(machine), 'DSK1.BBB',
                 'One row down should offer the second catalog entry.');

    // And ENTER opens the file the browser highlights.
    machine.press('enter');
    machine.waitFor((m) => topLineContent(m).toUpperCase().startsWith('DSK1.BBB'),
                    {timeout: 600, message: 'the browser to load DSK1.BBB'});
    machine.run(20);
    assert.match(machine.screen()[1], /^SECOND/,
                 assertions.describe(machine, 'ENTER should open the highlighted catalog entry.'));
});

test('F1 in the Favorites picker drops the selected entry from list and file', () => {
    const machine = boot({settings: null,
                          files: {STEVFAVS: ['# remark', 'DSK1.AAA', 'DSK1.BBB'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});

    favPicker(machine);
    machine.press('f1');                      // Remove the selected (first) entry
    // The drop redraws the list and moves the selection at once; wait for
    // that effect instead of counting frames.
    machine.waitFor((m) => listed(m).join('|') === 'DSK1.BBB',
                    {timeout: 300, message: 'the list to redraw without the dropped path'});

    assert.deepEqual(favorites(machine), ['DSK1.BBB'],
                     assertions.describe(machine, 'F1 should drop the selected entry from the RAM list.'));
    assert.deepEqual(listed(machine), ['DSK1.BBB'],
                     assertions.describe(machine, 'The list should be redrawn without the dropped path.'));
    assert.equal(machine.peek16(CMDB_DIALOG_VAR), 0,
                 assertions.describe(machine, 'The selection should move to the entry below.'));

    // The file write is deferred to task.fav.save and lands after the key
    // is released; wait for the effect instead of counting frames.
    machine.waitFor((m) => {
        disk.flushWrites(m);
        return JSON.stringify(saved(m)) === JSON.stringify(['DSK1.BBB']);
    }, {timeout: 300, message: 'the deferred favorites write to land'});
    assert.deepEqual(saved(machine), ['DSK1.BBB'],
                     'The favorites file should be rewritten without the dropped path.');
});

// --------------------------------------------------------------------------
// The picker is a pure picker: no input prompt field, ever (user directive)
// --------------------------------------------------------------------------

test('the Favorites picker shows no input prompt field', () => {
    // User-reported bug: the picker inherited the Recent files picker's
    // input prompt through the shared dialog machinery (dialog ID <= 99
    // shows the command line). The Favorites picker has no type-over
    // workflow - it must never render a prompt field, empty list or not.
    const machine = boot({settings: null,
                          files: {STEVFAVS: ['# remark', 'DSK1.AAA', 'DSK1.BBB'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});

    favPicker(machine);

    assert.deepEqual(listed(machine), ['DSK1.AAA', 'DSK1.BBB'],
                     assertions.describe(machine, 'The list itself should still render.'));
    assert.equal(commandLine(machine), null,
                 assertions.describe(machine, 'The picker must not render an input prompt field.'));
    assert.doesNotMatch(machine.screen().join('\n'), /^\S\s>/m,
                 assertions.describe(machine, 'No ">" prompt glyph anywhere on screen.'));
});

test('reopening the picker after dropping every favorite offers no stale path', () => {
    // cfg.fav.remove shifts the list down but never zeroes the freed slot,
    // so after dropping every entry a stale path sits in slot 0 while the
    // count is 0. dialog.hist.command used to walk the list without a count
    // guard and copy that uninitialized slot into the command line - the
    // user-visible garbage on an empty list. The guard must clear the line
    // instead; the buffer peek proves it independently of what is rendered.
    const machine = boot({settings: null,
                          files: {STEVFAVS: ['# remark', 'DSK1.AAA', 'DSK1.BBB'],
                                  AAA: ['FIRST'], BBB: ['SECOND']}});

    favPicker(machine);
    machine.press('f1').run(60);              // Drop DSK1.AAA
    machine.press('f1').run(60);              // Drop DSK1.BBB - list empty now
    assert.deepEqual(favorites(machine), [],
                     assertions.describe(machine, 'Both entries should be dropped.'));

    machine.press('f9');                      // Back out to the main menu
    machine.waitFor((m) => /Main Menu/.test(m.text()),
                    {timeout: 300, message: 'F9 to close the picker back to the main menu'});
    machine.press('f9');                      // And from there back to the editor,
    machine.waitFor((m) => /\[New file\]/.test(m.text()),
                    {timeout: 300, message: 'the editor to come back behind the menu'});
    favPicker(machine);                       // Reopen with the list empty

    assert.match(machine.screen()[LIST_FIRST], /No favorites yet/,
                 assertions.describe(machine, 'The empty-list hint should explain itself.'));
    assert.equal(commandLine(machine), null,
                 assertions.describe(machine, 'No prompt field on the reopened picker.'));
    assert.equal(machine.peek8(CMDB_CMD), 0,
                 assertions.describe(machine, 'The command buffer must not pick up the stale slot.'));
});

test('key hammering in the empty picker leaves the machine alive and the line untouched', () => {
    // The crash behind the garbage report: unbound keys fell through to the
    // command-line buffer (dialog ID <= 99), and the append path had no bound
    // - typing past the 80-byte buffer wrote on into adjacent structures.
    // With the prompt suppressed for this dialog the keys must be swallowed
    // whole: no buffer write, no garbage, machine alive, picker still up.
    const machine = boot({settings: null, files: {AAA: ['FIRST']}});

    favPicker(machine);                       // Zero favorites: nothing to select

    machine.type('ABCDEFGHIJ'.repeat(12)).run(120);   // 120 printable keys
    machine.press('down').run(20);            // Navigation stays functional...
    machine.press('up').run(20);
    machine.press('f1').run(20);              // ...and the guarded actions stay safe
    machine.press('enter').run(60);           // ENTER on an empty list is a no-op

    assert.equal(machine.peek16(CMDB_DIALOG), ID_DIALOG_FAV,
                 assertions.describe(machine, 'The picker should still be up after the hammering.'));
    assert.equal(machine.peek8(CMDB_CMD), 0,
                 assertions.describe(machine, 'Hammered keys must not reach the command buffer.'));
    assert.equal(commandLine(machine), null,
                 assertions.describe(machine, 'Still no prompt field after the hammering.'));
    assert.match(machine.screen()[LIST_FIRST], /No favorites yet/,
                 assertions.describe(machine, 'The empty-list hint should be untouched.'));
    assert.doesNotMatch(machine.text(), /crashed/i,
                 assertions.describe(machine, 'Key hammering must not crash Stevie.'));
});

// --------------------------------------------------------------------------
// Reading the file back
// --------------------------------------------------------------------------

test('a hand written STEVFAVS is read tolerantly, even without a settings file', () => {
    // d7384815: the list is read at startup even when no STEVCFG exists -
    // this case seeds a STEVFAVS on a disk without a settings file on purpose.
    const longPath = 'DSK1.' + 'Y'.repeat(55) + 'TOOLONG';   // 69 chars, over the 60 limit
    const padded = Array.from({length: 17}, (_, i) => `DSK1.P${String(i + 5).padStart(2, '0')}`);
    const machine = boot({settings: null,
                          files: {STEVFAVS: ['# A remark line is skipped',
                                             '',
                                             '   DSK1.SPACED   ',
                                             'dsk1.MiXeD',
                                             longPath,
                                             ...padded,
                                             'DSK1.P22']}});

    assert.equal(machine.option('favorites'), 'DSK1.STEVFAVS',
                 'Without a settings file the favorites file keeps its default name.');
    const list = favorites(machine);
    assert.equal(list.length, FAV.max, 'At most 20 entries are read, however many lines the file holds.');
    assert.equal(list[0], 'DSK1.SPACED', 'Blanks around a path are dropped.');
    assert.equal(list[1], 'dsk1.MiXeD', 'The case of a path is kept as written.');
    assert.equal(list[2], 'DSK1.' + 'Y'.repeat(55), 'A path longer than 60 characters is truncated.');
    assert.deepEqual(list.slice(3), padded, 'The first 20 valid lines fill the list, in file order.');
    assert.ok(!list.includes('DSK1.P22'), 'A line past the 20th entry must not enter the list.');
});

test('favorites survive a reboot', () => {
    const first = boot({settings: null, files: {AAA: ['FIRST'], BBB: ['SECOND']}});
    openCatalog(first);
    const path = commandLine(first);
    assert.match(path, /^DSK1\./,
                 assertions.describe(first, 'The DSK1 catalog should be loaded with a selection.'));

    first.combo('ctrl+k').run(10);
    first.waitForText('Added to favorites', {timeout: 120});
    messageGone(first);                      // the deferred write must land first

    const again = reboot(first);
    assert.deepEqual(favorites(again), [path],
                     'Stevie should read the favorites file back at startup.');

    favPicker(again);
    assert.deepEqual(listed(again), [path],
                     assertions.describe(again, 'The picker should show the path from the previous session.'));
});