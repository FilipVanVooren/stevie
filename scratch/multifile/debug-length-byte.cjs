'use strict';
// Debug why length byte is wrong
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE']})}});
    m.run(6);
    
    // Type something to make ALPHA dirty  
    m.type('XXX');
    m.run(12);
    
    console.log('\n--- Before trigger ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // Trigger quit via FCTN+= 
    // According to WIP doc, this calls edk.act.quit
    m.press('fctn').run(5);
    m.press('+').run(30);
    
    console.log('\n--- After trigger ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16), '=', lenByte);
    
    if (lenByte > 0 && lenByte < 76) {
        let msg = '';
        for (let i = 1; i <= lenByte && i < 76; i++) {
            const c = m.peek8(0xa120 + i);
            msg += String.fromCharCode(c);
        }
        console.log('Message:', msg);
    }
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
