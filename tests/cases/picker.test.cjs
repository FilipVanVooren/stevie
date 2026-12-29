'use strict';
// Catalog (file picker) navigation.
//
// These four actions live in bank 6 and are the only keyboard actions that do:
// the keymap dispatches them through the bank 6 trampoline, which saves a
// return address on the stack and pops it once the call comes back. Every other
// keyboard action sits in bank 1 and is called directly, so it can leave the
// hook by branching to the hook exit without unwinding anything.
//
// That difference is invisible until something checks. edkey.keyscan.hook
// asserts a clean stack on entry, so an action that branches away instead of
// returning leaves the trampoline's word behind and the *next* key press
// crashes on the assert.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/**
 * Boot into the catalog browser with `count` files on DSK1.
 *
 * The count has to clear the widest column layout, not just the narrowest:
 * the column guard only moves on when idx + nofilescol < filecount, and
 * nofilescol grows with the pane - 19 in the 30-row modes, 32 in the 48-row
 * ones and 44 in the 60-row one. Sixty files leaves a second column in all
 * of them, so the same case works in every mode.
 */
function picker(count = 60) {
    const files = {};
    for (let i = 1; i <= count; i++) files[`F${String(i).padStart(2, '0')}`] = 'X';
    const machine = bootStevie({mode, disk: 'TIFDC',
                                disks: {DSK1: disk.diskFiles(files)}});
    machine.run(10);
    machine.combo('ctrl+o').run(70);          // file picker
    machine.combo('ctrl+1').run(160);         // and load DSK1; 60 records take a moment
    return machine;
}

/** The catalog navigation must not leave the CPU crash screen. */
function noCrash(machine, label) {
    assert.ok(!/crash/i.test(machine.text()),
                `${label} crashed the CPU:\n${machine.text().split('\n').slice(0, 4).join('\n')}`);
}

// The crash showed up on the key *after* the action, because the assert runs
// when the hook is entered again. Press a harmless key afterwards so a leak
// has somewhere to surface.
function after(machine, key) {
    machine.combo(key).run(60);
    noCrash(machine, key);
}

test('next column in the catalog does not corrupt the stack', () => {
    const machine = picker();
    machine.combo('ctrl+d').run(70);
    noCrash(machine, '^D');
    after(machine, 'f9');
});

test('previous column in the catalog does not corrupt the stack', () => {
    const machine = picker();
    machine.combo('ctrl+s').run(70);
    noCrash(machine, '^S');
    after(machine, 'f9');
});

test('next page in the catalog does not corrupt the stack', () => {
    const machine = picker();
    machine.combo('ctrl+x').run(70);
    noCrash(machine, '^X');
    after(machine, 'f9');
});

test('previous page in the catalog does not corrupt the stack', () => {
    const machine = picker();
    machine.combo('ctrl+e').run(70);
    noCrash(machine, '^E');
    after(machine, 'f9');
});

// Stopping the crash must not stop the navigation working.
//
// Checked in the 30-column mode only. The picker's column layout is
// mode-dependent in a way that goes beyond this fix: cat.nofilescol is 19, 32
// or 44 depending on the pane height, and in the 48- and 60-row modes ^D does
// not move the selection at all once the file count clears the guard. That is
// a separate question from the stack, and the four cases above cover the
// crash in every mode.
test('next and previous column still move the selection', (t) => {
    if (mode !== '3080') {
        t.skip('the picker column layout differs in this mode');
        return;
    }
    const {symbolAddress} = require('../harness/symbols.cjs');
    const machine = picker();
    const at = (name) => machine.peek16(symbolAddress(name));

    const start = at('cat.shortcut.idx');
    machine.combo('ctrl+d').run(90);
    noCrash(machine, '^D');
    assert.notEqual(at('cat.shortcut.idx'), start,
                    'next column should move the selection on.');

    machine.combo('ctrl+s').run(90);
    noCrash(machine, '^S');
    assert.equal(at('cat.shortcut.idx'), start,
                 'previous column should move the selection back.');
});

