'use strict';
// Keyboard white-box trace diagnostic (WIP-keyboard-timing.md §7.1).
//
// Dumps the per-frame keyboard workspace (>8375 keycode latch, >837C new-key
// flag, >83C6..CA ISRWS debounce/edge state) while typing, for manual
// inspection and for engine-era comparison: a rom0_kscan_on=2 build should
// show zero missed pulses in the tap/fast/roll scenarios where the shipped
// ROM path drops keys (the acceptance pins live in cases/kbd-timing.test.cjs).
//
// Usage:
//   JS99ER_HOME=... STEVIE_TEST_MODE=3080 node probe-kbd-trace.cjs [scenario]
// scenarios: defaults | tap | fast | roll | life   (default: all)
// Environment: TRACE_VERBOSE=1 prints every sampled frame, not summaries.

const {bootStevie} = require('./harness/stevie.cjs');
const bounce = require('./harness/bounce.cjs');

const mode = process.env.STEVIE_TEST_MODE || '3080';
const STR = process.argv[3] || 'THEQUICKBROWNFOXJUMPS';
const WS_CODE = 0x8375, WS_NEW = 0x837C, WS_ISR = 0x83c6;

function rd(machine) {
    return {
        code: machine.peek8(WS_CODE), fresh: machine.peek8(WS_NEW),
        isr: [0, 1, 2, 3, 3 + 1, 4].slice(0, 5).map((i) => machine.peek8(WS_ISR + i)),
    };
}
const hex = (b) => b.toString(16).padStart(2, '0');

function prepare() {
    const machine = bootStevie({mode});
    machine.run(60);
    machine.keyboard().alphaLock = true;
    return machine;
}

function seqTyping(machine, str, hold, gap, label) {
    const cols = machine.keyboard().columns;
    console.log(`\n=== ${label}: hold=${hold} gap=${gap} ===`);
    for (const ch of str) {
        const cells = bounce.cellsFor(machine, ch);
        for (const [c, r] of cells) cols[c][r] = true;
        let seen = [];
        for (let i = 0; i < hold; i++) {
            machine.run(1);
            const s = rd(machine);
            if (process.env.TRACE_VERBOSE) {
                console.log(`  '${ch}' hold f${i}: code=${hex(s.code)} fresh=${hex(s.fresh)} isr=${s.isr.map(hex).join(' ')}`);
            }
            if (s.fresh >= 0x20) seen.push(i);
        }
        for (const [c, r] of cells) cols[c][r] = false;
        machine.run(gap);
        if (!process.env.TRACE_VERBOSE) {
            const s = rd(machine);
            console.log(`  '${ch}': pulses@[${seen.join(',')}] end-state code=${hex(s.code)} fresh=${hex(s.fresh)} isr=${s.isr.map(hex).join(' ')}`);
        }
    }
    console.log('  landed row:', JSON.stringify((machine.screen()[1] || '').trimEnd()));
}

const which = process.argv[2] || 'all';
if (which === 'life' || which === 'all') {
    const machine = prepare();
    console.log('=== single-key lifecycle (A held 8 frames, then released) ===');
    const cells = bounce.cellsFor(machine, 'A');
    const cols = machine.keyboard().columns;
    for (const [c, r] of cells) cols[c][r] = true;
    for (let f = 0; f < 8; f++) {
        machine.run(1);
        const s = rd(machine);
        console.log(`  f${f}: code=${hex(s.code)} fresh=${hex(s.fresh)} isr=${s.isr.map(hex).join(' ')}`);
    }
    for (const [c, r] of cells) cols[c][r] = false;
    for (let f = 0; f < 3; f++) {
        machine.run(1);
        const s = rd(machine);
        console.log(`  up f${f}: code=${hex(s.code)} fresh=${hex(s.fresh)} isr=${s.isr.map(hex).join(' ')}`);
    }
    console.log('  landed row:', JSON.stringify((machine.screen()[1] || '').trimEnd()));
}
for (const [name, hold, gap] of [['defaults', 6, 10], ['tap', 1, 4], ['fast', 3, 1]]) {
    if ((which !== 'all' && which !== name)) continue;
    seqTyping(prepare(), STR, hold, gap, name);
}
if (which === 'roll' || which === 'all') {
    const machine = prepare();
    console.log('\n=== roll: interval=5 holdSpan=8 (overlapping holds) ===');
    const {row, pulses} = bounce.rollTraced(machine, STR, {interval: 5, holdSpan: 8});
    console.log('  pulse frames:', pulses.join(','));
    console.log('  landed row:', JSON.stringify(row));
}
process.exit(0);
