'use strict';
// Scratch probe part 3: does a FAST, non-repeat-armed action re-fire while
// its key is held? The fav.toggle re-fire cycle (~25-34 frames) matches the
// duration of its synchronous cfg.fav.save disk write, so the question is
// whether the re-delivery follows *blocking* actions only, or every held key.
//
// Ctrl+Z (pane.colorscheme.cycle, bank 4, fast, not in keymap_repeat.actions)
// cycles @tv.colorscheme (>a212) once per fire. Hold it 100 frames and count
// changes. Control: the same hold on the favorites flag key in the Open
// dialog (the bug; F1 when found, ^K since - F1 is the filename field's
// delete-character key).

const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const config = require('./harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const COLORS = 0xa212;      // tv.colorscheme
const FAVCNT = 0xfa00;      // cfg.fav.count

function boot() {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({AAA: ['FIRST']})}});
}

function hold(machine, chord, frames) {
    const cols = machine.keyboard().columns;
    for (const k of chord) cols[k.col][k.row] = true;
    const changes = [];
    let prev = null;
    for (let f = 0; f < frames; f++) {
        machine.run(1);
        const now = machine.peek16(COLORS);
        if (prev === null) prev = now;
        if (now !== prev) { changes.push(`f${f}:${now}`); prev = now; }
    }
    for (const k of chord) cols[k.col][k.row] = false;
    machine.run(20);
    return changes;
}

// --- Ctrl+Z held in the editor (fast action) ---
const m1 = boot();
const {TIKey} = m1;
const ch = [TIKey.Ctrl, TIKey.KeyZ];
const zChanges = hold(m1, ch, 100);
console.log(`Ctrl+Z held 100 frames: ${zChanges.length} fires  [${zChanges.join(' ')}]`);

// --- Ctrl+Z tapped 3 times with gaps (sanity: each tap must fire once) ---
const m2 = boot();
const taps = [];
for (let i = 0; i < 3; i++) {
    for (const k of ch) m2.keyboard().columns[k.col][k.row] = true;
    m2.run(6);
    for (const k of ch) m2.keyboard().columns[k.col][k.row] = false;
    m2.run(10);
    taps.push(m2.peek16(COLORS));
}
console.log(`Ctrl+Z tapped 3x (6/10): colorscheme after each tap: ${taps.join(' -> ')}`);

// --- The flag chord held in the Open dialog (the bug, for comparison) ---
const m3 = boot();
m3.combo('ctrl+o').run(40);
m3.combo('ctrl+1').run(100);
const flag = [TIKey.Ctrl, TIKey.KeyK];
for (const k of flag) m3.keyboard().columns[k.col][k.row] = true;
const fires = [];
let prevCnt = m3.peek16(FAVCNT);
for (let f = 0; f < 100; f++) {
    m3.run(1);
    const now = m3.peek16(FAVCNT);
    if (now !== prevCnt) { fires.push(`f${f}`); prevCnt = now; }
}
for (const k of flag) m3.keyboard().columns[k.col][k.row] = false;
// Every entry of `fires` is one toggle (cfg.fav.count changes by one each);
// before the fix this read 5 for the same hold (f0 f34 f59 f84 + the press).
console.log(`^K held 100 frames in the Open dialog: ${fires.length} toggles  [${fires.join(' ')}]`);