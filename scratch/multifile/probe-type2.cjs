'use strict';
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const assertions = require(H + '/assert.cjs');
const DIRTY = symbolAddress('edb.dirty');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const has = (m, s) => { try { assertions.screenContains(m, s); return true; } catch (e) { return false; } };
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKERXYZ');   // chained, exactly like the test
    console.log('after chained type: dirty=' + machine.peek16(DIRTY) + ' line1=' + JSON.stringify(machine.screen()[1]));
    console.log('screenContains(MARKERXYZ)? ' + has(machine, 'MARKERXYZ'));
    machine.openFile('DSK1.BETA');
    console.log('after BETA: top=' + JSON.stringify(machine.screen()[0]));
    machine.openFile('DSK1.ALPHA');
    console.log('back to ALPHA: line0=' + JSON.stringify(machine.screen()[0]) + ' line1=' + JSON.stringify(machine.screen()[1]));
    console.log('screenContains(MARKERXYZ)? ' + has(machine, 'MARKERXYZ'));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);