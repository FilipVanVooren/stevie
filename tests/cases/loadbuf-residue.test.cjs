'use strict';
// Load-into-Buffer dialog: picker-highlight TAT residue (loadbuffix lane,
// Bug A - wip-loadbufdiag REPORT.md).
//
// Contract under test:
//   The file picker's selection highlight is a colour bar painted into VDP
//   TAT (per-cell attribute memory) by pane.filebrowser.colbar. Raising the
//   Load-into-Buffer dialog used to repaint CHARACTER cells only
//   (dialog.loadbuf.panel's filv/xutst0 never address TAT), so the bar's
//   attribute cells survived verbatim inside the raised dialog (measured:
//   a 25-cell bar on row 3 in every mode, paper nibble e vs the scheme
//   base f4). The fix mirrors the panel's pattern clear into TAT with the
//   colourscheme shadow byte - the same extent, the same fill idiom
//   pane.colorscheme.load uses for the fb area - and retires the stale
//   cat.barpos bookkeeping with it.
//
//   The self-heal paths stay green by construction and are pinned here so
//   a future refactor cannot silently regress them:
//     - F9 cancel: cmdb.dialog.close -> pane.cmdb.hide ->
//       pane.colorscheme.load restores the full base TAT;
//     - table-full reroute: edk.act.cmdb.load hides (= TAT restore) BEFORE
//       the fail.noslot reroute raises the prompt.
//
// Observables: the sanctioned colour channel (colorRows - the errpane
// suite idiom; glyph-only scans provably cannot see this class), the
// white-box cat.barpos word, and the absence of the CPU crash screen.
// All states are user-producible: the catalog browse + FCTN/B chord is the
// owner's own path; the full-table case pokes edb.table.limit down, the
// committed loadbuf suite's documented staging idiom.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {colorRows, screenRows} = require('../harness/screen.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

// Pane geometry per mode (slotpanel.test.cjs map): rows ABOVE paneTop are
// the panel/picker band this suite censuses; the pane keeps its own TAT.
const GEOM = {
    '2480': {rows: 24, paneTop: 16},
    '3080': {rows: 30, paneTop: 22},
    '6080': {rows: 60, paneTop: 47},
}[mode];
assert.ok(GEOM, `unknown STEVIE_TEST_MODE ${mode}`);

// Enough catalog entries that the grid paints a multi-row browse surface;
// the selection move (^D) repaints the colbar wherever it lands.
const FILES = {};
for (let i = 1; i <= 9; i++) FILES[`F${String(i).padStart(2, '0')}`] = [`FILE ${i} CONTENT`];

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

/** Resident word peek. */
function word(machine, symbol) {
    const address = symbolAddress(symbol);
    assert.notEqual(address, null, `${symbol} is not in build/list.`);
    return machine.peek16(address);
}

function promptUp(machine) {
    return /Load into buffer/.test(machine.text());
}

function confirmUp(machine) {
    return /Buffer in use/.test(machine.text());
}

