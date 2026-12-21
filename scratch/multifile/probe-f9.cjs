'use strict';
// Why does F9 no longer close the buffer dialog?
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const DIALOG = symbolAddress('cmdb.dialog');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    console.log('dialog open : cmdb.dialog=' + machine.peek16(DIALOG).toString(16));
    machine.type('2').run(20);
    console.log('after digit : cmdb.dialog=' + machine.peek16(DIALOG).toString(16) + ' line3=' + JSON.stringify(machine.screen()[3]));
    machine.press('esc').run(60);
    console.log('after F9    : cmdb.dialog=' + machine.peek16(DIALOG).toString(16));
    for (let i = 0; i < 6; i++) console.log('  row' + i + '=' + JSON.stringify(machine.screen()[i]));
    machine.run(200);
    console.log('settled    : cmdb.dialog=' + machine.peek16(DIALOG).toString(16));
    for (let i = 0; i < 6; i++) console.log('  row' + i + '=' + JSON.stringify(machine.screen()[i]));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
