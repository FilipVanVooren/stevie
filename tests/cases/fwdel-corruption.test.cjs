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
const disk = require('../harness/disk.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

// Spectra2 workspace cursor word: wyx equ >832a (by = Y in the high byte,
// bx = X in the low byte). Pinned against the assembler listing so a moved
// struct fails a test instead of silently asserting on the wrong memory.
const WYX = 0x832a;

/**
 * The drawn-cursor invariant: @wyx equals the cursor state (row<<8|col).
 *
 * @wyx is workspace memory that frame tasks transiently stage cell
 * coordinates through - right after any edit burst it briefly holds foreign
 * values on EVERY cursor path, including perfectly synced ones (measured on
 * a plain arrow-key hold). A genuinely frozen glyph, though, never comes
 * back: the unfixed handler leaves @wyx at the old append column while the
 * state walks away for good. So poll a bounded settle window and assert on
 * timeout: noise drains, corruption does not.
 */
function assertCursorWordSynced(machine, context, settleFrames = 40) {
    let wyx = machine.peek16(WYX);
    for (let frame = 0; frame < settleFrames; frame++) {
        const row = machine.peek16(symbolAddress('fb.row'));
        const col = machine.peek16(symbolAddress('fb.column'));
        wyx = machine.peek16(WYX);
        if (wyx === ((row << 8) | col) & 0xffff) return;
        machine.run(1);
    }
    const row = machine.peek16(symbolAddress('fb.row'));
    const col = machine.peek16(symbolAddress('fb.column'));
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

// ---------------------------------------------------------------------------
// Boundary siblings: the paths around the backstep must keep their behaviour,
// and the drawn-cursor invariant must hold on every edit surface.
// ---------------------------------------------------------------------------

test('a single mid-line F1 leaves the drawn cursor exactly where it was', () => {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type('HELLO');
    machine.run(15);
    machine.press('left').run(10);                  // over the last O
    const wyxBefore = machine.peek16(WYX);
    const colBefore = machine.peek16(symbolAddress('fb.column'));

    machine.press('del').run(12);                   // normal path: no step-back
    machine.run(20);                                // let frame tasks drain

    assertions.lineEquals(machine, 1, 'HELL');
    assert.equal(machine.peek16(WYX), wyxBefore,
        assertions.describe(machine, 'The normal delete path does not move the cursor.'));
    assert.equal(machine.peek16(symbolAddress('fb.column')), colBefore);
    assertCursorWordSynced(machine, 'after a mid-line F1');
});

test('F1 on the last character (not the append position) keeps the glyph put', () => {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type('ABCDE');
    machine.run(15);
    machine.press('left').run(10);                  // col 4 == len-1: on the 'E'
    const wyxBefore = machine.peek16(WYX);

    machine.press('del').run(12);                   // eol branch, no backstep
    machine.run(20);                                // let frame tasks drain

    assertions.lineEquals(machine, 1, 'ABCD');
    assert.equal(machine.peek16(WYX), wyxBefore,
        assertions.describe(machine, 'Deleting the last character in place must not move the glyph.'));
    // The cursor now sits at the append position of the shortened line;
    // the word must already agree with that state.
    assertCursorWordSynced(machine, 'after an in-place EOL F1');
});

/**
 * Release the cells holdKey() returned WITHOUT running any frames, so the
 * caller keeps observing (and counting) every frame up to its sampling point.
 * Mirrors input.cjs's cell model — the matrix cells are what KSCAN reads back
 * through the CRU — minus releaseKeys()'s internal run(2), which would sit
 * blind between the last count and the settle (delegations/fwdel-diag/
 * REPORT.md §4.1: the @2480 autorepeat blind-window fix). Local to this case
 * by choice: single consumer today; promote to harness/input.cjs if a second
 * frame-exact-release test ever appears.
 */
function releaseObserved(machine, keys) {
    const columns = machine.keyboard().columns;
    for (const key of keys) columns[key.col][key.row] = false;
    return machine;
}

test('held F1 at the append position keeps the glyph stepping with the edits', () => {
    // The user's actual flow: the key held down, the engine autorepeating
    // the fast-class action. Every repeat runs the same handler, so the
    // accumulated result must agree at rest. Note: @wyx is workspace memory
    // that frame tasks transiently stage through (>832a sees brief foreign
    // values right after any edit burst - measured identically on a plain
    // arrow-key hold with perfectly synced code), so the invariant is
    // asserted once the machine settles, not mid-burst.
    const input = require('../harness/input.cjs');
    const machine = bootStevie({mode});
    machine.alphaLock(true).type('XYZ'.repeat(20));  // 60 chars
    machine.run(15);
    const keys = input.holdKey(machine, 'del');
    let presses = 0;
    let lastCol = machine.peek16(symbolAddress('fb.column'));
    for (let frame = 0; frame < 150; frame++) {
        machine.run(1);
        const col = machine.peek16(symbolAddress('fb.column'));
        if (col !== lastCol) { presses++; lastCol = col; }
    }
    // Observed release + counting settle: clearing the cells without running
    // frames keeps EVERY emulated frame between here and the sampling point
    // inside the counting window. The former releaseKeys()+run(40) left the
    // release transition uncounted: at 2480 cadence one autorepeat delete
    // lands exactly at that boundary (rowLen fell one behind 60 - presses;
    // adjudicated STALE-TEST-ACCOUNTING, REPORT.md §3-§4). 42 counted frames
    // = the old 2 internal + 40 settle frames: same emulation trajectory,
    // fully observed.
    releaseObserved(machine, keys);
    for (let frame = 0; frame < 42; frame++) {
        machine.run(1);
        const col = machine.peek16(symbolAddress('fb.column'));
        if (col !== lastCol) { presses++; lastCol = col; }
    }
    assert.ok(presses > 5, `the hold must autorepeat (saw ${presses} steps)`);
    assertCursorWordSynced(machine, 'after the hold settles');

    // And the accumulated in-FB deletes left a consistent row: one column
    // deleted per backstep, glyph word and state in agreement at rest.
    const rowLen = machine.peek16(symbolAddress('fb.row.length'));
    assert.equal(rowLen, 60 - presses,
        assertions.describe(machine, 'Row length must match the stepped-back column count.'));
    assert.equal(machine.peek16(symbolAddress('fb.column')), rowLen,
        assertions.describe(machine, 'The cursor rests at the append position of the shortened row.'));
});

test('typing after repeated F1 resyncs nothing - the word never drifted', () => {
    // Guards the fix against a "repair" that drops the backstep instead of
    // syncing it: deletes still walk the column left, typing still advances
    // it, and @wyx tracks the whole walk.
    const machine = bootStevie({mode});
    machine.alphaLock(true).type('AB');
    machine.run(15);
    machine.press('del').run(12);                   // backstep off the 'B'
    machine.press('del').run(12);                   // backstep off the 'A'
    assertions.lineEquals(machine, 1, '');
    assertCursorWordSynced(machine, 'on the emptied line');

    machine.alphaLock(true).type('Z');              // typing re-arms the glyph path
    machine.run(15);
    assertions.lineEquals(machine, 1, 'Z');
    assertCursorWordSynced(machine, 'after typing onto the emptied line');
});

test('the gutter composite path keeps the same invariant', () => {
    // With the line-number gutter visible the cursor cell sits linenum.width
    // columns right of the text; vdp.cursor.tat.fb handles the shift itself,
    // but @wyx must stay in raw text coordinates or the composite desyncs.
    const machine = bootStevie({mode});
    machine.run(10);
    machine.combo('ctrl+n').run(40);                // ^N: gutter ON
    assert.notEqual(machine.peek16(symbolAddress('tv.linenum.visible')), 0);
    machine.alphaLock(true).type('ABCDE');
    machine.run(15);
    for (let press = 1; press <= 3; press++) {
        machine.press('del').run(12);
        assertCursorWordSynced(machine, `gutter ON, after F1 press ${press}`);
    }
    // Gutter ON composites the line number into the screen row itself.
    assertions.lineEquals(machine, 1, '    1 AB');
});

test('repeated append-position F1 still packs the exact record on save', () => {
    // The report family suspected FB-row <-> editor-buffer resync corruption;
    // the mechanism proof says the data path was never damaged. Pin that:
    // after the same repeated-delete sequence, the saved record is exactly
    // the surviving prefix - byte for byte, length prefix included.
    const line = 'FORWARDDELETE';
    const machine = bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles({SRC: [line]}),
                               DSK2: disk.emptyDiskImage()}});
    machine.openFile('DSK1.SRC');
    machine.run(25);
    machine.press('end').run(15);                   // append position
    const presses = 6;
    for (let i = 0; i < presses; i++) {
        machine.press('del').run(12);
        assertCursorWordSynced(machine, `save-pin, after F1 press ${i + 1}`);
    }
    machine.saveFile('DSK2.OUT');
    machine.run(30);
    disk.flushWrites(machine);
    machine.run(30);
    const recs = disk.records(machine, 'OUT', {drive: 'DSK2'});
    assert.equal(recs.length, 1,
        assertions.describe(machine, 'Exactly one record must survive the round trip.'));
    assert.equal(recs[0], line.slice(0, line.length - presses),
        assertions.describe(machine, 'The saved record must be the untouched surviving prefix.'));
});