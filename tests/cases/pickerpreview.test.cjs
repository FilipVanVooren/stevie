'use strict';
// File picker: preview toggle vs the multi-column list render.
//
// Owner-reported bug: with multiple columns displayed, switch to FILE
// PREVIEW (^V) - the browser collapses to a single column. While in
// preview, scroll DOWN until the list starts scrolling (the page anchor
// cat.fpicker.idx advances by whole single-column pages), then toggle
// preview OFF. The internal state comes back as three-column, but the
// rendered window still starts at the stale single-column-aligned anchor
// while every consumer of the page arithmetic (currentpage, the hilighter's
// idx-mod-nofilespage row/column math, the column-jump guards) assumes the
// window starts at a page boundary of the CURRENT layout. Result: the
// marker/cursor walks into a phantom column - empty space in the short
// modes, another file's cells in the tall ones - where the selected file
// is not drawn.
//
// The coherence contract asserted below is the navigation model itself:
// for any selection index, the hilighter places it at
//     offset = idx mod cat.nofilespage
//     column = offset / cat.norowscol,  row = offset mod cat.norowscol
//     screen cell x = 1 + 26*column,    y = 3 + row
// (column-major fill from the page start; the 26px column pitch and the
// 32px header block match the putlst cutover and the hilight col*26 math).
// After the toggle-off the SELECTED file must be drawn in exactly that
// cell - and so must every step of a subsequent FCTN/X walk, which is the
// owner's "walk the picker into a phantom column" gesture.
//
// Observables (idioms from picker.test.cjs / preview.test.cjs):
//   - machine.screen()[Y][X] lines up with the putat/vchar byte Y,X coords
//     (verified there via the size field slice(20,24) and type slice(13,18));
//   - symbol peeks: cat.norowscol, cat.nofilespage, cat.nofilescol,
//     cat.fpicker.idx, cat.shortcut.idx, cat.filecount, pv.on;
//   - filenames recovered through cat.ptrlist -> cat.fnlist.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Number of catalog files used by every case below. */
const FILE_COUNT = 60;

/** Boot into the catalog browser with FILE_COUNT small DIS/VAR files. */
function picker() {
    const files = {};
    for (let i = 1; i <= FILE_COUNT; i++) files[`F${String(i).padStart(2, '0')}`] = ['x'];
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskFiles(files)}});
    machine.run(10);
    machine.combo('ctrl+o').run(70);          // file picker
    machine.combo('ctrl+1').run(160);         // and load DSK1
    if (mode === '6080') machine.run(400);    // tall mode settles slowly
    // The catalog read completes asynchronously; do not sample the browser
    // before the full listing is on screen (a mid-read capture once made a
    // baseline look truncated).
    machine.waitFor((m) => m.peek16(symbolAddress('cat.filecount')) === FILE_COUNT &&
                           /Open file/.test(m.text()),
                    {timeout: 60000, message: 'catalog browser over the full listing'});
    machine.run(60);
    return machine;
}

function at(machine, name) {
    return machine.peek16(symbolAddress(name));
}

function fileNameAt(machine, i) {
    const ptr = machine.peek16(symbolAddress('cat.ptrlist') + i * 2);
    const len = machine.peek8(ptr);
    let s = '';
    for (let k = 0; k < len; k++) s += String.fromCharCode(machine.peek8(ptr + 1 + k));
    return s.trim().toUpperCase();
}

