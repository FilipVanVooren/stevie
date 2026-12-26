'use strict';
// Definitive cursor probe: verify each dialog opens (screen text), print
// @wyx + a toggle check at every step, from healthy editor state.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const {colorRows, screenRows} = require(H + '/screen.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const disk = require(H + '/disk.cjs');

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const WYX = symbolAddress('wyx');
const hx = (n) => '>' + (n & 0xffff).toString(16).padStart(4, '0');

function verify(machine, needle) {
    const text = screenRows(machine).join('\n');
    const ok = text.includes(needle);
    console.log(`  [${ok ? 'opened' : 'NOT OPENED'}] ${needle}`);
    return ok;
}
function wyx(machine) { return hx(machine.peek16(WYX)); }
function cursorAlive(machine, label) {
    const rows = screenRows(machine).length;
    let prev = colorRows(machine);
    const seen = new Set();
    for (let i = 0; i < 12; i++) {
        machine.run(6);
        const cur = colorRows(machine);
        for (let r = 1; r < rows - 2; r++)
            for (let c = 0; c < 80; c++)
                if (prev[r][c] !== cur[r][c]) seen.add(`${r},${c}`);
        prev = cur;
    }
    const uniq = [...seen];
    console.log(`  wyx=${wyx(machine)}  ${label}: ${uniq.length ? 'ALIVE at ' + uniq.slice(0, 3).join(' ') : 'DEAD'}`);
    return uniq.length > 0;
}

try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('X').run(30);
    console.log('1. editor baseline');
    cursorAlive(machine, 'editor');

    console.log('2. ^K buffer dialog, F9 close (healthy start)');
    machine.combo('ctrl+k').run(60);
    verify(machine, 'Open buffers');
    console.log('   wyx in dialog:', wyx(machine));
    machine.press('esc').run(60);
    cursorAlive(machine, 'after bufs F9');

    console.log('3. open BETA (load path)');
    machine.openFile('DSK1.BETA');
    machine.run(30);
    cursorAlive(machine, 'after openFile BETA');

    console.log('4. ^K, ENTER switch to ALPHA (the user flow)');
    machine.combo('ctrl+k').run(60);
    verify(machine, 'Open buffers');
    machine.press('enter').run(120);
    cursorAlive(machine, 'after ENTER switch');

    console.log('5. ^K, F9 close (after a switch)');
    machine.combo('ctrl+k').run(60);
    verify(machine, 'Open buffers');
    machine.press('esc').run(60);
    cursorAlive(machine, 'after bufs F9 #2');

    console.log('6. history dialog, F9 close');
    machine.press('f9').run(10).type('f').run(10).type('h').run(40);
    verify(machine, 'File history');
    machine.press('esc').run(60);
    cursorAlive(machine, 'after hist F9');
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);