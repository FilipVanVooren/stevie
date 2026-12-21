'use strict';
// After the broken F9: does the machine still process keys at all?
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
    machine.press('esc').run(60);          // the broken F9
    const cmdlen = symbolAddress('cmdb.cmdlen');
    console.log('before typing : cmdlen=' + machine.peek16(cmdlen).toString(16) + ' pc=' + machine.cpu().pc.toString(16));
    machine.type('XYZ').run(60);
    console.log('after typing  : cmdlen=' + machine.peek16(cmdlen).toString(16) + ' pc=' + machine.cpu().pc.toString(16));
    machine.run(300);
    console.log('settled       : pc=' + machine.cpu().pc.toString(16) +
                ' dialog=' + machine.peek16(symbolAddress('cmdb.dialog')).toString(16) +
                ' visible=' + machine.peek16(symbolAddress('cmdb.visible')).toString(16));
    for (let i = 0; i < 4; i++) console.log('  row' + i + '=' + JSON.stringify(machine.screen()[i]));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