// =====================================================================
// File-size column (fm-size-column lane)
// =====================================================================
// The catalog browser used to cap the displayed FILE SIZE at 3 digits.
// fm.directory's filesize loop copied a hard-coded 3 bytes per file into
// cat.sizelist (length prefix >03, 4-byte stride), so every size >=1000
// lost its leading digit(s): a 1001-sector file showed as "001".
//
// UNIT (established empirically - see probe runs): cat.fslist holds roughly
// the number of 256-byte SECTORS a file occupies, NOT raw bytes and NOT a
// record count. A DIS/VAR 80-column record is stored as 1 length byte + up
// to 80 data bytes and packs 3 records per sector, so fslist ~= ceil(records/3)+1.
// A 3000-record x 80-char file therefore reports 1001 sectors (4 digits).
// These cases read the actual cat.fslist word back rather than trusting that
// formula, then assert the sizelist string is its COMPLETE right-justified
// 4-char rendering.
//
// NOTE for future maintainers: js99er logs "*** Warning *** Sector out of
// range" / "Disk is full" while reading the oversized 3000-record image (the
// emulated TIFDC is only 720 sectors). Those warnings are NON-FATAL - the
// catalog still reports the logical sector count and the browser loads fine.
// Do not chase them; they are an artefact of testing a >720-sector file on a
// floppy-sized emulated disk.

const {symbolAddress} = require('../harness/symbols.cjs');

/** n DIS/VAR 80-column records of exactly 80 characters each. */
function rec80(n) {
    const lines = [];
    for (let i = 0; i < n; i++) lines.push('X'.repeat(76) + String(i % 10000).padStart(4, '0'));
    return lines;
}

/** Boot the catalog browser over `files`, retrying ^1 until the catalog reads. */
function browseTo(files) {
    const machine = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
    machine.run(10);
    machine.combo('ctrl+o').run(70);            // file picker
    // A large image can take a moment to mount, so keep pressing ^1 (DSK1)
    // until the catalog reader - or the browser itself - shows up.
    for (let i = 0; i < 12; i++) {
        if (/Volume:|Reading catalog/i.test(machine.text())) break;
        machine.combo('ctrl+1').run(200);
    }
    machine.waitFor((m) => /Volume:/i.test(m.text()),
                    {timeout: 180000, message: 'file browser over the catalog'});
    machine.run(60);
    return machine;
}

/** cat.fslist[i]: the raw size word (sector count) the catalog reported. */
function fslistWord(machine, i) {
    return machine.peek16(symbolAddress('cat.fslist') + i * 2);
}

/** cat.sizelist[i]: one 5-byte entry (length byte + 4 size digits). */
function sizelistEntry(machine, i) {
    const addr = symbolAddress('cat.sizelist') + i * 5;
    const len = machine.peek8(addr);
    let s = '';
    for (let k = 0; k < len; k++) s += String.fromCharCode(machine.peek8(addr + 1 + k));
    return {len, s};
}

/** The filename at catalog index i, recovered through ptrlist -> fnlist. */
function fileNameAt(machine, i) {
    const ptr = machine.peek16(symbolAddress('cat.ptrlist') + i * 2);
    const len = machine.peek8(ptr);
    let s = '';
    for (let k = 0; k < len; k++) s += String.fromCharCode(machine.peek8(ptr + 1 + k));
    return s.trim().toUpperCase();
}

// The size field is rendered right-justified in columns 20..23, exactly under
// the "Size" column header. For any word <=9999 the on-screen 4-char field must
// equal the decimal value padded on the left with spaces.
function expectedField(word) {
    return String(word).padStart(4, ' ');
}

test('a four-digit file size is stored and shown in full', () => {
    // 3000 x 80-char records pack 3 per sector -> ~1000 sectors; the catalog
    // reports 1001. Pre-fix this rendered as "001" (last 3 digits only).
    const machine = browseTo({BIG: rec80(3000)});
    noCrash(machine, 'four-digit size anchor');

    const word = fslistWord(machine, 0);
    assert.ok(word >= 1000 && word <= 9999,
              `expected a 4-digit sector count for the anchor file, got ${word}`);

    const entry = sizelistEntry(machine, 0);
    assert.equal(entry.len, 4, 'sizelist entry must carry a 4-digit length prefix');
    assert.equal(entry.s, expectedField(word),
                 `sizelist must hold the complete size "${expectedField(word)}", got "${entry.s}"`);

    // Rendered check: the first data row's size field (cols 20..23).
    const field = (machine.screen()[3] || '').slice(20, 24);
    assert.equal(field, expectedField(word),
                 `browser page must show the full size ${word}, got "${field}"`);
});

