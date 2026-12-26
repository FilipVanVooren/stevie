'use strict';
// Per-frame @wyx trace across digit-switch / ENTER-switch / carve.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const {screenRows} = require(H + '/screen.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const disk = require(H + '/disk.cjs');

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const WYX = symbolAddress('wyx');
const SLOT = symbolAddress('edb.slot.num');
const hx = (n) => '>' + (n & 0xffff).toString(16).padStart(4, '0');

let last = null;
function trace(machine, n, label) {
    for (let i = 0; i < n; i++) {
        machine.run(1);
        const w = machine.peek16(WYX), s = machine.peek16(SLOT);
        const cur = `wyx=${hx(w)} slot=${s}`;
        if (cur !== last) { console.log(`  ${label}+${i}: ${cur}`); last = cur; }
    }
}

try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');       // BETA active (#2)
    machine.alphaLock(true).type('X').run(30);
    last = null;
    trace(machine, 12, 'editor  ');

    console.log('== ^K, digit 1 (switch to ALPHA, in use) ==');
    machine.combo('ctrl+k').run(40);
    console.log('  dialog open:', screenRows(machine).join('\n').includes('Open buffers'));
    last = null;
    machine.type('1');                    // keypress + default frames
    trace(machine, 40, 'digit1  ');

    console.log('== ^K, ENTER (switch back to BETA #2) ==');
    machine.combo('ctrl+k').run(40);
    last = null;
    machine.press('down');                // select #2 (BETA)
    machine.press('enter');
    trace(machine, 40, 'enter   ');

    console.log('== ^K, digit 3 (free slot -> carve New file) ==');
    machine.combo('ctrl+k').run(40);
    last = null;
    machine.type('3');
    trace(machine, 40, 'carve   ');
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);