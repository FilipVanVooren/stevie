'use strict';
// Load-into-Buffer dialog: cursor-key slot navigation + default selection
// (feat-loadbuf-nav lane, extended by feat-loadbuf-default-select lane).
//
// Owner directive (nav lane): "using cursor keys to move up down and enter
// to pick slot or use the jump shortcut 1-9 and 0." The panel invited
// selection it did not have; this family mirrors the File Buffers (^K) list
// mechanism:
//   - FCTN E / FCTN X (the house cursor-up/down chords, the same scan-code
//     class dialog.bufs binds) move a visible highlight through the slot
//     rows, wrapping at both ends exactly like dialog.bufs.move;
//   - ENTER picks the HIGHLIGHTED slot through the existing target
//     machinery (@loadbuf.pending.slot -> occupancy gate): a free slot
//     loads straight in, an occupied slot raises the D2 confirm and the
//     confirmed ENTER takes the #179 same-slot replace path;
//   - typed digits keep their #179 semantics untouched and WIN over the
//     highlight when both are present (visible command-line text explains
//     the ENTER outcome);
//   - owner default-select ruling (this lane): a FRESH raise pre-highlights
//     the FIRST FREE slot scanning 1->10; when every slot is occupied it
//     highlights #1. The old ">ffff sentinel opens unselected + bare-ENTER
//     auto-#1" divergence is RETIRED - ENTER always follows the highlight.
//     The sentinel/past-limit guards survive ONLY as disclosed-unreachable
//     corruption defence (see the audit comments in dialog.loadbuf.panel.asm
//     and edk.act.cmdb.load.buf.asm).
// Observables: the resident selection word @cmdb.dialog.var (the same
// field dialog.bufs/dialog.hist/dialog.fav carry their selected row in),
// the TAT colour rows above the pane (the highlight is attribute-only,
// loadbuf-replace's colorRows idiom), the top status line, white-box FCB
// slot states, and the rendered hint/legend rows. Geometry map per
// slotpanel.test.cjs (rows unchanged - golden law, #173).

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {screenRows, colorRows} = require('../harness/screen.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

const GEOM = {
    '2480': {rows: 24, paneTop: 16, hint2: 20, hint: 21, keys: 23},
    '3080': {rows: 30, paneTop: 22, hint2: 26, hint: 27, keys: 29},
    '6080': {rows: 60, paneTop: 47, hint2: 55, hint: 57, keys: 59},
}[mode];
assert.ok(GEOM, `unknown STEVIE_TEST_MODE ${mode}`);

const NO_SELECTION = 0xffff;

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
const SWEEP_FILES = {};
// Ten files on disk: the full-table test opens ALL of them (the boot
// [New file] slot is reused by the FIRST open - documented prepare
// behaviour - so ten opens are needed to occupy ten slots).
for (let i = 1; i <= 10; i++) SWEEP_FILES[`F${String(i).padStart(2, '0')}`] = [`FILE ${i} CONTENT`];

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

function word(machine, symbol) {
    const address = symbolAddress(symbol);
    assert.notEqual(address, null, `${symbol} is not in build/list.`);
    return machine.peek16(address);
}
function slotNum(machine) {
    return word(machine, 'edb.slot.num');
}
function filesCap(machine) {
    return word(machine, 'edb.table.limit');
}
/** The selection word - the picker family's shared selected-row field. */
function selVar(machine) {
    return word(machine, 'cmdb.dialog.var');
}

/** White-box FCB record reader (SAMS page >1f; loadbuf idiom). */
function fcbSlot(machine, index) {
    const ram = machine.memory().sams.ram;
    const b = 0x1f000 + 8 + index * 256;
    const u16 = (off) => (ram[b + off] << 8) | ram[b + off + 1];
    let name = '';
    const len = ram[b + 38];
    if (len > 0 && len < 80) {
        for (let k = 0; k < len; k++) name += String.fromCharCode(ram[b + 39 + k]);
    }
    return {inUse: u16(248) === 0xffff, name: name.trim()};
}
function fcbName(machine, index) {
    const s = fcbSlot(machine, index);
    return s.inUse ? s.name : '(free)';
}
function slotsInUse(machine) {
    let n = 0;
    for (let i = 0; i < 10; i++) if (fcbSlot(machine, i).inUse) n++;
    return n;
}

/**
 * The default-select contract computed independently of the ROM: the first
 * free slot index scanning 1->cap, or 0 when every slot is occupied. The
 * white-box in-use word is the SAME edb.fcb.state the slotsDirty stub
 * reports through (>ffff = in use), so this is the oracle dialog.loadbuf.
 * defaultsel must agree with.
 */
function firstFreeRow(machine) {
    const cap = filesCap(machine);
    for (let i = 0; i < cap; i++) if (!fcbSlot(machine, i).inUse) return i;
    return 0;
}

function noCrash(machine, label) {
    assert.ok(!/crash/i.test(machine.text()),
                `${label} crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
}
function promptUp(machine) {
    return /Load into buffer/.test(machine.text());
}
function confirmUp(machine) {
    return /Buffer in use/.test(machine.text());
}

/** All screen rows above the command pane - the slot panel's home. */
function panelRows(machine) {
    return screenRows(machine, {trim: false}).slice(0, GEOM.paneTop);
}
function listOrigin(rows) {
    const o = rows.findIndex((r) => /^ {2}#\d+\s/.test(r));
    assert.ok(o >= 0, `no panel row found above the pane:\n${rows.join('\n')}`);
    return o;
}

/** Type a filename into the Open dialog and submit with ENTER (straight-load). */
function openAuto(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    machine.run(60);
    return machine;
}

/** Poll until the top status line starts with the loaded file's name. */
function waitLoaded(machine, name, {timeout = 6000} = {}) {
    const wanted = String(name).toUpperCase();
    const deadline = Date.now() + timeout;
    for (;;) {
        if (topLineContent(machine).toUpperCase().startsWith(wanted)) return machine;
        assert.ok(Date.now() < deadline,
                  `loading ${name} timed out;\nscreen:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
        machine.run(10);
    }
}

/** Type a filename, then raise the picker EXPLICITLY with the FCTN/B chord. */
function raisePicker(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.combo('fctn+b').run(60);
    return machine;
}
function waitPrompt(machine) {
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine), 'the explicit chord must raise the prompt');
}

