'use strict';
// Load-into-Buffer dialog: cursor-key slot navigation (feat-loadbuf-nav lane).
//
// Owner directive: "using cursor keys to move up down and enter to pick
// slot or use the jump shortcut 1-9 and 0." The panel invited selection it
// did not have (tonight's picker/loadbuf diagnostics: arrow keys silently
// dropped); this lane mirrors the File Buffers (^K) list mechanism:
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
//   - a fresh prompt opens WITHOUT a highlight (sentinel >ffff in
//     @cmdb.dialog.var): bare ENTER keeps the shipped auto-#1 behaviour.
//     Disclosure: the File Buffers dialog opens with its first row always
//     selected; the loadbuf prompt cannot mirror that initialization
//     because bare-ENTER-auto-#1 (#179, spec §6 canonicalisation) would
//     then contradict the visible selection. The highlight appears on the
//     first arrow press instead.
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
for (let i = 1; i <= 9; i++) SWEEP_FILES[`F${String(i).padStart(2, '0')}`] = [`FILE ${i} CONTENT`];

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
/** The nav lane's selection word - the picker family's shared field. */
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

test('DOWN/UP move the highlight cell-by-cell through the whole list, wrapping both ends', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);

    const cap = filesCap(machine);
    assert.ok(cap >= 2 && cap <= 10, `FILES cap out of range: ${cap}`);
    const origin = listOrigin(panelRows(machine));

    // A fresh prompt opens WITHOUT a highlight: the sentinel is the
    // contract that keeps bare ENTER on the shipped auto-#1 behaviour.
    assert.equal(selVar(machine), NO_SELECTION,
                 'a fresh prompt must open unselected (bare ENTER keeps auto-#1)');

    // DOWN from unselected lands on the FIRST row (#1) - like walking in
    // from above the list top.
    machine.press('down').run(8);
    assert.equal(selVar(machine), 0, 'first DOWN selects row #1');
    assertBarOn(machine, origin, 0, 1, 'first DOWN');

    // Cell-by-cell descent with the bar tracking the selection word.
    for (let i = 1; i < cap; i++) {
        machine.press('down').run(8);
        assert.equal(selVar(machine), i, `DOWN #${i + 1} must select row #${i + 1}`);
        assertBarOn(machine, origin, i, i - 1, `row #${i + 1}`);
    }
    // Wrap at the bottom: one more DOWN continues at the first slot
    // (the dialog.bufs.move wrap).
    machine.press('down').run(8);
    assert.equal(selVar(machine), 0, 'DOWN past the last row must wrap to row #1');
    assertBarOn(machine, origin, 0, cap - 1, 'bottom wrap');

    // Wrap at the top: UP from row #1 continues at the LAST row.
    machine.press('up').run(8);
    assert.equal(selVar(machine), cap - 1, 'UP above the first row must wrap to the last row');
    assertBarOn(machine, origin, cap - 1, cap - 2, 'top wrap');

    // And plain ascent steps back one row at a time.
    machine.press('up').run(8);
    assert.equal(selVar(machine), cap - 2, 'UP must step one row up');
    assertBarOn(machine, origin, cap - 2, cap - 3, 'ascent');
    noCrash(machine, 'cursor-key highlight sweep');
});

test('ENTER on a highlighted FREE slot loads INTO it (no confirm)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);
    const cap = filesCap(machine);

    // UP from unselected wraps to the LAST row - free at boot.
    machine.press('up').run(8);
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

test('ENTER on an OCCUPIED highlighted slot routes to the confirm-replace path (#179 machinery)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');           // #1 = target (occupied, clean)
    waitLoaded(machine, 'DSK1.ALPHA');
    openAuto(machine, 'DSK1.GAMMA');           // #2 = coexisting neighbor
    waitLoaded(machine, 'DSK1.GAMMA');
    assert.equal(slotsInUse(machine), 2, 'setup: ALPHA #1 + GAMMA #2');

    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);
    machine.press('down').run(8);              // highlight row #1 = ALPHA (occupied)
    assert.equal(selVar(machine), 0);
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine),
              'an occupied highlighted slot must raise the D2 confirm - the digit gate of #179');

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
    noCrash(machine, 'ENTER-on-occupied-highlight replace');
});

