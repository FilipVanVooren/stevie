'use strict';
// Sample the PC in healthy states vs the broken F9 state.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const pc = (m) => m.cpu().pc.toString(16);
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.run(100);
    console.log('boot idle     : pc=' + pc(machine));
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.run(60);
    console.log('editor idle   : pc=' + pc(machine));
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    machine.run(60);
    console.log('dialog idle   : pc=' + pc(machine));
    machine.type('2').run(20);
    machine.run(60);
    console.log('after digit   : pc=' + pc(machine));
    machine.press('esc').run(60);
    machine.run(60);
    console.log('after F9      : pc=' + pc(machine));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
