'use strict';
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const DIRTY = symbolAddress('edb.dirty');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const show = (m, label) => {
    console.log(label + ' dirty=' + m.peek16(DIRTY));
    m.screen().slice(0, 4).forEach((l, i) => console.log('   [' + i + '] ' + JSON.stringify(l)));
};
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    show(machine, 'A: after open    ');
    machine.alphaLock(true);
    machine.type('MARKERXYZ');
    show(machine, 'B: after type    ');
    machine.run(40);
    show(machine, 'C: after run40   ');
    machine.press('left').run(10);
    machine.type('ABC');
    show(machine, 'D: after left+ABC');
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);