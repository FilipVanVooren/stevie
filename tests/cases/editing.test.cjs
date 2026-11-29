'use strict';
// Typing into the editor buffer: what lands on screen, how lines are created,
// and how the status line follows the cursor.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const machine = bootStevie({mode});

test('typing text puts it on the first line', () => {
    // Alpha lock on: the console keyboard produces upper case unshifted.
    machine.alphaLock(true).type('hello');

    assertions.lineEquals(machine, 1, 'HELLO');
    assert.deepEqual(machine.cursor(), {line: 1, col: 6});
    assert.equal(machine.editorMode(), 'INS');
    assert.equal(assertions.toplineLineCount(machine), 1);
});

test('ENTER opens the next line', () => {
    machine.press('enter').type('world');

    assertions.lineEquals(machine, 1, 'HELLO');
    assertions.lineEquals(machine, 2, 'WORLD');
    assert.deepEqual(machine.cursor(), {line: 2, col: 6});
    assert.equal(assertions.toplineLineCount(machine), 2);
});

test('inserting in the middle shifts the line right', () => {
    machine.press('up').press('left').type('X'); // line 1, before the last O

    assertions.lineEquals(machine, 1, 'HELLXO');
    assert.deepEqual(machine.cursor(), {line: 1, col: 6});
});

test('delete removes the character under the cursor', () => {
    machine.press('left').press('del'); // back over the X

    assertions.lineEquals(machine, 1, 'HELLO');
});

test('shift reaches the shifted characters', () => {
    machine.press('end').combo('shift+digit1'); // '!' is shift + 1

    assertions.lineEquals(machine, 1, 'HELLO!');
});

test('overwrite mode replaces instead of inserting', () => {
    machine.press('left');                      // cursor over the '!'
    machine.combo('fctn+.');                    // fctn + . toggles insert/overwrite
    assert.equal(machine.editorMode(), 'OVR', assertions.describe(machine, 'Expected overwrite mode.'));

    machine.type('O');                          // overwrites, not inserts
    assertions.lineEquals(machine, 1, 'HELLOO'); // the '!' is gone, no extra column

    machine.combo('fctn+.');                    // back to insert
    assert.equal(machine.editorMode(), 'INS');
});

test('a line can be inserted above the current one', () => {
    machine.press('home');
    assert.deepEqual(machine.cursor(), {line: 1, col: 1});

    machine.press('f8').run(20);                // fctn 8: insert a line, cursor moves onto it
    assertions.lineEquals(machine, 1, '');
    assertions.lineEquals(machine, 2, 'HELLOO');
    assert.equal(assertions.toplineLineCount(machine), 3,
                 assertions.describe(machine, 'Inserting a line should add one to the total.'));

    machine.type('FIRST');
    assertions.lineEquals(machine, 1, 'FIRST');
});
