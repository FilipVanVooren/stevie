'use strict';
// Comprehensive test of M2.5 implementation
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
    
    console.log('\n--- Checking rambuf[32] area ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // According to documentation (§3.6), FCTN+= triggers edk.act.quit
    // But we don't have fctn key in harness API
    
    // Instead, let's examine what happens when triggering via other means
    console.log('\nAttempting various actions...');
    
    // Try pressing ctrl+q as mentioned in WIP docs as possible quit binding
    m.combo('ctrl', 'q').run(30);
    
    console.log('\n--- After ctrl+q attempt ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16), '=', lenByte);
    
    if (lenByte > 0 && lenByte < 76) {
        let msg = '';
        for (let i = 1; i <= lenByte && i < 76; i++) {
            const b = m.peek8(0xa120 + i);
            msg += String.fromCharCode(b);
        }
        console.log('Message:', msg);
    } else {
        console.log('Still invalid! Expected format: "#N NAME, #M NAME have/has unsaved changes"');
        
        // Dump full RAM area around message location
        console.log('\nRaw RAM dump >a120:');
        for (let addr = 0xa120; addr < 0xa120 + 48; addr += 16) {
            let row = addr.toString(16).padStart(4, '0') + ': ';
            for (let offset = 0; offset < 16; offset++) {
                const b = m.peek8(addr + offset);
                row += (b >= 32 && b < 127 ? String.fromCharCode(b) : '.').padEnd(4);
            }
            console.log(row);
        }
    }
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
