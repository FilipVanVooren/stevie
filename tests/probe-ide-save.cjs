'use strict';
// Device-and-size sweep for file saves - the diagnostic behind the open
// "I/O error when saving large files from an IDE card" report.
//
// What the cases in tests/cases/fileio.test.cjs cover (TIFDC round trips,
// the save position, the 80-column shape) this probe does not: it saves
// files of increasing size to *different emulated disk devices*, because
// the reported failure is device-specific - the TI FDC DSR is clean at
// every size, while the Myarc path corrupts the file past ~30720 bytes
// (120 sectors), independent of record width and of the disk's free
// space. See docs/devs/file-io-diagnostics.md, "Saving large files on a
// non-TI-FDC DSR".
//
// Run:  node tests/probe-ide-save.cjs            (all devices, size sweep)
//       STEVIE_TEST_MODE=4880 node tests/probe-ide-save.cjs
//
// The IDE card itself cannot be emulated (js99er offers NONE/TIFDC/
// MYARC/GENERIC); a repeat on the user's hardware is the remaining step,
// and with the status code now honest ("I/O error code:" shows the DSR's
// io.err.* value) the code in the message is the first thing to record.

const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');

const mode = process.env.STEVIE_TEST_MODE || '3080';
const DEVICES = ['TIFDC', 'MYARC', 'GENERIC'];
const SIZES = [700, 732, 733, 1024, 3300];

function boot(files = {}, device) {
    return bootStevie({mode, disk: device,
                       disks: {DSK1: disk.diskFiles(files), DSK2: disk.emptyDiskImage()}});
}

function saved(machine, name) {
    disk.flushWrites(machine);
    machine.run(30);
    return disk.records(machine, name, {drive: 'DSK2'});
}

async function sweep(device, lines) {
    const src = Array.from({length: lines},
        (_, i) => `LINE ${String(i + 1).padStart(5, '0')}`.padEnd(41, '.'));
    const m = boot({BIG: src}, device);
    m.openFile('DSK1.BIG');
    m.saveFile('DSK2.SAVED');
    const fail = m.ioFailure();
    if (fail) {
        console.log(`${device} ${lines} lines: IO FAIL: ${fail} (code ${m.ioErrorCode()})`);
        return;
    }
    const out = saved(m, 'SAVED');
    let firstBad = -1;
    for (let i = 0; i < lines; i++) {
        if (out[i] !== src[i]) { firstBad = i; break; }
    }
    const bytes = firstBad >= 0 ? (firstBad + 1) * 42 : lines * 42;
    console.log(`${device} ${lines} lines: ${firstBad < 0 ? 'ok' :
        `CORRUPT from record ${firstBad} (~${bytes} bytes), file holds ${out.length} records`}`);
}

(async () => {
    for (const device of DEVICES) {
        for (const lines of SIZES) await sweep(device, lines);
    }
})();