'use strict';
// One-off runtime probe: does typing '3' on a free slot actually carve a
// new file there, and is resident state intact afterward? Not a suite case.
const {bootStevie} = require('../../tests/harness/stevie.cjs');
const disk = require('../../tests/harness/disk.cjs');
const config = require('../../tests/harness/config.cjs');
const {symbolAddress} = require('../../tests/harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];

function fcb(machine, slot) {
    const ram = machine.memory().sams.ram;
    const base = 0x1f000 + 8 + slot * 256;
    const u16 = (off) => (ram[base + off] << 8) | ram[base + off + 1];
    return {state: u16(248), txstart: u16(238), txlen: u16(240),
            ixstart: u16(244), ixlen: u16(246)};
}

const machine = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
machine.openFile('DSK1.ALPHA');   // #1
machine.openFile('DSK1.BETA');   // #2 (active)

const snapBefore = [0, 1, 2].map((i) => ({slot: i, ...fcb(machine, i)}));

// Open the buffer dialog and address the free slot #3.
machine.press('esc').run(30);
machine.type('f').run(30);
machine.type('b').run(60);
machine.waitForText('Open buffers');
machine.type('3').run(60);       // free slot -> carve + activate

const out = {
    screen: machine.screen(),
    slots: [],
};
for (let i = 0; i < 10; i++) out.slots.push({slot: i, ...fcb(machine, i)});
out.slotNumWord = machine.peek16(symbolAddress('edb.slot.num'));
out.countWord = (() => { try { return machine.peek16(symbolAddress('edb.table.count')); } catch { return null; } })();
out.freecnt = (() => { try { return machine.peek16(symbolAddress('sams.pool.free.cnt')); } catch { return null; } })();

console.log(JSON.stringify(out, null, 2).slice(0, 6000));
