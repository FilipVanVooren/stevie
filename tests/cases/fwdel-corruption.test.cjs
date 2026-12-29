'use strict';
// Forward-delete (F1) corruption report: pressing F1 repeatedly made the
// deletion appear to march leftwards under an apparently stationary cursor.
// Root cause pinned here: edk.act.del_char's append-position backstep moves
// @fb.column but never @wyx - the cursor-position word every cursor-cell
// draw reads (vdp.cursor.tat.fb) - so the drawn glyph freezes while the
// edits step left beneath it. The editor-buffer data and the status line
// stay correct through the whole sequence; only the drawn cursor desyncs,
// which is why screen-text assertions never caught it.
//
// Run: tests/run.sh fwdel-corruption [modes]

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

// Spectra2 workspace cursor word: wyx equ >832a (by = Y in the high byte,
// bx = X in the low byte). Pinned against the assembler listing so a moved
// struct fails a test instead of silently asserting on the wrong memory.
const WYX = 0x832a;

/** The drawn-cursor invariant: @wyx equals the cursor state (row<<8|col). */
function assertCursorWordSynced(machine, context) {
    const row = machine.peek16(symbolAddress('fb.row'));
    const col = machine.peek16(symbolAddress('fb.column'));
    const wyx = machine.peek16(WYX);
    assert.equal(wyx, ((row << 8) | col) & 0xffff,
        assertions.describe(machine,
            `${context}: the VDP cursor word @wyx must track the cursor `
            + `state (row<<8|column). A @wyx left behind freezes the drawn `
            + `glyph while repeated F1 presses delete marching left of it.`));
}

test('the wyx address matches the assembler listing', () => {
    assert.equal(symbolAddress('wyx'), WYX,
        'wyx moved in the spectra2 workspace - update WYX in this case.');
});

test('F1 at the append position steps the drawn cursor left with the edit', () => {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type('ABCDE');
    machine.run(15);
    // Typing leaves the cursor one past the last character (col == len),
    // and @wyx - the position every cursor-cell draw reads - sits there too.
    assert.deepEqual(machine.cursor(), {line: 1, col: 6},
        assertions.describe(machine, 'Typing must leave the cursor at the append position.'));
    assertCursorWordSynced(machine, 'before the first press');

    // Each press hits the append handling: step back onto the last
    // character, delete it, shorten the row. The state column walks left
    // one per press; the drawn cursor must walk with it.
    for (let press = 1; press <= 5; press++) {
        machine.press('del').run(12);
        assertCursorWordSynced(machine, `after F1 press ${press}`);
    }

    // The data path was never the problem - pin it stays intact.
    assertions.lineEquals(machine, 1, '');
    assert.deepEqual(machine.cursor(), {line: 1, col: 1},
        assertions.describe(machine, 'The cursor ends on the emptied line.'));
});