// ---------------------------------------------------------------------------
// Highlight observables: the bar is TAT-only (attribute memory), so the
// census reads the colour rows exactly like loadbuf-replace's residue
// metric. A "barred" row carries one uniform attribute byte across the
// filled span (cols 1..79, the dialog.bufs.paint extent) that differs
// from the attribute byte of every unbarred panel row.
// ---------------------------------------------------------------------------

/** The modal attribute byte of panel row r over cols 1..79. */
function rowAttribute(machine, r) {
    const bytes = colorRows(machine)[r];
    assert.ok(bytes, `colour row ${r} missing`);
    const counts = {};
    for (let c = 1; c < 80; c++) counts[bytes[c]] = (counts[bytes[c]] || 0) + 1;
    let modal = -1, best = -1;
    for (const [k, n] of Object.entries(counts)) if (n > best) { modal = +k; best = n; }
    // Uniformity: the bar (and the strip-cleared background) cover the
    // whole span with one byte; a split row means a half-painted state.
    assert.equal(best, 79,
                 `row ${r} is not uniformly attributed (modal >${modal.toString(16)} covers ${best}/79)`);
    return modal;
}

/** Assert row r carries the highlight bar and row r2 (a neighbour) does not. */
function assertBarOn(machine, origin, r, plain, label) {
    const bar = rowAttribute(machine, origin + r);
    const bg = rowAttribute(machine, origin + plain);
    assert.notEqual(bar, bg,
                     `${label}: row ${origin + r} attribution >${bar.toString(16)} equals the ` +
                     `background >${bg.toString(16)} - no visible highlight`);
}

// ----------------------------------------------------------------------------

test('a fresh raise pre-highlights the FIRST FREE slot (owner default-select ruling)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);

    const cap = filesCap(machine);
    assert.ok(cap >= 2 && cap <= 10, `FILES cap out of range: ${cap}`);
    const origin = listOrigin(panelRows(machine));

    // Boot truth: slot #1 holds the [New file] buffer, rows 2..cap are free
    // -> the default highlight MUST sit on row index 1, painted, not sentinel.
    assert.equal(fcbSlot(machine, 0).inUse, true, 'setup: the boot [New file] occupies slot #1');
    const expected = firstFreeRow(machine);
    assert.equal(expected, 1, 'oracle: first free is row #2 at boot');
    assert.equal(selVar(machine), expected,
                 `a fresh prompt must pre-highlight the first free slot (was sentinel ${NO_SELECTION})`);
    assertBarOn(machine, origin, expected, expected + 1, 'default highlight');
    noCrash(machine, 'default-selection raise');
});

