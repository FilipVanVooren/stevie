'use strict';
// Stevie must run on the large SAMS cards its users actually have. The user
// owns real 4 MB and 8 MB cards; js99er emulates SAMS4M and SAMS16M (there is
// no SAMS8M, but 16 MB exercises the same word-masked mapper at a wider mask).
//
// Stevie today only uses the first 1 MB (SAMS pages 0-255), so it must boot and
// work unchanged on the larger cards. This guards the >1 MB environment ahead of
// the word-addressing work (plan section D1), and would catch the size-dependent
// register read-back format (plan section 8.2) should Stevie ever read a mapping
// register back on a big card.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const assertions = require('../harness/assert.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

function expectEditorUp(machine, label) {
    assertions.screenContains(machine, '[New file]');
    assertions.screenContains(machine, 'F9-Menu');
    assert.equal(assertions.toplineLineCount(machine), 1,
                 assertions.describe(machine, `${label}: a fresh buffer should report one line.`));
}

test('Stevie boots and runs on a 4 MB SAMS card (SAMS4M)', () => {
    const machine = bootStevie({mode, ram: 'SAMS4M'});
    expectEditorUp(machine, 'SAMS4M');
});

test('Stevie boots and runs on a 16 MB SAMS card (SAMS16M)', () => {
    const machine = bootStevie({mode, ram: 'SAMS16M'});
    expectEditorUp(machine, 'SAMS16M');
});