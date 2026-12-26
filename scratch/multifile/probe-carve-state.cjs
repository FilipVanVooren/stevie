'use strict';
// Decisive runtime diagnostic: capture the pool bitmap + all FCB slot run
// records BEFORE and AFTER typing '3' on a free slot, to see exactly what the
// carve path does to resident pool/table state. Not a suite case.
const {bootStevie} = require('../../tests/harness/stevie.cjs');
const disk = require('../../tests/harness/disk.cjs');
const config = require('../../tests/harness/config.cjs');
const {symbolAddress} = require('../../tests/harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];

// Resident RAM words we care about.
function rd(machine, addr, n = 16) {           // n words
    const out = [];
    for (let i = 0; i < n; i++) out.push('>' + machine.peek16(addr + 2 * i).toString(16));
    return out.join(' ');
}

// The pool bitmap: one byte per page at sams.pool.bitmap (>a60a), 211 pages.
function dumpBitmap(machine) {
    const base = symbolAddress('sams.pool.bitmap');
    const m = machine.memory();
    const ram = m && m.sams && m.sams.ram ? null : null;   // bitmap is RESIDENT RAM, not SAMS
    return base;
}

// Full FCB-table snapshot via the raw SAMS array (table lives on SAMS page >1f).
function fcbDump(machine) {
    const ram = machine.memory().sams.ram;
    const rows = [];
    for (let slot = 0; slot < 10; slot++) {
        const b = 0x1f000 + 8 + slot * 256;
        const u16 = (off) => (ram[b + off] << 8) | ram[b + off + 1];
        rows.push({
            slot,
            state: u16(248), txstart: u16(238), txlen: u16(240), txend: u16(242),
            ixstart: u16(244), ixlen: u16(246),
        });
    }
    return rows;
}

function residentWords(machine) {
    const addrOf = (name) => {
        const a = symbolAddress(name);
        return a === null ? null : a;
    };
    const out = {};
    for (const name of ['sams.pool.free.cnt', 'edb.tbl.count', 'edb.tbl.cur', 'edb.slot.num', 'edb.sams.page']) {
        const a = addrOf(name);
        out[name] = a === null ? 'MISSING' : '>' + machine.peek16(a).toString(16);
    }
    return out;
}

const machine = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
machine.openFile('DSK1.ALPHA');   // #1
machine.openFile('DSK1.BETA');   // #2 (active)

const before = {words: residentWords(machine), fcb: fcbDump(machine)};

machine.press('esc').run(30);
machine.type('f').run(30);
machine.type('b').run(60);
machine.waitForText('Open buffers');
machine.type('3').run(90);       // free slot -> carve + activate

const after = {words: residentWords(machine), fcb: fcbDump(machine)};
const screen = machine.screen().map((r) => r.trimEnd()).filter((r) => r.length);

console.log(JSON.stringify({before, after, screen}, null, 2));

// Extra: dump the bitmap region (resident RAM >a60a, 211 bytes) before/after.
