'use strict';
// Replacing search matches: the two-step dialog, replacing one match at a
// time, skipping matches, and replacing everything that is left.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot an editor with a fresh buffer holding `text` ('\n' starts a new line). */
function prepare(text) {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type(text);
    machine.run(4);
    return machine;
}

/** Open the replace dialog for `search`, then ask for `replacement`. */
function replaceWith(machine, search, replacement) {
    machine.combo('ctrl+t').run(10);
    machine.waitForText(/Enter text to replace/, {timeout: 200});

    machine.type(search).press('enter').run(10);
    machine.waitForText(/Enter replacement text/, {timeout: 200});

    machine.type(replacement).press('enter').run(60);
    machine.waitForText(/Replace current match/, {timeout: 400});
}

/** Close the dialog (if it is still open) and show the first line. */
function closeDialog(machine) {
    if (/Replace current match/.test(machine.text())) {
        machine.press('f9').run(20);           // 'A' closes the dialog itself
    }
    machine.waitFor((m) => !/Replace current match/.test(m.text()),
                    {timeout: 300, message: 'the replace dialog to close'});
    machine.combo('ctrl+v').run(10);           // Goto top of file
}

test('replace walks the matches and replaces them one by one', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat', 'fox');
    assertions.lineEquals(machine, 1, 'CAT DOG CAT');       // first match offered

    machine.press('space').run(20);
    assertions.lineEquals(machine, 1, 'FOX DOG CAT');       // second match, same line

    // The third match is on the next line; like Find, the walk brings that
    // line to the top of the screen.
    machine.press('space').run(20);
    assertions.lineEquals(machine, 1, 'BIRD CAT');

    machine.type('n').run(20);                               // skip it
    assertions.lineEquals(machine, 1, 'FOX DOG FOX');        // ... wraps to the first
    assert.match(machine.screen()[0], /1\/3/);               // index survives replacing

    closeDialog(machine);
    assertions.lineEquals(machine, 1, 'FOX DOG FOX');
    assertions.lineEquals(machine, 2, 'BIRD CAT');           // skipped, not replaced
});

test('A replaces the remaining matches at once', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat', 'fox');
    machine.type('a').run(60);
    closeDialog(machine);                                    // 'A' closes it itself

    assertions.lineEquals(machine, 1, 'FOX DOG FOX');
    assertions.lineEquals(machine, 2, 'BIRD FOX');
});

test('skipping a match keeps it out of A', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat', 'fox');
    machine.type('n').run(20);                               // skip the first match
    machine.type('a').run(60);
    closeDialog(machine);

    assertions.lineEquals(machine, 1, 'CAT DOG FOX');        // only what followed
    assertions.lineEquals(machine, 2, 'BIRD FOX');
});

test('an empty replacement deletes every match', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat ', '');                        // trailing space: 1 match
    machine.type('a').run(60);
    closeDialog(machine);

    assertions.lineEquals(machine, 1, 'DOG CAT');
    assertions.lineEquals(machine, 2, 'BIRD CAT');
});

test('a search string that matches nothing leaves the text alone', () => {
    const machine = prepare('cat dog cat\nbird cat');

    machine.combo('ctrl+t').run(10);
    machine.waitForText(/Enter text to replace/, {timeout: 200});
    machine.type('zzz').press('enter').run(10);
    machine.waitForText(/Enter replacement text/, {timeout: 200});

    machine.press('enter').run(60);                          // nothing to confirm
    machine.waitFor((m) => !/Replace current match|Enter replacement text/.test(m.text()),
                    {timeout: 300, message: 'the replace dialog to close'});

    assertions.lineEquals(machine, 1, 'CAT DOG CAT');
});
