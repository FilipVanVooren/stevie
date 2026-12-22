'use strict';
// Basic test: can we see the composed message at all?
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

function hex(b) { return '[' + b.toString(16).padStart(2,'0') + ']'; }

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({ALPHA: ['LINE 1'], BETA: ['LINE 2']})}});
    m.run(6);
    
    // Type something to make ALPHA dirty
    m.type('HELLO');
    m.run(12);
    
    // Open BETA 
    m.openFile('DSK1.BETA');
    m.run(12);
    m.type('WORLD');
    m.run(12);
    
    console.log('\n--- Before quit ---');
    let screen = m.screen();
    console.log(screen.split('\n').slice(-3).map(l => '|' + l.substring(0, 50)).join('\n'));
    
    // Trigger quit flow
    console.log('\n--- Pressing FCTN+= ---');
    m.press('fctn', '+');
    m.run(30);
    
    console.log('\n--- After trigger ---');
    screen = m.screen();
    console.log(screen.split('\n').slice(-5).map(l => '|' + l.substring(0, 50)).join('\n'));
    
    // Check rambuf for message
    console.log('\n--- RAM buffer at >a120 ---');
    let lenByte = m.peek8(0xa120);
    console.log('Length byte:', hex(lenByte));
    
    if (lenByte > 0 && lenByte < 76) {
        let msg = '';
        for (let i = 1; i <= lenByte && i < 76; i++) {
            const c = m.peek8(0xa120 + i);
            msg += (c >= 32 && c < 127) ? String.fromCharCode(c) : '?';
        }
        console.log('Message:', msg);
    } else {
        console.log('Invalid length byte!');
    }
    
} catch (e) { 
    console.log('ERROR: ' + (e && e.stack || e)); 
}
process.exit(0);
