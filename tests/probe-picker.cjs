'use strict';
const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const config = require('./harness/config.cjs');
const {cellColors} = require('./harness/screen.cjs');
const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

const W = 40;
function colors(machine, r) {
    const out = [];
    for (let c = 0; c < W; c++) {
        const cc = cellColors(machine, r, c);
        out.push(cc.ink === 1 && cc.paper === 14 ? 'B' : (cc.ink === 15 && cc.paper === 4 ? '.' : `${cc.ink}${cc.paper}`));
    }
    return out.join('');
}

(async () => {
    const machine = bootStevie({mode, disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({STEVCFG: ['history = on'],
                                      AAA: ['FIRST'], BBB: ['SECOND'], CCC: ['THIRD']})}});
    for (const n of ['DSK1.AAA', 'DSK1.BBB', 'DSK1.CCC']) machine.openFile(n);
    machine.press('f9').run(10).type('f').run(10).type('h').run(40);
    const rows = 12;
    for (let r = 0; r < rows; r++) {
        console.log(String(r).padStart(2), JSON.stringify((machine.screen()[r]||'').slice(0,14)), colors(machine, r));
    }
    machine.press('down').run(60);
    console.log('--- after DOWN ---');
    for (let r = 0; r < rows; r++) {
        console.log(String(r).padStart(2), JSON.stringify((machine.screen()[r]||'').slice(0,14)), colors(machine, r));
    }
    process.exit(0);
})();