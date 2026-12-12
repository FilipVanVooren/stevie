'use strict';
const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const config = require('./harness/config.cjs');
const {cellColors} = require('./harness/screen.cjs');

function cell(machine, r, c) {
    const cc = cellColors(machine, r, c);
    return (cc.ink === 1 && cc.paper === 14) ? 'B' : '.';
}

(async () => {
    const machine = bootStevie({mode: config.DEFAULT_MODE, disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({STEVCFG: ['history = on'],
                                      AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']})}});
    for (const n of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(n);
    machine.press('f9').run(10).type('f').run(10).type('h').run(40);
    console.log('open   row3 col0-3:', [0,1,2,3].map(c=>cell(machine,3,c)).join(''));
    machine.press('down');           // no run - immediate
    console.log('down+0 row3 col0-3:', [0,1,2,3].map(c=>cell(machine,3,c)).join(''));
    machine.run(2);
    console.log('down+2 row3 col0-3:', [0,1,2,3].map(c=>cell(machine,3,c)).join(''));
    machine.run(8);
    console.log('down+10 row3 col0-3:', [0,1,2,3].map(c=>cell(machine,3,c)).join(''));
    machine.run(50);
    console.log('down+60 row3 col0-3:', [0,1,2,3].map(c=>cell(machine,3,c)).join(''));
    process.exit(0);
})();