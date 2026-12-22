// Instrumented probe: trace every decision point during M2.5 quit flow
const { bootStevie } = require('../harness/stevie');
const disk = require('../harness/disk');
const assert = require('assert');

async function test() {
  // Load fixture and open multiple files
  const dskPath = '../tests/fixtures/hd/minized.dsk';
  console.log(`Loading disk image: ${dskPath}`);
  const m = await bootStevie({ rom: '../../build/bin/stevie3080.bin' });
  await m.loadDisk('DSK1', dskPath);
  await m.waitFor(/Ready/);
  
  // Open ALPHA file
  console.log('\n=== Opening ALPHA ===');
  await m.combo('ctrl+f').type('.\\ALPHA').press('ENTER');
  await m.waitFor(/F9 Menu/, 30);
  console.log('After open:', JSON.stringify(m.screen()).substring(0, 200));
  
  // Type some text to make it dirty
  await m.type('HELLO WORLD');
  console.log('After typing:');
  console.log(JSON.stringify(m.screen()));
  
  // Check internal state via peek8/peek16
  const edb_struct_base = 0xa500;
  const cmdb_dialog = await m.peek16(edb_struct_base + 30);
  const edb_dirty = await m.peek8(0xa506);
  const outparm1 = await m.peek8(0xa018);
  console.log(`\nedb.dirty=${edb_dirty.toString(16)} cmdb.dialog=${cmdb_dialog} outparm1=${outparm1}`);
  
  // Trigger quit via FCTN+=
  console.log('\n=== Pressing QUIT ===');
  await m.press('quit');  // This is the only valid key name per constraints
  
  // Wait a bit
  await m.run(60);
  console.log('Screen after quit attempt:');
  console.log(JSON.stringify(m.screen(), null, 2).substring(0, 500));
  
  // Dump relevant memory regions
  const regions = [
    { addr: 0xa018, size: 4, label: 'outparm area' },
    { addr: 0xa120, size: 64, label: 'rambuf+32 message area' },
    { addr: 0xa500, size: 64, label: 'edb struct area' },
  ];
  
  for (const region of regions) {
    console.log(`\n${region.label}:`);
    for (let offset = 0; offset < region.size; offset += 16) {
      const bytes = [];
      for (let j = 0; j < 16 && offset + j < region.size; j++) {
        bytes.push(await m.peek8(region.addr + offset + j));
      }
      const hexLine = bytes.map(b => b.toString(16).padStart(2, '0')).join(' ');
      const asciiLine = bytes.map(b => b >= 32 && b < 127 ? String.fromCharCode(b) : '.').join('');
      console.log(`${offset.toString(16).padStart(4, '0')}: ${hexLine.padEnd(48)} |${asciiLine}|`);
    }
  }
  
  await m.shutdown();
}

test().catch(e => {
  console.error('Test failed:', e.message);
  process.exit(1);
}).finally(() => process.exit(0));
