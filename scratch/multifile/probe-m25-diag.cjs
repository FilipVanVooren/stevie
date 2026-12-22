// Diagnostic probe for M2.5 dirty buffer scanning
const path = require('path');
const root = path.join(__dirname, '..', '..');
const { bootStevie } = require(path.join(root, 'tests', 'harness'));
const { DISK1 } = require(path.join(root, 'tests', 'fixtures', 'disks.js'));

(async () => {
    const m = await bootStevie({ mode: 3, drives: { DSK1: DISK1() }, verbose: false });
    m.run(6);
    if (!m.ready) throw new Error('stevie did not become ready');

    // Type something in ALPHA to make it dirty
    await m.machine.type("LINE ONE");
    m.run(12);
    
    console.log('\n=== After typing LINE ONE ===');
    let screen = m.machine.screen();
    console.log(screen.split('\n').slice(-8).map(l => '|' + l.substring(0, 50)).join('\n'));
    
    // Open second file via FCTN+=
    console.log('\n--- Triggering quit flow ---');
    await m.machine.press('FCTN', '+');
    m.run(20);
    
    console.log('\n=== Screen after FCTN+= ===');
    screen = m.machine.screen();
    console.log(screen.split('\n').slice(-10).map(l => '|' + l.substring(0, 50)).join('\n'));
    
    // Check rambuf+32 area for message content
    console.log('\n--- RAM buffer dump at >a120 (rambuf+32) ---');
    let buf = [];
    for (let i = 0; i < 40; i++) {
        buf[i] = m.machine.peek8(0xa120 + i);
    }
    console.log('Length byte:', `<${buf[0].toString(16)}>`);
    let text = '';
    for (let i = 1; i < Math.min(buf[0] + 1, 76); i++) {
        const c = buf[i];
        text += (c >= 32 && c < 127) ? String.fromCharCode(c) : '.';
    }
    console.log('Content:', text);
    
    process.exit(0);
})().catch(e => { console.error('PROBE ERROR:', e.message); process.exit(1); });
