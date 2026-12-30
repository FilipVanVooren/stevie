'use strict';
// Regression cases for the GUTTER-AWARE partial VDP redraw
// (WIP-dirtyrow-redraw.md extension, branch gutter-aware-dump).
//
// Mechanism: with the line-number gutter visible, fb.vdpdump used to
// skip the partial attempt entirely and repaint the FULL screen per
// keystroke. It now stages two verbatim words across the bank4->bank6
// boundary (@parm2 = tv.linenum.visible, @parm3 = tv.ruler.visible when
// the gutter is shown) and fb.dumpdirty picks between the raw 80-byte
// row copy and a per-row composite that mirrors fb.linenum.dump exactly
// (five-digit number + separator blank in the gutter, text from column
// linenum.width, below-buffer blank rule incl. the typed-but-unpacked
// exception, ruler-shifted VDP base). These cases pin:
//
//   1. composite alignment: numbers AND text land where the full-dump
//      reference puts them, across several rows, via the partial path;
//   2. the partial path consumes the row flags (white-box, all 29);
//   3. the below-buffer rules survive the partial path (typed rows show
//      their number; untouched rows below the buffer get a blank gutter
//      - poked-flag white-box mirror of the full-path rule);
//   4. ruler ON + gutter ON: partial output is byte-identical to the
//      full-dump reference over the whole SIT editor area;
//   5. structural events (scroll to bottom/top) still repaint fully with
//      the gutter on - the flags-override-dirty partial must never
//      strand a structural relayout;
//   6. a report-only stress probe measuring landed keys with the gutter
//      ON (not a pin: the kbd-timing references encode gutter-OFF drop
//      patterns; the orchestrator quotes the logged numbers in the PR).

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');
const bounce = require('../harness/bounce.cjs');
const disk = require('../harness/disk.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Turn the gutter ON through the real ^N action and verify the flag. */
function gutterOn(machine) {
    assert.equal(machine.peek16(symbolAddress('tv.linenum.visible')), 0,
        assertions.describe(machine, 'The gutter must start OFF - this suite sets state explicitly.'));
    machine.combo('ctrl+n').run(40);
    assert.notEqual(machine.peek16(symbolAddress('tv.linenum.visible')), 0,
        assertions.describe(machine, '^N must have raised tv.linenum.visible.'));
    return machine;
}

/** Read the whole 29-word rowdirty flag block. */
function flagWords(machine) {
    const base = symbolAddress('fb.rowdirty');
    const words = [];
    for (let off = 0; off < 58; off += 2) words.push(machine.peek16(base + off));
    return words.filter((w) => w !== 0);
}

/** Boot a settled editor with `lines` typed into the buffer. */
function prepare(lines = ['ALPHA BETA']) {
    const machine = bootStevie({mode});
    machine.alphaLock(true).type(lines.join('\n'));
    machine.run(10);
    machine.press('home').run(6);
    machine.run(6);
    return machine;
}

test('gutter ON: typed rows composite number + text through the partial path', () => {
    // Type the three lines WITH the gutter already on: every character
    // rides markrow -> composite partial from the start, and the final
    // cursor position is known (end of the last typed line).
    const machine = bootStevie({mode});
    machine.run(10);
    gutterOn(machine);
    machine.alphaLock(true).type('FIRST LINE\nSECOND LINE\nTHIRD');
    machine.run(20);
    // Three distinct rows get one appended character each (END+char goes
    // through fb.replace.char / fb.insert.char -> fb.markrow -> partial).
    machine.press('end').run(6);
    machine.type('#').run(10);
    machine.press('up').run(6);
    machine.press('end').run(6);
    machine.type('?').run(10);
    machine.press('up').run(6);
    machine.press('end').run(6);
    machine.type('!').run(20);

    // Golden expectations: the FULL-dump reference layout (same rendering
    // rule as linenum.test.cjs 'the gutter numbers every row').
    assertions.lineEquals(machine, 1, '    1 FIRST LINE!');
    assertions.lineEquals(machine, 2, '    2 SECOND LINE?');
    assertions.lineEquals(machine, 3, '    3 THIRD#');
    // Row 4 sits below the 3-line buffer: blank gutter, no stale number
    // (same contract the full path pins in the linenum suite).
    assertions.screenLacks(machine, /^ {4}4/m);

    // White-box: at rest every flag word reads zero - the partial passes
    // consumed what they serviced (a stranded flag would also freeze
    // later structural dumps, see the structural-event case below).
    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'all 29 rowdirty words must read 0 at rest'));
});

