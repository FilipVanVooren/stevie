'use strict';
// Diagnose the failing M2.1 case "switching through the buffer dialog moves
// the tag with the slot": digit jump '2' + ENTER shows "DSK1.BETA (#4)".
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

const top = (m) => JSON.stringify((m.screen()[0] || '').trimEnd());

function dumpSlots(m, label) {
    const ram = m.memory().sams.ram;
    const base = 0x1f000 + 8; // slot 0
    const u16 = (slot, off) => (ram[base + slot * 256 + off] << 8) | ram[base + slot * 256 + off + 1];
    const name = (slot) => {
        // inline filename buffer at edb.struct+38 within the 222-byte image
        let s = '';
        const len = ram[base + slot * 256 + 38];
        for (let i = 0; i < len; i++) s += String.fromCharCode(ram[base + slot * 256 + 39 + i]);
        return s;
    };
    const rows = [];
    for (let i = 0; i < 4; i++) {
        rows.push(`slot${i}: state=${u16(i, 248).toString(16)} name=${JSON.stringify(name(i))}`);
    }
    console.log(label + ' -> ' + rows.join(' | '));
}

try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    console.log('after 3 opens: ' + top(machine));
    dumpSlots(machine, 'slots');
    // open the buffer dialog
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    console.log('dialog open:  ' + top(machine));
    // the command line should carry the selected slot's name
    console.log('cmdline:      ' + JSON.stringify((machine.screen()[1] || '').trimEnd()));
    machine.type('2').run(20);
    console.log("after '2':    " + top(machine));
    console.log("cmdline:      " + JSON.stringify((machine.screen()[1] || '').trimEnd()));
    dumpSlots(machine, 'slots');
    machine.press('enter').run(120);
    machine.run(60);
    console.log('after ENTER:  ' + top(machine));
    console.log('cmdline:      ' + JSON.stringify((machine.screen()[1] || '').trimEnd()));
    dumpSlots(machine, 'slots');
    // what does the resident mirror say?
    const {symbolAddress} = require(H + '/symbols.cjs');
    const addr = symbolAddress('edb.slot.num');
    console.log('edb.slot.num @' + addr.toString(16) + ' = ' + machine.peek16(addr));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