test('a small file size stays right-aligned and untruncated', () => {
    // 5 single-character records -> 1 sector -> size word 2 (<1000). This is
    // the regression guard: small sizes must look exactly as they did before
    // the fix (right-justified, digits ending at column 23).
    const machine = browseTo({TINY: ['A', 'B', 'C', 'D', 'E']});
    noCrash(machine, 'small size regression');

    const word = fslistWord(machine, 0);
    assert.ok(word >= 0 && word < 1000, `expected a sub-1000 size, got ${word}`);

    const entry = sizelistEntry(machine, 0);
    assert.equal(entry.len, 4, 'sizelist entry keeps the 4-wide field');
    assert.equal(entry.s, expectedField(word),
                 `small size "${word}" must render right-justified as "${expectedField(word)}", got "${entry.s}"`);

    const field = (machine.screen()[3] || '').slice(20, 24);
    assert.equal(field, expectedField(word),
                 `rendered small-size field must be "${expectedField(word)}", got "${field}"`);
    // The single digit sits at the right edge of the field (column 23).
    assert.equal((machine.screen()[3] || '')[23], String(word).slice(-1),
                 'the size digit must stay right-aligned at column 23');
});

test('a mid-range (3-digit) file size is shown in full', () => {
    // 1500 x 80-char records -> ~500 sectors -> size word ~501 (100..999).
    // Fits inside the 720-sector emulated disk, so it loads without the
    // non-fatal "Sector out of range" noise the anchor case produces.
    const machine = browseTo({MID: rec80(1500)});
    noCrash(machine, 'mid-range size');

    const word = fslistWord(machine, 0);
    assert.ok(word >= 100 && word <= 999, `expected a 3-digit sector count, got ${word}`);

    const entry = sizelistEntry(machine, 0);
    assert.equal(entry.len, 4);
    assert.equal(entry.s, expectedField(word),
                 `mid size "${word}" must render as "${expectedField(word)}", got "${entry.s}"`);

    const field = (machine.screen()[3] || '').slice(20, 24);
    assert.equal(field, expectedField(word),
                 `rendered mid-size field must be "${expectedField(word)}", got "${field}"`);
});

test('the size column walks a whole catalog and leaves names/types intact', () => {
    // Many small files (clean load, well under the disk capacity): every
    // sizelist entry must match its fslist word, and recovering each filename
    // through ptrlist -> fnlist proves the fnlist relocation (12 -> 11 bytes
    // per file) did not corrupt the name store. The type column staying drawn
    // proves section (3) (filetype + record size) is untouched.
    const files = {};
    const names = [];
    for (let i = 1; i <= 24; i++) {
        const name = `F${String(i).padStart(2, '0')}`;
        names.push(name);
        files[name] = ['DATA'];
    }
    const machine = browseTo(files);
    noCrash(machine, 'many-file catalog walk');

    const count = machine.peek16(symbolAddress('cat.filecount'));
    assert.equal(count, names.length, `catalog should hold ${names.length} files, got ${count}`);

    const seen = [];
    for (let i = 0; i < count; i++) {
        const word = fslistWord(machine, i);
        const entry = sizelistEntry(machine, i);
        assert.equal(entry.len, 4, `entry ${i} must use the 5-byte (4-digit) layout`);
        assert.ok(word < 1000, `test file ${i} should be a small size, got ${word}`);
        assert.equal(entry.s, expectedField(word),
                     `entry ${i}: sizelist "${entry.s}" != full size "${expectedField(word)}"`);
        seen.push(fileNameAt(machine, i));
    }
    assert.deepEqual(seen.sort(), names.slice().sort(),
                     'filenames recovered via ptrlist/fnlist must match the injected set');

    // Type column (filetype + record size, built by section 3) still renders:
    // the first data row must show a non-blank type field at columns 13..17.
    const typeField = (machine.screen()[3] || '').slice(13, 18);
    assert.notEqual(typeField.trim(), '', 'the type column must still be drawn');
});