/** The catalog navigation must not leave the CPU crash screen. */
function noCrash(machine, label) {
    assert.ok(!/crash/i.test(machine.text()),
                `${label} crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
}

/**
 * Cells above the command pane whose colour-deviation from their row's
 * modal PAPER nibble marks them as non-base decoration. Row-modal method:
 * persistent per-row chrome (status line etc.) sets its own modal and is
 * invisible to the metric; only cells DEVIATING from their row survive.
 * Verified on the diagnostic tree: the picker bar reads as a contiguous
 * deviant run (25 cells, measured row 3 cols 0..24 in all three modes),
 * while a settled editor reports zero deviants above the pane.
 */
function deviantCellsAbovePane(machine) {
    const census = colorRows(machine, {trim: false}).slice(0, GEOM.paneTop);
    const out = [];
    census.forEach((rowBytes, r) => {
        const counts = {};
        for (const b of rowBytes) counts[b & 0x0f] = (counts[b & 0x0f] || 0) + 1;
        let modal = -1, best = -1;
        for (const [k, n] of Object.entries(counts)) if (n > best) { modal = +k; best = n; }
        rowBytes.forEach((b, c) => {
            if ((b & 0x0f) !== modal) {
                out.push(`r${r}c${c}(paper ${(b & 0x0f).toString(16)}!=${modal.toString(16)}, full >${b.toString(16)})`);
            }
        });
    });
    return out;
}

/**
 * Residue census with the Item A legitimate-geometry exclusion (default-
 * select lane): the fresh-raise highlight bar paints TAT cols 1..79 of
 * the selected panel row while col 0 stays MARGIN by design (rowxy's
 * ori tmp0,1 - the dialog.bufs.paint extent), so the single cell class
 * (selected row, col 0) deviating from its row modal is expected geometry.
 * EXCLUSION SCOPE (deliberately narrow per review condition): ONLY that
 * one cell on the row @cmdb.dialog.var selects; every other cell keeps
 * full detection power - partial spans, wrong rows and picker-colbar
 * residue anywhere else still fail the verdict exactly as before. When no
 * valid selection exists (sentinel/corrupt/past-cap) NOTHING is excluded.
 * Non-vacuity guard: when the exclusion applies, the selected row must
 * actually carry a modal paper distinct from another rendered panel row -
 * a 'clean' verdict without a painted bar fails loudly instead of passing
 * vacuously (the suite's own anti-vacuous-pass discipline).
 */
function selBarScreenRow(machine) {
    const rows = screenRows(machine, {trim: false}).slice(0, GEOM.paneTop);
    const origin = rows.findIndex((r) => /^ {2}#\d+\s/.test(r));
    if (origin < 0) return null;
    const cap = word(machine, 'edb.table.limit');
    const sel = word(machine, 'cmdb.dialog.var');
    if (!(sel >= 0 && sel < cap)) return null; // unselected/corrupt: no exclusion
    return origin + sel;
}

function deviantCellsAbovePaneSelBar(machine) {
    const deviants = deviantCellsAbovePane(machine);
    const selRow = selBarScreenRow(machine);
    if (selRow === null) return deviants;
    // Non-vacuity: the bar must be VISIBLY distinct from a neighbour panel
    // row before its margin cell may be excused.
    const census = colorRows(machine, {trim: false});
    const modalPaper = (r) => {
        const counts = {};
        for (const b of census[r] || []) counts[b & 0x0f] = (counts[b & 0x0f] || 0) + 1;
        let modal = -1, best = -1;
        for (const [k, n] of Object.entries(counts)) if (n > best) { modal = +k; best = n; }
        return modal;
    };
    const rows = screenRows(machine, {trim: false}).slice(0, GEOM.paneTop);
    const neighbour = rows.findIndex((r, i) => i !== selRow && /^ {2}#\d+\s/.test(r));
    assert.ok(neighbour >= 0 && modalPaper(selRow) !== modalPaper(neighbour),
              `selection-bar exemption requested but row ${selRow} shows no distinct `
              + `highlight (modal paper >${modalPaper(selRow).toString(16)} vs neighbour `
              + `>${modalPaper(neighbour).toString(16)}) - refusing a vacuous clean verdict`);
    return deviants.filter((d) => !d.startsWith(`r${selRow}c0(`));
}

/**
 * Cells within the given screen rows whose paper nibble deviates from
 * their row-modal baseline (same metric as deviantCellsAbovePane, row-
 * scoped). The self-heal pins use it over the BAR'S OWN ROWS - derived
 * from the picker census, never hardcoded - because the cancelled editor
 * legitimately repaints other bands through machinery this lane does not
 * own (a boot-settling artefact cell at r1c0 with paper 1 - NOT the bar's
 * paper e - was measured at 6080 after cancel; scoping to the bar rows
 * keeps the verdict exact for the defect class instead of chasing foreign
 * chrome).
 */
function deviantCellsInRows(machine, rowsWanted) {
    const census = colorRows(machine, {trim: false});
    const wanted = new Set(rowsWanted);
    const out = [];
    census.forEach((rowBytes, r) => {
        if (!wanted.has(r)) return;
        const counts = {};
        for (const b of rowBytes) counts[b & 0x0f] = (counts[b & 0x0f] || 0) + 1;
        let modal = -1, best = -1;
        for (const [k, n] of Object.entries(counts)) if (n > best) { modal = +k; best = n; }
        rowBytes.forEach((b, c) => {
            if ((b & 0x0f) !== modal) out.push(`r${r}c${c}(full >${b.toString(16)})`);
        });
    });
    return out;
}

/** Open dialog -> DSK1 catalog grid shown (device-select choreography). */
function waitForCatalog(machine) {
    for (let i = 0; i < 12; i++) {
        if (/Volume:|Reading catalog/i.test(machine.text())) break;
        machine.combo('ctrl+1').run(200);
    }
    machine.waitFor((m) => /Volume:/i.test(m.text()), {timeout: 180000, message: 'catalog browser'});
}

/** Browse to a selection and paint the colbar (the ^D idiom). */
function browseSelection(machine) {
    machine.combo('ctrl+d').run(90);
    machine.combo('ctrl+d').run(90);
}

/** Type a filename into the Open dialog and submit with ENTER. */
function submitStraight(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    machine.run(60);
}

/** Poll until the top status line starts with the loaded file's name. */
function waitLoaded(machine, name, {timeout = 8000} = {}) {
    const wanted = String(name).toUpperCase();
    const deadline = Date.now() + timeout;
    for (;;) {
        const top = (machine.screen()[0] ?? '').toUpperCase();
        if (top.replace(/^#\d+\s*/, '').trimStart().startsWith(wanted)) return machine;
        assert.ok(Date.now() < deadline,
                  `loading ${name} timed out;\nscreen:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
        machine.run(10);
    }
}

// ----------------------------------------------------------------------------

test('chord raise from a browsed picker leaves NO highlight-bar residue above the pane', () => {
    const machine = boot(FILES);
    machine.run(10);
    machine.combo('ctrl+o').run(70);
    waitForCatalog(machine);
    browseSelection(machine);

    // Pre-condition self-check: the picker bar MUST be painted before the
    // verdict means anything (a vacuous pass with no bar is worse than red).
    assert.notEqual(word(machine, 'cat.barpos'), 0,
                    'setup: the catalog selection must have painted the colbar');
    const pickerDeviants = deviantCellsAbovePane(machine);
    assert.ok(pickerDeviants.length >= 10,
              `setup: expected a visible colour bar above the pane, got ${pickerDeviants.length} deviant cells`);

    // The owner's path: FCTN/B raises the Load-into-Buffer dialog HERE,
    // without any picker-exit removal running in between.
    machine.combo('fctn+b').run(80);
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine), 'the chord must raise the prompt');
    machine.run(40);

    // VERDICT: no picker-decoration attribute cell survives inside the
    // dialog frame. Under the default-select lane the raised prompt ALSO
    // carries its own legitimate highlight bar (owner ruling), so the
    // census runs through the narrowly-scoped exclusion: only the selected
    // row's col-0 margin cell is exempt, everything else keeps full
    // detection power (see deviantCellsAbovePaneSelBar).
    const dlgDeviants = deviantCellsAbovePaneSelBar(machine);
    assert.deepEqual(dlgDeviants, [],
                     `highlight-bar attribute residue inside the raised dialog:\n${dlgDeviants.join('\n')}`);
    // Bar bookkeeping retired with the bar itself: a stale cat.barpos would
    // let a later unconditional colbar.remove scribble nomarkers over the
    // live editor (pane.filebrowser.hilight/dialog.main call sites).
    assert.equal(word(machine, 'cat.barpos'), 0,
                 'the raise must retire the stale picker-bar position');
    // The fix repaints attributes only - the slot panel's GLYPHS must
    // still render (the pattern-memory side of the panel is untouched).
    const above = screenRows(machine, {trim: false}).slice(0, GEOM.paneTop);
    assert.ok(above.some((r) => /^ {2}#1\s/.test(r)),
              `the slot panel must still render above the pane:\n${above.join('\n')}`);
    noCrash(machine, 'chord-raise residue verdict');

    // The confirm repaint runs the SAME panel path (fields -> panel):
    // digit '1' targets the boot [New file] slot (occupied) -> confirm up;
    // the repaint band must stay residue-free too.
    machine.type('1').run(5);
    machine.press('enter').run(30);
    assert.ok(confirmUp(machine), 'an occupied target must raise the confirm');
    // Same narrow exclusion: the confirm repaint preserves the selection
    // and re-marks its bar (fields -> panel strip-clear -> mark), so the
    // selected row's col-0 margin cell is expected geometry here too.
    const confirmDeviants = deviantCellsAbovePaneSelBar(machine);
    assert.deepEqual(confirmDeviants, [],
                     `residue after the confirm repaint:\n${confirmDeviants.join('\n')}`);
    machine.press('f9').run(60);
    noCrash(machine, 'confirm-repaint residue');
});

