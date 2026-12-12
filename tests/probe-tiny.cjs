'use strict';
const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const config = require('./harness/config.cjs');
const {cellColors} = require('./harness/screen.cjs');

function cells(machine, r, from, to) {
    const out = [];
    for (let c = from; c <= to; c++) {
        const cc = cellColors(machine, r, c);
        out.push((cc.ink === 1 && cc.paper === 14) ? 'B' : '.');
    }
    return out.join('');
}

(async () => {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({STEVCFG: ['history = on'],
                                      AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']})}});
    for (const n of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(n);
    machine.press('f9').run(10).type('f').run(10).type('h').run(40);
    console.log('open  row2 col0-7:', cells(machine, 2, 0, 7), '(entry0 selected)');
    machine.press('down').run(60);
    console.log('down  row3 col0-7:', cells(machine, 3, 0, 7), '(entry1 selected)');
    machine.press('down').run(60);
    console.log('down2 row4 col0-7:', cells(machine, 4, 0, 7), '(entry2 selected)');
    process.exit(0);
})();