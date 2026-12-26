// Debug test: Check if stack frame handling in edb.file.dirty.list is correct
const { bootStevie } = require('../harness/stevie');
const { disk } = require('../harness/disk');
const path = require('path');

async function test() {
  const machine = await bootStevie({
    rom: '../build/bin/stevie3080.bin',
    disks: [{ type: 'harddisk', options: { imageFile: '../tests/fixtures/hd/minized.dsk' } }]
  });
  
  // Type some text to make things dirty
  await machine.type("HELLO");
  console.log('✓ Typed HELLO\n');
  
  // Press FCTN+= (quit action)
  await machine.press('F10');  // This should trigger unsaved dialog
  await machine.wait();
  console.log('After pressing F10:\n');
  console.log(machine.screen());
  
  // Now inspect the RAM buffers directly
  const bufAddr = 0xa120;  // rambuf+32 per the docs
  const lengthByte = await machine.peek8(bufAddr);
  console.log(`\nLength byte at $${bufAddr.toString(16)}: ${lengthByte} (${lengthByte})\n`);
  
  if (lengthByte > 0 && lengthByte < 128) {
    const content = await machine.readText(bufAddr + 1, lengthByte);
    console.log(`Message contents (${lengthByte} bytes):\n"${content}"`);
  } else {
    console.log(`Invalid length byte! Expected reasonable value.`);
    
    // Dump more context
    for (let offset = 0; offset < 64; offset += 16) {
      const hex = [];
      for (let j = 0; j < 16; j++) {
        const b = await machine.peek8(bufAddr + offset + j);
        hex.push(b.toString(16).padStart(2, '0'));
      }
      console.log(`${offset.toString(16).padStart(4, '0')}: ${hex.join(' ')}`);
    }
  }
  
  await machine.shutdown();
}

test().then(() => process.exit(0)).catch(e => {
  console.error('Test failed:', e.message);
  process.exit(1);
});