test('F9 cancel after a chord raise restores the band completely (self-heal path)', () => {
    const machine = boot(FILES);
    machine.run(10);
    machine.combo('ctrl+o').run(70);
    waitForCatalog(machine);
    browseSelection(machine);
    assert.notEqual(word(machine, 'cat.barpos'), 0, 'setup: the colbar must be painted');
    const pickerDeviants = deviantCellsAbovePane(machine);
    assert.ok(pickerDeviants.length >= 10,
              `setup: expected a visible colour bar, got ${pickerDeviants.length} deviant cells`);

    machine.combo('fctn+b').run(80);
    for (let f = 0; f < 200 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine));
    machine.run(40);

    // Remember which rows carried the bar so the post-cancel verdict can
    // be scoped to exactly those rows (see deviantCellsInRows note).
    const barRows = [...new Set(pickerDeviants.map((d) => +d.match(/^r(\d+)/)[1]))];
    assert.ok(barRows.length >= 1, 'setup: the picker census must identify a bar row');

    // F9 self-heal rides cmdb.dialog.close -> pane.cmdb.hide ->
    // pane.colorscheme.load (full base-TAT restore). Pin it so the
    // fix-time strip cannot accidentally become the ONLY restore path.
    machine.press('f9').run(60);
    machine.run(60);
    assert.ok(!promptUp(machine), 'F9 must dismiss the prompt');
    const afterCancel = deviantCellsInRows(machine, barRows);
    assert.deepEqual(afterCancel, [],
                     `attribute residue on the bar rows ${barRows.join(',')} after cancel:\n${afterCancel.join('\n')}`);
    noCrash(machine, 'F9 cancel self-heal');
});