function noCrash(machine, label) {
    assert.ok(!/crash/i.test(machine.text()),
                `${label} crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
}

/** Screen rows holding the filename columns (row 3 .. 3+norowscol-1). */
function contentRowRange(machine) {
    const rows = at(machine, 'cat.norowscol');
    return [3, Math.min(3 + rows, machine.screen().length)];
}

/**
 * Where each catalog filename is currently drawn: Map idx -> {row, x}.
 * Scans only the filename content rows, so the CMDB prompt line (which
 * carries "DSK1.Fnn" for the selection) cannot false-positive. Preview
 * pane content never contains an "Fnn" token either, given the test's
 * single-character-content files.
 */
function drawnNames(machine) {
    const [y0, y1] = contentRowRange(machine);
    const found = new Map();
    for (let i = 0; i < FILE_COUNT; i++) {
        const name = fileNameAt(machine, i);
        for (let y = y0; y < y1; y++) {
            const row = machine.screen()[y] || '';
            const x = row.indexOf(name);
            if (x >= 0) {
                found.set(i, {row: y, x});
                break;
            }
        }
    }
    return found;
}

/** Index set of filenames drawn at or beyond the column-2 boundary. */
function col2Names(machine) {
    const out = [];
    for (const [idx, pos] of drawnNames(machine)) {
        if (pos.x >= 26) out.push(idx);
    }
    return out.sort((a, b) => a - b);
}

/**
 * The cell the navigation model (hilight, column jumps, paging) assigns
 * to a catalog index under the CURRENT layout: column-major fill from the
 * page start, 26-column pitch, first data row 3.
 */
function expectedCell(machine, idx) {
    const page = at(machine, 'cat.nofilespage');
    const rows = at(machine, 'cat.norowscol');
    const offset = idx % page;
    const col = Math.floor(offset / rows);
    const row = offset % rows;
    return {x: 1 + 26 * col, y: 3 + row};
}

/**
 * GREEN condition of the whole bug class: the selected file is drawn in
 * exactly the cell the internal state claims it is in. Red pre-fix: the
 * selection sits at the stale anchor while the marker model points into
 * the phantom column, so the predicted cell holds another file or nothing.
 */
function assertSelectedCoherent(machine, label) {
    const sel = at(machine, 'cat.shortcut.idx');
    const count = at(machine, 'cat.filecount');
    if (sel >= count) return;               // selection at the very end: nothing picked
    const name = fileNameAt(machine, sel);
    const cell = expectedCell(machine, sel);
    const rowStr = machine.screen()[cell.y] || '';
    const got = rowStr.slice(cell.x, cell.x + name.length);
    assert.equal(got, name,
                 `${label}: selected ${name} (idx ${sel}) must be drawn at its ` +
                 `modelled cell (x=${cell.x}, y=${cell.y}); ` +
                 `row reads "${rowStr.replace(/\s+$/, '')}"`);
}

test('toggling preview off after a scrolled preview keeps the columns coherent', () => {
    const machine = picker();

    // ---- Geometry baseline (three-column mode) -----------------------
    const rowsPerCol = at(machine, 'cat.norowscol');
    const perPage3 = at(machine, 'cat.nofilespage');
    assert.equal(perPage3, 3 * rowsPerCol,
                 `multi-column page must hold three columns (${perPage3} != 3*${rowsPerCol})`);
    assert.ok(FILE_COUNT > rowsPerCol,
              'precondition: more files than one column, so column 2 exists');
    assert.ok(col2Names(machine).length > 0,
              'baseline: three-column mode must draw filenames in column 2');
    // Sanity-check the oracle against the healthy state before toggling.
    assertSelectedCoherent(machine, 'baseline');

    // ---- Toggle preview ON -------------------------------------------
    machine.combo('ctrl+v').run(120);
    noCrash(machine, '^V on');
    assert.equal(at(machine, 'pv.on'), 0xffff, '^V turns preview on');
    assert.equal(at(machine, 'cat.nofilespage'), rowsPerCol,
                 'preview mode shrinks the page to a single column internally');
    assert.deepEqual(col2Names(machine), [],
                     'preview mode renders a single column');
    assertSelectedCoherent(machine, 'preview on');

    // ---- Scroll down while in preview --------------------------------
    // ^X (nextpage) jumps a whole page: in preview that is one single-
    // column page (norowscol files) per press, until the last page clamps.
    machine.combo('ctrl+x').run(90);
    machine.combo('ctrl+x').run(90);
    noCrash(machine, 'scroll in preview');
    const anchor = at(machine, 'cat.fpicker.idx');
    assert.ok(anchor > 0 && anchor < FILE_COUNT,
              `the viewport must actually scroll (anchor ${anchor})`);
    // Reproduction precondition: the preserved anchor is NOT a page start
    // of the restored three-column layout - the state the bug needs.
    assert.notEqual(anchor % perPage3, 0,
                    `scrolled anchor ${anchor} must be misaligned under the ${perPage3}-file page ` +
                    `(otherwise the round trip cannot desync)`);
    // The scrolled window really starts at the anchor: its first file is
    // drawn in column 1 of the preview listing.
    const firstName = fileNameAt(machine, anchor);
    assert.ok([...drawnNames(machine).values()].some((p) =>
                  (machine.screen()[p.row] || '').slice(p.x, p.x + 3) === firstName),
              `scrolled window must show ${firstName}`);

    // ---- Toggle preview OFF - the reported bug moment -----------------
    machine.combo('ctrl+v').run(120);
    noCrash(machine, '^V off');
    assert.equal(at(machine, 'pv.on'), 0, '^V turns preview off');
    assert.equal(at(machine, 'cat.nofilespage'), perPage3,
                 'internal state must be back to the three-column layout');

    // The selection survived the flip and must now be drawn where the
    // three-column arithmetic says it is. Pre-fix red signature: the
    // predicted cell is empty (short modes) or holds a DIFFERENT file
    // (2480), because the window still starts at the stale anchor.
    assertSelectedCoherent(machine, 'toggle off after scroll');

    // ---- The phantom walk: step the selection and re-check each cell --
    // FCTN/X is the owner's gesture that walks the cursor into the phantom
    // column; every step must land on the selected file's drawn cell,
    // across the page boundary as well.
    let sel = at(machine, 'cat.shortcut.idx');
    for (let step = 0; step < 8 && sel < at(machine, 'cat.filecount') - 1; step++) {
        machine.combo('fctn+x').run(70);
        noCrash(machine, `walk step ${step}`);
        const next = at(machine, 'cat.shortcut.idx');
        if (next === sel) break;            // reached the last file: skipped
        sel = next;
        assertSelectedCoherent(machine, `walk step ${step} (idx ${sel})`);
    }

    // Stack hygiene like the neighbouring picker cases: a harmless key
    // after the bank 6 actions, watching for the hook's clean-stack assert.
    machine.combo('down').run(60);
    noCrash(machine, 'after walk');
});

test('preview on after a scrolled multi-column browse renders a single column coherently', () => {
    const machine = picker();
    const rowsPerCol = at(machine, 'cat.norowscol');

    // Scroll in the three-column layout first (whole pages of 3*R) - but
    // only where the geometry allows it: paging needs the catalog to span
    // more than one three-column page (filecount > 3*norowscol: true in
    // 2480/3080 with 60 files, false in 6080 whose page holds 132).
    if (at(machine, 'cat.totalpages') > 1) {
        machine.combo('ctrl+x').run(90);
        const anchorScrolled = at(machine, 'cat.fpicker.idx');
        assert.ok(anchorScrolled >= at(machine, 'cat.nofilespage'),
                  'the multi-column viewport must actually scroll');
    }

    // Toggle ON: single-column render must match the internal state.
    // Symmetry verdict lives here: a three-column-aligned anchor is always
    // single-column-aligned too (3R*k is a multiple of R), so the ON flip
    // cannot desync the way the OFF flip did - this case guards that.
    machine.combo('ctrl+v').run(120);
    noCrash(machine, '^V on after scroll');
    assert.equal(at(machine, 'pv.on'), 0xffff);
    assert.equal(at(machine, 'cat.nofilespage'), rowsPerCol);
    assert.deepEqual(col2Names(machine), [],
                     'preview mode must not leave column-2 filenames on screen');
    assertSelectedCoherent(machine, 'preview on after multi-column scroll');

    // Round trip back OFF: same coherence contract as the main case.
    machine.combo('ctrl+v').run(120);
    noCrash(machine, '^V off round trip');
    assert.equal(at(machine, 'pv.on'), 0);
    assert.equal(at(machine, 'cat.nofilespage'), 3 * rowsPerCol);
    assertSelectedCoherent(machine, 'round trip off');
    machine.combo('down').run(60);
    noCrash(machine, 'after round trip');
});

test('toggling preview on with the selection in a later column keeps the marker on the selected file', () => {
    // Owner report (v2.4.5/2.4.7 hardware): browse into column 2 or 3,
    // press ^V - the preview of the SELECTED file is right (the prompt
    // filename proves the selection state), but the marker lands on a
    // WRONG file in column 1, and stays wrong until ^V dismisses the
    // preview. Sibling defect of the #157 phantom-columns class, ON
    // direction: the flip shrinks the page to one column, so a selection
    // standing more than one column past the page anchor falls out of
    // the redrawn window while cat.fpicker.idx stayed put. The hilighter
    // then wraps sel mod nofilespage back into column 1 and marks another
    // file's row. The fix realigns the anchor to the page CONTAINING the
    // selection under the layout about to be drawn, so the window keeps
    // the selection visible and the marker math points at its own cell.
    const machine = picker();
    const rowsPerCol = at(machine, 'cat.norowscol');

    // Walk the selection down into column 2, one file per step (FCTN/X
    // is the picker's own row walk). Precondition: the selection must
    // genuinely stand in column 2 before the toggle - otherwise the case
    // would not exercise the divergent path.
    for (let i = 0; i < rowsPerCol; i++) machine.combo('fctn+x').run(40);
    noCrash(machine, 'walk into column 2');
    const sel = at(machine, 'cat.shortcut.idx');
    assert.ok(sel >= rowsPerCol && sel < 2 * rowsPerCol,
              `precondition: selection ${sel} must sit in column 2 (${rowsPerCol}..${2 * rowsPerCol - 1})`);
    assertSelectedCoherent(machine, 'column-2 baseline before ^V');

    // ---- Toggle ON - the reported bug moment --------------------------
    machine.combo('ctrl+v').run(120);
    noCrash(machine, '^V on with column-2 selection');
    assert.equal(at(machine, 'pv.on'), 0xffff, '^V turns preview on');
    assert.equal(at(machine, 'cat.nofilespage'), rowsPerCol,
                 'preview mode shrinks the page to a single column internally');
    assert.deepEqual(col2Names(machine), [],
                     'preview mode renders a single column');

    // The core contract: the selected file is drawn in exactly the cell
    // the hilighter claims, i.e. the marker sits on the selected file.
    // Pre-fix red signature: the window still starts at the stale anchor,
    // the selection is off screen, and the modelled cell holds the FIRST
    // file of the old column-1 view instead (probe: F001 under the
    // marker in all three modes).
    assertSelectedCoherent(machine, 'preview on, selection in column 2');
    // And the window really re-anchored under the selection: the anchor
    // is the single-column page start of the selected file.
    assert.equal(at(machine, 'cat.fpicker.idx'),
                 Math.floor(sel / rowsPerCol) * rowsPerCol,
                 'the page anchor must follow the selection into its column page');

    // ---- Dismiss guard: the OFF direction must stay coherent ----------
    machine.combo('ctrl+v').run(120);
    noCrash(machine, '^V off after column-2 preview');
    assert.equal(at(machine, 'pv.on'), 0, '^V turns preview off');
    assert.equal(at(machine, 'cat.nofilespage'), 3 * rowsPerCol,
                 'internal state must be back to the three-column layout');
    assertSelectedCoherent(machine, 'dismiss after column-2 preview');

    machine.combo('down').run(60);
    noCrash(machine, 'after column-2 round trip');
});

test('toggling preview without scrolling keeps the window and selection intact', () => {
    const machine = picker();
    const anchor0 = at(machine, 'cat.fpicker.idx');
    const sel0 = at(machine, 'cat.shortcut.idx');
    const col2Before = col2Names(machine);

    machine.combo('ctrl+v').run(120);
    machine.combo('ctrl+v').run(120);
    noCrash(machine, 'toggle round trip');

    assert.equal(at(machine, 'cat.fpicker.idx'), anchor0,
                 'an unscrolled round trip must not move the page anchor');
    assert.equal(at(machine, 'cat.shortcut.idx'), sel0,
                 'an unscrolled round trip must keep the selection');
    assert.deepEqual(col2Names(machine), col2Before,
                     'column-2 content must survive an unscrolled round trip');
    assertSelectedCoherent(machine, 'unscrolled round trip');
    machine.combo('down').run(60);
    noCrash(machine, 'after unscrolled round trip');
});