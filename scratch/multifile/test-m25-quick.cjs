'use strict';
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

try {
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE']})}});
    m.run(6);
    
    // Type something to make ALPHA dirty  
    m.type('HELLO');
    m.run(12);
    
    console.log('\n--- Before trigger ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // Trigger quit flow using correct key name
    m.press('F9').run(30);  // This opens menu
    
    // Now press ESC to close it first
    m.press('esc').run(30);
    
    // Try the actual quit sequence
    console.log('\nTrying direct quit call...');
    
    // We need to directly invoke edk.act.quit somehow
    // Let's check current state instead
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
