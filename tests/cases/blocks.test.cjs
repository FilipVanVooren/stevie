'use strict';
// Block operations in the editor buffer.
//
// Regression: ^D with a block marked used to open the "Delete file" dialog
// instead of deleting the marked lines, because the editor keymap sent ^D
// straight to dialog.delete. ^D must now delete the lines between marker M1
// and marker M2 from the editor buffer (edk.act.delblock_or_filedel), and
// only fall back to the "Delete file" dialog when no block is marked.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** A five-line file with distinct, easy-to-assert content. */
const SOURCE = ['ALPHA', 'BRAVO', 'CHARLIE', 'DELTA', 'ECHO'];

/** Boot into the editor with DSK1 holding the block test file. */
function boot() {
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles({BLOCKS: SOURCE})}});
}

test('^D deletes a marked block from the editor buffer', () => {
    const machine = boot();
    machine.openFile('DSK1.BLOCKS');
    assert.equal(machine.fileState().lines, SOURCE.length,
                 assertions.describe(machine, 'The file must load into the editor buffer.'));

    // Mark lines 1-3: ^SPACE on the first line sets M1=M2=1, then move to
    // line 3 and mark again to extend the block to M2=3.
    machine.press('home').combo('ctrl+space').run(10);
    machine.press('down').press('down').combo('ctrl+space').run(10);

    machine.combo('ctrl+d').run(30);

    // The marked lines are gone, the rest shifted up...
    assertions.lineEquals(machine, 1, 'DELTA');
    assertions.lineEquals(machine, 2, 'ECHO');
    assertions.lineEquals(machine, 3, '');
    assert.equal(assertions.toplineLineCount(machine), SOURCE.length - 3,
                 assertions.describe(machine, 'Deleting a block must remove its lines from the buffer.'));
    // ...and the "Delete file" dialog must not have opened.
    assertions.screenLacks(machine, 'Delete file');
});

test('^D on a single marked line deletes that line', () => {
    const machine = boot();
    machine.openFile('DSK1.BLOCKS');

    // M1 = M2 = 2: mark the current line once and delete it.
    machine.press('home').press('down').combo('ctrl+space').run(10);

    machine.combo('ctrl+d').run(30);

    assertions.lineEquals(machine, 1, 'ALPHA');
    assertions.lineEquals(machine, 2, 'CHARLIE');
    assertions.lineEquals(machine, 3, 'DELTA');
    assertions.lineEquals(machine, 4, 'ECHO');
    assert.equal(assertions.toplineLineCount(machine), SOURCE.length - 1,
                 assertions.describe(machine, 'A one-line block must delete exactly that line.'));
    assertions.screenLacks(machine, 'Delete file');
});

test('^D without a marked block opens the Delete file dialog', () => {
    const machine = boot();
    machine.openFile('DSK1.BLOCKS');

    machine.combo('ctrl+d').run(30);

    // With no block marked the old behaviour stays: the file dialog opens.
    machine.waitForText('Delete file');
    assert.equal(machine.fileState().lines, SOURCE.length,
                 assertions.describe(machine, 'Opening the dialog must not touch the buffer.'));
});