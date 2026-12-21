'use strict';
// Case B: close the active buffer - does the next slot activate?
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const SLOT = symbolAddress('edb.slot.num');
const FREECNT = symbolAddress('sams.pool.free.cnt');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const fcb = (m, s) => {
    const ram = m.memory().sams.ram;
    const b = 0x1f000 + 8 + s * 256;
    return {state: (ram[b + 248] << 8) | ram[b + 249],
            tx: (ram[b + 238] << 8) | ram[b + 239],
            txlen: (ram[b + 240] << 8) | ram[b + 241],
            txend: (ram[b + 242] << 8) | ram[b + 243],
            ix: (ram[b + 244] << 8) | ram[b + 245],
            ixlen: (ram[b + 246] << 8) | ram[b + 247]};
};
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    console.log('ALPHA open : slot=' + machine.peek16(SLOT) + ' free=' + machine.peek16(FREECNT) +
                ' slot0=' + JSON.stringify(fcb(machine, 0)));
    machine.openFile('DSK1.BETA');
    console.log('BETA open  : slot=' + machine.peek16(SLOT) + ' free=' + machine.peek16(FREECNT) +
                ' slot1=' + JSON.stringify(fcb(machine, 1)));
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    machine.type('2').run(20);      // select #2 (BETA)
    machine.press('f6').run(120);   // close the active buffer
    console.log('after F6   : slot=' + machine.peek16(SLOT) + ' free=' + machine.peek16(FREECNT) +
                ' slot0=' + JSON.stringify(fcb(machine, 0)) + ' slot1=' + JSON.stringify(fcb(machine, 1)));
    machine.run(200);
    console.log('settled    : slot=' + machine.peek16(SLOT) + ' free=' + machine.peek16(FREECNT));
    for (let i = 0; i < 5; i++) console.log('  row' + i + '=' + JSON.stringify(machine.screen()[i]));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
