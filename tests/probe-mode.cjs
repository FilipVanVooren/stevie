'use strict';
const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const config = require('./harness/config.cjs');
const {cellColors} = require('./harness/screen.cjs');

function barStart(machine, r) {
    for (let c = 0; c < 20; c++) {
        const cc = cellColors(machine, r, c, {cols: machine.cols});
        if (cc.ink === 1 && cc.paper === 14) return c;
    }
    return -1;
}

async function run(mode) {
    const machine = bootStevie({mode, disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({STEVCFG: ['history = on'],
                                      AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']})}});
    for (const n of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(n);
    machine.press('f9').run(10).type('f').run(10).type('h').run(40);
    const open = barStart(machine, 2);
    machine.press('down').run(60);
    const down = barStart(machine, 3);
    machine.press('up').run(60);
    const up = barStart(machine, 2);
    console.log(`mode ${mode}: bar starts  open(row2)=${open}  afterDOWN(row3)=${down}  afterUP(row2)=${up}`);
    process.exit(0);
}
run(process.argv[2] || config.DEFAULT_MODE);