test('every slot occupied: a fresh raise highlights #1 and ENTER routes to the D2 confirm', () => {
    const machine = boot(SWEEP_FILES);
    // User-producible full table: ten sequential opens. The first open reuses
    // the boot [New file] slot (prepare step 3), each subsequent open claims
    // the next free row -> all ten slots occupied.
    for (let i = 1; i <= 10; i++) {
        openAuto(machine, `DSK1.F${String(i).padStart(2, '0')}`);
        waitLoaded(machine, `DSK1.F${String(i).padStart(2, '0')}`);
    }
    assert.equal(slotsInUse(machine), 10, 'setup: all ten slots occupied');

    raisePicker(machine, 'DSK1.F01');
    waitPrompt(machine);
    const origin = listOrigin(panelRows(machine));

    // No free slot -> the owner ruling falls back to row #1 (index 0).
    assert.equal(selVar(machine), 0,
                 'with every slot occupied the fresh raise must highlight #1 (not sentinel)');
    assertBarOn(machine, origin, 0, 1, 'full-table default highlight');

    // ENTER follows the highlight through the occupancy gate: #1 is occupied
    // (F01) -> the D2 confirm appears instead of a silent load.
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'the highlighted occupied row must raise the D2 confirm');

    // Leave the state clean: F9 cancels the whole prompt.
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine) && !confirmUp(machine), 'F9 must dismiss prompt + confirm');
    noCrash(machine, 'full-table default + confirm route');
});

test('a bare arrow chord ONLY moves the highlight - it never commits (outcome-coverage pin)', () => {
    // Owner field-report class: "arrow-up highlights the last slot AND the
    // picker opens without ENTER." The harness never reproduced it (scratch
    // probes, four injection variants x three modes + race bracket), so this
    // pin locks the healthy contract instead of a fix: after ONE bare chord
    // the prompt must still be up, the dialog ID untouched, no load started,
    // no confirm raised, and only the selection word moved.
    for (const chord of ['up', 'down']) {
        const machine = boot({ALPHA, BETA, GAMMA});
        raisePicker(machine, 'DSK1.BETA');
        waitPrompt(machine);
        const cap = filesCap(machine);
        const dialogBefore = word(machine, 'cmdb.dialog');
        assert.equal(dialogBefore, 61, 'id.dialog.loadbuf owns the scope');
        const topBefore = topLineContent(machine);

        machine.press(chord).run(30);

        assert.ok(promptUp(machine), `the prompt must SURVIVE a bare ${chord} chord`);
        assert.equal(word(machine, 'cmdb.dialog'), 61, `dialog scope must not change after a bare ${chord}`);
        assert.equal(word(machine, 'loadbuf.pending.slot'), 0, `no target may be staged by a bare ${chord}`);
        assert.equal(word(machine, 'loadbuf.confirm'), 0, `no confirm may arm on a bare ${chord}`);
        assert.equal(word(machine, 'loadbuf.inflight'), 0, `no load may start on a bare ${chord}`);
        assert.ok(!/BETA LINE/.test(machine.text()), `a bare ${chord} chord must not load the file`);
        assert.equal(topLineContent(machine), topBefore, 'the status line must not move');
        const sel = selVar(machine);
        assert.ok(sel >= 0 && sel < cap, `selection must stay in range after a bare ${chord}: ${sel}`);
        assert.notEqual(sel, NO_SELECTION, `the highlight must persist (and move) across a bare ${chord}`);
        noCrash(machine, `bare-${chord}-no-commit`);
    }
});

