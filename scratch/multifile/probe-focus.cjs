'use strict';
// What is @tv.pane.focus while dialog.bufs is open, and does FCTN E/X
// actually move the selection (or hit the pane-scoped cursor-up entry)?
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const FOCUS = symbolAddress('tv.pane.focus');
const DIALOGVAR = symbolAddress('cmdb.dialog.var');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    console.log('dialog open : focus=' + machine.peek16(FOCUS) + ' var=' + machine.peek16(DIALOGVAR));
    machine.press('down').run(30);  // fctn X = dialog.bufs.key.down
    console.log('after fctn X: focus=' + machine.peek16(FOCUS) + ' var=' + machine.peek16(DIALOGVAR) + ' line3=' + JSON.stringify(machine.screen()[3]));
    machine.press('down').run(30);
    console.log('after fctn X: focus=' + machine.peek16(FOCUS) + ' var=' + machine.peek16(DIALOGVAR) + ' line4=' + JSON.stringify(machine.screen()[4]));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
