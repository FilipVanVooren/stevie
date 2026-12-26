'use strict';
// The SAMS page pool (M1 step 4, src/modules/sams.pool.asm) tracks free
// pages with a byte-per-page bitmap in the idx.struct tail (>a60a): one
// RAM byte per pool page over the shared range >20->f2 (211 pages),
// 0 = free, >0 = allocated. sams.pool.init seeds the boot state at
// power-on (from sams.idx.clear's first-call branch): slot 0's index
// base page >20 and text base page >40 are allocated, leaving 209
// free (POOL_FULL). Each run starts at one page and grows through
// extend (4B per-file model - the 4A static >20->3f index reservation
// is gone). The file loader grows the text run page by page through
// sams.pool.extend (which marks the bitmap); edb.clear.sams (new file)
// returns the whole text run through sams.pool.free, which counts only
// the pages that were actually marked.
//
// The resident bump (edb.hipage.alloc) consumes pages inside the run
// WITHOUT marking them (4A single-file model - nothing else allocates
// them), and free counts only marked pages, so free.cnt stays exact
// across the load/new-file cycle instead of inflating.
//
// These cases watch the pool struct directly (peek8/peek16) across the
// boot / load / new-file / reload cycle, and - via poke16 - simulate the
// resident bump path to prove a buffer grown without the pool is handled
// correctly by the next free.
const test = require('node:test');
const assert = require('node:assert/strict');
const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Lines in the multi-page file: 400 x 80 chars ≈ 9 editor buffer pages. */
const LINES = 400;
function bigFile() {
    return Array.from({length: LINES}, (_, i) =>
        `L${String(i + 1).padStart(4, '0')} ${'x'.repeat(74)}`);
}

function boot(files = {}) {
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles(files), DSK2: disk.emptyDiskImage()}});
}

// Pool struct (equ.asm: sams.pool.edb @>a608 - the idx.struct tail):
//   +0 free.cnt, +2 bitmap (1 byte per pool page >20->f2)
const POOL_FREECNT = 0xa608;
const POOL_BITMAP  = 0xa60a;
// edb.sams.hipage (edb.struct @>a500 + 28): the buffer's top page.
const EDB_HIPAGE   = 0xa51c;
const POOL_BASE    = 0x20;    // sams.pool.base - first pool page
const POOL_COUNT   = 211;     // sams.pool.count - pages in the pool (>20->f2)
const TX_BASE      = 0x40;    // sams.tx.base - slot 0's text base page
const POOL_FULL    = 209;     // freecnt at boot / after new file (211 - 2)
const IX_LAST      = 0x20;    // index base - the only reserved index page (4B)

/** Bitmap byte for a SAMS page (0 = free, >0 = allocated). */
function bitmapByte(machine, page) {
    return machine.peek8(POOL_BITMAP + (page - POOL_BASE));
}
function isMarked(machine, page) {
    return bitmapByte(machine, page) !== 0;
}
/** Number of allocated pages in the bitmap. */
function markedCount(machine) {
    let n = 0;
    for (let i = 0; i < POOL_COUNT; i++) {
        if (machine.peek8(POOL_BITMAP + i) !== 0) n++;
    }
    return n;
}

function poolState(machine) {
    return {
        freecnt: machine.peek16(POOL_FREECNT),
        hipage:  machine.peek16(EDB_HIPAGE),
        marked:  markedCount(machine),
    };
}

/**
 * The M1 bitmap invariants, which must hold after every pool operation:
 *  - free.cnt equals the pool size minus the number of marked pages
 *    (the ledger is exact: extend marks, free unmarks only marked pages),
 *  - slot 0's index base page >20 stays reserved,
 *  - slot 0's text base page >40 stays allocated.
 */
function assertPoolInvariants(machine, what) {
    const p = poolState(machine);
    assert.equal(p.freecnt, POOL_COUNT - p.marked,
                 `${what}: free.cnt (${p.freecnt}) must equal pool count ` +
                 `(${POOL_COUNT}) minus marked pages (${p.marked})`);
    for (let page = POOL_BASE; page <= IX_LAST; page++) {
        assert.ok(isMarked(machine, page),
                  `${what}: index page >${page.toString(16)} must stay reserved`);
    }
    assert.ok(isMarked(machine, TX_BASE),
              `${what}: text base page >40 must stay allocated`);
    return p;
}

