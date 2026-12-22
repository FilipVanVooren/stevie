'use strict';
// Debug why the flag handling might be incorrect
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
    
    console.log('\n--- Current rambuf state ---');
    let lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16));
    
    // According to evidence, pressing 'q' or invalid keys causes issues
    // Let's check what actually triggers edk.act.quit
    
    console.log('\nAnalyzing key bindings...');
    
    // The test harness shows available keys: enter, space, esc, del, ins, backspace, left, right, down, up, home, end, pword, nword, top, bot, quit, clear, f1-f10
    
    // So 'quit' IS a valid key!  Let me check its mapping
    
    console.log('\nAttempting to invoke quit via \'quit\' key...');
    m.press('quit').run(30);
    
    console.log('\n--- After triggering quit ---');
    lenByte = m.peek8(0xa120);
    console.log('rambuf[32]:', lenByte.toString(16), '=', lenByte);
    
    if (lenByte > 0 && lenByte < 76) {
        let msg = '';
        for (let i = 1; i <= lenByte && i < 76; i++) {
            const c = m.peek8(0xa120 + i);
            msg += String.fromCharCode(c);
        }
        console.log('Message:', msg);
    } else {
        console.log('Invalid length byte value');
        
        // Check full RAM area
        console.log('\nRaw RAM dump:');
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
