// Direct diagnostic: call edb.file.dirty.list and inspect its output
const path = require('path');
const root = path.join(__dirname, '..', '..');
const { bootStevie } = require(path.join(root, 'tests', 'harness', 'stevie.cjs'));
const { DISK1, EMPTY1 } = require(path.join(root, 'tests', 'fixtures', 'disks.js'));

(async () => {
    const m = await bootStevie({ mode: 3, drives: { DSK1: DISK1() }, verbose: false });
    m.run(6);
    if (!m.ready) throw new Error('stevie did not become ready');

    // Open two files to create dirty buffers
    await m.machine.openFile('DSK1.ALPHA');
    await m.machine.type("LINE ONE");
    await m.machine.press('ENTER');
    m.run(12);
    
    console.log('--- After typing LINE ONE ---');
    let buf = [];
    for (let i = 0; i < 32; i++) buf[i] = m.machine.peek8(0xa120 + i);
    console.log('rambuf+32:', buf.map(b => `<${b.toString(16)}>`).join(''));
    
    // Now open second file
    await m.machine.openFile('DSK1.BETA');
    await m.machine.type("LINE TWO");
    await m.machine.press('ENTER');
    m.run(12);
    
    console.log('\n--- After opening BETA and typing ---');
    for (let i = 0; i < 32; i++) buf[i] = m.machine.peek8(0xa120 + i);
    console.log('rambuf+32:', buf.map(b => `<${b.toString(16)}>`).join(''));
    
    // Trigger quit via FCTN+= 
    await m.machine.press('FCTN', '+');
    m.run(20);
    
    console.log('\n--- After FCTN+= trigger ---');
    const screen = m.machine.screen();
    console.log(screen.split('\n').slice(-5).map(l => '|' + l.substring(0, 40)).join('\n'));
    
    process.exit(0);
})().catch(e => { console.error('PROBE ERROR:', e.message); process.exit(1); });
