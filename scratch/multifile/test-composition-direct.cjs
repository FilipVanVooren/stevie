'use strict';
// Test the walker directly by examining what message would be composed
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

try {
    console.log('=== Booting with two files ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE'], BETA: ['LINE TWO']})}});
    m.run(6);
    
    // Open ALPHA and type to make dirty
    m.openFile('DSK1.ALPHA');
    m.alphaLock(true).type('MARKER');       // Make ALPHA dirty (resident)
    m.run(12);
    
    console.log('\n--- After making ALPHA dirty ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // Now open BETA (this makes ALPHA inactive but still open)
    m.openFile('DSK1.BETA');
    m.type('TEST');                      // Make BETA dirty too
    m.run(12);
    
    console.log('\n--- State after opening second file ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // At this point we have two files open, one active (BETA), one inactive (ALPHA)
    // Both should show as dirty in FCB snapshot vs resident flag
    
    // Now trigger the quit action
    console.log('\nAttempting to invoke walker...');
    
    // We need direct access to call edb.file.dirty.list
    // Let's check if harness exposes any low-level invocation API
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
