'use strict';
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const SLOT = symbolAddress('edb.slot.num');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
const st = (m) => 'slot=' + m.peek16(SLOT);
function dump(m, tag) {
    console.log('=== ' + tag + ' (' + st(m) + ') ===');
    const rows = m.screen();
    for (let i = 0; i < rows.length; i++) {
        if (rows[i].trim()) console.log(String(i).padStart(2) + '| ' + rows[i]);
    }
}
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    console.log('1 open ALPHA   : ' + st(machine));
    machine.openFile('DSK1.BETA');
    console.log('2 open BETA    : ' + st(machine));
    machine.press('f9').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.peek16(0xa018);  // touch outparm1 - no-op
    machine.type('b').run(60);
    dump(machine, 'buffer dialog');
    const ROW = 0xa3c5;               // edb.diag.rowbuf = fb.free
    const FPRE = 0xb8b8;              // txt.bufs.fpre (dialog page)
    const RB = 0xa100;                // rambuf
const RB5 = 0xa118;               // rambuf+24 (footer)
const RB7 = 0xa02c;               // uint16.unpacked
const RB8 = 0xa130;               // rambuf+48
const RB6 = 0xa120;               // rambuf+32 (command)
const RB2 = 0xa108;               // rambuf after '207'
const RB3 = 0xa110;               // rambuf after '207'+4
const RB4 = 0xa116;               // rambuf[22..]
    for (const [tag, base, n] of [['rowbuf', ROW, 49], ['rambuf', 0xa100, 24], ['fpre>page', FPRE, 12], ['rambuf', RB, 24], ['rb+8', RB2, 12], ['rb+16', RB3, 8], ['rb+22', RB4, 2], ['footer', RB5, 24], ['cmd', RB6, 12], ['unpack', RB7, 8], ['rb+48', RB8, 8]]) {
        let bytes = [];
        for (let i = 0; i < n; i++) bytes.push(machine.peek8(base + i));
        console.log(tag.padEnd(11) + ' len=' + bytes[0] + '  ' + JSON.stringify(bytes.slice(1).map(b => (b >= 32 && b < 127) ? String.fromCharCode(b) : '<' + b.toString(16) + '>').join('')));
    }
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