test('DOWN/UP move the highlight cell-by-cell through the whole list, wrapping both ends', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);

    const cap = filesCap(machine);
    assert.ok(cap >= 2 && cap <= 10, `FILES cap out of range: ${cap}`);
    const origin = listOrigin(panelRows(machine));

    // The fresh prompt opens ON the default highlight (first free = row #2 at
    // boot; the sentinel era is retired).
    let sel = firstFreeRow(machine);
    assert.equal(selVar(machine), sel, 'the walk starts from the default highlight');

    // Cell-by-cell descent with the bar tracking the selection word.
    while (sel < cap - 1) {
        machine.press('down').run(8);
        sel++;
        assert.equal(selVar(machine), sel, `DOWN must select row #${sel + 1}`);
        assertBarOn(machine, origin, sel, sel - 1, `row #${sel + 1}`);
    }
    // Wrap at the bottom: one more DOWN continues at the first slot
    // (the dialog.bufs.move wrap).
    machine.press('down').run(8);
    sel = 0;
    assert.equal(selVar(machine), sel, 'DOWN past the last row must wrap to row #1');
    assertBarOn(machine, origin, sel, cap - 1, 'bottom wrap');

    // Wrap at the top: UP from row #1 continues at the LAST row.
    machine.press('up').run(8);
    sel = cap - 1;
    assert.equal(selVar(machine), sel, 'UP above the first row must wrap to the last row');
    assertBarOn(machine, origin, sel, sel - 1, 'top wrap');

    // And plain ascent steps back one row at a time.
    machine.press('up').run(8);
    sel--;
    assert.equal(selVar(machine), sel, 'UP must step one row up');
    assertBarOn(machine, origin, sel, sel - 1, 'ascent');
    noCrash(machine, 'cursor-key highlight sweep');
});

test('ENTER on a highlighted FREE slot loads INTO it (no confirm)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);
    const cap = filesCap(machine);

    // Walk down to the LAST row - free at boot and NOT the default highlight,
    // so the landing proves ENTER follows the highlight rather than the
    // prepare-time first-free choice.
    for (let i = firstFreeRow(machine) + 1; i < cap; i++) machine.press('down').run(8);
    assert.equal(selVar(machine), cap - 1, 'setup: the highlight sits on the last slot');
    machine.press('enter').run(30);
    assert.ok(!confirmUp(machine), 'a free highlighted slot must pass the occupancy gate straight through');

    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.equal(slotNum(machine), cap,
                 `the highlighted free slot #${cap} must receive the file (not the first-free slot)`);
    assert.match(fcbName(machine, cap - 1), /BETA/, 'FCB slot must hold the incoming file');
    assert.equal(slotsInUse(machine), 2, 'the boot [New file] plus the loaded buffer coexist');
    noCrash(machine, 'ENTER-on-free-highlight');
});

test('ENTER on an OCCUPIED highlighted slot routes to the confirm-replace path and the repaint PRESERVES the selection', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');           // #1 = ALPHA (occupied, clean)
    waitLoaded(machine, 'DSK1.ALPHA');
    openAuto(machine, 'DSK1.GAMMA');           // #2 = coexisting neighbor
    waitLoaded(machine, 'DSK1.GAMMA');
    assert.equal(slotsInUse(machine), 2, 'setup: ALPHA #1 + GAMMA #2');

    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);
    const origin = listOrigin(panelRows(machine));
    // Default highlight = first free = row #3 (indices: #1 ALPHA, #2 GAMMA).
    // Two UPs land on #1 = ALPHA (occupied) - the D2 confirm target.
    machine.press('up').run(8);
    machine.press('up').run(8);
    assert.equal(selVar(machine), 0, 'setup: the bar sits on row #1 (ALPHA, occupied)');
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine),
              'an occupied highlighted slot must raise the D2 confirm - the digit gate of #179');

    // The confirm repaint (fields -> panel snapshot -> mark) must PRESERVE
    // the selection: same word, same bar - a repaint that clobbers it would
    // silently redirect the confirmed ENTER.
    assert.equal(selVar(machine), 0, 'the confirm repaint must not clobber the selection');
    assertBarOn(machine, origin, 0, 1, 'selection survives the repaint');

    // The confirm ENTER: the #179 same-slot replace consumes the target.
    machine.press('enter').run(60);
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    machine.run(120);
    assert.equal(slotNum(machine), 1, 'the confirmed replace must land in the highlighted slot #1');
    assert.match(fcbName(machine, 0), /BETA/, 'FCB slot 0 must hold the incoming file');
    assert.ok(!/ALPHA LINE/.test(machine.text()), 'the outgoing content must be gone');
    assert.equal(slotsInUse(machine), 2, 'replace semantics: ALPHA released, BETA claimed its slot');
    machine.combo('ctrl+2').run(60);
    assert.match(topLineContent(machine), /GAMMA/, 'the coexisting neighbor must survive');
    noCrash(machine, 'ENTER-on-occupied-highlight replace + repaint preservation');
});

