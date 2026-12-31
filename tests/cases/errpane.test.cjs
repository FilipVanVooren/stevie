'use strict';
// Message-pane regressions: the save-all result message and the pane header.
//
// Two features under test (branch feat-info-pane):
//   - The FCTN+M save-all message ("<saved> saved[, <skipped> skipped]")
//     renders on the INFO pane: the dialog title-bar colour (@tv.cmdb.hcolor
//     since the owner decision of 2026-12-31; #165 shipped it with the body
//     colour @tv.cmdb.color - the ink mismatch the owner reported), not the
//     error pane's hardcoded white-on-dark-red, under a dialog-style
//     title-bar header. Before the fix the message over-copied one byte past its text
//     (producer stored chars+1, consumer expects chars) and rendered a
//     trailing garbage glyph ("2 savedX") - the exact-text assertions below
//     are the regression.
//   - Every error-pane render carries an "Error message" title bar too,
//     keeping the red colour and all current behaviour.
//
// Header chrome (owner directive: "the normal horizontal line as in
// dialogs"): the header row is painted with the dialog-chrome glyphs from
// data.patterns.asm - the >01 single-line glyph fills the row behind the
// ' Title ' literal - exactly the fill mechanism the dialog title bars use
// (txt.head.* strings + the CMDB drawer's >01 fill). The old ASCII-dash
// decoration ('--- Info message ---' / '---- Error message ----') is gone.
//
// Owner refinement (decision 2026-12-31, after the #165 build went out),
// two directives that supersede parts of #165's original pins:
//   1. The pane header's FOREGROUND must match the dialog title bars'. The
//      dialogs paint their title bar from @tv.cmdb.hcolor (see
//      pane.colorscheme.load.asm's "Dump colors for CMDB header line" and
//      pane.errline.hide, which restores the CMDB colours with the very same
//      variable); #165 had pinned the rule row to @tv.cmdb.color - the BODY
//      colour - which is why the built pane's ink differed from the dialogs'.
//      The attribute pins below now compare the pane-header cells against a
//      LIVE dialog title bar captured through cellColors, not against a
//      guessed variable.
//   2. Column 0 becomes the line-fill glyph (>01), "same as 2nd character"
//      - the #165 top-left corner lead (>04) is gone from the PANE header.
//      Rationale: the message pane is a floating header without box sides,
//      so a corner glyph reads broken there. (The dialogs themselves keep
//      their >04 lead - txt.head.* is untouched - and the reference checks
//      below still verify that.)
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

const TITLE_INFO = 'Info message';
const TITLE_ERROR = 'Error message';
const RED = {ink: 0xf, paper: 0x6};          // white on dark red (>00f6)

// Dialog-chrome glyphs (numbering per the comments in data.patterns.asm):
// >04 = top-left corner pattern that leads every DIALOG title bar
// (txt.head.* strings start byte len,4,1), >01 = the single-line pattern the
// drawer pads dialog headers and separator rows with. The cross-check test
// below re-derives the dialog chrome from a LIVE File Buffers dialog title
// bar, so these constants cannot drift away from the real dialog chrome
// unnoticed. Since the owner decision of 2026-12-31 the PANE header no
// longer copies the corner lead (floating header, no box sides - see the
// file docblock); CHROME_LEAD survives only as the dialog-side reference.
const CHROME_LEAD = 0x04;
const CHROME_LINE = 0x01;

/** Untrimmed screen row as an array of characters. */
function rawRow(machine, row) {
    const lines = machine.screen({trim: false});
    return [...(lines[row] ?? '')];
}

/**
 * Raw name-table bytes of one row (screenRows substitutes a middot for every
 * non-printable code, which would collapse the distinct chrome glyphs into
 * one indistinguishable character - this reads VDP RAM directly).
 */
function nameRow(machine, row) {
    const vdp = machine.vdp();
    const info = screenInfo(vdp);
    const cols = machine.cols ?? info.cols;
    const ram = vdp.getRAM();
    const out = [];
    for (let c = 0; c < cols; c++) {
        out.push(ram[(info.nameTable + row * cols + c) & (ram.length - 1)]);
    }
    return out;
}

/**
 * Assert a title-bar header row: the >01 single-line fill leading TWO cells
 * (owner decision 2026-12-31: "the 1st character of the header line should
 * be a line character (same as 2nd character)" - this SUPERSEDES #165's
 * >04 corner-lead expectation; the pane rule is a floating header without
 * box sides, so a top-left corner glyph reads broken), then ' <title> '
 * punched through the fill run to the very end of the row. Same fill
 * mechanism as the dialog title bars (see CHROME_LEAD/CHROME_LINE above and
 * the live-dialog cross-check test).
 */
