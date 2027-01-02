'use strict';
// Slot panel enrichment of the "Load into buffer" prompt (slot-panel lane).
//
// Contract under test:
//   - Raising the picker (FCTN/B inside id.dialog.open) renders a live
//     SLOT PANEL above the command pane: one row per slot up to the
//     FILES cap (@edb.table.limit, config-driven - never hardcoded),
//     each row "#N" + filename (clamped) + ' *' when dirty + '(free)'
//     on an empty slot + '(here)' on the active slot. The stage-2b
//     prompt composition below the pane is byte-for-byte unchanged:
//     digit parsing via tv.uint16.pack, #10='0', bare ENTER=auto,
//     occupied-target D2 confirm gate, F9 cancel, invalid-char
//     error-stay.
//   - The panel is a raise-time snapshot: slots cannot mutate while
//     the dialog is modal, and the rows sit outside every cell
//     pane.cmdb.draw writes, so they persist through the confirm
//     repaint and are wiped by the close machinery's editor repaint.
//   - The Open dialog's second hint line advertises the FCTN B chord
//     ('Enter filename, or FCTN B choose buffer.' wording flagged for
//     owner sign-off - assert structure, not verbatim). The Append /
//     Insert dialogs keep the old catalog wording (the FCTN B chord
//     is bound only under id.dialog.open - the shared txt.hint.open2
//     alias was split for honesty).
// Observables: per-row screen scans above the pane (quit-polish
// screenRows idiom), the resident mirror edb.slot.num / edb.table.limit,
// and the absence of the CPU crash screen. Geometry map (all modes are
// 80 columns wide; they differ in rows and pane height):
//   2480: pane top 16, hint2 20, hint 21, keys 23
//   3080: pane top 22, hint2 26, hint 27, keys 29
//   6080: pane top 47, hint2 55, hint 57, keys 59

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {screenRows} = require('../harness/screen.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

// Per-geometry constants (equ.vdp.<mode>.asm): pane header row, hint row
// (pane.botrow - 2), hint2 row (botrow-3 except 6080's botrow-4), bottom.
const GEOM = {
    '2480': {rows: 24, paneTop: 16, hint2: 20, hint: 21},
    '3080': {rows: 30, paneTop: 22, hint2: 26, hint: 27},
    '6080': {rows: 60, paneTop: 47, hint2: 55, hint: 57},
}[mode];
assert.ok(GEOM, `unknown STEVIE_TEST_MODE ${mode}`);

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

/** Resident word peek (edb.slot.num >ada4 family). */
function residentWord(machine, symbol) {
    const address = symbolAddress(symbol);
    assert.notEqual(address, null, `${symbol} is not in build/list.`);
    return machine.peek16(address);
}

/** The FILES cap the panel must honour (config-driven row count). */
function filesCap(machine) {
    return residentWord(machine, 'edb.table.limit');
}

/** White-box: number of in-use FCB slots (loadbuf.test idiom). */
function slotsInUse(machine) {
    const ram = machine.memory().sams.ram;
    let n = 0;
    for (let i = 0; i < 10; i++) {
        const b = 0x1f000 + 8 + i * 256;
        if (((ram[b + 248] << 8) | ram[b + 249]) === 0xffff) n++;
    }
    return n;
}

/** The catalog navigation must not leave the CPU crash screen. */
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

/**
 * The panel's list-origin row inside the scanned region: the first
 * "  #N " row (the panel's fixed column-2 prefix). Derived from content,
 * never baked in - the golden contract (owner directive) is that this
 * equals the File Buffers switcher's list-origin row, checked live in the
 * cross-check case below.
 */
function listOrigin(rows) {
    const o = rows.findIndex((r) => /^ {2}#\d+\s/.test(r));
    assert.ok(o >= 0, `no panel row found above the pane:\n${rows.join('\n')}`);
    return o;
}

/**
 * Type a filename into the Open dialog and submit with ENTER (straight-load),
 * waiting until the editor view actually shows the loaded file.
 *
 * Contract: the blind fixed tail this replaced (run(60)) could end BEFORE
 * the load transaction finished drawing - measured content arrival is
 * 59-61f after the ENTER settle @6080 (~+1f per extra catalog file; 53f
 * @3080), and any UI chord fired entirely inside the last pending frame is
 * dropped whole by the dispatch path (dialog never opens; min-settle sweep
 * + chain probes 2026-12-31, wip-peerB-scratch/REPORT.md). Pure
 * screen-stability waiting is NOT sufficient either: the screen sits
 * pixel-static for ~20+ frames mid-load while the drive transfers
 * (probe-stability-timing), so stability fires far early. waitLoaded's
 * top-line filename switch lands AFTER content arrival (measured f=66 vs
 * f=61 @6080/3-files) and its 10-frame poll can only detect LATE - the
 * safe side of the receptivity boundary. A failed load now fails loudly
 * here instead of silently continuing on a stale screen.
 */
function openAuto(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    waitLoaded(machine, name);
    return machine;
}

/** Poll until the top status line starts with the loaded file's name. */
function waitLoaded(machine, name, {timeout = 6000} = {}) {
    const wanted = String(name).toUpperCase();
    const deadline = Date.now() + timeout;
    for (;;) {
        if (topLineContent(machine).toUpperCase().startsWith(wanted)) return machine;
        assert.ok(Date.now() < deadline,
                  `loading ${name} timed out; screen:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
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

// ----------------------------------------------------------------------------
// (1) Mixed-state panel accuracy + (2) per-geometry legibility
// ----------------------------------------------------------------------------

test('the raised panel renders one accurate row per slot (clean, dirty*, free, active)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});

    // #1 = ALPHA, then dirty it (active stays #1); #2 = BETA via digit 2
    // (active moves to #2, clean). Raise over GAMMA: the panel must show
    // #1 dirty+inactive, #2 active+clean, #3..#cap free.
    openAuto(machine, 'DSK1.ALPHA');
    machine.waitForText('ALPHA LINE ONE', {timeout: 1000});
    machine.alphaLock(true).type('MARKER').run(20);      // #1 dirty
    machine.alphaLock(false);
    assert.equal(residentWord(machine, 'edb.dirty'), 0xffff, 'setup: ALPHA must be dirty');

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine), 'the explicit chord must raise the prompt');
    machine.type('2').run(5);
    machine.press('enter').run(30);   // free slot -> straight proceed, no confirm
    // Both buffers now live (#1 ALPHA dirty, #2 BETA active-clean).
    // Re-raise over GAMMA for the panel inspection.
    waitLoaded(machine, 'DSK1.BETA');
    raisePicker(machine, 'DSK1.GAMMA');
    assert.ok(promptUp(machine), 'second raise must work (init-on-entry hygiene)');

    const cap = filesCap(machine);
    assert.ok(cap >= 2 && cap <= 10, `FILES cap out of range: ${cap}`);
    const rows = panelRows(machine);
    const o = listOrigin(rows);

    // Row count follows the cap, never a hardcoded ten.
    assert.match(rows[o + cap - 1], new RegExp(`^\\s*#${cap}\\s`),
                 `last panel row must be slot #${cap}: ${JSON.stringify(rows[o + cap - 1])}`);
    if (o + cap < GEOM.paneTop) {
        assert.doesNotMatch(rows[o + cap] || '', /#\d/,
                            'no panel row may render past the FILES cap');
    }

    // #1: ALPHA, dirty star, NOT active (slot #2 holds the focus now).
    assert.match(rows[o], /^\s*#1\s+\S*ALPHA/, `row #1 wrong: ${JSON.stringify(rows[o])}`);
    assert.ok(rows[o].includes('*'), `dirty slot must show '*': ${JSON.stringify(rows[o])}`);
    assert.ok(!rows[o].includes('(here)'), 'inactive slot must not carry the marker');

    // #2: BETA, clean (no star), active marker.
    assert.match(rows[o + 1], /^\s*#2\s+\S*BETA/, `row #2 wrong: ${JSON.stringify(rows[o + 1])}`);
    assert.ok(!rows[o + 1].includes('*'),
                `clean slot must not show '*': ${JSON.stringify(rows[o + 1])}`);
    assert.ok(rows[o + 1].includes('(here)'), `active slot must be marked: ${JSON.stringify(rows[o + 1])}`);

    // #3 and the tail: free slots.
    assert.match(rows[o + 2], /^\s*#3\s+\(free\)/, `row #3 wrong: ${JSON.stringify(rows[o + 2])}`);
    for (let i = 3; i < cap; i++) {
        assert.match(rows[o + i], new RegExp(`^\\s*#${i + 1}\\s+\\(free\\)`),
                     `row #${i + 1} wrong: ${JSON.stringify(rows[o + i])}`);
    }

    // The pane composition below is untouched: header on its geometry row.
    const all = screenRows(machine, {trim: false});
    assert.ok(all[GEOM.paneTop].includes('Load into buffer'),
              `pane header must sit at row ${GEOM.paneTop}: ${JSON.stringify(all[GEOM.paneTop])}`);
    assert.equal(slotsInUse(machine), 2, 'both buffers stay allocated (white-box)');
    noCrash(machine, 'mixed-state panel');
});

test('every geometry hosts the full panel above the pane without scrolling', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));

    const cap = filesCap(machine);
    const rows = panelRows(machine);
    const o = listOrigin(rows);
    // Full grid visible at once: first and last slot rows both rendered,
    // nothing scrolled or glyph-compacted away.
    assert.match(rows[o], /^\s*#1\s/, `first slot row missing in mode ${mode}`);
    assert.match(rows[o + cap - 1], new RegExp(`^\\s*#${cap}\\s`),
                 `last slot row missing in mode ${mode} (compact fallback would fail here)`);
    // Pane chrome intact at the mode's fixed rows.
    const all = screenRows(machine, {trim: false});
    assert.ok(all[GEOM.paneTop].includes('Load into buffer'));
    // Nav-lane wording revision: the stage-2b hint now leads with the
    // FE/X cursor chords and keeps the auto disclosure (see
    // loadbuf-nav.test.cjs + data.dialogs.asm).
    assert.ok(all[GEOM.hint].includes('FE/X') && all[GEOM.hint].includes('auto'),
              `stage-2b hint must survive at row ${GEOM.hint}: ${JSON.stringify(all[GEOM.hint])}`);
    noCrash(machine, `geometry ${mode}`);
});

// ----------------------------------------------------------------------------
// (2b) Golden-placement contract (owner directive): the slot panel's table
// starts on the SAME screen row as the File Buffers switcher's list - the
// picker family used to render from the very top row. The expected row is
// derived live from the ^K dialog (#165 cross-check technique), never
// baked in as a magic number.
// ----------------------------------------------------------------------------

test('the panel list origin equals the live File Buffers list origin', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    // Settle like the accuracy case does - raising chords straight after
    // the load can outrun the 6080 mode's slower repaint.
    machine.waitForText('ALPHA LINE ONE', {timeout: 2000});
    machine.run(20);

    // Golden reference: the File Buffers switcher (^K). Its slot rows
    // carry the same "  #N " prefix the panel renders.
    machine.combo('ctrl+k').run(60);
    const bufs = panelRows(machine);
    const golden = listOrigin(bufs);
    machine.press('esc').run(60);            // F9 back to the editor

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine), 'the picker must be up for the comparison');
    const rows = panelRows(machine);
    const origin = listOrigin(rows);
    assert.equal(origin, golden,
                 `panel list origin row ${origin} != File Buffers list origin row ${golden}`);
    // The header-less panel keeps everything above its origin clear -
    // no residue climbing back into the margin.
    for (let r = 0; r < origin; r++) {
        assert.equal(rows[r].trim(), '',
                     `row ${r} above the panel must be blank: ${JSON.stringify(rows[r])}`);
    }
    noCrash(machine, 'golden placement cross-check');
});

