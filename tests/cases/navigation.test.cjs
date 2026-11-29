'use strict';
// Moving around, and the main menu that frames everything else.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const machine = bootStevie({mode});

test.before(() => {
    machine.alphaLock(true).type('alpha\nbravo\ncharlie');
    machine.run(4);
});

test('the cursor tracks what was typed', () => {
    assertions.lineEquals(machine, 1, 'ALPHA');
    assertions.lineEquals(machine, 2, 'BRAVO');
    assertions.lineEquals(machine, 3, 'CHARLIE');
    assert.deepEqual(machine.cursor(), {line: 3, col: 8});
});

test('the cursor keys move one step at a time', () => {
    machine.press('left').press('left');
    assert.deepEqual(machine.cursor(), {line: 3, col: 6});

    machine.press('right');
    assert.deepEqual(machine.cursor(), {line: 3, col: 7});

    // Moving up keeps the column when the target line is long enough; "BRAVO"
    // ends at column 6, so the cursor stops there.
    machine.press('up');
    assert.deepEqual(machine.cursor(), {line: 2, col: 6});
});

test('home and end jump to the line edges', () => {
    machine.press('home');
    assert.deepEqual(machine.cursor(), {line: 2, col: 1});

    machine.press('end');
    assert.deepEqual(machine.cursor(), {line: 2, col: 6}); // after "BRAVO"
});

test('word keys step over words', () => {
    machine.press('home').type('one two ');
    assertions.lineEquals(machine, 2, 'ONE TWO BRAVO');

    machine.press('pword');                    // fctn J = previous word
    const after = machine.cursor();
    assert.equal(after.line, 2);
    assert.ok(after.col >= 5 && after.col <= 9,
              assertions.describe(machine, `Expected a word step, landed on column ${after.col}.`));
});

test('F9 opens the main menu, SPACE closes it', () => {
    machine.press('f9');
    machine.waitForText('Main Menu', {timeout: 200});
    assertions.screenContains(machine, /Close menu/);

    machine.press('space');
    machine.waitFor((m) => !/Main Menu/.test(m.text()), {timeout: 200, message: 'the menu to close'});
    assertions.lineEquals(machine, 3, 'CHARLIE');
});

test('the main menu reports the version that is on disk', () => {
    const image = fs.readFileSync(config.imagePath(mode));
    const fromImage = /STEVIE (\d+\.\d+\.\d+)-\d+/.exec(image.subarray(0, 512).toString('latin1'));
    assert.ok(fromImage, 'expected the cartridge header to carry a version string');

    machine.press('f9');
    machine.waitForText(new RegExp(`Stevie ${fromImage[1].replace(/\./g, '\\.')}`), {timeout: 200});
    machine.press('space');
    machine.waitFor((m) => !/Main Menu/.test(m.text()), {timeout: 200, message: 'the menu to close'});
});
