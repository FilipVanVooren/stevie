'use strict';
// Message-pane regressions: the save-all result message and the pane header.
//
// Two features under test (branch feat-info-pane):
//   - The FCTN+M save-all message ("<saved> saved[, <skipped> skipped]")
//     renders on the INFO pane: theme colour (tv.cmdb.color, not the error
//     pane's hardcoded white-on-dark-red) with a "--- Info message ---"
//     header padded with dashes to the end of the row. Before the fix the
//     message over-copied one byte past its text (producer stored chars+1,
//     consumer expects chars) and rendered a trailing garbage glyph
//     ("2 savedX") - the exact-text assertions below are the regression.
//   - Every error-pane render carries a "---- Error message ----" header
//     padded the same way, keeping the red colour and all current behaviour
//     (owner sign-off pending on the leading-dash asymmetry between the two
//     literals - they are implemented as written).
//
// Geometry: the message pane is the fixed 3-row region above the status
// line (tv.error.rows = 3). Row 1 (pane.botrow-3) carries the header; the
// message moved down one row (pane.botrow-2) and pads to 160 cells, so the
// region content never displaces the frame buffer beyond the pane's usual
// fb.calc.scrrows shrink.
//
// Dismissal parity: the info pane shares the error pane's visibility flag,
// region and hide paths - whatever clears one clears the other (tested via
// the dialog route: pane.cmdb.show hides the pane).
//
// Model: multifile.test.cjs (boot with DSK1 fixtures, real key matrix) and
// quitdialog.test.cjs (quit-dialog ENTER flow).

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const {screenInfo, cellColors, colorRows} = require('../harness/screen.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];

// Pane geometry: rows come from the mode; the status line is the last row,
// the 3-row message pane sits directly above it.
const ROWS = {2480: 24, 3080: 30, 6080: 60}[mode];
const HEADER_ROW = ROWS - 4;   // pane.botrow-3
const MSG_ROW = ROWS - 3;      // pane.botrow-2 (was pane.botrow-3 before the header)

const HDR_INFO = '--- Info message ---';
const HDR_ERROR = '---- Error message ----';
const RED = {ink: 0xf, paper: 0x6};          // white on dark red (>00f6)

/** Untrimmed screen row as an array of characters. */
function rawRow(machine, row) {
    const lines = machine.screen({trim: false});
    return [...(lines[row] ?? '')];
}

/** Assert a header row: literal at col 0, dashes to the very end of the row. */
function assertHeader(machine, row, literal) {
    const chars = rawRow(machine, row);
    assert.equal(chars.length >= 80, true,
                 `header row must span the full 80 columns, got ${chars.length}`);
    assert.equal(chars.slice(0, literal.length).join(''), literal,
                 `header row must start with ${JSON.stringify(literal)}`);
    for (let c = literal.length; c < 80; c++) {
        assert.equal(chars[c], '-',
                     `header padding: column ${c} must be a dash (to the END of the row)`);
    }
}

/**
 * Per-cell colour bytes for a row, or null when the read is unsupported:
 * 6080's emulated VDP exposes fewer colour-table rows than Stevie draws, so
 * the pane rows sit outside what colorRows can reach (screen.cjs caps at the
 * VDP-reported rows). Text/presence assertions still cover those modes.
 */
function colorsFor(machine, row) {
    if (!screenInfo(machine.vdp()).positionAttributes) return null;
    const rows = colorRows(machine);
    return row < rows.length ? rows[row] : null;
}

/** Raise the Delete-file dialog and ask to delete a file that is open. */
function refuseDeletingOpenFile(machine, fname) {
    machine.combo('ctrl+d').run(30);            // no block marked -> Delete dialog
    machine.waitForText('Delete file');
    machine.press('f3').run(5);                 // clear the prefilled name
    machine.type(fname).run(10);
    machine.press('enter').run(60);             // fm.delfile.guard refuses
}

// ---------------------------------------------------------------------------
// (1)+(2) Save-all message: exact text (odd AND even char counts, with and
// without the skip suffix), info-pane header, themed colour, no garbage.
// ---------------------------------------------------------------------------

test('FCTN+M renders "2 saved" exactly - odd length, no trailing glyph', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(20);   // #1 dirty
    machine.openFile('DSK1.BETA');                      // snapshots ALPHA
    machine.alphaLock(true).type('MARKER-B').run(20);   // #2 dirty

    machine.combo('fctn+m').run(150);

    // '2 saved' is 7 characters - ODD. The old producer stored chars+1 and
    // the consumer copied one byte too many: this assertion failed with a
    // trailing garbage glyph ('2 saved·') before the fix.
    assert.equal((machine.screen()[MSG_ROW] ?? '').trim(), '2 saved',
                 'the save-all message must carry no trailing glyph');
    assertHeader(machine, HEADER_ROW, HDR_INFO);

    // Info pane: NOT the error red, uniform across the row.
    const msgColors = colorsFor(machine, MSG_ROW);
    if (msgColors) {
        const colors = msgColors;
        const first = colors[0];
        for (let c = 0; c < 80; c++) {
            assert.notEqual(colors[c] & 0x0f, RED.paper,
                            `save-all message row must not use the error red (col ${c})`);
            assert.equal(colors[c], first, 'message row must be uniformly coloured');
        }
    }

    // White-box corroboration: pane visible, pane type = info.
    const visAddr = symbolAddress('tv.error.visible');
    assert.notEqual(visAddr, null, 'tv.error.visible is not in build/list.');
    assert.ok(machine.peek16(visAddr), 'the message pane must be visible after FCTN+M');
    const typeAddr = symbolAddress('tv.pane.type');
    assert.notEqual(typeAddr, null, 'tv.pane.type is not in build/list - the pane-type state word is missing.');
    assert.equal(machine.peek16(typeAddr), 1, 'tv.pane.type must read info (1) after FCTN+M');
});

