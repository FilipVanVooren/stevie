'use strict';
// Step-by-step diagnostic for M2.5
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

function hex(b) { return '[' + b.toString(16).padStart(2,'0') + ']'; }

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE'], BETA: ['LINE TWO']})}});
    m.run(6);
    
    // Type something to make ALPHA dirty  
    m.type('XXX');
    m.run(12);
    
    console.log('\n--- Checking initial rambuf state ---');
    for (let i = 0; i < 32; i++) {
        const b = m.peek8(0xa120 + i);
        process.stdout.write((b >= 32 && b < 127 ? String.fromCharCode(b) : '.').padEnd(4));
    }
    console.log();
    
    // Now let's try to call the walker directly via memory manipulation
    // We know edb.file.dirty.list is at vec.24 in bank 8
    
    // First, get address of stub table entry
    console.log('\nAttempting to invoke dirty.list...');
    
    // Set up parm2? Actually the input spec says INPUT none
    // So just need to jump to it
    
    // Check if we have access to low-level machine APIs
    console.log('Machine API available:', typeof m.memory === 'function');
    console.log('Peek8 test:', hex(m.peek8(0xa120)));
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