test('table-full reroute raise is residue-free as well (self-heal path locked in)', () => {
    const machine = boot({...FILES, ALPHA: ['ALPHA LINE ONE'], BETA: ['BETA LINE ONE'],
                          GAMMA: ['GAMMA LINE ONE'], DELTA: ['DELTA LINE ONE']});
    // Documented staging idiom (committed loadbuf suite): lower the runtime
    // cap so the table fills fast and the next open routes into the picker.
    const limitAddr = symbolAddress('edb.table.limit');
    assert.notEqual(limitAddr, null, 'edb.table.limit is not in build/list.');
    machine.poke16(limitAddr, 3);
    for (const f of ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']) {
        submitStraight(machine, f);
        waitLoaded(machine, f);
    }

    // Browse a selection first so the colbar IS painted, then route the
    // 4th file in: edk.act.cmdb.load hides (full TAT restore) BEFORE the
    // fail.noslot reroute raises the prompt - the discriminator path that
    // never showed the residue. The raise-time strip must keep it clean.
    machine.combo('ctrl+o').run(70);
    waitForCatalog(machine);
    browseSelection(machine);
    assert.notEqual(word(machine, 'cat.barpos'), 0, 'setup: the colbar must be painted');
    machine.press('f3').run(5);
    machine.type('DSK1.DELTA').run(5);
    machine.press('enter');
    for (let f = 0; f < 300 && !promptUp(machine); f++) machine.run(1);
    assert.ok(promptUp(machine), 'the full-table open must route into the picker');
    machine.run(40);

    // Item A note: under a FULL table the fresh-raise default highlight
    // falls back to row #1 (owner ruling), so this up-time census carries
    // the same narrowly-scoped exclusion as the chord-raise verdict.
    const rerouted = deviantCellsAbovePaneSelBar(machine);
    assert.deepEqual(rerouted, [],
                     `attribute residue inside the routed dialog:\n${rerouted.join('\n')}`);
    machine.press('f9').run(60);
    noCrash(machine, 'reroute self-heal lock-in');
});