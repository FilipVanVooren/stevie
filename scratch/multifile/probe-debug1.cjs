'use strict';
// Debug: step through the failing open-BETA-after-type sequence, dumping
// the screen + a few state words after every keystroke group.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const SLOT = symbolAddress('edb.slot.num');
const DIRTY = symbolAddress('edb.dirty');
const ROWDIRTY = 0xa30a;            // fb.row.dirty (fb.struct+10, fb at >a300)
const DIALOG = symbolAddress('cmdb.dialog');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const st = (m) => 'slot=' + m.peek16(SLOT) + ' dirty=' + m.peek16(DIRTY) +
                  ' rowdirty=' + m.peek16(ROWDIRTY) + ' dialog=' +
                  (DIALOG === null ? '?' : m.peek16(DIALOG));
function dump(tag, m) {
    console.log('--- ' + tag + ' : ' + st(m));
    const s = m.screen();
    for (let i = 20; i < 30 && i < s.length; i++) console.log(String(i).padStart(2) + ' |' + s[i]);
}
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    dump('open ALPHA', machine);
    machine.alphaLock(true).type('MARKERXYZ');
    dump('typed MARKER', machine);
    machine.combo('ctrl+o').run(20);
    dump('after ctrl+o', machine);
    machine.press('f3').run(5);
    dump('after f3', machine);
    machine.type('DSK1.BETA').run(5);
    dump('after type name', machine);
    machine.press('enter');
    machine.run(30);
    dump('after enter', machine);
    machine.run(200);
    dump('after settle', machine);
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