test('typed digits keep #179 semantics and win over the highlight; bare ENTER follows the default highlight', () => {
    const machine = boot(SWEEP_FILES);
    // (a) Digit beats highlight: move the bar, THEN type a digit - the
    // visible command-line text is the ENTER contract, so the digit wins.
    raisePicker(machine, 'DSK1.F05');
    waitPrompt(machine);
    machine.press('down').run(8);
    machine.press('down').run(8);
    assert.equal(selVar(machine), firstFreeRow(machine) + 2, 'setup: the bar stepped two rows down');
    machine.type('5').run(5);
    machine.press('enter').run(30);
    assert.ok(!confirmUp(machine), 'slot #5 must be free at boot');
    waitLoaded(machine, 'DSK1.F05');
    assert.equal(slotNum(machine), 5,
                 'a typed digit must still target its slot after arrow use (#179 regression lock)');
    assert.equal(fcbName(machine, 1), '(free)', 'the highlighted-but-overtaken default row #2 must stay free');

    // (b) Bare ENTER follows the DEFAULT highlight: with #1 occupied by ALPHA
    // the fresh prompt pre-selects the first free row (#2), and the bare
    // ENTER loads there. (The retired auto-#1 route coincidentally chose the
    // same slot in this state; the selection-word assertion above is what
    // pins the new contract.)
    const machine2 = boot({ALPHA, BETA});
    openAuto(machine2, 'DSK1.ALPHA');
    waitLoaded(machine2, 'DSK1.ALPHA');
    raisePicker(machine2, 'DSK1.BETA');
    waitPrompt(machine2);
    assert.equal(selVar(machine2), 1, 'the fresh prompt must open on the first free row (#2)');
    machine2.press('enter').run(60);
    assert.ok(!confirmUp(machine2), 'the highlighted free row must pass the occupancy gate');
    waitLoaded(machine2, 'DSK1.BETA');
    assert.match(topLineContent(machine2), /BETA/, 'bare ENTER must load (follow-the-highlight ship behaviour)');
    assert.equal(slotNum(machine2), 2, 'the bare ENTER must land in the DEFAULT-highlighted slot #2');
    noCrash(machine, 'digit precedence + bare-ENTER default highlight');
});

test('F9 after navigation cancels cleanly and the next raise re-highlights the default row', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    waitLoaded(machine, 'DSK1.ALPHA');
    const heldSlot = slotNum(machine);

    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);
    machine.press('down').run(8);
    machine.press('down').run(8);
    machine.press('up').run(8);
    assert.notEqual(selVar(machine), NO_SELECTION, 'setup: a highlight exists');

    machine.press('f9').run(30);
    assert.ok(!promptUp(machine), 'F9 must dismiss the prompt (unchanged)');
    assert.match(topLineContent(machine), /ALPHA/, 'the cancel must leave the editor untouched');
    assert.equal(slotNum(machine), heldSlot, 'the cancel must not move the active slot');
    assert.ok(!/#\d{1,2}\s+\(free\)/.test(machine.text()), 'no panel residue after cancel');

    // Re-raise: init-on-entry RECOMPUTES the default highlight (the table is
    // unchanged since the cancel: ALPHA holds #1 -> first free = row #2),
    // and the repaint leaves exactly one barred row.
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);
    assert.equal(selVar(machine), firstFreeRow(machine), 'a re-raised prompt must open on the default row');
    const origin = listOrigin(panelRows(machine));
    const attrs = new Set();
    for (let i = 0; i < filesCap(machine); i++) attrs.add(rowAttribute(machine, origin + i));
    assert.equal(attrs.size, 2,
                 `exactly two attributes expected (bar + background) when the default row is highlighted: ${[...attrs].map((a) => '>' + a.toString(16)).join(',')}`);
    assertBarOn(machine, origin, firstFreeRow(machine), firstFreeRow(machine) + 1, 're-raise default highlight');
    noCrash(machine, 'F9 cancel + re-raise default hygiene');
});

// ----------------------------------------------------------------------------
// C2(b) pin (default-select lane follow-on): the D2 'Buffer in use' confirm
// must NAME THE INCOMING FILE - the file that will actually load into the
// in-use buffer (owner addition) - while preserving the legacy literal
// 'Buffer in use' verbatim (cross-suite confirmUp() detector contract used
// by ten-plus suites, including read-only ones) and the 'ENTER replace
// F9 cancel' affordance wording. Composed format (locked here):
//   <INCOMING> -> #N Buffer in use - ENTER replace F9 cancel
// where <INCOMING> is the full staged path, clamped to 28 chars as
// first-26 + '..' (honest visible-marker truncation, never overflow) when
// longer. Carrier verified empirically pre-implementation: the staged
// [len][path] lives at loadbuf.pending.desc -> heap.top and survives to
// the confirm (scratch probe-c2-carrier.cjs measurement).
// ----------------------------------------------------------------------------

