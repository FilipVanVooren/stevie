'use strict';
// Does the harness itself work? These cases need no Stevie image: they boot a
// bare TI-99/4A in js99er and check that the emulated hardware behaves, so a
// failure here points at the harness or the js99er checkout rather than Stevie.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');

const {createMachine} = require('../harness/machine.cjs');
const config = require('../harness/config.cjs');

test('the emulator boots console ROM and GROM headless', () => {
    const machine = createMachine({loadCartridge: false});

    // The 9900 starts in the console ROM; the GPL title screen appears after a
    // few dozen frames.
    // The title screen is bitmap mode; the character bytes only look like text
    // because the GPL font happens to be arranged in ASCII order.
    machine.waitFor((m) => /TEXAS INSTRUMENTS/i.test(m.text()),
                    {timeout: 300, message: 'the GPL title screen'});
    assert.match(machine.text(), /READY-PRESS ANY KEY TO BEGIN/);
    assert.ok(machine.frames > 0);
});

test('the emulated console has the memory Stevie needs', () => {
    const machine = createMachine({loadCartridge: false, ram: 'SAMS1M'});

    const sams = machine.memory().sams; // Memory keeps the card here
    assert.ok(sams, 'expected a SAMS card with the SAMS1M setting');
    assert.equal(sams.ram.length, 1024 * 1024, 'Stevie needs the 1 MB SAMS setting');

    // Scratch pad is plain CPU memory; >8300 is Spectra2's primary workspace.
    machine.poke16(0x8300, 0x1234);
    assert.equal(machine.peek16(0x8300), 0x1234);

    // Expansion RAM above >2000 goes through the SAMS mapping.
    machine.poke16(0x2000, 0xbeef);
    assert.equal(machine.peek16(0x2000), 0xbeef);
});

test('a Stevie cartridge image is present and bank-switches', (t) => {
    const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
    let image;
    try {
        image = fs.readFileSync(config.imagePath(mode));
    } catch (error) {
        t.skip(error.message);
        return;
    }
    assert.equal(image.length, 16 * 8192, 'a Stevie image is 16 banks of 8 KB');
    assert.equal(image[0], 0xaa, 'bank 0 starts with a cartridge header');

    const machine = createMachine({mode, boot: false});
    machine.loadCartridge(config.imagePath(mode));
    machine.run(1);

    assert.equal(machine.peek16(0x6000) >> 8, 0xaa, 'bank 0 should be mapped at >6000');

    // Stevie switches banks by writing to >6000 + 2 * bank (see rom.farjump);
    // bank 1 holds main.stevie.
    const bankOne = image.subarray(8192, 8194);
    machine.poke16(0x6002, 0);
    assert.equal(machine.peek16(0x6000), (bankOne[0] << 8) | bankOne[1],
                 'writing >6002 should map bank 1 into the cartridge window');
});
