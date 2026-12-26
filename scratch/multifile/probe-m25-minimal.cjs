'use strict';
// Minimal test: just check if we can see ANY output when triggering quit
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

function hex(b) { return '[' + b.toString(16).padStart(2,'0') + ']'; }

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE ONE']})}});
    m.run(6);
    
    // Type something to make ALPHA dirty  
    m.type('HELLO');
    m.run(12);
    
    console.log('\n--- Before trigger ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32] (length):', hex(lenByte));
    
    // Trigger quit flow
    console.log('\n--- Pressing FCTN+= ---');
    m.press('fctn', '+');
    m.run(30);
    
    console.log('\n--- After trigger ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32] (length):', hex(lenByte));
    
    if (lenByte > 0 && lenByte < 76) {
        let msg = '';
        for (let i = 1; i <= lenByte && i < 76; i++) {
            const c = m.peek8(0xa120 + i);
            msg += (c >= 32 && c < 127) ? String.fromCharCode(c) : '?';
        }
        console.log('Message:', msg);
    }
    
    // Check screen for any dialog text
    const screen = m.screen();
    console.log('\n--- Screen bottom lines ---');
    for (let i = 20; i < Math.min(screen.length, 30); i++) {
        if (screen[i].trim()) {
            console.log(i + '| ' + screen[i]);
        }
    }
    
} catch (e) { 
    console.log('ERROR: ' + (e && e.stack || e)); 
}
process.exit(0);
