'use strict';
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const dump = (m, label) => {
    console.log(label);
    m.screen().slice(0, 5).forEach((l, i) => console.log('  [' + i + '] ' + JSON.stringify(l)));
};
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    dump(machine, 'ALPHA:');
    machine.openFile('DSK1.BETA');
    dump(machine, 'BETA:');
    machine.openFile('DSK1.ALPHA');
    dump(machine, 'ALPHA again:');
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);