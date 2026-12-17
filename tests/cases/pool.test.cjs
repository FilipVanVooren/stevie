'use strict';
// The SAMS page pool (stage M0, src/modules/sams.pool.asm) replaces the
// static editor-range bump with a run-list allocator: a free-run list in
// the idx.struct tail (>a608), first-fit allocation with splitting, and
// coalescing on free. The file loader (fh.file.read.edb) allocates the
// buffer's pages through the pool; edb.clear.sams (new file) returns them.
//
// M0 keeps the resident growth path (edb.hipage.alloc, RAM) on its bump
// pointer - it cannot reach bank 6 without spending bytes bank 1 does not
// have. The pool stays consistent through resync: every pool operation
// rebuilds the free run from the current buffer top (@edb.sams.hipage)
// first, so pages grown by the resident path are absorbed before the next
// alloc/free. sams.pool.alloc also advances the buffer top, which keeps
// the resync fresh during a load.
//
// These cases watch the pool struct directly (peek16) across the load /
// new-file / reload cycle, and - via poke16 - simulate the resident bump
// path to prove the resync absorbs a buffer grown without the pool.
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
//   +0 runcnt, +2 free.cnt, +4 runs[0].start, +6 runs[0].len
const POOL_RUNCNT   = 0xa608;
const POOL_FREECNT  = 0xa60a;
const POOL_RUNSTART = 0xa60c;
const POOL_RUNLEN   = 0xa60e;
// edb.sams.hipage (edb.struct @>a500 + 28): the buffer's top page.
const EDB_HIPAGE    = 0xa51c;
const POOL_BASE     = 0x41;    // sams.pool.base - first pool page
const POOL_LAST     = 0xf2;    // last pool page (>f3->ff reserved for TI-Basic dumps)
const POOL_FULL     = 178;     // sams.pool.count - pages in the pool (>41->f2)

function poolState(machine) {
    return {
        runcnt:   machine.peek16(POOL_RUNCNT),
        freecnt:  machine.peek16(POOL_FREECNT),
        runStart: machine.peek16(POOL_RUNSTART),
        runLen:   machine.peek16(POOL_RUNLEN),
        hipage:   machine.peek16(EDB_HIPAGE),
    };
}

/**
 * The M0 invariants, which must hold after every pool operation:
 * one run, whose length equals freecnt and starts exactly above the
 * buffer top (the resync rebuilds it from @edb.sams.hipage).
 */
function assertPoolInvariants(machine, what) {
    const p = poolState(machine);
    assert.equal(p.runcnt, 1, `${what}: the run list must hold one run`);
    assert.equal(p.runLen, p.freecnt,
                 `${what}: the run length must equal freecnt`);
    assert.equal(p.runStart, Math.max(POOL_BASE, p.hipage + 1),
                 `${what}: the free run must start above the buffer top`);
    assert.equal(p.freecnt, POOL_LAST - p.hipage,
                 `${what}: freecnt must track the buffer top`);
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

test('loading a multi-page file allocates pool pages and keeps the run list consistent', () => {
    const machine = boot({BIG: bigFile()});
    machine.openFile('DSK1.BIG');
    const p = assertPoolInvariants(machine, 'after load');
    assert.ok(p.hipage > POOL_BASE,
              'the loader must have allocated at least one pool page');
    assert.ok(p.freecnt < POOL_FULL,
              'freecnt must be below the full pool after a multi-page load');
});

test('new file returns the pool pages and restores the full pool', () => {
    const machine = boot({BIG: bigFile()});
    machine.openFile('DSK1.BIG');
    newFile(machine);
    const p = assertPoolInvariants(machine, 'after new file');
    assert.equal(p.freecnt, POOL_FULL,
                 'the whole pool must be free again after new file');
    assert.equal(p.runStart, POOL_BASE,
                 'the free run must start at the pool base');
    assert.equal(p.hipage, POOL_BASE - 1,
                 'the buffer must restart at its base page');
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
    assert.equal(second.runStart, first.runStart,
                 'the free run must sit at the same place after a reload');
});

test('a buffer grown without the pool is resynced before the next pool operation', () => {
    const machine = boot({BIG: bigFile()});
    machine.openFile('DSK1.BIG');
    const before = poolState(machine);
    // Simulate the resident bump path (edb.hipage.alloc): it grows the
    // buffer top without touching the pool. The next pool operation -
    // here the new file's free - must resync from the grown top first,
    // so the freed prefix still matches the run exactly and coalesces.
    machine.poke16(EDB_HIPAGE, before.hipage + 2);
    newFile(machine);
    const p = assertPoolInvariants(machine, 'after new file following a bump');
    assert.equal(p.freecnt, POOL_FULL,
                 'the resynced free must still restore the full pool');
    assert.equal(p.hipage, POOL_BASE - 1,
                 'the buffer must restart at its base page');
});