test('FCTN+M renders "1 saved, 1 skipped" exactly - even length with suffix', () => {
    const machine = boot({ALPHA});
    machine.type('MARKER-NEW').run(20);                   // boot New file, dirty, unsavable
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(20);    // named + dirty

    machine.combo('fctn+m').run(150);

    // '1 saved, 1 skipped' is 18 characters - EVEN, with the skip suffix.
    assert.equal((machine.screen()[MSG_ROW] ?? '').trim(), '1 saved, 1 skipped',
                 'the save-all message must carry no trailing glyph');
    assertHeader(machine, HEADER_ROW, HDR_INFO);
});

test('FCTN+M renders "0 saved, 1 skipped" exactly - odd length with suffix', () => {
    const machine = boot({ALPHA});
    machine.type('MARKER-NEW').run(20);                   // only the unsavable New file

    machine.combo('fctn+m').run(150);

    // '0 saved, 1 skipped' is 17 characters - ODD, with the skip suffix.
    assert.equal((machine.screen()[MSG_ROW] ?? '').trim(), '0 saved, 1 skipped',
                 'the save-all message must carry no trailing glyph');
    assertHeader(machine, HEADER_ROW, HDR_INFO);
});

// ---------------------------------------------------------------------------
// (3) The error pane keeps its red and gains the Error header - on both
// entry families: error.display callers (delete guard) and the direct
// pane.errline.show callers (load-failure callbacks).
// ---------------------------------------------------------------------------

test('a refused delete keeps the red error pane and shows the Error header', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');                       // ALPHA open in a buffer

    refuseDeletingOpenFile(machine, 'DSK1.ALPHA');
    assertions.screenContains(machine, /open in buffer #1/);

    assertHeader(machine, HEADER_ROW, HDR_ERROR);
    // The guard message itself keeps rendering (its own pre-existing
    // trailing-garbage sibling is a separate defect, flagged separately -
    // hence startsWith/contains, not exact equality).
    const msg = (machine.screen()[MSG_ROW] ?? '').trim();
    assert.ok(msg.startsWith('File is open in buffer #1'),
              `guard message expected on the pane message row, got ${JSON.stringify(msg)}`);
    const errColors = colorsFor(machine, MSG_ROW);
    if (errColors) {
        assert.deepEqual({...cellColors(machine, MSG_ROW, 0)}, {...RED},
                         'the error pane must stay white on dark red');
        assert.equal(errColors[0] & 0x0f, RED.paper, 'error pane background must stay dark red');
    }
    const typeAddr = symbolAddress('tv.pane.type');
    assert.notEqual(typeAddr, null, 'tv.pane.type is not in build/list.');
    assert.equal(machine.peek16(typeAddr), 0, 'an error render must leave the pane type at error (0)');
});

