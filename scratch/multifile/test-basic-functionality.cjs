'use strict';
// Test whether the basic M2.5 functionality works at all
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

try {
    console.log('=== Booting with test files ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE'], BETA: ['LINE TWO']})}});
    m.run(6);
    
    // Type something to make ALPHA dirty
    m.type('XXX');
    m.run(12);
    
    console.log('\n--- Checking initial state ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // Now try triggering quit via FCTN+= 
    // But first, we need to understand what keys actually trigger the quit action
    // From WIP docs, it mentions "FCTN+=" triggers edk.act.quit
    
    console.log('\nPressing function keys to find quit...');
    
    // Try various combinations
    m.press('quit').run(30);  // Direct 'quit' key?
    
    console.log('\n--- After trying quit key ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32] after:', lenByte.toString(16));
    
    // Check screen output
    const screen = m.screen();
    console.log('\nScreen bottom lines:');
    for (let i = 20; i < Math.min(screen.length, 30); i++) {
        if (screen[i].trim()) {
            console.log(i + '| ' + screen[i]);
        }
    }
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
