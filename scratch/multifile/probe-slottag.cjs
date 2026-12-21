'use strict';
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
const top = (m) => JSON.stringify((m.screen()[0] || '').trimEnd());
try {
    const machine = bootStevie({mode: '3080', disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA, GAMMA})}});
    console.log('boot:        ' + top(machine));
    machine.openFile('DSK1.ALPHA');
    console.log('ALPHA:       ' + top(machine));
    machine.openFile('DSK1.BETA');
    console.log('BETA:        ' + top(machine));
    machine.openFile('DSK1.GAMMA');
    console.log('GAMMA:       ' + top(machine));
    // Switch back to ALPHA through the buffer dialog: digit jump selects,
    // ENTER switches (the load path dedupes and activates the slot).
    machine.press('esc').run(30); machine.type('f').run(30); machine.type('b').run(60);
    machine.type('1').run(20);
    machine.press('enter').run(120);
    machine.run(30);
    console.log('ALPHA ret:   ' + top(machine));
    // Search mode: the tag belongs to the filename display only - while the
    // top line shows the find message the driver must draw nothing.
    machine.combo('ctrl+f').run(30);
    machine.waitForText(/Enter search string/, {timeout: 200});
    machine.type('LINE').press('enter').run(60);
    machine.run(30);
    console.log('search:      ' + top(machine));
    // A no-match search clears the results (srch.matches = 0) and the top
    // line returns to the filename - with the tag.
    machine.combo('ctrl+f').run(30);
    machine.waitForText(/Enter search string/, {timeout: 200});
    machine.type('ZZZ').press('enter').run(60);
    machine.run(30);
    console.log('search end:  ' + top(machine));
    // Close GAMMA (#3) and BETA (#2) from the dialog with F6 (clean -> close)
    machine.press('esc').run(30); machine.type('f').run(30); machine.type('b').run(60);
    machine.type('3').run(20); machine.press('f6').run(40);
    machine.type('2').run(20); machine.press('f6').run(40);
    machine.press('esc').run(60);
    machine.run(30);
    console.log('after close: ' + top(machine));
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);