/** The hint-row content between the pane's edge markers, trimmed. */
function hintContent(machine) {
    const row = screenRows(machine, {trim: false})[GEOM.hint] || '';
    // Observed shape: leading '·' marker cell, content, pad spaces,
    // trailing '·' marker. The markers are pane chrome; composed content
    // never carries a '·', so stripping them is exact.
    return row.split('\u00b7').join('').trim();
}

test('C2(b): the D2 confirm names the incoming file and keeps the affordances', () => {
    // Short name: full staged path shown verbatim.
    const m1 = boot({ALPHA, BETA});
    openAuto(m1, 'DSK1.ALPHA');                 // #1 = ALPHA (occupied target)
    waitLoaded(m1, 'DSK1.ALPHA');
    raisePicker(m1, 'DSK1.BETA');
    waitPrompt(m1);
    m1.press('up').run(8);                      // default row #2 -> wrap to... 
    // NOTE: from the default highlight (row index 1) one UP steps to row 0
    // (#1 = ALPHA, occupied) - no wrap involved.
    assert.equal(selVar(m1), 0, 'setup: the bar sits on the occupied row #1');
    m1.press('enter').run(30);
    assert.ok(confirmUp(m1), 'an occupied highlighted slot must raise the D2 confirm');
    assert.equal(hintContent(m1),
                 'DSK1.BETA -> #1 Buffer in use - ENTER replace F9 cancel',
                 'the confirm hint must compose the incoming name into the legacy string');

    // Long name: honest clamping with the visible '..' marker, budget kept.
    const LONG = 'DSK1.THISNAMEISEXTRAORDINARILYLONG.BETA';   // 39 chars
    const m2 = boot({ALPHA});
    openAuto(m2, 'DSK1.ALPHA');
    waitLoaded(m2, 'DSK1.ALPHA');
    // The staged name need not exist on disk for the confirm step (typing
    // is the user action; the gate runs on the slot, not the media) - and
    // a typed-overlong name IS user-producible on the command line.
    raisePicker(m2, LONG);
    waitPrompt(m2);
    m2.press('up').run(8);
    m2.press('enter').run(30);
    assert.ok(confirmUp(m2), 'the confirm must raise for the long-name staging too');
    const content = hintContent(m2);
    assert.equal(content,
                 'DSK1.THISNAMEISEXTRAORDINA.. -> #1 Buffer in use - ENTER replace F9 cancel',
                 'overlong names clamp to first-26 + ".." (28-char field)');
    assert.ok(content.length <= 76,
                `the composed hint must respect the 76-char info-line budget: ${content.length}`);
    // The legacy detector contract holds on BOTH variants.
    assert.ok(/Buffer in use/.test(content), 'the cross-suite literal must survive verbatim');
    noCrash(m1, 'C2(b) confirm composition (short)');
    noCrash(m2, 'C2(b) confirm composition (truncated)');
});

test('the hint and legend rows describe the combined interaction honestly', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);

    const all = screenRows(machine, {trim: false});
    const hint = all[GEOM.hint] || '';
    const keys = all[GEOM.keys] || '';
    // Structure, not full verbatim: the interaction legs must all be
    // advertised - cursor selection, the ENTER pick, the default-selection
    // disclosure ('free auto else #1' - the stale nav-era '(#1 auto if
    // none)' clause described the retired sentinel behavior and was
    // corrected in data.dialogs.asm), the digit shortcuts, and F9.
    assert.match(hint, /FE\/X/, `hint must name the cursor chords: ${JSON.stringify(hint)}`);
    assert.match(hint, /ENTER/, `hint must name ENTER: ${JSON.stringify(hint)}`);
    assert.match(hint, /auto/i, `hint must disclose the default-selection behavior: ${JSON.stringify(hint)}`);
    assert.match(hint, /1-9,0/, `hint must keep the digit promise: ${JSON.stringify(hint)}`);
    assert.match(hint, /F9/, `hint must name F9: ${JSON.stringify(hint)}`);
    assert.match(keys, /FE\/X/, `legend must name the cursor chords: ${JSON.stringify(keys)}`);
    assert.match(keys, /F9/, `legend must name F9: ${JSON.stringify(keys)}`);
    noCrash(machine, 'hint honesty');
});