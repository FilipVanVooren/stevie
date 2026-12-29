'use strict';
// The "File" menu after the standalone Catalog dialog was removed: every
// choice keeps a working letter marker, "History/Favorites" spells both
// labels out in full and carries the H and F markers the way "Ins/App"
// carries I and A, and the retired "Cat" entry leaves no trace - 'C' is
// inert and the legend never offers it. With the editor buffer locked the
// menu trims to the read-only choices, which carry their own markers.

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
const MENU = [['New', 'N'], ['Open', 'O'], ['Save', 'S'], ['Buffers', 'B'],
              ['Ins/App', 'I'], ['Ins/App', 'A'], ['Delete', 'D'], ['Print', 'P'],
              ['Run', 'R'], ['History/Favorites', 'H'], ['History/Favorites', 'F']];
/** Locked-menu words - the read-only subset, same marker convention. */
const MENU_LOCKED = [['New', 'N'], ['Open', 'O'], ['Save', 'S'],
                     ['Delete', 'D'], ['Print', 'P'], ['Run', 'R'],
                     ['History/Favorites', 'H'], ['History/Favorites', 'F']];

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

test('the file menu spells out History/Favorites and marks every entry', () => {
    const machine = prepare();
    openFileMenu(machine);

    const {info, markers} = menuRows(machine);
    assert.match(info, /History\/Favorites/,
                 assertions.describe(machine, 'Expected the full History/Favorites label.'));
    assert.doesNotMatch(info, /\bCat\b/,
                        assertions.describe(machine, 'The removed Cat entry must not be offered.'));
    assertMarkers(machine, info, markers, MENU);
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
    assert.match(info, /History\/Favorites/,
                 assertions.describe(machine, 'The menu must survive an unbound letter.'));
    closeFileMenu(machine);
});

test('the locked file menu trims to the read-only choices', () => {
    const machine = prepare({locked: true});
    machine.openFile('DSK1.AAA');
    openFileMenu(machine);

    const {info, markers} = menuRows(machine);
    assert.match(info, /History\/Favorites/,
                 assertions.describe(machine, 'The locked menu must spell out History/Favorites.'));
    assert.doesNotMatch(info, /Buffers|Ins\/App|\bCat\b/,
                        assertions.describe(machine, 'The locked menu must trim the write operations.'));
    assertMarkers(machine, info, markers, MENU_LOCKED);
    closeFileMenu(machine);
});