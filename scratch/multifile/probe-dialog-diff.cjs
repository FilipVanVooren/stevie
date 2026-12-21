'use strict';
// Differential experiments on the buffer-dialog ENTER path:
//   A: default selection (row 0 = ALPHA) + ENTER
//   B: digit '2' (select BETA) + ENTER
//   C: FCTN+X once (select BETA) + ENTER
//   D: digit '1' (select ALPHA) + ENTER
// Each run boots fresh, opens all three files, then varies the selection.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

function slotNames(m) {
    const ram = m.memory().sams.ram;
    const base = 0x1f000 + 8;
    const u16 = (slot, off) => (ram[base + slot * 256 + off] << 8) | ram[base + slot * 256 + off + 1];
    const name = (slot) => {
        let s = '';
        const len = ram[base + slot * 256 + 38];
        for (let i = 0; i < len; i++) s += String.fromCharCode(ram[base + slot * 256 + 39 + i]);
        return s || '-';
    };
    const rows = [];
    for (let i = 0; i < 5; i++) {
        rows.push(`#${i + 1}=${u16(i, 248) === 0xffff ? name(i) : '(free)'}`);
    }
    return rows.join(' ');
}

function run(label, selectKeys) {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    // open the buffer dialog
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    if (selectKeys) {
        for (const k of selectKeys) {
            if (k.startsWith("'")) machine.type(k.slice(1, -1)).run(30);
            else machine.press(k).run(30);
        }
        machine.run(30);
    }
    machine.press('enter').run(200);
    machine.run(60);
    const top = (machine.screen()[0] || '').trimEnd();
    console.log(`${label}: slot.num=${machine.peek16(symbolAddress('edb.slot.num'))} top=${JSON.stringify(top.slice(0, 40))}`);
    console.log('   slots: ' + slotNames(machine));
}

try {
    run('A default (row0=ALPHA)', null);
    run("B digit '2'           ", ["'2'"]);
    run('C fctn+x once (BETA) ', ['down']);
    run("D digit '1' (ALPHA)  ", ["'1'"]);
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