function assertHeader(machine, row, title) {
    const codes = nameRow(machine, row);
    assert.equal(codes.length >= 80, true,
                 `header row must span the full 80 columns, got ${codes.length}`);
    assert.equal(codes[0], CHROME_LINE,
                 `column 0 must carry the line-fill glyph (>01, same as column 1 - owner decision 2026-12-31), got >${codes[0].toString(16)}`);
    assert.equal(codes[1], CHROME_LINE,
                 'column 1 must carry the single-line fill glyph (>01)');
    assert.equal(codes[2], 0x20, 'column 2 must be the space before the title');
    for (let i = 0; i < title.length; i++) {
        assert.equal(codes[3 + i], title.charCodeAt(i),
                     `title text mismatch at offset ${i} of '${title}'`);
    }
    const end = 3 + title.length;
    assert.equal(codes[end], 0x20,
                 `the space after '${title}' must close the title before the fill run`);
    for (let c = end + 1; c < 80; c++) {
        assert.equal(codes[c], CHROME_LINE,
                     `header padding: column ${c} must be the single-line glyph (>01) to the END of the row, got >${codes[c].toString(16)}`);
    }
    // And never the old ASCII decoration anywhere on the row.
    for (let c = 0; c < 80; c++) {
        assert.notEqual(codes[c], 0x2d, `column ${c}: no ASCII dash may remain`);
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
    assertHeader(machine, HEADER_ROW, TITLE_INFO);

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
    assertHeader(machine, HEADER_ROW, TITLE_INFO);
});

test('FCTN+M renders "0 saved, 1 skipped" exactly - odd length with suffix', () => {
    const machine = boot({ALPHA});
    machine.type('MARKER-NEW').run(20);                   // only the unsavable New file

    machine.combo('fctn+m').run(150);

    // '0 saved, 1 skipped' is 17 characters - ODD, with the skip suffix.
    assert.equal((machine.screen()[MSG_ROW] ?? '').trim(), '0 saved, 1 skipped',
                 'the save-all message must carry no trailing glyph');
    assertHeader(machine, HEADER_ROW, TITLE_INFO);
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

    assertHeader(machine, HEADER_ROW, TITLE_ERROR);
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
    assertHeader(machine, HEADER_ROW, TITLE_ERROR);
    assertions.screenContains(machine, /I\/O error code:|Failed loading file/);
    const loadColors = colorsFor(machine, MSG_ROW);
    if (loadColors) {
        assert.equal(loadColors[0] & 0x0f, RED.paper,
                     'the load-failure pane must stay on the dark-red background');
    }
});

// ---------------------------------------------------------------------------
// (5) Dialog-chrome parity, one level below the letters: the glyph codes are
// re-derived from a LIVE File Buffers dialog title bar (not hardcoded), the
// pane header must reproduce them, and the pane-header attribute cells must
// match the LIVE dialog title bar's cells (owner decision 2026-12-31:
// "The foreground color of the header line in the Info message pane should
// be the same as for all dialogs" - this SUPERSEDES #165's pin of the rule
// row to @tv.cmdb.color, which pinned the dialog BODY colour and was exactly
// the divergence the owner saw in the built build). Mechanism tie-in: the
// dialog title-bar region is painted by pane.colorscheme.load.asm from
// @tv.cmdb.hcolor, so the live-captured rule byte must also equal the low
// byte of tv.cmdb.hcolor - parity is measured against the pixels, but the
// variable that feeds them stays cited so a scheme change can't silently
// drift the pane away from the dialogs.
//
// Comparison details: Stevie runs F18A position-attribute mode, so each
// cell's colour lives as one raw byte in the VDP colour table - high nibble
// ink, low nibble paper (screen.cjs cellColors). There are NO transparency
// or blink bits in these bytes (that is TMS9918 name-table format, unused
// here), so full-byte equality IS ink+paper parity; no bit masking needed.
// The live dialog title row legitimately carries TWO attribute regions:
// cols 0..62 in @tv.cmdb.hcolor (the rule/title run) and the right-hand
// version-banner segment (cols 63..79, observed >17 vs hcolor >71 under the
// default scheme - the inverted pair the logo fill in pane.colorscheme.load
// writes). The floating pane header has no banner, so it must be UNIFORMLY
// the rule-region byte across all 80 columns - the banner segment is dialog
// furniture, not part of the "header line foreground" directive.
// ---------------------------------------------------------------------------