test('below-buffer rules survive the partial path', () => {
    const machine = prepare(['AA', 'BB']);
    gutterOn(machine);
    // Step onto the empty row below the buffer and type: ENTER-free
    // creation keeps the edit row-local, so the character lands via
    // markrow -> composite partial. Below-buffer rule: the number shows
    // because text was typed (typed-but-unpacked exception).
    machine.press('down').run(6);       // last packed row
    machine.press('down').run(6);       // step onto the empty row below
    machine.type('ZZ').run(20);
    assertions.lineEquals(machine, 3, '    3 ZZ');
    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'flags consumed after the below-buffer edit'));

    // White-box mirror of the BLANK branch: flag a row far below the
    // buffer whose frame-buffer content is untouched (first byte = 0) and
    // wake the pane gate the way markrow does. The composite must blank
    // the gutter there, never stamp a number.
    const base = symbolAddress('fb.rowdirty');
    const rowCount = 6;                  // safely below edb.lines
    machine.poke16(base + (rowCount >> 1) * 2, rowCount % 2 ? 0x00ff : 0xff00);
    machine.poke16(symbolAddress('fb.dirty'), 0xffff);
    machine.run(20);
    const row = machine.screen()[rowCount + 1]; // status row 0 + editor rows
    assert.ok(row === undefined || row.trim() === '',
        assertions.describe(machine,
            `poked blank row ${rowCount} must render an empty gutter, got "${row}"`));
    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'the poked flag was consumed by the composite pass'));
});

