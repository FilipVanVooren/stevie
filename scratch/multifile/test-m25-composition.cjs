'use strict';
// Test if the message composition itself is working correctly
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE']})}});
    m.run(6);
    
    // Type something to make ALPHA dirty  
    m.type('HELLO');
    m.run(12);
    
    console.log('\n--- Checking initial rambuf state ---');
    for (let i = 0; i < 32; i++) {
        const b = m.peek8(0xa120 + i);
        process.stdout.write((b >= 32 && b < 127 ? String.fromCharCode(b) : '.').padEnd(4));
    }
    console.log();
    
    // Now let's try calling edb.file.dirty.list directly via stub
    console.log('\n--- Attempting direct call to walker ---');
    
    // We need to invoke it properly... but we don't have a direct API
    // Let's check what happens when we press keys
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
