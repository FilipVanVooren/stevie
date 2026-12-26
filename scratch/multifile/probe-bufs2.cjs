'use strict';
// Clean check of the buffer dialog (M2.2b): open 3 files, navigate to
// the dialog (FCTN+9 main menu -> f file menu -> b buffers), dump the
// screen, then exercise move/digit-jump/ENTER-switch.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const SLOT = symbolAddress('edb.slot.num');
const DIALOG = symbolAddress('cmdb.dialog');
const VAR = symbolAddress('cmdb.dialog.var');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
const st = (m) => 'slot=' + m.peek16(SLOT) + ' dialog=' + m.peek16(DIALOG) + ' var=' + m.peek16(VAR);
function dump(m, tag, n = 16) {
    console.log('=== ' + tag + ' (' + st(m) + ') ===');
    const rows = m.screen();
    for (let i = 0; i < Math.min(n, rows.length); i++) {
        if (rows[i].trim()) console.log(String(i).padStart(2) + '| ' + rows[i]);
    }
}
function hex(m, base, n) {
    let bytes = [];
    for (let i = 0; i < n; i++) bytes.push(m.peek8(base + i));
    return 'len=' + bytes[0] + '  ' + JSON.stringify(bytes.slice(1).map(b => (b >= 32 && b < 127) ? String.fromCharCode(b) : '<' + b.toString(16) + '>').join(''));
}
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    console.log('after 3 opens: ' + st(machine));
    machine.press('esc').run(30);      // FCTN+9 -> main menu
    machine.type('f').run(30);         // f -> file menu
    machine.type('b').run(60);         // b -> buffer dialog
    dump(machine, 'buffer dialog');
    const ROW = 0xa3c5;   // edb.diag.rowbuf = fb.free
    const RB = 0xa100;    // rambuf
    console.log('rowbuf     ' + hex(machine, ROW, 49));
    console.log('rambuf+24  ' + hex(machine, RB + 24, 24));
    console.log('rambuf+32  ' + hex(machine, RB + 32, 24));
    // Move the selection down twice (FCTN+X), then digit-jump to #1
    machine.press('down').run(20);
    machine.press('down').run(20);
    dump(machine, 'after 2x fctn+x', 6);
    machine.type('1').run(20);
    dump(machine, 'after digit 1', 6);
    // ENTER: switch to the selected buffer (slot #1 = ALPHA)
    machine.press('enter').run(120);
    dump(machine, 'after ENTER (switch)', 30);
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
