'use strict';
// Post-mortem memory peek after the bank-9 engine crash.
// The crash screen halts the CPU but the emulator keeps running, so
// memory is still readable. We inspect:
//   - the runtime kbscan stub at >3138 (was the reloc copy correct?)
//   - the farjump stack around >B000 (what frames are pending?)
//   - >7F88 as mapped at crash time (bank 9 should show vec.1 = >6004)
//   - scratchpad engine state >8342->836C
const config = require('./harness/config.cjs');
const {createMachine} = require('./harness/machine.cjs');

(async () => {
    const machine = createMachine({mode: '3080', boot: false});
    machine.loadCartridge(config.imagePath('3080'));
    machine.run(60); // let it boot into the crash (if it does)

    const dump = (addr, n, label) => {
        const words = [];
        for (let i = 0; i < n; i += 2) words.push(machine.peek16(addr + i).toString(16).padStart(4, '0'));
        console.log(`${label} @>${addr.toString(16).toUpperCase()}: ${words.join(' ')}`);
    };

    // Runtime stub copy at >3138 (kbscan, XORG execution address).
    dump(0x3138, 32, 'kbscan stub (RAM >3138)');
    // Farjump stack: tv.fj.stackpnt lives in the tv struct; peek the
    // stack region itself just below >B000.
    dump(0xB000 - 32, 32, 'farjump stack region (just below >B000)');
    // Vector table as currently mapped (crash screen says ROM#9).
    dump(0x7F88, 8, 'vector table @>7F88 (mapped bank)');
    // Engine scratchpad state.
    dump(0x8342, 44, 'engine state >8342->836A');
    // The ROM placement of the stub: >721A as seen through the mapped
    // bank window is only meaningful if bank 0 were mapped; skip.
    process.exit(0);
})().catch(e => { console.error('ERROR:', e.message); process.exit(2); });
