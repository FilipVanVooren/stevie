'use strict';
// The editor buffer used to cap at ~10201 lines. The index reorg shifted
// the whole slot tail inside one five-page SAMS window (>b000->ffff) and
// asserted above 5 x 2048 = 10240 slots, so any mid-buffer insert past
// that line crashed the machine (docs/devs/wip-sams-scaling.md section 1).
//
// The multi-pass reorg (src/modules/sams.idx.reorg.asm) lifts the cap:
// slots shift in chunks of at most 8192, each chunk inside its own mapped
// five-page window, and the index may span its full 32-page range. These
// cases load a file past the old cap, then insert and delete a line near
// the top - shifts that cross chunk and index-page boundaries - and hold
// on to what the shifts did to the rest of the buffer.
//
// The file uses short, distinct lines: 12000 records must fit a 180 KB
// disk image (720 sectors) and the editor's 192-page SAMS range at once.
// Loading and saving that many records through the DSR takes far more
// frames than the default file timeout, so the cases raise it.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Lines in the big file - past the old 10240-slot reorg cap. */
const LINES = 12000;

/** 12000 records through the DSR need ~13k frames; the default is 8k. */
const BIG_IO_TIMEOUT = 30000;

/** Distinct, short records: 6 characters keep 12000 of them on one disk. */
function bigFile() {
    return Array.from({length: LINES}, (_, i) => `L${String(i + 1).padStart(5, '0')}`);
}

function boot(files = {}) {
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles(files), DSK2: disk.emptyDiskImage()}});
}

/** Jump to a 1-based line number through the goto dialog and land on it. */
function gotoLine(machine, line) {
    machine.combo('ctrl+g').run(10);
    machine.type(String(line)).run(5);
    machine.press('enter').run(30);
}

test('a file with more lines than the old reorg cap loads', () => {
    const machine = boot({BIGFILE: bigFile()});

    machine.openFile('DSK1.BIGFILE', {timeout: BIG_IO_TIMEOUT});

    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Loading a big file must not report an I/O error.'));
    assert.equal(machine.fileState().lines, LINES,
                 assertions.describe(machine, `All ${LINES} records must reach the editor buffer.`));
});

test('inserting and deleting a line above a huge buffer shifts the whole index', () => {
    const machine = boot({BIGFILE: bigFile()});
    machine.openFile('DSK1.BIGFILE', {timeout: BIG_IO_TIMEOUT});

    // --- Insert above the first line: the whole tail shifts up ---------
    machine.press('home').run(20);
    machine.press('f8').run(60);                // fctn 8: insert a line above
    assert.equal(machine.fileState().lines, LINES + 1,
                 assertions.describe(machine, 'The insert must add one line to the buffer.'));

    machine.type('TOP').run(20);
    assertions.lineEquals(machine, 1, 'TOP',
                 assertions.describe(machine, 'The new line must sit on top.'));
    assertions.lineEquals(machine, 2, 'L00001',
                 assertions.describe(machine, 'The old first line must survive the shift.'));

    // The upward shift runs in 8192-slot chunks: slot 3809 starts the
    // second chunk (12000 - 8191). Line 3810 (1-based) holds record
    // L03809 right after the chunk boundary.
    gotoLine(machine, 3810);
    assertions.lineEquals(machine, 1, 'L03809',
                 assertions.describe(machine, 'The line after the chunk boundary must be intact.'));

    // Index page boundary: 2048 slots per page.
    gotoLine(machine, 2049);
    assertions.lineEquals(machine, 1, 'L02048',
                 assertions.describe(machine, 'The line after the index-page boundary must be intact.'));

    // The tail: the shift moves the last slot one up and clears the
    // insert point - the last record must still be addressable.
    gotoLine(machine, LINES + 1);
    assertions.lineEquals(machine, 1, `L${String(LINES).padStart(5, '0')}`,
                 assertions.describe(machine, 'The last line must survive the shift.'));

    // --- Delete the inserted line: the tail shifts back down -----------
    gotoLine(machine, 1);                       // back to the TOP line
    machine.combo('fctn+3').run(60);            // fctn 3: delete the line
    assert.equal(machine.fileState().lines, LINES,
                 assertions.describe(machine, 'The delete must remove the inserted line.'));
    assertions.lineEquals(machine, 1, 'L00001',
                 assertions.describe(machine, 'The first record must be back on top.'));

    gotoLine(machine, LINES);
    assertions.lineEquals(machine, 1, `L${String(LINES).padStart(5, '0')}`,
                 assertions.describe(machine, 'The last line must survive the shift back.'));

    // --- A full round trip proves every slot survived both shifts ------
    machine.saveFile('DSK2.SAVED', {timeout: BIG_IO_TIMEOUT});
    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Saving must not report an I/O error.'));
    disk.flushWrites(machine);
    machine.run(30);
    assert.deepEqual(disk.records(machine, 'SAVED', {drive: 'DSK2'}), bigFile(),
                     'The saved file must be byte-identical to the loaded one.');
});