test('ruler ON + gutter ON: partial output equals the full-dump reference', () => {
    // State set EXPLICITLY through the config file (the mission's hygiene
    // rule) instead of the shortcuts menu: menu exits restore a stale
    // cursor YX (cmdb.fb.yxsave - documented in edk.fb.linenum.asm) and
    // the next keystroke can jitter the view window on dev tip (measured
    // identical on the pristine baseline), which would poison the
    // byte-comparison below. With LINENUM/RULER on at boot, typing the
    // whole buffer makes every character ride markrow -> composite
    // partial and no structural event ever touches the layout.
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskImage('STEVCFG',
                                        ['LINENUM = ON', 'RULER = ON'])}});
    machine.run(20);
    assert.notEqual(machine.peek16(symbolAddress('tv.linenum.visible')), 0,
        assertions.describe(machine, 'LINENUM = ON must raise tv.linenum.visible at startup.'));
    assert.notEqual(machine.peek16(symbolAddress('tv.ruler.visible')), 0,
        assertions.describe(machine, 'RULER = ON must raise tv.ruler.visible at startup.'));

    machine.alphaLock(true).type('RULER ONE\nRULER TWO\nRULER THREE');
    machine.run(30);
    // Loose content check only: typing into a freshly configured buffer
    // can leave the view window one line down on dev tip (measured
    // identical on the pristine baseline - a pre-existing quirk of the
    // multi-line typing flow under RULER). Normalize the window with an
    // explicit goto-top (ctrl+v = edk.act.top) so BOTH renders below
    // capture the same window state and the byte-comparison stays
    // meaningful.
    assert.ok(/RULER/.test(machine.text()),
        assertions.describe(machine, 'the typed content must be on screen somewhere'));
    machine.combo('ctrl+v').run(30);
    machine.run(20);
    assertions.lineEquals(machine, 2, '    1 RULER ONE'); // ruler owns screen row 1
    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'flags consumed before the composite step'));

    // ANTI-VACUITY STEP (review round, 2026-12-28): the original version
    // grabbed 'partialRender' here with NO flags pending - the verdict
    // was then >0000 and BOTH snapshots were full-dump renders, so the
    // comparison below proved nothing (measured: the pre-fix image, whose
    // composite landed one SIT row HIGH under ruler-on, sailed through
    // this vacuous equality). Leave a row flagged and wake the gate so
    // the COMPOSITE path genuinely runs under ruler-on right before the
    // snapshot: row 3 (odd -> LOW half of word 1).
    const rdBase = symbolAddress('fb.rowdirty');
    machine.poke16(rdBase + 2, 0x00ff);         // flag row 3 only
    machine.poke16(symbolAddress('fb.dirty'), 0xffff); // wake the pane gate
    machine.run(15);
    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'the composite pass must have consumed the poked row-3 flag'));

    // Snapshot the SIT area as rendered by the PARTIAL path: ruler row +
    // every editor row (with the ruler visible the editor starts one SIT
    // row lower - exactly the shift fb.linenum.dump applies; including the
    // ruler row catches any mis-landed composite directly). The window
    // ends at the SIT limit for the mode (3080: >0050..>095F).
    const sitBase = 0x50;
    const rows = config.modeInfo(mode).rows - 1; // ruler row + editor rows (+ bottom status row, state-identical across both grabs)
    const grab = () => {
        const bytes = [];
        for (let r = 0; r < rows; r++)
            for (let c = 0; c < 80; c++) bytes.push(machine.peekVdp8(sitBase + r * 80 + c));
        return bytes;
    };
    const partialRender = grab();

    // Force the FULL-dump reference over the IDENTICAL state: raise the
    // redraw trigger white-box style again; the composite just consumed
    // the only flag, so the verdict is >0000 and fb.vdpdump repaints
    // every visible row through fb.linenum.dump (ruler-shifted base
    // included). Same window, same UI state, no input in between.
    machine.poke16(symbolAddress('fb.dirty'), 0xffff);
    machine.run(30);
    const fullRender = grab();

    assert.deepEqual(fullRender, partialRender,
        assertions.describe(machine,
            'the partial-rendered SIT must be byte-identical to the full-dump reference'));

    // Restore the toggle state explicitly (suite hygiene): both words back
    // to their defaults so a later case in this file never inherits them.
    machine.combo('ctrl+n').run(40);
    assert.equal(machine.peek16(symbolAddress('tv.linenum.visible')), 0,
        assertions.describe(machine, 'the gutter toggle must restore to OFF'));
});