// ----------------------------------------------------------------------------
// (3) D2 confirm-replace flow intact through the enriched dialog
// ----------------------------------------------------------------------------

test('digit at an occupied slot still confirms; the panel persists into the confirm', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('1').run(5);            // #1 = where ALPHA sits (dirty? no - clean load)
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'an occupied target must raise the confirm (D2 stays)');

    // The confirm variant hint shows on the pane's hint row ...
    const all = screenRows(machine, {trim: false});
    assert.ok(all[GEOM.hint].includes('Buffer in use'),
              `confirm hint must render at row ${GEOM.hint}: ${JSON.stringify(all[GEOM.hint])}`);
    // ... and the slot panel survived the confirm repaint (snapshot cells).
    const rows = panelRows(machine);
    assert.match(rows[listOrigin(rows)], /^\s*#1\s+\S*ALPHA/, `panel must persist through confirm: ${JSON.stringify(rows[0])}`);

    machine.press('enter').run(30);      // discard-and-proceed
    waitLoaded(machine, 'DSK1.BETA');
    machine.waitForText('BETA LINE ONE', {timeout: 1000});
    assert.ok(!/ALPHA LINE/.test(machine.text()),
              'the confirmed outgoing buffer must be gone (same-slot replace)');
    assert.match(topLineContent(machine), /BETA/, 'the view must show the incoming buffer');
    noCrash(machine, 'confirm-replace through the enriched dialog');
});

