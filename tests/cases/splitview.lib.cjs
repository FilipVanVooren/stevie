'use strict';
// Shared helpers for the split-view test family (WIP-split-view.md S1+).
//
// Idiom follows the owner-diag poollib/odlib precedent (read-only white-box
// observation; every state produced through public UI operations; geometry
// resolved from build/list symbols with an equ.asm ground-truth guard so a
// moved struct fails loudly instead of testing ghosts).
//
// Conventions for this family:
//   - peek-only reads of resident state; NO memory pokes into feature state
//     (house rule: committed tests may only use user-producible states).
//   - multi-mode geometry expectations live in GEOM below, keyed by VDP mode.

const {symbolAddress} = require('../harness/symbols.cjs');

// ---------------------------------------------------------------------------
// Geometry, resolved from build/list so a moved struct fails loudly.
// equ.asm ground truth (S1 stage 1, extended stage 3b): tv.struct >a200;
// the split words occupy the audited unused tail >a2e8..>a2f7 (eight WORD
// fields — the region is SAMS page #04 where MOVB drops, so everything is
// word-stored at even offsets), tv.free advanced to +248 (>a2f8). The three
// stage-3b mirror words (wxyoff/dstooff/budlim) were re-audited unused at
// allocation time (src sweep + build/list label sweep, WIP §16.8).
// ---------------------------------------------------------------------------
const SPLIT_SYMBOLS = {
    mode: 'tv.split.mode',
    active: 'tv.split.active',
    aSlot: 'tv.split.aslot',
    bSlot: 'tv.split.bslot',
    posA: 'tv.split.posa',
    wxyoff: 'tv.split.wxyoff',   // stage 3b: imgoff << 8 (cursor-TAT row offset)
    dstoff: 'tv.split.dstoff',   // stage 3b: imgoff * colrow (dumpdirty SIT dst offset)
    budlim: 'tv.split.budlim',   // stage 3b: active-band render bound
    free: 'tv.free',
};

const EXPECTED_ADDRS = {
    mode: 0xa2e8,
    active: 0xa2ea,
    aSlot: 0xa2ec,
    bSlot: 0xa2ee,
    posA: 0xa2f0,
    wxyoff: 0xa2f2,
    dstoff: 0xa2f4,
    budlim: 0xa2f6,
    free: 0xa2f8,
};

const FCB_SYMBOLS = {
    topline: 'edb.fcb.topline',
    column: 'edb.fcb.column',
    vwco: 'edb.fcb.vwco',
    fbrow: 'edb.fcb.fbrow',
};

// Per-mode physical geometry, measured at S0 (§15.2) and locked here so a
// geometry regression trips the suite instead of silently skewing budgets.
// pool = rows available to a split layout (identity row + fb window).
const GEOM = {
    '2480': {rows: 24, scrrowsMax: 22, botrow: 23, poolBase: 23},
    '3080': {rows: 30, scrrowsMax: 28, botrow: 29, poolBase: 29},
    '6080': {rows: 60, scrrowsMax: 58, botrow: 59, poolBase: 59},
};

const SENTINEL_UNBOUND = 0xffff; // split.unbound (>ffff) — pane has no slot
const SPLIT_FLOOR = 4;           // split.floor — min TEXT rows per pane (D5)
const SPLIT_STRIPS = 2;          // split.strips — identity-strip rows

function resolve(splitSymbols = SPLIT_SYMBOLS, extraSymbols = {}) {
    const addr = {};
    for (const [key, sym] of Object.entries({...splitSymbols, ...extraSymbols})) {
        const a = symbolAddress(sym);
        if (a === null) throw new Error(`splitview.lib: symbol ${sym} missing from build/list`);
        addr[key] = a;
    }
    return addr;
}

/** Resolve + assert equ.asm ground truth for the split words (drift guard). */
function resolveGuarded() {
    const addr = resolve();
    for (const [key, expect] of Object.entries(EXPECTED_ADDRS)) {
        if (addr[key] !== expect) {
            throw new Error(`split geometry drift: ${key} at >${addr[key].toString(16)}, ` +
                            `equ.asm says >${expect.toString(16)} — update the lib and re-audit`);
        }
    }
    return addr;
}

/** Snapshot of the split words (+ the error-pane terms the calculator reads). */
function readSplitState(machine, addr = resolveGuarded()) {
    const peek = (a) => machine.peek16(a);
    return {
        mode: peek(addr.mode),
        active: peek(addr.active),
        aSlot: peek(addr.aSlot),
        bSlot: peek(addr.bSlot),
        posA: peek(addr.posA),
        wxyoff: peek(addr.wxyoff),   // stage 3b mirror staging
        dstoff: peek(addr.dstoff),
        budlim: peek(addr.budlim),
        rulerVisible: peek(symbolAddress('tv.ruler.visible')),
        errorVisible: peek(symbolAddress('tv.error.visible')),
        errorRows: peek(symbolAddress('tv.error.rows')),
        scrrows: peek(symbolAddress('fb.scrrows')),
        scrrowsMax: peek(symbolAddress('fb.scrrows.max')),
    };
}

/** Screen rows as an array (trimmed right, untrimmed otherwise raw). */
function rows(machine) {
    return machine.text({trim: false}).split('\n');
}