test('typed digits keep #179 semantics and win over the highlight; bare ENTER with none is auto-#1', () => {
    const machine = boot(SWEEP_FILES);
    // (a) Digit beats highlight: move the bar, THEN type a digit - the
    // visible command-line text is the ENTER contract, so the digit wins.
    raisePicker(machine, 'DSK1.F05');
    waitPrompt(machine);
    machine.press('down').run(8);
    machine.press('down').run(8);
    assert.equal(selVar(machine), 1, 'setup: the bar sits on row #2');
    machine.type('5').run(5);
    machine.press('enter').run(30);
    assert.ok(!confirmUp(machine), 'slot #5 must be free at boot');
    waitLoaded(machine, 'DSK1.F05');
    assert.equal(slotNum(machine), 5,
                 'a typed digit must still target its slot after arrow use (#179 regression lock)');
    assert.equal(fcbName(machine, 1), '(free)', 'the highlighted-but-overtaken row #2 must stay free');

    // (b) Bare ENTER with no highlight and no digits keeps auto-#1:
    // route through the dedupe/first-free canonicalisation as shipped.
    const machine2 = boot({ALPHA, BETA});
    openAuto(machine2, 'DSK1.ALPHA');
    waitLoaded(machine2, 'DSK1.ALPHA');
    raisePicker(machine2, 'DSK1.BETA');
    waitPrompt(machine2);
    assert.equal(selVar(machine2), NO_SELECTION, 'no arrow was pressed - still unselected');
    machine2.press('enter').run(60);
    assert.ok(!confirmUp(machine2), 'the auto route must not trip the occupied gate');
    waitLoaded(machine2, 'DSK1.BETA');
    assert.match(topLineContent(machine2), /BETA/, 'bare ENTER must still load (auto #1 ship behaviour)');
    noCrash(machine, 'digit precedence + bare-ENTER auto');
});

test('F9 after navigation cancels cleanly and the next raise opens unselected again', () => {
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

    // Re-raise: init-on-entry resets the selection sentinel AND the
    // repaint leaves no bar behind (the unselected contract survives).
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);
    assert.equal(selVar(machine), NO_SELECTION, 'a re-raised prompt must open unselected');
    const origin = listOrigin(panelRows(machine));
    const attrs = new Set();
    for (let i = 0; i < filesCap(machine); i++) attrs.add(rowAttribute(machine, origin + i));
    assert.equal(attrs.size, 1,
                 `every panel row must share one background attribute when unselected: ${[...attrs].map((a) => '>' + a.toString(16)).join(',')}`);
    noCrash(machine, 'F9 cancel + re-raise hygiene');
});

test('a bare arrow chord ONLY moves the highlight - it never commits (outcome-coverage pin)', () => {
    // Owner field-report class: "arrow-up highlights the last slot AND the
    // picker opens without ENTER." The harness never reproduced it (scratch
    // probes: four injection variants x three VDP modes + a timing-race
    // bracket), so this pin locks the healthy contract instead of a fix:
    // after ONE bare chord the prompt must still be up, the dialog ID
    // untouched, no load started, no confirm raised, and only the selection
    // word moved. Disclosed: green by construction on pristine dev - it is
    // a regression lock for the reported class, not a seen-red defect pin.
    for (const chord of ['up', 'down']) {
        const machine = boot({ALPHA, BETA, GAMMA});
        raisePicker(machine, 'DSK1.BETA');
        waitPrompt(machine);
        const cap = filesCap(machine);
        assert.equal(word(machine, 'cmdb.dialog'), 61, 'id.dialog.loadbuf owns the scope');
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
        noCrash(machine, `bare-${chord}-no-commit`);
    }
});

test('the hint and legend rows describe the combined interaction honestly', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    raisePicker(machine, 'DSK1.BETA');
    waitPrompt(machine);

    const all = screenRows(machine, {trim: false});
    const hint = all[GEOM.hint] || '';
    const keys = all[GEOM.keys] || '';
    // Structure, not full verbatim: the three interaction legs must all
    // be advertised - cursor selection, the ENTER pick (with the bare
    // auto fallback disclosed), the digit shortcuts, and F9.
    assert.match(hint, /FE\/X/, `hint must name the cursor chords: ${JSON.stringify(hint)}`);
    assert.match(hint, /ENTER/, `hint must name ENTER: ${JSON.stringify(hint)}`);
    assert.match(hint, /auto/i, `hint must disclose the bare-ENTER auto fallback: ${JSON.stringify(hint)}`);
    assert.match(hint, /1-9,0/, `hint must keep the digit promise: ${JSON.stringify(hint)}`);
    assert.match(hint, /F9/, `hint must name F9: ${JSON.stringify(hint)}`);
    assert.match(keys, /FE\/X/, `legend must name the cursor chords: ${JSON.stringify(keys)}`);
    assert.match(keys, /F9/, `legend must name F9: ${JSON.stringify(keys)}`);
    noCrash(machine, 'hint honesty');
});