// ----------------------------------------------------------------------------
// (4) F9 clean cancel + residue + invalid-char error-stay regressions
// ----------------------------------------------------------------------------

test('F9 cancels cleanly and the close machinery wipes the panel (no residue)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');
    const heldSlot = residentWord(machine, 'edb.slot.num');

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.press('f9').run(30);
    assert.ok(!promptUp(machine), 'F9 must dismiss the prompt');
    assert.ok(!confirmUp(machine));
    assert.match(topLineContent(machine), /ALPHA/, 'the cancel must leave the editor untouched');
    assert.equal(residentWord(machine, 'edb.slot.num'), heldSlot);

    // Residue guard: the panel's distinctive glyphs are gone once the
    // editor repaints over the area (the post-cancel status line itself
    // reads '#1 DSK1.ALPHA ...', so match the panel-only markers).
    machine.run(60);
    const text = machine.text();
    assert.ok(!text.includes('(here)'), 'no (here) residue after cancel');
    assert.ok(!/#\d{1,2}\s+\(free\)/.test(text), 'no free-slot residue after cancel');
    noCrash(machine, 'F9 cancel + residue');
});

test('invalid input keeps the prompt alive AND the panel intact (error-stay)', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    openAuto(machine, 'DSK1.ALPHA');

    raisePicker(machine, 'DSK1.BETA');
    assert.ok(promptUp(machine));
    machine.type('x').run(5);
    machine.press('enter').run(30);
    assert.ok(promptUp(machine), 'an invalid character must not dismiss the prompt');
    assert.ok(!/loaded|BETA LINE/i.test(topLineContent(machine)),
              'invalid input must not load anything');
    // Error-stay must not disturb the snapshot either.
    const rows = panelRows(machine);
    const o = listOrigin(rows);
    assert.match(rows[o], /^\s*#1\s+\S*ALPHA/, `panel must survive error-stay: ${JSON.stringify(rows[o])}`);
    assert.ok(rows[o].includes('(here)'), 'active marker must survive error-stay');
    noCrash(machine, 'invalid-input error-stay with panel');
});

// ----------------------------------------------------------------------------
// (5) Open-dialog hint2 wording (structure asserted; verbatim flagged)
// ----------------------------------------------------------------------------

test('the Open dialog hint2 advertises the FCTN B chord', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.run(10);

    const all = screenRows(machine, {trim: false});
    const hint2 = all[GEOM.hint2] || '';
    // Structure, not verbatim: the owner may reword (flagged strings).
    assert.ok(/FCTN/.test(hint2) && /\bB\b/.test(hint2),
              `hint2 must mention FCTN B in mode ${mode}: ${JSON.stringify(hint2)}`);
    assert.ok(!/catalog/i.test(hint2),
              'the stale catalog phrase should give way to the FCTN B advertisement');
    noCrash(machine, 'open-dialog hint2');
});