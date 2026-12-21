'use strict';
// Sample the PC after F9 - is the machine stuck, and where?
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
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
    machine.press('esc').run(10);
    for (let i = 0; i < 5; i++) {
        machine.run(30);
        const cpu = machine.cpu();
        console.log('sample ' + i + ': pc=' + cpu.pc.toString(16) + ' wp=' + cpu.wp.toString(16) +
                    ' dialog=' + machine.peek16(symbolAddress('cmdb.dialog')).toString(16) +
                    ' visible=' + machine.peek16(symbolAddress('cmdb.visible')).toString(16));
    }
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