/** New file through the menus: F9 (main menu) -> f (File) -> n (New). */
function newFile(machine) {
    machine.press('f9').run(10);
    machine.waitForText('Main Menu', {timeout: 200});
    machine.type('f').run(10);
    machine.waitForText(/New\s+Open\s+Save/, {timeout: 200});
    machine.type('n').run(10);
    machine.waitForText(/New file/, {timeout: 500}); // top line after the reset
}

test('boot seeds the bitmap: index base and text base reserved, 209 free', () => {
    const machine = boot();
    const p = assertPoolInvariants(machine, 'at boot');
    assert.equal(p.freecnt, POOL_FULL,
                 'the pool must boot with 209 free pages');
    assert.equal(p.hipage, TX_BASE,
                 'the buffer must start at its base page');
    // Page >41 (the first growable text page) must be free at boot.
    assert.ok(!isMarked(machine, TX_BASE + 1),
              'the first growable text page must be free at boot');
});

test('loading a multi-page file marks the text run and keeps the ledger exact', () => {
    const machine = boot({BIG: bigFile()});
    machine.openFile('DSK1.BIG');
    const p = assertPoolInvariants(machine, 'after load');
    assert.ok(p.hipage > TX_BASE,
              'the loader must have grown the text run past the base page');
    assert.ok(p.freecnt < POOL_FULL,
              'freecnt must be below the full pool after a multi-page load');
    // Every text page from the base up to the top must be marked.
    for (let page = TX_BASE; page <= p.hipage; page++) {
        assert.ok(isMarked(machine, page),
                  `text page >${page.toString(16)} up to the top must be allocated`);
    }
});

test('new file returns the text run and restores the full pool', () => {
    const machine = boot({BIG: bigFile()});
    machine.openFile('DSK1.BIG');
    const loaded = assertPoolInvariants(machine, 'after load');
    newFile(machine);
    const p = assertPoolInvariants(machine, 'after new file');
    assert.equal(p.freecnt, POOL_FULL,
                 'the whole pool must be free again after new file');
    assert.equal(p.hipage, TX_BASE,
                 'the buffer must restart at its base page');
    // The growable text pages must be free again; the reserved ones stay.
    assert.ok(!isMarked(machine, TX_BASE + 1),
              'the first growable text page must be free after new file');
    assert.ok(isMarked(machine, IX_LAST),
              'the reserved index base must survive new file');
});

test('reloading after new file reuses the same pool pages', () => {
    const machine = boot({BIG: bigFile()});
    machine.openFile('DSK1.BIG');
    const first = assertPoolInvariants(machine, 'first load');
    newFile(machine);
    machine.openFile('DSK1.BIG');
    const second = assertPoolInvariants(machine, 'reload');
    assert.equal(second.freecnt, first.freecnt,
                 'the same pages must be reused after a free');
    assert.equal(second.hipage, first.hipage,
                 'the buffer must grow to the same top after a reload');
});

test('a buffer grown without the pool is handled correctly by the next free', () => {
    const machine = boot({BIG: bigFile()});
    machine.openFile('DSK1.BIG');
    const before = poolState(machine);
    // Simulate the resident bump path (edb.hipage.alloc): it grows the
    // buffer top WITHOUT marking the bitmap (4A single-file model). The
    // next pool operation - here the new file's free - counts only the
    // marked pages, so the unmarked grown pages are not double-counted
    // and free.cnt is restored exactly.
    machine.poke16(EDB_HIPAGE, before.hipage + 2);
    newFile(machine);
    const p = assertPoolInvariants(machine, 'after new file following a bump');
    assert.equal(p.freecnt, POOL_FULL,
                 'the free must restore the full pool even past unmarked pages');
    assert.equal(p.hipage, TX_BASE,
                 'the buffer must restart at its base page');
});