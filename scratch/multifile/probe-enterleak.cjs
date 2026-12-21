'use strict';
// Does ENTER (switch via edk.act.cmdb.load) leave @cmdb.dialog set to
// id.dialog.bufs? If so, dialog-scoped keys (FCTN E/X, digits - and after
// M2.4b, F6) keep dispatching to the hidden buffer dialog.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const DIALOG = symbolAddress('cmdb.dialog');
const SLOT = symbolAddress('edb.slot.num');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    // Open the buffer dialog: FCTN+9 (main menu), f (file menu), b (buffers)
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    console.log('dialog open : cmdb.dialog=' + machine.peek16(DIALOG).toString(16) + ' slot=' + machine.peek16(SLOT));
    machine.press('enter').run(120);
    console.log('after ENTER : cmdb.dialog=' + machine.peek16(DIALOG).toString(16) + ' slot=' + machine.peek16(SLOT));
    // If the dialog id leaked, FCTN E/X still paints the selection bar onto
    // the (hidden) dialog rows - check the screen for the color bar side effect.
    machine.press('up').run(30);   // fctn E = dialog.bufs.key.up
    console.log('after fctn E: line2=' + JSON.stringify(machine.screen()[2]));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
