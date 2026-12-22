'use strict';
// Test current implementation directly without file loading complications
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({})}});
    m.run(6);
    
    // Type something in new file to make it dirty
    m.type('HELLO WORLD');
    m.run(12);
    
    console.log('\n--- Before attempting quit ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // Try pressing various keys to find what triggers quit
    // According to WIP docs: FCTN+= triggers edk.act.quit via keybinding
    // But we don't have fctn key, only function keys f1-f10
    
    console.log('\nTrying different key combinations...');
    
    // Method: use ctrl+q or similar common quit binding?
    // Actually from earlier analysis: "key.fctn.plus, key.ctrl.q, key.uc.q"
    // So maybe try ctrl+q
    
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
        console.log('Invalid length! Checking RAM...');
        
        // Dump full area
        console.log('\nRaw RAM dump >a120:');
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
