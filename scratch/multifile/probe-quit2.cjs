'use strict';
// M2.5 probe: the quit gate must see EVERY dirty slot, not just the
// active one, and compose the numbered confirmation message.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

function peekStr(m, base, n) {
    const len = m.peek8(base);
    let s = '';
    for (let i = 1; i <= len && i <= n; i++) {
        const b = m.peek8(base + i);
        s += (b >= 32 && b < 127) ? String.fromCharCode(b) : '<' + b.toString(16) + '>';
    }
    return '[' + len + ']' + JSON.stringify(s);
}
function dump(m, tag) {
    console.log('=== ' + tag + ' ===');
    const rows = m.screen();
    for (let i = 0; i < rows.length; i++) {
        if (rows[i].trim()) console.log(String(i).padStart(2) + '| ' + rows[i]);
    }
}
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER');       // ALPHA dirty (resident)
    machine.openFile('DSK1.BETA');               // switch: ALPHA snapshot dirty
    machine.type('MARK');                        // BETA dirty (resident)
    machine.openFile('DSK1.GAMMA');              // GAMMA clean+active; ALPHA/BETA dirty in snapshots
    console.log('rambuf+32 before trigger: ' + peekStr(machine, 0xa120, 80));
    machine.press('quit').run(60);               // FCTN+= -> edk.act.quit
    dump(machine, 'after quit trigger (3 slots: 2 dirty)');
    console.log('rambuf+32 after trigger: ' + peekStr(machine, 0xa120, 80));
    // re-trigger from inside the confirm: resident flag still set -> reshow, no quit
    machine.press('quit').run(60);
    const rows = machine.screen();
    console.log('re-trigger row24: ' + JSON.stringify((rows[24] || '').trim()));
    // cancel path: ENTER opens the save flow? first check what keys do here
    machine.press('esc').run(60);               // F9 -> ??? (main menu today)
    dump(machine, 'after F9');
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
