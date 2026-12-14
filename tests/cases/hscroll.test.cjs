'use strict';
// Horizontal scrolling (FCTN-5 / ^5) slides a view window over each line. The
// window shares the 80 column frame buffer with the text, so a scroll used to
// refresh straight from the editor buffer and drop whatever had only been typed
// into the frame buffer. fb.hscroll now crunches the current row first, so a
// scroll never loses a line - not its head when the window slides past it, nor
// a line that is shorter than the offset.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot an editor with `lines` typed into the buffer, cursor back at home. */
function prepare(lines) {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type(lines.join('\n'));
    machine.run(4);
    machine.press('home').run(4);
    machine.run(4);
    return machine;
}

test('a scroll keeps a full line on screen', () => {
    const machine = prepare(['A'.repeat(80)]);

    // Slide the window 16 columns right: columns 16..79 stay visible. The bug
    // emptied the row here, because the refresh unpacked a buffer that the
    // typed line had never reached.
    machine.combo('fctn+5').run(15);
    assertions.lineEquals(machine, 1, 'A'.repeat(64));

    machine.combo('ctrl+5').run(15);
    assertions.lineEquals(machine, 1, 'A'.repeat(80));
});

test('the head of a line survives a scroll right and back', () => {
    // Columns 0..15 slide out of the window; they must come back untouched.
    const head = '0123456789ABCDEF';
    const machine = prepare([head + 'X'.repeat(64)]);

    machine.combo('fctn+5').run(15);
    assertions.lineEquals(machine, 1, 'X'.repeat(64));   // only the tail window

    machine.combo('ctrl+5').run(15);
    assertions.lineEquals(machine, 1, head + 'X'.repeat(64));
});

test('lines shorter than the offset survive the round trip', () => {
    // A 5 column line is fully hidden by a 16 column scroll, and must return.
    const machine = prepare(['ALPHA', 'BETA', 'GAMMA']);

    machine.combo('fctn+5').run(15);
    assertions.lineEquals(machine, 1, '');               // hidden, not erased
    machine.combo('ctrl+5').run(15);

    assertions.lineEquals(machine, 1, 'ALPHA');
    assertions.lineEquals(machine, 2, 'BETA');
    assertions.lineEquals(machine, 3, 'GAMMA');
    assert.equal(assertions.toplineLineCount(machine), 3,
                 'A scroll must not invent or drop buffer lines.');
});