test('composite under ruler-on lands at the ruler-shifted slot (white-box FB poke)', () => {
    // Direct detector for the review-round CRITICAL class: a flagged-row
    // composite under ruler-on MUST land at the ruler-shifted SIT slot
    // (vdp.fb.toprow.sit + colsline + row*colrow), never one row high.
    // Fully deterministic - no keyboard timing, no comparison subtleties:
    // write witness bytes straight into the frame buffer, flag the row,
    // wake the gate, then assert WHERE the composite put them. Against the
    // pre-fix image (entry wiped @parm3 before its reader, so the ruler
    // shift never applied) this case FAILS on the first content assert:
    // the witness bytes land at >00a0 instead of >00f0.
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskImage('STEVCFG',
                                        ['LINENUM = ON', 'RULER = ON'])}});
    machine.run(20);
    machine.alphaLock(true).type('PROBE LINE');
    machine.run(30);
    machine.combo('ctrl+v').run(30);   // normalize the view window
    machine.run(20);
    assert.notEqual(machine.peek16(symbolAddress('tv.ruler.visible')), 0,
        assertions.describe(machine, 'RULER = ON must be active for this case.'));
    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'precondition: no flags pending before the poke'));

    // Witness bytes into FB row 1 (raw 80-byte rows at fb.top.ptr + r*colsline)
    const fbPtr = machine.peek16(symbolAddress('fb.top.ptr'));
    const witness = 'WITNESS!';
    for (let i = 0; i < witness.length; i++) machine.poke8(fbPtr + 80 + i, witness.charCodeAt(i));

    const rulerBefore = Array.from({length: 80}, (_, c) => machine.peekVdp8(0x50 + c));

    // Flag row 1 (odd -> LOW half of word 0) and wake the pane gate.
    machine.poke16(symbolAddress('fb.rowdirty'), 0x00ff);
    machine.poke16(symbolAddress('fb.dirty'), 0xffff);
    machine.run(15);

    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'the composite pass must consume the poked flag'));

    // Correct placement: row 1's ruler-shifted slot is >00f0 (>00a0 base +
    // 1*colrow). Full composite layout: 5-digit number ('    2' - topline 0
    // + row 1 + 1), separator blank, text from column linenum.width.
    const slotText = (addr) => Array.from({length: 80}, (_, c) => {
        const b = machine.peekVdp8(addr + c);
        return (b >= 32 && b < 127) ? String.fromCharCode(b) : '.';
    }).join('');
    const row1Slot = slotText(0xf0);
    const row0Slot = slotText(0xa0);
    assert.ok(row1Slot.startsWith('    2 ' + witness),
        assertions.describe(machine,
            `row-1 composite must render at its ruler-shifted slot >00f0 as '    2 ${witness}...', got "${row1Slot.slice(0, 20)}"`));
    assert.ok(!row0Slot.includes(witness),
        assertions.describe(machine, 'row 0 slot must stay untouched by a row-1 composite'));

    // The ruler row itself must survive untouched (a one-high landing of
    // ANY flagged row would corrupt it unless the pane ruler redraw masks
    // it within the same frame - assert the bytes directly anyway).
    const rulerAfter = Array.from({length: 80}, (_, c) => machine.peekVdp8(0x50 + c));
    assert.deepEqual(rulerAfter, rulerBefore,
        assertions.describe(machine, 'the ruler row must be byte-identical after the composite'));

    // PHASE 2 (review round WARNING 2): the BOTTOM visible row must be
    // serviced too. The gut loop originally inherited the raw loop's
    // pre-decrement countdown, which processes only scrrows-1 rows - the
    // bottom row's flag would strand forever while verdict >ffff suppresses
    // full dumps. After the conversion to fb.linenum.dump's
    // test-then-post-decrement form this phase pins the corrected coverage
    // (it FAILS against the pre-conversion loop: the witness never lands).
    const scrrows = machine.peek16(symbolAddress('fb.scrrows'));
    const bottom = scrrows - 1;
    assert.ok(bottom >= 1, assertions.describe(machine, 'sanity: viewport must have rows'));
    const fbPtr2 = machine.peek16(symbolAddress('fb.top.ptr'));
    for (let i = 0; i < witness.length; i++)
        machine.poke8(fbPtr2 + bottom * 80 + i, witness.charCodeAt(i));
    const rd2 = symbolAddress('fb.rowdirty');
    machine.poke16(rd2 + (bottom >> 1) * 2, bottom % 2 ? 0x00ff : 0xff00); // parity-correct half
    machine.poke16(symbolAddress('fb.dirty'), 0xffff);
    machine.run(15);
    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'the composite pass must consume the bottom-row flag'));
    const bottomSlot = 0xa0 + bottom * 80;   // ruler-shifted editor base (>00a0)
    const bt = slotText(bottomSlot);
    assert.ok(bt.includes(witness),
        assertions.describe(machine,
            `bottom row ${bottom} composite must land at its ruler-shifted slot >${bottomSlot.toString(16)}, got "${bt.slice(0, 24)}"`));
});

