'use strict';
// The "File" menu after the standalone Catalog dialog was removed: every
// choice keeps a working letter marker, "Recent files/Favorites" spells
// both labels out in full - carrying ONLY the F marker now that the label
// is renamed (the H trigger still opens the picker, but its letter is no
// longer in the label; marking R would misinform because R runs programs
// - orchestrator ruling on the rename), while "Insert/Append" still marks
// I and A, the retired "Cat" entry leaves no trace
// ('C' is inert and the legend never offers it), and the retired
// "Buffers" entry leaves no trace either ('B' is inert; buffers live on
// the ^K chord now - editor bottom row and main menu). With the editor
// buffer locked the menu trims to the read-only choices, which carry
// their own markers.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
/** How the harness renders VDP codes below 32, which is what a marker is. */
const MARKER = '\u00b7';
/** Unlocked-menu words and the character of each that carries a marker. */
const MENU = [['New', 'N'], ['Open', 'O'], ['Save', 'S'],
              ['Insert/Append', 'I'], ['Insert/Append', 'A'],
              ['Delete', 'D'], ['Print', 'P'],
              ['Run', 'R'], ['Recent files/Favorites', 'F']];
/** Locked-menu words - the read-only subset, same marker convention. */
const MENU_LOCKED = [['New', 'N'], ['Open', 'O'], ['Save', 'S'],
                     ['Delete', 'D'], ['Print', 'P'], ['Run', 'R'],
                     ['Recent files/Favorites', 'F']];

/** Boot an editor with one line of text in it, optionally AUTOLOCK-protected. */
function prepare(options = {}) {
    if (!options.locked) return bootStevie({mode});
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles({STEVCFG: ['autolock = on'],
                                                     AAA: ['FIRST LINE']})}});
}

/** Open the File menu through the main menu and wait for its legend. */
function openFileMenu(machine) {
    machine.press('f9').run(10);
    machine.waitForText('Main Menu', {timeout: 200});
    machine.type('f').run(10);
    machine.waitForText(/New\s+Open\s+Save/, {timeout: 200});
    return machine;
}

/** The legend row of the menu, and the marker row sitting under its letters. */
function menuRows(machine) {
    const row = machine.screen().findIndex((line) => /New\s+Open\s+Save/.test(line));
    assert.ok(row >= 0, assertions.describe(machine, 'Expected the file menu to be drawn.'));
    return {info: machine.screen()[row], markers: machine.screen()[row + 1]};
}

/** Assert a marker sits on the named letter of every listed menu word. */
function assertMarkers(machine, info, markers, words) {
    for (const [word, letter] of words) {
        const column = info.indexOf(word) + word.indexOf(letter);
        assert.equal(markers[column], MARKER,
                     assertions.describe(machine, `Expected a marker on the '${letter}' of ${word}.`));
    }
}

/** Close the menu with SPACE and wait for the legend to disappear. */
function closeFileMenu(machine) {
    machine.press('space').run(10);
    machine.waitFor((m) => !/New\s+Open\s+Save/.test(m.text()), {timeout: 200,
                                                                 message: 'the menu to close'});
}

test('the file menu spells out Recent files/Favorites and marks every entry', () => {
    const machine = prepare();
    openFileMenu(machine);

    const {info, markers} = menuRows(machine);
    assert.match(info, /Recent files\/Favorites/,
                 assertions.describe(machine, 'Expected the full Recent files/Favorites label.'));
    assert.match(info, /Insert\/Append/,
                 assertions.describe(machine, 'Expected the spelled-out Insert/Append label.'));
    assert.doesNotMatch(info, /\bCat\b/,
                        assertions.describe(machine, 'The removed Cat entry must not be offered.'));
    assert.doesNotMatch(info, /\bBuffers\b/,
                        assertions.describe(machine, 'The moved Buffers entry must not be offered.'));
    assertMarkers(machine, info, markers, MENU);
    // Negative pin (rename ruling): the renamed entry carries only the F
    // marker - no marker may sit on its first letters (an R there would
    // read as "R opens Recent files", but R runs programs).
    for (const letter of ['R', 'e', 'c']) {
        const column = info.indexOf('Recent files/Favorites') +
                       'Recent files/Favorites'.indexOf(letter);
        assert.notEqual(markers[column], MARKER,
                        assertions.describe(machine, `No marker may sit on '${letter}' of the renamed entry.`));
    }
    closeFileMenu(machine);
});

test('C no longer raises anything from the file menu', () => {
    const machine = prepare();
    openFileMenu(machine);

    // The binding is gone, so the key must fall on the floor: no catalog
    // browser, no crash, and the menu stays up for the next letter.
    machine.type('c').run(30);
    assert.ok(!/crash/i.test(machine.text()),
              `pressing C crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
    const {info} = menuRows(machine);
    assert.match(info, /Recent files\/Favorites/,
                 assertions.describe(machine, 'The menu must survive an unbound letter.'));
    closeFileMenu(machine);
});

test('B no longer raises anything from the file menu', () => {
    const machine = prepare();
    openFileMenu(machine);

    // Same inert-letter precedent as 'C': the buffers binding moved to
    // the ^K chord, so B falls on the floor - no buffer dialog, no
    // crash, and the menu stays up for the next letter.
    machine.type('b').run(30);
    assert.ok(!/crash/i.test(machine.text()),
              `pressing B crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
    assert.ok(!/·\s*File Buffers/.test(machine.text()),
              assertions.describe(machine, 'B must not raise the buffer dialog.'));
    const {info} = menuRows(machine);
    assert.match(info, /Recent files\/Favorites/,
                 assertions.describe(machine, 'The menu must survive an unbound letter.'));
    closeFileMenu(machine);
});

test('the locked file menu trims to the read-only choices', () => {
    const machine = prepare({locked: true});
    machine.openFile('DSK1.AAA');
    openFileMenu(machine);

    const {info, markers} = menuRows(machine);
    assert.match(info, /Recent files\/Favorites/,
                 assertions.describe(machine, 'The locked menu must spell out Recent files/Favorites.'));
    assert.doesNotMatch(info, /Buffers|Insert\/Append|\bCat\b/,
                        assertions.describe(machine, 'The locked menu must trim the write operations.'));
    assertMarkers(machine, info, markers, MENU_LOCKED);
    closeFileMenu(machine);
});