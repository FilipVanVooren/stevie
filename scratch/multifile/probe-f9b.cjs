'use strict';
// Is the machine alive after F9? Peek the frame-loop state.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const syms = ['cmdb.dialog', 'cmdb.visible', 'fb.dirty', 'fb.status.dirty', 'tv.pane.focus'];
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    machine.openFile('DSK1.BETA');
    machine.press('esc').run(30);
    machine.type('f').run(30);
    machine.type('b').run(60);
    machine.waitForText('Open buffers');
    const st = (tag) => {
        const vals = syms.map((s) => s + '=' + machine.peek16(symbolAddress(s)).toString(16)).join(' ');
        console.log(tag + ': ' + vals);
    };
    st('dialog open');
    machine.press('esc').run(10);
    st('F9 +10   ');
    machine.run(100);
    st('F9 +110  ');
    // Is the main loop still running? The cursor blink toggles a word per
    // blink period; the frame counter (if any) advances. Peek a few RAM
    // words that only the main loop touches.
    const probe1 = machine.peek16(symbolAddress('fb.dirty'));
    machine.type('X').run(60);
    console.log('typed X    : line1=' + JSON.stringify(machine.screen()[1]) + ' fb.dirty=' + machine.peek16(symbolAddress('fb.dirty')).toString(16));
    console.log('probe fb.dirty unchanged: ' + (probe1 === machine.peek16(symbolAddress('fb.dirty'))));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
