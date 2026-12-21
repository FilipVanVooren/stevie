'use strict';
// Diagnose why the buffer dialog's digit-jump + ENTER duplicates the file
// into a fresh slot instead of deduping onto the already-open slot.
//
// Instrumented: after every step, dump the command-line buffer, the slot
// table (raw SAMS page >1f) and the resident mirrors.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

const HEX = (n) => '>' + n.toString(16);

function u16(m, addr) { return m.peek16(addr); }

/** The command buffer: [len byte MSB-aligned? plain?][chars...] at cmdb.cmdall. */
function dumpCmd(m, label) {
    const base = symbolAddress('cmdb.cmdall');
    // cmdb.cmdlen == cmdb.cmdall (same label): the length byte is the first
    // byte, then the chars. Read 82 bytes and show as text + hex.
    let s = '';
    const bytes = [];
    for (let i = 0; i < 82; i++) {
        const b = m.peek8(base + i);
        bytes.push(b);
        if (i === 0) { s += `[len=${b}]`; continue; }
        if (b >= 0x20 && b < 0x7f) s += String.fromCharCode(b);
        else s += '.';
    }
    console.log(label + ' cmd: ' + JSON.stringify(s));
}

function dumpSlots(m, label) {
    const ram = m.memory().sams.ram;
    const base = 0x1f000 + 8; // table header occupies the first 8 bytes
    const u16s = (slot, off) => (ram[base + slot * 256 + off] << 8) | ram[base + slot * 256 + off + 1];
    const name = (slot) => {
        let s = '';
        const len = ram[base + slot * 256 + 38];
        for (let i = 0; i < len; i++) s += String.fromCharCode(ram[base + slot * 256 + 39 + i]);
        return s;
    };
    const rows = [];
    for (let i = 0; i < 5; i++) {
        rows.push(`#${i + 1}(idx${i}):state=${u16s(i, 248).toString(16)},name=${JSON.stringify(name(i))}`);
    }
    console.log(label + ' slots: ' + rows.join(' '));
}

function dumpAll(m, label) {
    console.log('== ' + label);
    console.log('   top:  ' + JSON.stringify((m.screen()[0] || '').trimEnd()));
    console.log('   row1: ' + JSON.stringify((m.screen()[1] || '').trimEnd()));
    dumpCmd(m, '   ');
    const sn = symbolAddress('edb.slot.num');
    const tblcur = symbolAddress('edb.tbl.cur');
    console.log('   edb.slot.num=' + u16(m, sn) + '  edb.tbl.cur@' + HEX(tblcur) + '=' + HEX(u16(m, tblcur)));
}

try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    dumpAll(machine, 'after 3 opens');
    dumpSlots(machine, '  ');

    // open the buffer dialog: FCTN+9 (main menu), f (file menu), b (buffers)
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    dumpAll(machine, 'dialog open (selection = row 0 = ALPHA)');

    machine.type('2').run(20);
    dumpAll(machine, "after '2'");
    dumpSlots(machine, '  ');

    machine.press('enter').run(200);
    machine.run(60);
    dumpAll(machine, 'after ENTER');
    dumpSlots(machine, '  ');

    // What does the editor show now - whose content is on screen?
    console.log('screen rows 0..3:');
    for (let r = 0; r < 4; r++) console.log('  [' + r + '] ' + JSON.stringify((machine.screen()[r] || '').trimEnd()));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
