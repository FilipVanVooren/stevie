'use strict';
// Probe: buffer dialog digit-on-free-slot (edb.file.enter) - before/after state.
const path = require('node:path');
const ROOT = path.resolve(__dirname, '..', '..');
const {bootStevie} = require(path.join(ROOT, 'tests', 'harness', 'stevie.cjs'));
const disk = require(path.join(ROOT, 'tests', 'harness', 'disk.cjs'));

function hex(n, w) { return '>' + n.toString(16).toUpperCase().padStart(w || 4, '0'); }

async function run() {
    const machine = bootStevie({mode: process.argv[2] || '3080',
        disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA: ['ALPHA LINE ONE'], BETA: ['BETA LINE ONE']})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);

    const m = machine;
    const u16 = (addr) => (m.peek8(addr) << 8) | m.peek8(addr + 1);
    const dumpWords = (tag, base, count) => {
        const words = [];
        for (let i = 0; i < count; i++) words.push(hex(u16(base + 2 * i)));
        console.log(`${tag} @${hex(base)}: ${words.join(' ')}`);
    };
    console.log('=== BEFORE digit ===');
    console.log('marker @a04a =', JSON.stringify(String.fromCharCode(m.peek8(0xa04a) || 0x20)));
    dumpWords('tv a220', 0xa220, 8);
    dumpWords('value stack a800', 0xa800, 8);
    dumpWords('value stack a8f0', 0xa8f0, 8);

    machine.type('3').run(120);

    console.log('=== AFTER digit ===');
    const screen = m.screen();
    for (let i = 0; i < 3 && i < screen.length; i++) {
        if (screen[i]) console.log(`[${i}] ${screen[i].replace(/\s+$/, '')}`);
    }
    console.log('marker @a04a =', JSON.stringify(String.fromCharCode(m.peek8(0xa04a) || 0x20)));
    // Snapshot taken at the .nosave convergence (before the first pool call)
    dumpWords('snap struct a220', 0xff7c, 8);
    dumpWords('snap vstack a8f0', 0xff8c, 8);
    dumpWords('tv a220', 0xa220, 8);
    dumpWords('value stack a800', 0xa800, 8);
    dumpWords('value stack a8f0', 0xa8f0, 8);
    process.exit(0);
}
run().catch((e) => { console.error(e); process.exit(1); });
