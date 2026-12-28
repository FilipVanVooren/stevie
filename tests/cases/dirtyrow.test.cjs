'use strict';
// Regression cases for the dirty-row partial VDP redraw
// (WIP-dirtyrow-redraw.md, branch dirtyrow-redraw).
//
// The mechanism: in-place single-row edits call fb.markrow instead of only
// setting @fb.dirty; fb.markrow flags the row in the fb.rowdirty block and
// re-raises @fb.dirty; fb.dumpdirty then copies exactly the flagged rows to
// the SIT. These cases pin the two bug classes the mechanism debug exposed
// (§7 L2/L3 of the WIP doc) plus the boot-state contract:
//
//   1. flag-block placement/overlap regressions (cursor-state word collision),
//   2. lost updates when a mark races the dump (scrolled-view editing where
//      the ring buffer makes naive src/dst maths wrong),
//   3. the converted mark sites (fb.replace.char / edk.fb.del paths) not
//      visibly updating the screen.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

test('the dirty-row flag block boots clear and clears fb.cursor.state', () => {
    const machine = bootStevie({mode});
    machine.run(4);

    // Placement guard: the block must start AFTER the fb.cursor.state word
    // (a WORD spanning two bytes). An early layout put its first byte at
    // >a3c5 - the high half of cursor state - so every cursor move wiped
    // row 0's flag (WIP §7 L2a). This assert fails if that regresses.
    const base = symbolAddress('fb.rowdirty');
    const cursorState = symbolAddress('fb.cursor.state');
    assert.ok(base >= cursorState + 2,
        `fb.rowdirty must not overlap the fb.cursor.state word ` +
        `(fb.rowdirty=${base.toString(16)}, fb.cursor.state=${cursorState.toString(16)})`);

    // tv.reset clears all 29 words after fb.init: power-on garbage in the
    // block would trigger phantom partial dumps from the first frame on.
    for (let off = 0; off < 58; off += 2) {
        assert.equal(machine.peek16(base + off), 0,
            `flag word at fb.rowdirty+${off} must be zero on a fresh boot`);
    }
});

test('editing a scrolled view updates exactly the edited row', () => {
    const machine = bootStevie({mode});
    const screenRows = config.modeInfo(mode).rows;

    // More lines than the tallest viewport: the view MUST scroll, which is
    // what exercises the ring-buffer src walk (fb.top.ptr + r*80 across a
    // wrapped window) and the neighbour-row integrity of the partial copy.
    const nLines = screenRows + 6;
    // Alpha lock types upper case (console keyboard behaviour) - the screen
    // shows what was typed, expectations must match.
    const lines = Array.from({length: nLines}, (_, i) => `LINE ${i + 1}`);
    machine.alphaLock(true).type(lines.join('\n'));
    machine.run(10);

    const before = machine.screen();
    assert.notEqual(before[1], 'LINE 1',
        'the view should have scrolled past the first line');

    // Cursor sits at the end of the last line after typing. One row up,
    // append at EOL (INS mode at EOL goes through fb.replace.char - one of
    // the converted mark sites - and shifts nothing).
    const target = nLines - 1;                 // 1-based line number
    machine.press('up').run(4);
    machine.press('end').run(4);
    assert.ok(before.some((l) => l === `LINE ${target}`),
        `line ${target} should be visible after scrolling`);

    machine.type('Z').run(10);
    const after = machine.screen();

    // Row 0 is the status line (its cursor readout may legitimately move);
    // among the rest, EXACTLY ONE row may change - the edited one. A
    // lost-update race or a flag-block neighbour corruption shows up here
    // as a stale row or as collateral rows changing.
    // Rows 0 and screenRows-1 are the status lines (their cursor/flag
    // readouts may legitimately move); among the EDITOR rows exactly one
    // may change - the edited one. A lost-update race or a flag-block
    // neighbour corruption shows up as a stale row or as collateral rows.
    const changed = [];
    for (let r = 1; r <= screenRows - 2; r++) {
        if (before[r] !== after[r]) changed.push(r);
    }
    assert.equal(changed.length, 1,
        `exactly one editor row should change, got ${changed.length} ` +
        `(rows ${changed.join(',')})`);
    assert.equal(after[changed[0]], `LINE ${target}Z`);

    // Direct neighbours of the edit still render their original text.
    const row = changed[0];
    if (row - 1 >= 1) assert.equal(after[row - 1], before[row - 1]);
    if (row + 1 < after.length) assert.equal(after[row + 1], before[row + 1]);
});

test('overwrite, delete-char and delete-to-EOL updates reach the screen', () => {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type('ABCDEF');
    machine.run(6);
    assertions.lineEquals(machine, 1, 'ABCDEF');

    // fb.replace.char conversion: toggle OVERWRITE (FCTN+.), home, type
    // over 'A'.
    machine.combo('fctn+.');
    assert.equal(machine.editorMode(), 'OVR',
        assertions.describe(machine, 'Expected overwrite mode.'));
    machine.press('home').run(4);
    machine.type('X').run(8);
    assertions.lineEquals(machine, 1, 'XBCDEF');

    // edk.act.del_char conversion (FCTN 1): step left onto 'X', delete it;
    // the tail shifts left within the same row.
    machine.press('left').run(4);
    machine.press('del').run(8);
    assertions.lineEquals(machine, 1, 'BCDEF');

    // edk.act.del_eol conversion (CTRL L): OVERWRITE is still active -
    // rewrite the head, then delete from the cursor (col 2, where the
    // typing parked it) to EOL. The action sets row.length = column, so
    // the row must keep exactly "QQ".
    machine.press('home').run(4);
    machine.type('QQ').run(8);                 // OVERWRITE: B,C -> Q,Q
    assertions.lineEquals(machine, 1, 'QQDEF');
    // CTRL L deletes from the cursor (parked past the two Q's) to EOL;
    // edk.act.del_eol sets row.length = column, so "QQ" must remain.
    machine.combo('ctrl+l').run(10);
    const row1 = machine.screen()[1];
    assert.ok(/^QQ\s*$/.test(row1),
        `delete-to-EOL should leave "QQ", got "${row1}"`);
});