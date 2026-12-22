'use strict';
// M2.5 probe 3: full RAM-state capture around the quit trigger, to find
// where the composed message gets corrupted and why the gate still quits.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

function hex(b) { return '[' + b.toString(16) + ']'; }
function dumpRam(m, tag, base, n) {
    let s = '';
    for (let i = 0; i < n; i += 16) {
        let row = i.toString(16).padStart(2, '0') + ': ';
        for (let j = 0; j < 16; j++) {
            const b = m.peek8(base + i + j);
            row += (b >= 32 && b < 127) ? String.fromCharCode(b) : '.';
        }
        s += row + '\n';
    }
    console.log('--- ' + tag + ' ---\n' + s);
}
function word(m, addr) { return (m.peek8(addr) << 8) | m.peek8(addr + 1); }
function dumpState(m, tag) {
    console.log('=== ' + tag + ' ===');
    console.log('outparm1 (a018) = ' + hex(word(m, 0xa018)) + ' (' + word(m, 0xa018) + ')');
    console.log('parm2    (a01a) = ' + hex(word(m, 0xa01a)));
    console.log('edb.dirty(a506) = ' + hex(word(m, 0xa506)));
    console.log('cmdb.dialog(a71e) = ' + hex(word(m, 0xa71e)));
    console.log('cmdb.paninfo(a728) = ' + hex(word(m, 0xa728)));
    console.log('cmdb.panhead(a722) = ' + hex(word(m, 0xa722)));
    console.log('rambyte a120 = ' + hex(m.peek8(0xa120)));
    const rows = m.screen();
    for (let i = 20; i < rows.length; i++) {
        if (rows[i].trim()) console.log(String(i).padStart(2) + '| ' + rows[i]);
    }
}
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER');       // ALPHA dirty (resident)
    machine.openFile('DSK1.BETA');               // switch: ALPHA snapshot dirty
    machine.type('MARK');                        // BETA dirty (resident)
    machine.openFile('DSK1.GAMMA');              // GAMMA clean+active
    dumpState(machine, 'before trigger');
    dumpRam(machine, 'rambuf before', 0xa100, 64);
    machine.press('quit').run(60);               // FCTN+= -> edk.act.quit
    dumpState(machine, 'after trigger');
    dumpRam(machine, 'rambuf after', 0xa100, 96);
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