test('structural events with gutter ON still repaint (full-dump fallback intact)', () => {
    // File-backed content, same recipe as linenum.test.cjs 'the numbers
    // follow the view window to the end of the file' (records padded to
    // 41 chars for the js99er DSR end-of-file quirks): a buffer taller
    // than the viewport, gutter on, then the structural scrolls. Before
    // the scan fix, phantom-flag partial verdicts swallowed these full
    // relayouts and stranded the stale view on screen.
    const nLines = config.modeInfo(mode).rows + 6;
    const lines = Array.from({length: nLines}, (_, i) => `LINE ${i + 1}`.padEnd(41, '.'));
    const machine = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({BIG: lines})}});
    machine.run(4);
    machine.openFile('DSK1.BIG');
    machine.run(20);
    // Gutter on through the real ^N action.
    machine.combo('ctrl+n').run(40);
    assert.notEqual(machine.peek16(symbolAddress('tv.linenum.visible')), 0,
        assertions.describe(machine, '^N must have raised tv.linenum.visible.'));

    // Scroll to the bottom: structural, must take the full dump path and
    // re-lay-out every row with its absolute number (fb.topline based).
    machine.combo('ctrl+b').run(20);
    machine.run(10);
    assertions.screenContains(machine, new RegExp(`^ {0,4}${nLines} LINE ${nLines}`, 'm'),
        {message: 'the last file line must carry its number after scrolling to the bottom'});

    // And back to the top (ctrl+v = edk.act.top, the file-top binding -
    // plain 'home' is only start-of-line): same contract the other way.
    machine.combo('ctrl+v').run(30);
    machine.run(20);
    assertions.screenContains(machine, /^ {4}1 LINE 1\.\.+/m,
        {message: 'the first file line must carry its number after scrolling to the top'});
    assert.deepEqual(flagWords(machine), [],
        assertions.describe(machine, 'no flags may linger after structural repaints'));
});

test('STRESS PROBE (report-only): landed keys with the gutter ON', () => {
    // Mirrors tests/cases/kbd-timing.test.cjs typeTraced. NOT a pin: the
    // drop patterns belong to the keyboard-engine lane; this only measures
    // and logs so the orchestrator can quote the numbers in the PR body.
    const STR = 'THEQUICKBROWNFOXJUMPS';

    const probe = (hold, gap) => {
        const machine = bootStevie({mode});
        machine.run(60);
        machine.keyboard().alphaLock = true;
        gutterOn(machine);
        const cols = machine.keyboard().columns;
        for (const ch of STR) {
            const cells = bounce.cellsFor(machine, ch);
            for (const [c, r] of cells) cols[c][r] = true;
            for (let i = 0; i < hold; i++) machine.run(1);
            for (const [c, r] of cells) cols[c][r] = false;
            for (let i = 0; i < gap; i++) machine.run(1);
        }
        const landed = (machine.screen()[1] || '').trimEnd();
        // Strip the 6-column gutter prefix ("NNNNN ") so the count
        // reflects typed characters, comparable with the kbd-timing pins.
        const text = landed.length > 6 ? landed.slice(6) : landed;
        console.log(`STRESS PROBE mode=${mode} gutter=ON hold=${hold} gap=${gap} ` +
                    `landed(${text.length}/21 chars; row ${JSON.stringify(landed)})`);
        assert.equal(typeof landed, 'string');
        // Explicit restore (suite hygiene). Settle first: at fast cadences
        // (gap <= release-retirement lag, measured 4f worst @6080 on dev
        // eea4f93e) the last typed key's release event can still stand when
        // the chord fires, and a press <=1 frame after an unretired release
        // is swallowed whole by the ROM KSCAN single-saved-transition path
        // (WIP-keyboard-timing §3 root cause 1; wedge geometry measured
        // 2026-12-30, worker 01a2c811). run(6) clears the worst observed
        // lag with margin. Belt-and-braces: retry while the toggle stands;
        // a PERSISTENT wedge still fails the assert below loudly - the loop
        // can never turn a dead keyboard into a silent pass.
        machine.run(6);
        machine.combo('ctrl+n').run(40);
        for (let attempt = 0;
             attempt < 2 && machine.peek16(symbolAddress('tv.linenum.visible')) !== 0;
             attempt++) {
            machine.combo('ctrl+n').run(40);
        }
        assert.equal(machine.peek16(symbolAddress('tv.linenum.visible')), 0,
            assertions.describe(machine, 'the gutter toggle must restore to OFF'));
    };

    probe(1, 4);
    probe(3, 1);
});