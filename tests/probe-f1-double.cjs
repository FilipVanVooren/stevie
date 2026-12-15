'use strict';
// Scratch probe for the double-fire reported during manual verification of
// the favorites feature: one press of the flag key in the "Open file" dialog
// showed "Added to favorites" and then immediately "Favorite removed".
// The press was F1 when the bug was found; the flag binding has since moved
// to ^K (F1 is the filename field's delete-character key), so the probe
// replays the Ctrl+K chord against the same action.
//
// The committed cases press F1 with the harness's fixed 6-frame hold
// (tests/harness/input.cjs DEFAULTS), which is shorter than a deliberate
// human press and releases FCTN and the digit in the same frame. This probe
// replays press-timing variations frame by frame, samples the overlay message
// and cfg.fav.count (which changes by exactly one per toggle) every frame,
// and peeks the repeat state to see what, if anything, re-fires the action.
//
// Run:  node tests/probe-f1-double.cjs
//       STEVIE_TEST_MODE=4880 node tests/probe-f1-double.cjs

const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const config = require('./harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

// Keyboard state (src/modules/equ.asm, core1 = >a000)
const KB = {flags: 0xa026, key1: 0xa028, key2: 0xa02a,
            rkey: 0xa036, rcount: 0xa038, rallow: 0xa03a, remapmit: 0xa03c,
            rfocus: 0xa03e, rdialog: 0xa040, rmods: 0xa042, rslow: 0xa044};
// The favorites list (src/modules/cfg.fav.asm via equ.asm)
const FAV = {count: 0xfa00, list: 0xfa40, entrySize: 62};

const FAV_MESSAGES = /Added to favorites|Favorite removed|Favorite list full/;

function favorites(machine) {
    const count = machine.peek16(FAV.count);
    const entries = [];
    for (let i = 0; i < count; i++) {
        const address = FAV.list + i * FAV.entrySize;
        const length = machine.peek8(address);
        let text = '';
        for (let k = 0; k < length; k++) text += String.fromCharCode(machine.peek8(address + 1 + k));
        entries.push(text);
    }
    return entries;
}

function boot() {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({AAA: ['FIRST']})}});
}

function openCatalog(machine) {
    machine.combo('ctrl+o').run(40);      // the Open dialog
    machine.combo('ctrl+1').run(100);     // and the DSK1 catalog
    return machine;
}

/**
 * Replay a cell schedule and sample per frame.
 * @param {object} machine
 * @param {Array<{at:number, set?:Array, clear?:Array}>} events per-frame cell changes
 * @param {number} frames total frames to run
 * @returns {{fires:number, messages:string[], list:string[], state:any[]}}
 */
function replay(machine, events, frames) {
    const cols = machine.keyboard().columns;
    const byFrame = new Map();
    for (const ev of events) {
        if (!byFrame.has(ev.at)) byFrame.set(ev.at, []);
        byFrame.get(ev.at).push(ev);
    }
    let count = 0;                       // toggles seen (count deltas)
    let prevCount = machine.peek16(FAV.count);
    const messages = [];
    const state = [];
    let lastMsg = null;
    let prev = null;
    for (let frame = 0; frame < frames; frame++) {
        for (const ev of byFrame.get(frame) || []) {
            for (const k of ev.set || []) cols[k.col][k.row] = true;
            for (const k of ev.clear || []) cols[k.col][k.row] = false;
        }
        machine.run(1);
        const now = machine.peek16(FAV.count);
        if (now !== prevCount) { count += Math.abs(now - prevCount); prevCount = now; }
        const match = machine.text().match(FAV_MESSAGES);
        const msg = match ? match[0] : null;
        if (msg && msg !== lastMsg) messages.push(`f${frame}:${msg}`);
        lastMsg = msg;
        const cur = `cnt=${now} key1=>${machine.peek16(KB.key1).toString(16)}`
                  + ` rkey=>${machine.peek16(KB.rkey).toString(16)}`
                  + ` allow=>${machine.peek16(KB.rallow).toString(16)}`
                  + ` emit=>${machine.peek16(KB.remapmit).toString(16)}`
                  + ` count=>${machine.peek16(KB.rcount)}`
                  + ` mods=>${machine.peek16(KB.rmods).toString(16)}`;
        if (cur !== prev) state.push(`f${frame} ${cur}`);
        prev = cur;
    }
    return {fires: count, messages, list: favorites(machine), state};
}

// The flag chord (^K) as TIKeys, and pieces of it for staggered schedules.
// fctn/x drive the FE/X selection move one variant starts from.
function keys(machine) {
    const {TIKey} = machine;
    return {mod: TIKey.Ctrl, letter: TIKey.KeyK, fctn: TIKey.Fctn, x: TIKey.KeyX,
            chord: [TIKey.Ctrl, TIKey.KeyK]};
}

const VARIANTS = [
    // name, schedule(machine) -> events, frames to watch
    ['baseline 6/10 (what the tests do)', (k) => [
        {at: 0, set: k.chord}, {at: 6, clear: k.chord}], 60],
    ['hold 35 frames (past the 30-frame repeat delay)', (k) => [
        {at: 0, set: k.chord}, {at: 35, clear: k.chord}], 90],
    ['hold 70 frames (~1.2 s, message clears mid-hold)', (k) => [
        {at: 0, set: k.chord}, {at: 70, clear: k.chord}], 120],
    ['hold 150 frames (2.5 s deliberate press)', (k) => [
        {at: 0, set: k.chord}, {at: 150, clear: k.chord}], 200],
    ['Ctrl held 8 frames before the letter', (k) => [
        {at: 0, set: [k.mod]}, {at: 8, set: [k.letter]}, {at: 40, clear: k.chord}], 90],
    ['letter released before Ctrl', (k) => [
        {at: 0, set: k.chord}, {at: 30, clear: [k.letter]}, {at: 36, clear: [k.mod]}], 90],
    ['Ctrl held alone for 20 frames first', (k) => [
        {at: 0, set: [k.mod]}, {at: 20, set: [k.letter]}, {at: 50, clear: k.chord}], 100],
    ['after an FCTN/X selection move', (k) => [
        {at: 0, set: [k.fctn, k.x]}, {at: 6, clear: [k.fctn, k.x]},
        {at: 10, set: k.chord}, {at: 40, clear: k.chord}], 100],
];

for (const [name, schedule, frames] of VARIANTS) {
    const machine = openCatalog(boot());
    const result = replay(machine, schedule(keys(machine)), frames);
    console.log(`\n=== ${name}`);
    console.log(`    toggles: ${result.fires}   favorites: ${JSON.stringify(result.list)}`);
    console.log(`    messages: ${result.messages.length ? result.messages.join(' -> ') : '(none)'}`);
    for (const line of result.state.slice(0, 20)) console.log(`      ${line}`);
}