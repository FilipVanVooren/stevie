'use strict';
// Proper test: use correct key names from harness API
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
    
    // According to WIP docs, FCTN+= triggers quit
    // But we need to know exact sequence...
    // Let's try different combinations
    
    console.log('\nTrying various key sequences...');
    
    // Method 1: Direct 'q' press? Unlikely but worth checking
    m.press('q').run(30);
    
    console.log('\n--- After attempt ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32] now:', lenByte.toString(16), '=', lenByte);
    
    if (lenByte > 0 && lenByte < 76) {
        let msg = '';
        for (let i = 1; i <= lenByte && i < 76; i++) {
            const c = m.peek8(0xa120 + i);
            msg += String.fromCharCode(c);
        }
        console.log('Message:', msg);
    } else {
        console.log('Still invalid!');
        
        // Dump full RAM area
        console.log('\nRaw RAM dump around message area:');
        for (let i = 0; i < 48; i += 16) {
            let row = i.toString(16).padStart(2, '0') + ': ';
            for (let j = 0; j < 16; j++) {
                const b = m.peek8(0xa120 + i + j);
                row += (b >= 32 && b < 127 ? String.fromCharCode(b) : '.').padEnd(4);
            }
            console.log(row);
        }
    }
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
