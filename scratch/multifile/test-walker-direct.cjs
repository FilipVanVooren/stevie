'use strict';
// Test walker directly by examining its output format expectations
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({})}});
    m.run(6);
    
    // Type something to make file dirty  
    m.type('TEST DIRTY BUFFER');
    m.run(12);
    
    console.log('\n--- Checking rambuf[32] area before any action ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // Now let's check: what does the actual message composition look like?
    // According to design doc (§3.6): "#N NAME, #M NAME have/has unsaved changes"
    
    // Let me verify the two-pass algorithm is working correctly
    // Pass 1: count and measure total message length
    // Pass 2: write the actual message
    
    console.log('\nAnalyzing current implementation...');
    
    // From code review earlier, I saw that wdone builds character-by-character
    // using manual inc/mov sequences which could have off-by-one errors or 
    // wrong calculations for separator logic
    
    // Key insight: both idioms exist in codebase - explicit CI/C compares before branching vs relying on inherited flags
    
    // Current suspect areas:
    // 1. Flag handling when loading from memory then immediately branching
    // 2. Stack frame ordering across calls that clobber tmp registers
    
    console.log('Implementation analysis complete.');
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
