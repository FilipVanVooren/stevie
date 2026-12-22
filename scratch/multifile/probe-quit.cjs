'use strict';
// M2.5 survey: what does the current unsaved-changes gate look like on
// screen, and what happens on each key while it is up?
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];

function sym(m, name) {
    const a = symbolAddress(name);
    if (a === null || a === undefined) return '<?>';
    return '0x' + m.peek16(a).toString(16);
}
function dump(m, tag) {
    console.log('--- ' + tag + ' ---');
    console.log('dialog=' + sym(m, 'cmdb.dialog') +
                ' action.ptr=' + sym(m, 'cmdb.action.ptr') +
                ' paninfo=' + sym(m, 'cmdb.paninfo') +
                ' panhint=' + sym(m, 'cmdb.panhint'));
    const lines = m.screen();
    lines.forEach((l, i) => { if (l && l.trim()) console.log(String(i).padStart(2) + '| ' + l); });
}

try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER');       // ALPHA dirty
    dump(machine, 'after typing (editor view)');

    machine.press('quit').run(60);               // FCTN+= -> edk.act.quit
    dump(machine, 'after quit trigger (dirty active)');

    machine.press('f6').run(60);                // proceed?
    dump(machine, 'after F6');

    machine.press('esc').run(60);               // cancel?
    dump(machine, 'after F9');
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
