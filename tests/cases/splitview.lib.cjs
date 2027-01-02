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

module.exports = {
    SPLIT_SYMBOLS, FCB_SYMBOLS, GEOM, SENTINEL_UNBOUND, SPLIT_FLOOR, SPLIT_STRIPS,
    resolve, resolveGuarded, readSplitState, rows,
};