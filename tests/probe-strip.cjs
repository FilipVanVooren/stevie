'use strict';
const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const config = require('./harness/config.cjs');
const {cellColors} = require('./harness/screen.cjs');

function strip(machine, r) {
    const out = [];
    for (let c = 0; c < machine.cols; c++) {
        const cc = cellColors(machine, r, c);
        out.push(cc.ink === 1 && cc.paper === 14 ? 'B' : '.');
    }
    return out.join('');
}

(async () => {
    const machine = bootStevie({mode: config.DEFAULT_MODE, disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({STEVCFG: ['history = on'],
                                      AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']})}});
    for (const n of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(n);
    machine.press('f9').run(10).type('f').run(10).type('h').run(40);
    console.log('open  row2:', strip(machine, 2));
    console.log('open  row3:', strip(machine, 3));
    machine.press('down').run(60);
    console.log('down  row2:', strip(machine, 2));
    console.log('down  row3:', strip(machine, 3));
    console.log('down  row4:', strip(machine, 4));
    machine.press('up').run(60);
    console.log('up    row2:', strip(machine, 2));
    console.log('up    row3:', strip(machine, 3));
    process.exit(0);
})();