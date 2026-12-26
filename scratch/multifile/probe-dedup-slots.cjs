'use strict';
// Is the dedupe failure specific to the buffer dialog, or does re-opening
// an already-open file through the ^O dialog ALSO duplicate when the match
// lives in a slot other than idx 0?
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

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
    for (let i = 0; i < 5; i++) rows.push(`#${i + 1}=${u16(i, 248) === 0xffff ? name(i) : '(free)'}`);
    return rows.join(' ');
}

try {
    // E: ^O re-open of BETA (target idx1) while ALPHA... wait, active becomes
    // whichever opened last. Open ALPHA then BETA, then re-open BETA via ^O.
    let machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');   // idx0
    machine.openFile('DSK1.BETA');   // idx1 (active)
    machine.openFile('DSK1.BETA');   // re-open the ACTIVE file via ^O
    console.log('E ^O re-open active BETA: ' + slotNames(machine));

    // F: ^O re-open of BETA (idx1) while GAMMA (idx2) is active.
    machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');  // active = idx2
    machine.openFile('DSK1.BETA');  // target idx1, not active
    console.log('F ^O re-open BETA from GAMMA: ' + slotNames(machine));

    // G: buffer dialog, digit '3' (select GAMMA idx2), ENTER.
    machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.openFile('DSK1.GAMMA');
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    machine.type('3').run(30);
    machine.run(30);
    machine.press('enter').run(200);
    machine.run(60);
    console.log("G dialog '3' + ENTER: " + slotNames(machine));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
