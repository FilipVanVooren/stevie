'use strict';
// Trace M2.5 execution step-by-step
process.env.STEVIE_TEST_MODE = '3080';
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {bootStevie} = require(H + '/stevie.cjs');
const disk = require(H + '/disk.cjs');

function hex(b) { return '[' + b.toString(16).padStart(2,'0') + ']'; }
function word(m, addr) { return (m.peek8(addr) << 8) | m.peek8(addr + 1); }

try {
    console.log('=== Booting ===');
    const m = bootStevie({mode: '3080', disks: {DSK1: disk.diskFiles({})}});
    m.run(12);
    
    // Create two files with content
    console.log('\n--- Creating file ALPHA ---');
    m.type('HELLO');
    m.press('enter');
    m.run(12);
    
    console.log('\n--- Saving as ALPHA ---');
    m.saveFile('DSK1.ALPHA');
    m.run(30);
    
    console.log('\n--- Now editing BETA ---');
    m.type('WORLD');
    m.press('enter');
    m.run(12);
    m.saveFile('DSK1.BETA');
    m.run(30);
    
    console.log('\n--- Before quit trigger ---');
    console.log('outparm1:', hex(word(m, 0xa018)));
    
    console.log('\n--- Triggering FCTN+= ---');
    m.press('FCTN', '+');
    m.run(40);
    
    console.log('\n--- After trigger ---');
    console.log('outparm1:', hex(word(m, 0xa018)));
    
    // Dump full rambuf area around message location
    console.log('\nrambuf[32..79]:');
    let text = '';
    for (let i = 0; i < 48; i++) {
        const b = m.peek8(0xa120 + i);
        if (b >= 32 && b < 127) text += String.fromCharCode(b);
        else text += '.';
    }
    console.log(text);
    
    // Also dump raw bytes at a120 (length byte location)
    console.log('\nBytes at >a120 (first 32):');
    let line = '';
    for (let i = 0; i < 32; i++) {
        line += hex(m.peek8(0xa120 + i)) + ' ';
    }
    console.log(line);
    
} catch (e) { 
    console.log('PROBE ERROR: ' + (e && e.stack || e)); 
}
process.exit(0);
