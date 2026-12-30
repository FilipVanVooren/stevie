'use strict';
// Stevie comes up: the editor initialises, takes over the screen and shows its
// UI for the VDP mode the image was built for.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const screen = require('../harness/screen.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
let machine;

test.before(() => {
    machine = bootStevie({mode});
});

test('the editor takes over the screen', () => {
    assertions.screenContains(machine, '[New file]');
    assertions.screenContains(machine, 'F9-Menu');
    const info = screen.screenInfo(machine.vdp());
    assert.equal(info.modeName, 'TEXT_80', assertions.describe(machine, 'Stevie runs in 80 column text.'));
    assert.equal(info.cols, 80);
});

test('the buffer starts empty with one line', () => {
    assert.equal(assertions.toplineLineCount(machine), 1,
                 assertions.describe(machine, 'A fresh buffer should report one line.'));
    const rows = machine.screen();
    // Row 0 is the top line and the last row is the status line; the editor
    // pane in between is still blank.
    assert.equal(rows.slice(1, -1).join('').trim(), '',
                 assertions.describe(machine, 'A fresh buffer should have no text.'));
});

test('js99er presents the VDP Stevie requires', () => {
    assert.ok(machine.emulatorLogMatch(/F18A emulation enabled/),
              'expected an F18A or PICO9918 VDP');
    assert.equal(machine.stevieConfig() & 0x4000, 0x4000,
                 "Spectra2's F18A probe (CONFIG bit 1) should be set, otherwise Stevie halts");
});

test('the bottom line offers the editor keys', () => {
    const status = machine.statusLine();
    assert.match(status, /F9-Menu/, assertions.describe(machine, 'The menu key belongs on the bottom line.'));
    assert.match(status, /\^H-Help/);
    assert.match(status, /\^K File Buffers/,
                 assertions.describe(machine, 'The buffer-list chord belongs on the bottom line.'));
    // The cursor position and INS/OVR flag only appear once there is a buffer
    // to speak of; see cases/editing.test.cjs for those.
});

// Buffers-relocation guard: in the TI Basic session variant the '^K File
// Buffers' hint trails 'F0-Basic#' and the session digit keeps its old
// column right after the '#'. Nothing else covers that layout persistently,
// so this pins it (poke + main-menu round trip forces the botline repaint;
// the session state is reset before the test ends).
test('the Basic-session bottom line keeps the session digit beside # and carries the ^K hint', () => {
    const sess = symbolAddress('tib.session');
    const repaint = () => {
        machine.press('f9').run(15);
        machine.waitForText('Main Menu', {timeout: 500});
        machine.press('f9').run(15);
        machine.run(20);
    };

    machine.poke16(sess, 1);
    repaint();
    const basic = machine.statusLine();
    assert.match(basic, /F0-Basic#1\s+\^K File Buffers/,
                 assertions.describe(machine, 'Session variant must keep the digit beside # and carry the hint.'));

    machine.poke16(sess, 0);
    repaint();
    assert.doesNotMatch(machine.statusLine(), /F0-Basic/,
                        assertions.describe(machine, 'The session variant must clear again.'));
});
