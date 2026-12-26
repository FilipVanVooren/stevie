'use strict';
// M2.5 Diagnostic: Trace register state and memory contents during quit flow

const { bootStevie } = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');

async function runDiagnostic() {
  console.log('=== M2.5 Quit Flow Diagnostic ===\n');
  
  // Boot and open first file
  const m = await bootStevie({ rom: '../../build/bin/stevie3080.bin' });
  await m.loadDisk('DSK1', '../tests/fixtures/hd/minized.dsk');
  await m.waitFor(/Ready/, 60);
  
  // Type text to make buffer dirty
  console.log('Typing to create dirty buffer...');
  await m.type('HELLO WORLD');
  await m.run(30);
  
  // Check internal state BEFORE triggering quit
  const edb_struct_base = 0xa500; // base address for edb struct
  const cmdb_dialog_addr = edb_struct_base + 30; // cmdb.dialog offset
  const edb_dirty_addr = edb_struct_base + 6;    // edb.dirty offset per docs
  
  console.log('\nBefore trigger:');
  console.log(`  @cmdb.dialog =>a71e region: ${(await m.peek8(cmdb_dialog_addr)).toString(16)}`);
  console.log(`  @edb.dirty: ${dirty_val?.toString(16)} (${dirty_val})`);
  
  // Trigger quit via FCTN+= 
  await m.press('quit');
  await m.run(60);
  
  console.log('\nScreen after quit attempt:');
  console.log(JSON.stringify(m.screen()).substring(0, 800));
  
  // Dump critical RAM areas
  const regions = [
    { addr: 0xa018, size: 4, label: 'outparm area' },
    { addr: 0xa120, size: 64, label: 'rambuf+32 message area' },
    { addr: 0xa500, size: 32, label: 'edb.struct area' },
  ];
  
  for (const region of regions) {
    console.log(`\n${region.label} (@ $${region.addr.toString(16)}):`);
    let hexLine = '';
    let asciiChars = [];
    
    for (let i = 0; i < region.size; i++) {
      if ((i % 8) === 0 && i > 0) {
        console.log(`  ${hexLine.trim().padEnd(24)}| ${asciiChars.join('')}`);
        hexLine = '';
        asciiChars = [];
      }
      
      const b = await m.peek8(region.addr + i);
      hexLine += b.toString(16).padStart(2, '0') + ' ';
      asciiChars.push(b >= 32 && b < 127 ? String.fromCharCode(b) : '.');
    }
    if (hexLine.trim()) {
      console.log(`  ${hexLine.trim()}| ${asciiChars.join('')}`);
    }
  }
  
  await m.shutdown();
}

runDiagnostic().then(() => process.exit(0)).catch(e => {
  console.error('ERROR:', e.message);
  process.exit(1);
});
