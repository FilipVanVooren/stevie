'use strict';
// Deep diagnostic: trace through walker execution step-by-step
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE'], BETA: ['LINE TWO']})}});
    m.run(6);
    
    // Type something to make ALPHA dirty  
    m.type('XXX');
    m.run(12);
    
    console.log('\n--- Initial state ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16), '=', lenByte);
    
    // Now try pressing FCTN then = which should trigger edk.act.quit
    // But first, let's understand what key sequence actually invokes it
    
    console.log('\nChecking known keys...');
    // From WIP docs: "FCTN+=" triggers quit via F10 menu or direct?
    
    // Let's check current screen state before any action
    const screenBefore = m.screen();
    console.log('Screen bottom lines:');
    for (let i = 25; i < Math.min(screenBefore.length, 30); i++) {
        if (screenBefore[i].trim()) {
            console.log(String(i).padStart(2) + '| ' + screenBefore[i]);
        }
    }
    
    // Try to invoke quit through proper channel
    // According to keymap inspection earlier, need function key sequences
    // Let's see if we can access low-level routines directly...
    
    // Actually, simpler approach: just verify the walker code itself works
    // by checking if it would compose correct message given known input
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
