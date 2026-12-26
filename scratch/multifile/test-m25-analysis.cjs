'use strict';
// Analyze what's happening in the walker code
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
    
    // Open BETA as well
    m.openFile('DSK1.BETA');
    m.type('YYY');
    m.run(12);
    
    console.log('\n--- State before any quit attempt ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // Now let's check: does pressing 'q' actually trigger edk.act.quit?
    console.log('\nPressing q...');
    m.press('q').run(30);
    
    console.log('\n--- After q press ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    if (lenByte > 0 && lenByte < 76) {
        let msg = '';
        for (let i = 1; i <= lenByte && i < 76; i++) {
            const b = m.peek8(0xa120 + i);
            msg += String.fromCharCode(b);
        }
        console.log('Message:', msg);
    } else {
        console.log('Invalid or corrupt!');
        
        // Dump RAM area
        console.log('\nRAM dump around message area:');
        for (let addr = 0xa120; addr < 0xa120 + 32; addr += 16) {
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