// ---------------------------------------------------------------------------
// Defect-fix lane helpers (WIP §16.10; diagnosis REPORT §§1.5/3.5 pin sketches).
// The family's FIRST attribute-colour + drawn-cursor-cell assertions live
// here so every suite shares one spelling of the scrape idioms:
//   - themeAttr/invertAttr: the LIVE top-line tenant (tv.color & >00ff, the
//     mode-0 pane.colorscheme.topline idiom) and its D7 inverted-video pair
//     (F18A nibble swap) — computed from resident state, never hardcoded.
//   - attrGrid/blinkCells: raw VRAM attribute-grid scrape (peekVdp8 through
//     vdp().colorTable) + the frame-diff locator for the drawn cursor block.
//   - logicalCursorYX/expectedDrawnCell: the window-relative cursor words
//     and the physical cell vdp.cursor.tat.fb must draw them into.
// All reads are white-box OBSERVATION of user-producible states (house rule);
// nothing here pokes feature state.
// ---------------------------------------------------------------------------
const FIX_SYMBOLS = {
    wyx: 'wyx',
    fbRow: 'fb.row',
    fbColumn: 'fb.column',
    tvColor: 'tv.color',
    curToggle: 'fb.curtoggle',
};

function resolveFix() {
    const addr = {};
    for (const [key, sym] of Object.entries(FIX_SYMBOLS)) {
        const a = symbolAddress(sym);
        if (a === null) throw new Error(`splitview.lib: symbol ${sym} missing from build/list`);
        addr[key] = a;
    }
    return addr;
}

/** Live top-line theme attribute byte: tv.color & >00ff (mode-0 topline idiom). */
function themeAttr(machine) {
    return machine.peek16(resolveFix().tvColor) & 0x00ff;
}

/** D7 inverted-video pair of an attribute byte (F18A ink/paper nibble swap). */
function invertAttr(attr) {
    return ((attr & 0x0f) << 4) | ((attr >> 4) & 0x0f);
}

/** Raw VRAM attribute grid rows (peekVdp8 idiom; 80 columns per row). */
function attrGrid(machine, rowCount) {
    const vdp = machine.vdp();
    const g = [];
    for (let r = 0; r < rowCount; r++) {
        const line = new Uint8Array(80);
        for (let c = 0; c < 80; c++) line[c] = machine.peekVdp8(vdp.colorTable + r * 80 + c);
        g.push(line);
    }
    return g;
}

/** One attribute row as a plain array (histories/histograms friendly). */
function attrRow(machine, row) {
    return Array.from(attrGrid(machine, row + 1)[row]);
}

/** Histogram summary of an attribute row, e.g. ">e1x80" — failure-output aid. */
function attrHist(rowAttrs) {
    const counts = new Map();
    for (const b of rowAttrs) counts.set(b, (counts.get(b) || 0) + 1);
    return [...counts.entries()].sort((a, b) => b[1] - a[1])
        .map(([v, n]) => `>${Number(v).toString(16)}x${n}`).join(' ');
}

/**
 * Locate the drawn (blinking) cursor cell by PHASE-FLIP sampling.
 *
 * Mechanism (measured, diagnosis-lane refinement): task.vdp.cursor drives
 * vdp.cursor.tat.fb, which INVERTS fb.curtoggle on every call and writes
 * the block cell on the flip-to-show call (hide restores the background on
 * the flip-to-hide call). Settled editor states flip on a ~15-FRAME
 * half-period — a short fixed-window frame diff is phase-LUCK (naive 6-frame
 * scans missed the cell outright after switch cycles). So: capture the
 * attribute grid, poll fb.curtoggle (cheap peek16 per frame, bounded) until
 * it flips, capture again — cells differing between the two phase grids ARE
 * the drawn block. Two grid captures instead of N; bounded and deterministic.
 *
 * Returns {cells: Map "r,c" -> ">before/>after", polled}.
 */
function drawnCursorCell(machine, rowCount, maxPollFrames = 48) {
    const togAddr = resolveFix().curToggle;
    const gridBefore = attrGrid(machine, rowCount);
    let prev = machine.peek16(togAddr);
    let polled = 0;
    let flipped = false;
    while (polled < maxPollFrames) {
        machine.run(1);
        polled++;
        if (machine.peek16(togAddr) !== prev) { flipped = true; break; }
    }
    const gridAfter = attrGrid(machine, rowCount);
    const changed = new Map();
    for (let r = 0; r < rowCount; r++) {
        for (let c = 0; c < 80; c++) {
            const b0 = gridBefore[r][c];
            const b1 = gridAfter[r][c];
            if (b0 !== b1) changed.set(`${r},${c}`, `>${b0.toString(16)}/>${b1.toString(16)}`);
        }
    }
    return {cells: changed, polled, flipped};
}

/** Logical cursor YX, window-relative (the fb.restore-tail @wyx invariant). */
function logicalCursorYX(machine, addr = resolveFix()) {
    const row = machine.peek16(addr.fbRow);
    const col = machine.peek16(addr.fbColumn);
    return ((row << 8) | col) & 0xffff;
}

/**
 * Physical screen cell the drawn cursor block MUST sit at: the TAT conversion
 * mirrors vdp.cursor.tat.fb (wyx + >0100 topline adjust + wxyoff mirror row
 * offset). Derived from the resident words, not hardcoded — binding-reality
 * lesson (§16.8): derive, don't assume.
 */
function expectedDrawnCell(machine, st, addr = resolveFix()) {
    const imgoff = (st.wxyoff >> 8) & 0xff;   // stage-3b staging term; 0 on lens A
    return {
        row: machine.peek16(addr.fbRow) + 1 + imgoff,
        col: machine.peek16(addr.fbColumn),
    };
}

module.exports = {
    SPLIT_SYMBOLS, FCB_SYMBOLS, GEOM, SENTINEL_UNBOUND, SPLIT_FLOOR, SPLIT_STRIPS,
    resolve, resolveGuarded, readSplitState, rows,
    FIX_SYMBOLS, resolveFix, themeAttr, invertAttr, attrGrid, attrRow, attrHist,
    drawnCursorCell, logicalCursorYX, expectedDrawnCell,
};