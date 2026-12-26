'use strict';
// Direct diagnostic: manually invoke dirty.list and inspect results
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

function hex(b) { return '[' + b.toString(16).padStart(2,'0') + ']'; }

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE'], BETA: ['LINE TWO']})}});
    m.run(6);
    
    // Type something to make both files dirty
    m.type('XXX');
    m.run(12);
    
    console.log('\n--- Before calling walker ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', hex(lenByte));
    
    // We need a way to call edb.file.dirty.list directly
    // Since we don't have that API exposed, let's check what happens
    // when we trigger the normal flow instead
    
    console.log('\nTriggering quit via FCTN+=...');
    m.press('fctn', '+');
    m.run(30);
    
    console.log('\n--- After trigger ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', hex(lenByte));
    
    if (lenByte > 0 && lenByte < 76) {
        let msg = '';
        for (let i = 1; i <= lenByte && i < 76; i++) {
            const c = m.peek8(0xa120 + i);
            msg += (c >= 32 && c < 127) ? String.fromCharCode(c) : '.';
        }
        console.log('Message:', msg);
    } else {
        console.log('Invalid/empty length byte!');
    }
    
} catch (e) { 
    console.log('ERROR:', e.message); 
}
process.exit(0);
