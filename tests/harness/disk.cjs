'use strict';
// Disk images for the file-I/O cases.
//
// The TIFDC DSR is built into js99er, so a case only needs a disk *image*:
// build one with `diskImage()`, hand the buffer to createMachine as
// `disks: {DSK1: image}`, and read what Stevie wrote back with `records()`.
// Images are DIS/VAR 80 in the TIFILES container, which is the format js99er's
// own DiskImage parser reads - so the emulator parses exactly what it serves.

const {loadEmulator} = require('./machine.cjs');
const {installDom} = require('./dom.cjs');
const {js99erHome} = require('./config.cjs');

const SECTOR = 256;
const HEADER = 128;
const RECORD_MAX = 80;

/**
 * TIFILES container for DIS/VAR 80 records.
 *
 * A record is `<length><bytes>` and never crosses a sector; the rest of a
 * sector is >ff, which js99er's parser reads as "no more records".
 *
 * @param {string[]} lines one record per entry ('' keeps an empty record)
 * @param {string} name TI file name (max 8 characters, no dot)
 */
function tifiles(lines, name = 'FILE') {
    const bytes = (text) => Array.from(Buffer.from(text, 'ascii'));

    const sectors = [];
    let sector = [];
    const closeSector = () => {
        while (sector.length < SECTOR) sector.push(0xff);
        sectors.push(sector);
        sector = [];
    };
    for (const line of lines) {
        const record = bytes(line).slice(0, RECORD_MAX);
        if (sector.length + 1 + record.length > SECTOR) closeSector();
        sector.push(record.length, ...record);
    }
    closeSector();

    const header = new Array(HEADER).fill(0);
    const place = (offset, list) => list.forEach((b, i) => { header[offset + i] = b; });
    header[0] = 7;
    place(1, bytes('TIFILES'));
    header[8] = (sectors.length >> 8) & 0xff;
    header[9] = sectors.length & 0xff;
    header[0x0a] = 0x80;                                  // variable, display, data
    header[0x0b] = Math.floor(SECTOR / (RECORD_MAX + 1)); // records per sector
    header[0x0c] = 0;                                     // last sector exactly filled
    header[0x0d] = RECORD_MAX;                            // record length
    place(0x10, bytes(String(name).toUpperCase().padEnd(10).slice(0, 10)));

    return Uint8Array.from([].concat(header, ...sectors));
}

/**
 * A DSK1 image holding the given DIS/VAR 80 files.
 *
 * @param {Object<string, string[]>} files file name to records (max 8 characters)
 *
 * Needs the emulator loaded, so it must run after `installDom()` - which this
 * does itself (both are memoised), letting a case build its disk before boot.
 */
function diskFiles(files) {
    installDom(js99erHome());
    const {DiskImage} = loadEmulator(js99erHome());
    const image = new DiskImage('DSK1', () => {});
    for (const [name, lines] of Object.entries(files)) {
        if (!image.loadTIFile(name, tifiles(lines, name), false)) {
            throw new Error(`Could not build a DIS/VAR 80 image for ${name}`);
        }
    }
    return Buffer.from(image.getBinaryImage());
}

/** A DSK1 image holding a single DIS/VAR 80 file. */
function diskImage(name, lines) {
    return diskFiles({[name]: lines});
}

/** A formatted DSK1 with no files on it. */
function emptyDiskImage() {
    installDom(js99erHome());
    const {DiskImage} = loadEmulator(js99erHome());
    const image = new DiskImage('DSK1', () => {});
    return Buffer.from(image.getBinaryImage());
}

/** The live DiskImage of a drive (js99er re-parses it after a write flush). */
function diskImageOf(machine, drive = 'DSK1') {
    const found = machine.console.getDiskDrives().find((d) => d.getName() === drive);
    return found ? found.getDiskImage() : null;
}

/**
 * Current content of a drive as an image buffer - what a second machine can
 * boot with, so a case can check that Stevie reads back what it wrote.
 * Flush pending writes first (`flushWrites`), js99er re-parses on the flush.
 */
function snapshot(machine, drive = 'DSK1') {
    const image = diskImageOf(machine, drive);
    if (!image) throw new Error(`No ${drive} in this machine.`);
    return Buffer.from(image.getBinaryImage());
}

/** Is a file in the drive's catalogue? */
function hasFile(machine, name, options = {}) {
    const image = diskImageOf(machine, options.drive);
    return Boolean(image && image.getFiles()[String(name).toUpperCase()]);
}

/**
 * Records of a file as strings; null when the file is not on the disk.
 * Trailing blanks are kept: they are part of what Stevie wrote.
 */
function records(machine, name, options = {}) {
    const image = diskImageOf(machine, options.drive);
    const file = image && image.getFiles()[String(name).toUpperCase()];
    if (!file) return null;
    return file.getRecords().map((r) => Buffer.from(r.getData()).toString('ascii'));
}

/**
 * js99er does not update a disk image when the TI closes a file: writes are
 * flushed by a 2 s virtual timer. Advance the clock before reading records back.
 */
function flushWrites(machine, {ms = 2100} = {}) {
    machine.clock.advance(ms);
    return machine;
}

module.exports = {tifiles, diskFiles, diskImage, emptyDiskImage, diskImageOf, snapshot,
                  hasFile, records, flushWrites, RECORD_MAX};
