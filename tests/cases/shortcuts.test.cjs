'use strict';
// The "Shortcuts" menu: what it offers, and that its letter markers match the
// keys that actually work. "Find/Replace" shares one label with two markers,
// like "Insert/Append" in the File menu, and 'R' is taken - so Ruler is
// reached with the 'U' of its own word. Line numbers sit on the 'T' of "Gutter".

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
/** How the harness renders VDP codes below 32, which is what a marker is. */
const MARKER = '\u00b7';
/** Menu words and the character of them that carries the marker. */
const MENU = [['Colors', 'C'], ['Find/Replace', 'F'], ['Find/Replace', 'R'],
              ['Goto', 'G'], ['Ruler', 'u'], ['Gutter', 't'], ['M1', '1'], ['M2', '2']];

/** Boot an editor with one line of text in it. */
function prepare() {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type('ALPHA BETA');
    machine.run(4);
    return machine;
}

/** Open the shortcuts menu through the main menu. */
function openShortcuts(machine) {
    machine.press('f9').run(10);
    machine.waitForText('Main Menu', {timeout: 200});
    machine.type('s').run(10);
    machine.waitForText(/Colors\s+Find\/Replace\s+Goto\s+Ruler/, {timeout: 200});
    return machine;
}

/** Screen row that holds the menu's first text line. */
function menuRow(machine) {
    const row = machine.screen().findIndex((line) => /Colors\s+Find/.test(line));
    assert.ok(row >= 0, assertions.describe(machine, 'Expected the shortcuts menu to be drawn.'));
    return row;
}

/** Screen row that holds the buffer's first line. */
function textRow(machine) {
    return machine.screen().findIndex((line) => line === 'ALPHA BETA');
}

test('the shortcuts menu marks the key of every entry', () => {
    const machine = prepare();
    openShortcuts(machine);

    const row = menuRow(machine);
    const info = machine.screen()[row];
    const markers = machine.screen()[row + 1];      // markers sit under their letter
    for (const [word, letter] of MENU) {
        const column = info.indexOf(word) + word.indexOf(letter);
        assert.equal(markers[column], MARKER,
                     assertions.describe(machine, `Expected a marker on the '${letter}' of ${word}.`));
    }

    machine.press('space');
    machine.waitFor((m) => !/Colors\s+Find/.test(m.text()), {timeout: 200,
                                                             message: 'the menu to close'});
});

test('R opens the replace dialog from the shortcuts menu', () => {
    const machine = prepare();
    openShortcuts(machine);

    machine.type('r').run(10);
    machine.waitForText(/Enter text to replace/, {timeout: 200});
    assertions.screenLacks(machine, /Colors\s+Find/);   // the menu is gone, not stacked
});

test('U toggles the ruler from the shortcuts menu', () => {
    const machine = prepare();
    const before = textRow(machine);
    assert.ok(before >= 0, assertions.describe(machine, 'Expected the text on screen.'));

    openShortcuts(machine);
    machine.type('u').run(20);
    machine.waitFor((m) => !/Colors\s+Find/.test(m.text()), {timeout: 200,
                                                             message: 'the menu to close'});
    // The ruler takes a row off the frame buffer, so the text moves down one.
    assert.equal(textRow(machine), before + 1,
                 assertions.describe(machine, 'Expected the ruler to push the text down.'));

    openShortcuts(machine);
    machine.type('u').run(20);
    machine.waitFor((m) => !/Colors\s+Find/.test(m.text()), {timeout: 200,
                                                             message: 'the menu to close'});
    assert.equal(textRow(machine), before,
                 assertions.describe(machine, 'Expected the ruler to disappear.'));
});

test('T toggles the line numbers from the shortcuts menu', () => {
    const machine = prepare();

    openShortcuts(machine);
    machine.type('t').run(20);
    machine.waitFor((m) => !/Colors\s+Find/.test(m.text()), {timeout: 200,
                                                             message: 'the menu to close'});
    // The gutter keeps the row count: the number sits left of the text.
    assertions.screenContains(machine, /1 ALPHA BETA/);

    openShortcuts(machine);
    machine.type('t').run(20);
    machine.waitFor((m) => !/Colors\s+Find/.test(m.text()), {timeout: 200,
                                                             message: 'the menu to close'});
    assertions.lineEquals(machine, 1, 'ALPHA BETA');
});