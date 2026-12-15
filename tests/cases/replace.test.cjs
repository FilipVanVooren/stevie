'use strict';
// Replacing search matches: the two-step input dialog (^J), then the prompt
// that walks the matches - which has no panel of its own and lives in the
// status lines - replacing one match at a time (^R or ENTER), skipping
// matches (^N), replacing everything that is left (^A), and leaving with F9.
//
// ^C toggles case sensitivity in the Find and Replace dialogs; the prompt of
// the open dialog shows the state. The walk itself is case sensitive again:
// the case mode steers the scan that fills the match index.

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

/** The prompt is armed when its keys own the bottom status line. */
const ARMED = /F9 Done\s+\^R Replace\s+\^N Skip\s+\^A All/;

/** Open the replace dialog for `search`, then ask for `replacement`. */
function replaceWith(machine, search, replacement) {
    machine.combo('ctrl+j').run(10);
    machine.waitForText(/Enter text to replace/, {timeout: 200});

    machine.type(search).press('enter').run(10);
    machine.waitForText(/Enter replacement text/, {timeout: 200});

    machine.type(replacement).press('enter').run(60);
    machine.waitForText(ARMED, {timeout: 400});
}

/** Disarm the prompt (if it is still armed) and show the first line. */
function closeDialog(machine) {
    if (ARMED.test(machine.text())) {
        machine.press('f9').run(20);           // ^A disarms it itself
    }
    machine.waitFor((m) => !ARMED.test(m.text()),
                    {timeout: 300, message: 'the replace prompt to close'});
    machine.combo('ctrl+v').run(10);           // Goto top of file
}

test('replace walks the matches and replaces them one by one', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat', 'fox');
    assertions.lineEquals(machine, 1, 'CAT DOG CAT');       // first match offered

    machine.combo('ctrl+r').run(20);
    assertions.lineEquals(machine, 1, 'FOX DOG CAT');       // second match, same line

    // The third match is on the next line; like Find, the walk brings that
    // line to the top of the screen.
    machine.combo('ctrl+r').run(20);
    assertions.lineEquals(machine, 1, 'BIRD CAT');

    machine.combo('ctrl+n').run(20);                         // skip it
    assertions.lineEquals(machine, 1, 'FOX DOG FOX');        // ... wraps to the first

    closeDialog(machine);
    assertions.lineEquals(machine, 1, 'FOX DOG FOX');
    assertions.lineEquals(machine, 2, 'BIRD CAT');           // skipped, not replaced
});

test('^A replaces the remaining matches at once', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat', 'fox');
    machine.combo('ctrl+a').run(60);
    closeDialog(machine);                                    // 'A' closes it itself

    assertions.lineEquals(machine, 1, 'FOX DOG FOX');
    assertions.lineEquals(machine, 2, 'BIRD FOX');
});

test('skipping a match keeps it out of ^A', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat', 'fox');
    machine.combo('ctrl+n').run(20);                         // skip the first match
    machine.combo('ctrl+a').run(60);
    closeDialog(machine);

    assertions.lineEquals(machine, 1, 'CAT DOG FOX');        // only what followed
    assertions.lineEquals(machine, 2, 'BIRD FOX');
});

test('an empty replacement deletes every match', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat ', '');                        // trailing space: 1 match
    machine.combo('ctrl+a').run(60);
    closeDialog(machine);

    assertions.lineEquals(machine, 1, 'DOG CAT');
    assertions.lineEquals(machine, 2, 'BIRD CAT');
});

test('a search string that matches nothing leaves the text alone', () => {
    const machine = prepare('cat dog cat\nbird cat');

    machine.combo('ctrl+j').run(10);
    machine.waitForText(/Enter text to replace/, {timeout: 200});
    machine.type('zzz').press('enter').run(10);
    machine.waitForText(/Enter replacement text/, {timeout: 200});

    machine.press('enter').run(60);                          // nothing to confirm
    machine.waitFor((m) => !ARMED.test(m.text()) && !/Enter replacement text/.test(m.text()),
                    {timeout: 300, message: 'the replace dialog to close'});

    assertions.lineEquals(machine, 1, 'CAT DOG CAT');
});

test('ENTER replaces too, instead of opening a new line', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat', 'fox');
    machine.press('enter').run(20);
    assertions.lineEquals(machine, 1, 'FOX DOG CAT');   // no newline inserted

    closeDialog(machine);                               // F9 leaves the walk
    assertions.lineEquals(machine, 1, 'FOX DOG CAT');   // only what was replaced
});

