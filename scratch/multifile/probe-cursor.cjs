'use strict';
// Cursor-after-switch probe: the buffer dialog's switch path (digit/ENTER)
// vs the F9-close path vs plain editor use. The cursor is a color-table cell
// repainted by timer task 2 (task.vdp.cursor, every >0f frames) - detect it
// by scanning the editor area for cells whose color toggles between samples.
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const {colorRows, screenRows} = require(H + '/screen.cjs');
const {symbolAddress} = require(H + '/symbols.cjs');
const disk = require(H + '/disk.cjs');

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];

const TASK2 = 0x8334;   // wtitab(>832c) + slot 2 * 4: word0 = target address

function hx(n) { return '>' + n.toString(16).padStart(4, '0'); }

function state(machine) {
    const sym = (s) => machine.peek16(symbolAddress(s));
    return {
        task2: hx(machine.peek16(TASK2)),
        focus: hx(sym('tv.pane.focus')),
        curcolor: hx(sym('tv.curcolor')),
        prevcur: hx(sym('fb.prevcursor')),
        row: sym('fb.row'), col: sym('fb.column'),
        topline: sym('fb.topline'),
        curtoggle: hx(sym('fb.curtoggle')),
        curstate: hx(sym('fb.cursor.state')),
        wyx: hx(sym('wyx')),
        slot: sym('edb.slot.num'),
    };
}

// Sample over ~2 blink cycles; report whether any editor-area cell toggles
// color (the cursor cell does; nothing else in the area is dynamic).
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
    console.log(`  ${label}: ${uniq.length ? 'cursor ALIVE at ' + uniq.slice(0, 4).join(' ') : 'NO cursor cell toggles'}`);
    return uniq.length > 0;
}

try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('X').run(30);   // move the cursor onto typed text
    console.log('== plain editor (ALPHA active) ==');
    console.log('  state:', JSON.stringify(state(machine)));
    cursorAlive(machine, 'editor');

    console.log('== open buffer dialog (^K) ==');
    machine.combo('ctrl+k').run(60);
    console.log('  state:', JSON.stringify(state(machine)));
    cursorAlive(machine, 'in dialog');

    console.log('== digit switch to BETA (#2) ==');
    machine.type('2').run(90);
    console.log('  state:', JSON.stringify(state(machine)));
    cursorAlive(machine, 'after digit switch');

    console.log('== reopen dialog (^K opens on #1 = ALPHA), ENTER switches ==');
    machine.combo('ctrl+k').run(60);
    machine.press('enter').run(90);
    console.log('  state:', JSON.stringify(state(machine)));
    cursorAlive(machine, 'after ENTER switch');

    console.log('== reopen dialog, F9 close ==');
    machine.combo('ctrl+k').run(60);
    machine.press('esc').run(60);
    console.log('  state:', JSON.stringify(state(machine)));
    cursorAlive(machine, 'after F9 close');
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);