test('a failed load shows the Error header through the direct renderer callers', () => {
    const machine = boot({ALPHA});
    // The load-failure path (fm.callbacks.edb) writes tv.error.msg and calls
    // pane.errline.show directly - it must gain the header like every other
    // error-pane render.
    assert.throws(() => machine.openFile('DSK1.MISSING'), /Failed loading file/);
    assertHeader(machine, HEADER_ROW, HDR_ERROR);
    assertions.screenContains(machine, /I\/O error code:|Failed loading file/);
    const loadColors = colorsFor(machine, MSG_ROW);
    if (loadColors) {
        assert.equal(loadColors[0] & 0x0f, RED.paper,
                     'the load-failure pane must stay on the dark-red background');
    }
});

// ---------------------------------------------------------------------------
// (4) Dismissal parity: whatever clears the error pane clears the info pane.
// No key or timer owns the pane - it hides when the command pane shows (any
// dialog), so both pane types are exercised through the same dialog route.
// ---------------------------------------------------------------------------

test('the dialog route dismisses the info pane exactly like the error pane', () => {
    const visAddr = symbolAddress('tv.error.visible');
    assert.notEqual(visAddr, null, 'tv.error.visible is not in build/list.');
    const typeAddr = symbolAddress('tv.pane.type');
    assert.notEqual(typeAddr, null, 'tv.pane.type is not in build/list.');

    // Info pane up ...
    const m1 = boot({ALPHA, BETA});
    m1.openFile('DSK1.ALPHA');
    m1.alphaLock(true).type('MARKER-A').run(20);
    m1.openFile('DSK1.BETA');
    m1.alphaLock(true).type('MARKER-B').run(20);
    m1.combo('fctn+m').run(150);
    assert.ok(m1.peek16(visAddr), 'sanity: the info pane is visible');
    // ... dismissed by opening any dialog (pane.cmdb.show hides the pane) ...
    m1.combo('ctrl+k').run(60);
    assertions.screenContains(m1, /File Buffers/);
    assert.equal(m1.peek16(visAddr), 0, 'the dialog route must hide the info pane');
    assert.equal(m1.peek16(typeAddr), 0, 'hiding must reset the pane type to the error default');

    // Error pane up ...
    const m2 = boot({ALPHA, BETA});
    m2.openFile('DSK1.ALPHA');
    refuseDeletingOpenFile(m2, 'DSK1.ALPHA');
    assertions.screenContains(m2, /open in buffer #1/);
    assert.ok(m2.peek16(visAddr), 'sanity: the error pane is visible');
    // ... dismissed by the very same route, same observables.
    m2.combo('ctrl+k').run(60);
    assertions.screenContains(m2, /File Buffers/);
    assert.equal(m2.peek16(visAddr), 0, 'the dialog route must hide the error pane too');
    assert.equal(m2.peek16(typeAddr), 0, 'the error pane type stays at the default');
});

// ---------------------------------------------------------------------------
// (6) Quit-dialog ENTER stays SILENT about saves: edk.act.quit.enter delegates
// to the raw edb.file.saveall core without the message wrapper. Staged with
// an unsavable New file so the dialog re-raises (stable observation window,
// quitdialog.test.cjs pattern) instead of quitting the editor mid-check.
// ---------------------------------------------------------------------------

test('quit-dialog ENTER saves without ever raising the save-all message', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.BETA');                        // #1 named, savable
    machine.alphaLock(true).type('MARKER-B1').run(20);    // #1 dirty
    machine.combo('ctrl+2').run(80);                      // carve #2 (New file)
    machine.type('UNNAMED EDIT').run(20);                 // #2 dirty, unsavable

    machine.press('quit').run(60);
    assertions.screenContains(machine, 'Unsaved changes');

    machine.press('enter');
    machine.run(60);
    assertions.screenLacks(machine, 'Info message');      // no info header ...
    assertions.screenLacks(machine, /\d+ saved/);         // ... and no result message
    machine.run(240);
    assertions.screenLacks(machine, 'Info message');
    assertions.screenLacks(machine, /\d+ saved/);

    // The save itself happened (the silent path still saves every savable).
    disk.flushWrites(machine);
    const recs = disk.records(machine, 'BETA');
    assert.ok(recs.some(r => r.includes('MARKER-B1')),
              `BETA on disk must carry the edit, got ${JSON.stringify(recs)}`);
    // And the dialog re-raised for the unsavable leftover, untouched wording.
    assertions.screenContains(machine, 'Unsaved changes');
});