test('a search reset while armed leaves nothing to replace', () => {
    const machine = prepare('cat dog cat\nbird cat');

    replaceWith(machine, 'cat', 'fox');
    machine.combo('ctrl+4').run(30);                       // reset the search results
    assertions.screenContains(machine, ARMED);             // the prompt waits to be answered

    machine.combo('ctrl+r').run(30);                        // nothing left to replace
    machine.waitFor((m) => !ARMED.test(m.text()),
                    {timeout: 300, message: 'the prompt to give up'});
    assertions.screenContains(machine, /F9-Menu/);         // the editor keys are back

    machine.type('n').run(20);                             // so 'n' types again
    assertions.lineEquals(machine, 1, 'NCAT DOG CAT');
});

test('the prompt keeps the screen: status lines only, no panel', () => {
    // Enough lines that a panel would cover the last one that is on screen.
    const lastLine = config.MODES[mode].rows - 4;
    const lines = Array.from({length: lastLine + 1}, (_, n) => `line ${n} cat`).join('\n');
    const machine = prepare(lines);

    replaceWith(machine, 'cat', 'fox');

    assertions.screenContains(machine, ARMED);        // keys in the bottom line
    assertions.screenLacks(machine, /Stevie/);        // no command buffer pane
    assert.ok(machine.screen().some((row) => row.includes(`LINE ${lastLine}`)),
              assertions.describe(machine, `Expected 'LINE ${lastLine}' to stay on screen.`));

    machine.combo('ctrl+r').run(20);                   // replace and walk on
    assertions.lineEquals(machine, 1, 'LINE 1 CAT');  // next match comes to the top
    closeDialog(machine);
});

test('the help lists the Find and Replace dialogs', () => {
    const machine = bootStevie({mode});
    machine.combo('ctrl+h').run(60);
    // The pages differ per mode; walk to the page that carries them.
    for (let page = 0; page < 3; page++) {
        const text = machine.screen().join('\n');
        if (/ctrl f\s+\^f\s+Find dialog/.test(text) &&
            /ctrl j\s+\^j\s+Replace dialog/.test(text)) break;
        machine.press('space').run(40);
    }
    const text = machine.screen().join('\n');
    assert.match(text, /ctrl f\s+\^f\s+Find dialog/,
                 'The help should list the key that opens the Find dialog.');
    assert.match(text, /ctrl j\s+\^j\s+Replace dialog/,
                 'The help should list the key that opens the Replace dialog.');
});

test('^C toggles case sensitivity and the replace scan honors it', () => {
    const machine = bootStevie({mode});
    machine.alphaLock(false).type('cat dog Cat');          // mixed case in the buffer
    machine.run(4);

    machine.combo('ctrl+j').run(10);
    machine.waitForText(/Enter text to replace/, {timeout: 200});

    machine.combo('ctrl+c').run(10);                       // toggle case sensitivity
    machine.waitForText(/Ignoring case/, {timeout: 200});  // the prompt shows the state

    machine.type('CAT').press('enter').run(10);            // an upper case search string
    machine.waitForText(/Enter replacement text/, {timeout: 200});

    machine.type('X').press('enter').run(60);
    machine.waitForText(ARMED, {timeout: 400});            // the scan found the matches

    machine.combo('ctrl+a').run(60);                             // replace all
    closeDialog(machine);

    assertions.lineEquals(machine, 1, 'X dog X');          // 'cat' and 'Cat' both replaced
});

test('^C toggles case sensitivity in the Find dialog', () => {
    const machine = bootStevie({mode});
    machine.alphaLock(false).type('cat dog Cat');
    machine.run(4);

    machine.combo('ctrl+f').run(10);
    machine.waitForText(/Enter search string/, {timeout: 200});

    // Sensitive by default: the upper case search matches nothing and the
    // dialog stays where it was - only the case-insensitive scan finds the
    // lower case line, so toggle and search again.
    machine.type('CAT').press('enter').run(30);
    assertions.lineEquals(machine, 1, 'cat dog Cat');

    machine.combo('ctrl+f').run(10);
    machine.waitForText(/Enter search string/, {timeout: 200});
    machine.combo('ctrl+c').run(10);
    machine.waitForText(/Ignoring case/, {timeout: 200});
    machine.press('enter').run(60);            // the input still holds 'CAT'

    // The cursor sits on the first match; walking to the next one reaches
    // the upper case 'Cat' on the same line.
    const cursor = machine.cursor();
    assert.deepEqual({line: cursor.line, col: cursor.col}, {line: 1, col: 1},
                     assertions.describe(machine, 'Expected the cursor on the first match.'));

    machine.combo('ctrl+.').run(20);
    const next = machine.cursor();
    assert.equal(next.col, cursor.col + 8,
                 assertions.describe(machine, 'Expected the walk to reach the second match.'));
});