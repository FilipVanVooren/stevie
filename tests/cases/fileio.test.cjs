'use strict';
// File I/O with files that are big enough to matter.
//
// The existing cases read and write a handful of records; a user reports I/O
// errors while loading and saving a ±3300 line source file from an IDE card,
// where a single operation runs for seconds and crosses SAMS pages, index
// pages and thousands of disk sectors. These cases keep such a file openable
// and byte-identical after a round trip, and pin down two behaviours that the
// report turned up (both marked `failing`, see docs/devs/file-io-diagnostics.md):
//
//   * line termination writes an 81-byte record for an 80-column line, which
//     is longer than the DIS/VAR 80 record the PAB declares;
//   * the code in "I/O error code:" is not the status code the DSR reported.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, FILE_STATE} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const assertions = require('../harness/assert.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/**
 * Lines in the "big" file: enough to cross the 1024-line index page and many
 * SAMS pages, at a record length that never fills a disk sector exactly.
 * js99er's DSR loses end-of-file on records whose length plus the count byte
 * divides 256 (31, 63, ...), which Stevie cannot tell from a broken file.
 *
 * STEVIE_TEST_BIG_LINES reproduces a file of a given size, e.g. the reported
 * TI Invaders source: STEVIE_TEST_BIG_LINES=3300 tests/run.sh fileio
 */
const LINES = Number(process.env.STEVIE_TEST_BIG_LINES || 1200);
const WIDTH = 41;

/** DSR status codes, from spectra2's equates/fio.equ (bits 5-7 of PAB byte 1). */
const IO_ERR = {noError: 0, writeProtected: 1, badOpen: 2, illegalOperation: 3,
                outOfSpace: 4, eof: 5, deviceError: 6, fileError: 7};

/** Records of the big file: distinct content, no trailing blanks. */
function bigFile(lines = LINES) {
    return Array.from({length: lines},
                      (_, i) => `LINE ${String(i + 1).padStart(5, '0')} * ${'x'.repeat(WIDTH - 17)}`
                                .padEnd(WIDTH, '.'));
}

/** Boot with DSK1 holding `files` and an empty, writable DSK2. */
function boot(files = {}) {
    return bootStevie({mode, disk: 'TIFDC',
                       disks: {DSK1: disk.diskFiles(files), DSK2: disk.emptyDiskImage()}});
}

/** Run until the write flush landed in the image, then read the file back. */
function savedRecords(machine, name, drive = 'DSK2') {
    disk.flushWrites(machine);
    machine.run(30);
    return disk.records(machine, name, {drive});
}

/** The status code the DSR left in VDP PAB byte 1 (bits 5-7). */
function dsrStatusCode(machine) {
    const pab = symbolAddress('fh.vpab');
    assert.ok(pab !== null, 'fh.vpab is missing from the assembler listing.');
    return (machine.peekVdp8(pab + 1) >> 5) & 7;
}

test('the file state addresses still match the assembler listing', () => {
    for (const [name, entry] of Object.entries(FILE_STATE)) {
        assert.equal(symbolAddress(entry.symbol), entry.address,
                     `harness FILE_STATE.${name} no longer points at ${entry.symbol}.`);
    }
});

test('a big file loads into the editor without an I/O error', () => {
    const machine = boot({BIGFILE: bigFile()});

    machine.openFile('DSK1.BIGFILE');

    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Loading a big file must not report an I/O error.'));
    assert.match(machine.screen()[0], /Load completed/i,
                 assertions.describe(machine, 'The top line must report the load.'));
    assert.equal(machine.fileState().lines, LINES,
                 assertions.describe(machine, `All ${LINES} records must reach the editor buffer.`));
});

test('a big file is written back record for record', () => {
    const source = bigFile();
    const machine = boot({BIGFILE: source});

    machine.openFile('DSK1.BIGFILE');
    machine.saveFile('DSK2.SAVED');

    assert.equal(machine.ioFailure(), null,
                 assertions.describe(machine, 'Saving a big file must not report an I/O error.'));
    assert.deepEqual(savedRecords(machine, 'SAVED'), source,
                     assertions.describe(machine, 'The saved file must hold the loaded records.'));
});

// Stevie appends the line termination character without checking the record
// length it declared in the PAB (src/modules/fh.file.write.edb.asm, "1b: Write
// line termination character"), so an 80-column line becomes an 81-byte record.
// The emulated DSR accepts it and silently truncates on the way back; a real
// DSR rejects the write instead - which is how a save turns into an I/O error.
test.failing('line termination keeps every record within the DIS/VAR 80 limit', () => {
    const wide = 'B'.repeat(80);
    const source = ['FIRST LINE', wide, 'LAST LINE'];
    const machine = boot({WIDE: source});

    machine.openFile('DSK1.WIDE');
    machine.saveFile('DSK2.WIDE', {lineTerm: true});

    const records = savedRecords(machine, 'WIDE');
    assert.ok(records, assertions.describe(machine, 'The save must produce a file.'));
    const tooLong = records.filter((record) => record.length > 80);
    assert.deepEqual(tooLong, [],
                     assertions.describe(machine,
                       `Records of ${tooLong.map((r) => r.length).join(', ')} bytes exceed the ` +
                       'DIS/VAR 80 record length the PAB declares.'));
});

// Stevie shows whatever `_file.record.fop` handed back in @fh.pabstat: the DSR
// error nibble with an address byte next to it, and >00 whenever its DSRLNK
// walked past the DSR that reported the error. The real code stays in VDP PAB
// byte 1 (see docs/devs/file-io-diagnostics.md).
test.failing('a failed load reports the status code the DSR reported', () => {
    const machine = boot({PRESENT: ['HELLO']});

    assert.throws(() => machine.openFile('DSK1.MISSING'), /Failed loading file/);

    assert.equal(dsrStatusCode(machine), IO_ERR.fileError,
                 assertions.describe(machine, 'The DSR must report a missing file as 7.'));
    assert.equal(machine.ioErrorCode(), dsrStatusCode(machine),
                 assertions.describe(machine, 'Stevie must show the DSR status code.'));
});

test('a second failing load reports the same thing as the first', () => {
    const machine = boot({PRESENT: ['HELLO']});
    const seen = [];

    for (const attempt of [1, 2]) {
        try {
            machine.openFile('DSK1.MISSING');
            assert.fail(`attempt ${attempt} loaded a file that is not on the disk`);
        } catch (error) {
            assert.match(String(error.message), /Failed loading file/, String(error.message));
        }
        seen.push({code: machine.ioErrorCode(), message: machine.ioFailure()});
        machine.run(150);                 // let the one-shot clear the message
    }

    assert.deepEqual(seen[1], seen[0],
                     assertions.describe(machine, 'A repeated failure must not change what Stevie reports.'));
});

test('the editor still works after a file operation failed', () => {
    const machine = boot({PRESENT: ['HELLO']});

    try {
        machine.openFile('DSK1.MISSING');
    } catch (error) {
        assert.match(String(error.message), /Failed loading file/);
    }
    machine.run(150);

    machine.type('BACK TO WORK');
    assert.match(machine.screen().slice(1, 3).join('\n'), /BACK TO WORK/,
                 assertions.describe(machine, 'A failed load must not leave the editor frozen.'));
});
