'use strict';
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const SLOT = symbolAddress('edb.slot.num');
const FREECNT = 0xa608;               // sams.pool.free.cnt
const HIPAGE = 0xa51c;                // edb.sams.hipage (resident bump)
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const st = (m) => 'slot=' + m.peek16(SLOT) + ' free=' + m.peek16(FREECNT) +
                  ' hipage=' + m.peek16(HIPAGE) + ' line1=' + JSON.stringify(m.screen()[1]);
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    console.log('1 open ALPHA   : ' + st(machine));
    machine.alphaLock(true).type('MARKERXYZ');
    console.log('2 typed MARKER : ' + st(machine));
    machine.openFile('DSK1.BETA');
    console.log('3 open BETA    : ' + st(machine));
    machine.openFile('DSK1.ALPHA');
    console.log('4 open ALPHA#2 : ' + st(machine));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);