test('the pane header reproduces live dialog title-bar glyphs and attributes', () => {
    const machine = boot({ALPHA});

    // Reference chrome: raise the File Buffers dialog and capture its title bar.
    machine.combo('ctrl+k').run(60);
    assertions.screenContains(machine, /File Buffers/);
    const lines = machine.screen({trim: false});
    let dlgRow = -1;
    for (let r = 0; r < lines.length; r++) {
        if (lines[r].includes('File Buffers')) { dlgRow = r; break; }
    }
    assert.ok(dlgRow >= 0, 'sanity: the File Buffers title row must exist');
    const dlgCodes = nameRow(machine, dlgRow);
    // Sanity on the reference itself: the DIALOG title bar still leads with
    // the corner glyph and pads with the single-line glyph (txt.head.*
    // convention - untouched by the 2026-12-31 pane-only refinement).
    assert.equal(dlgCodes[0], CHROME_LEAD,
                 'reference: dialog title bars must lead with the >04 corner glyph');
    // Modal control code (<32, nonzero) across the filler span = the fill run.
    const counts = {};
    for (let c = 16; c < 80; c++) {
        if (dlgCodes[c] !== 0 && dlgCodes[c] < 32) {
            counts[dlgCodes[c]] = (counts[dlgCodes[c]] ?? 0) + 1;
        }
    }
    const top = Object.entries(counts).sort((a, b) => b[1] - a[1])[0];
    assert.ok(top, 'reference: the dialog title bar must carry a control-glyph fill run');
    assert.equal(Number(top[0]), CHROME_LINE,
                 'reference: the dialog title-bar fill must be the >01 single-line glyph');

    // Capture the live title-bar attribute cells WHILE the dialog is up
    // (null on modes without position attributes - see colorsFor).
    const dlgTitleColors = colorsFor(machine, dlgRow);

    // Back to the editor, dirty the buffer, raise the info pane.
    machine.press('f9').run(40);
    machine.alphaLock(true).type('MARKER-A').run(20);
    machine.combo('fctn+m').run(150);
    assertions.screenContains(machine, /saved/);

    // Glyph parity with the derived dialog codes (assertHeader covers the
    // full row shape; restate the mechanism codes here explicitly). Column 0
    // is the fill glyph per the owner decision of 2026-12-31 - NOT the
    // dialog corner lead (#165's old hdr[0]==dlgCodes[0] assertion is
    // superseded by that decision: floating header, no box sides).
    const hdr = nameRow(machine, HEADER_ROW);
    assert.equal(hdr[0], CHROME_LINE,
                 'pane header column 0 must be the line-fill glyph (>01), same as column 1 (owner decision 2026-12-31)');
    assert.equal(hdr[1], Number(top[0]),
                 'pane header fill glyph must equal the dialog title-bar fill glyph');
    assert.equal(hdr[79], Number(top[0]),
                 'pane header fill glyph must equal the dialog title-bar fill glyph');

    // Attribute parity against the LIVE dialog title bar: derive the rule-
    // region byte as the modal attribute of the captured dialog row (the
    // banner segment is the minority), tie it to @tv.cmdb.hcolor, then
    // require every pane-header cell to equal it - full byte = ink AND
    // paper (no transparency bits exist in position-attribute cells).
    const hcolorAddr = symbolAddress('tv.cmdb.hcolor');
    assert.notEqual(hcolorAddr, null, 'tv.cmdb.hcolor is not in build/list.');
    const hcolorByte = machine.peek16(hcolorAddr) & 0xff;
    assert.notEqual(hcolorByte, 0, 'sanity: tv.cmdb.hcolor must hold a colour combination');
    const hdrColors = colorsFor(machine, HEADER_ROW);
    const msgColors = colorsFor(machine, MSG_ROW);
    if (dlgTitleColors && hdrColors) {
        const tally = {};
        for (const b of dlgTitleColors) tally[b] = (tally[b] ?? 0) + 1;
        const ruleByte = Number(Object.entries(tally).sort((a, b) => b[1] - a[1])[0][0]);
        assert.equal(dlgTitleColors[0], ruleByte,
                     'reference sanity: the dialog title bar col 0 must sit in the rule region');
        assert.equal(ruleByte, hcolorByte,
                     `reference sanity: the dialog title-bar rule attribute must be the tv.cmdb.hcolor low byte >${hcolorByte.toString(16)}, got >${ruleByte.toString(16)} - the mechanism feeding dialog title-bar foreground changed`);
        for (let c = 0; c < 80; c++) {
            assert.equal(hdrColors[c], ruleByte,
                         `pane-header column ${c}: attribute must match the live dialog title-bar rule cell >${ruleByte.toString(16)} (ink+paper), got >${hdrColors[c].toString(16)}`);
        }
    }
    // #165 pin kept: the rule row and the message row share one attribute.
    if (hdrColors && msgColors) {
        for (let c = 0; c < 80; c++) {
            assert.equal(hdrColors[c], msgColors[c],
                         `rule row and message row must share one attribute (column ${c})`);
        }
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