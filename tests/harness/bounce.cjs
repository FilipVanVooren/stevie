'use strict';
// Bounce-injection primitives for keyboard-timing cases (§7.2 of
// WIP-keyboard-timing.md), at the resolution the shipped path can observe.
//
// RESOLUTION LIMIT (measured 2026-12-27, dev ecf94207 + current js99er):
// the console ROM KSCAN runs exactly once per VDP frame (WIP §1), and the
// harness drives time in whole frames (machine.run(n)). Contact bounce finer
// than one frame (~16.7 ms) therefore cannot be observed by the SHIPPED scan
// path at all - a bounce that resolves between two samples is invisible by
// construction. Sub-frame injection needs stepping control INSIDE a frame;
// two viable routes are documented here for the engine-calibration era
// (§7.3 A/B matrix, rom0_kscan_on=2 builds), neither attempted tonight:
//
//   Route 1 - replicate TI994A.frame()'s scanline loop harness-side:
//     js99er exposes TMS9900.CYCLES_PER_FRAME / CYCLES_PER_SCANLINE and
//     console.vdp.drawScanline/drawInvisibleScanline; running cpu.run() in
//     slices BETWEEN those calls reproduces a frame with toggle points at
//     arbitrary sub-frame phases. Cost: ~30 lines of js99er-internals
//     coupling that must track upstream frame() changes.
//     MEASURED PITFALL: raw console.cpu.run(N) slices WITHOUT the surrounding
//     frame machinery starve the machine completely (zero keyboard events,
//     blank screen after 6 "frames" of slicing) - do not shortcut it this way.
//
//   Route 2 - CPU breakpoint at the sample point: tms9900.ts supports
//     BreakpointType.CPU_MEMORY_READ breakpoints and suspends execution at
//     them; a read breakpoint on the CRU/matrix instruction RKSCAN executes
//     would suspend the emulator exactly at the sampling instant, allowing
//     toggles precisely phased against it. Needs the CRU-read instruction
//     address per build and confirmation that frame(true) resumes cleanly
//     after stoppedAtBreakpoint.
//
// Timing constants (measured, 3080, current js99er): ~50062 CPU cycles per
// frame ≈ 16.7 ms NTSC ⇒ ~3000 cycles/ms at the 3 MHz master clock. Useful
// for converting ms bounce widths when Route 1/2 land.

/** Resolve a typed character to its matrix cells, alpha-lock aware. */
function cellsFor(machine, ch) {
    const {KeyMapper} = machine;
    const locked = machine.keyboard().alphaLock !== false;
    const lookup = /[a-z]/.test(ch) && locked ? ch.toUpperCase() : ch;
    const key = KeyMapper.getKeyFromKey(lookup) || KeyMapper.getKeyFromKey(ch);
    if (!key || !key.tiKeys || key.tiKeys.length === 0) {
        throw new Error(`No TI keyboard mapping for '${ch}'`);
    }
    return key.tiKeys.map((k) => [k.col, k.row]);
}

/**
 * A contact-bounce glitch the scanner cannot see: the cells go down and come
 * back up without a single frame being run in between, so the once-per-frame
 * KSCAN never observes the press at all. This is the negative control for
 * bounce immunity - whatever the sampler's phase, nothing resolved inside a
 * sample window.
 */
function glitch(machine, cells) {
    const cols = machine.keyboard().columns;
    for (const [c, r] of cells) cols[c][r] = true;
    for (const [c, r] of cells) cols[c][r] = false;   // no machine.run between!
}

/**
 * Press-and-release with `holdMs`-class realism at FRAME granularity: the key
 * is down for `hold` sampled frames surrounded by `gap` idle frames. With
 * hold=0 the press collapses into a between-samples glitch (see glitch()).
 */
function bouncedPress(machine, cells, hold, gap = 0) {
    const cols = machine.keyboard().columns;
    for (const [c, r] of cells) cols[c][r] = true;
    if (hold > 0) machine.run(hold);
    for (const [c, r] of cells) cols[c][r] = false;
    if (gap > 0) machine.run(gap);
}

/**
 * True rolling: each character goes down `interval` frames after the previous
 * one and keys only come up `holdSpan` frames after their own press, so
 * consecutive presses OVERLAP - the fluent-typing pattern that defeats the
 * ROM's single saved-transition edge state (WIP §3 root cause 1). Returns the
 * landed screen row plus the pulse frame list for diagnostics.
 */
function rollTraced(machine, str, opts = {}) {
    const interval = opts.interval ?? 5;
    const holdSpan = opts.holdSpan ?? 8;
    const cols = machine.keyboard().columns;
    const pulses = [];
    let held = [];
    let f = 0;
    for (let i = 0; i < str.length; i++) {
        const cells = cellsFor(machine, str[i]);
        for (const [c, r] of cells) cols[c][r] = true;
        held.push({cells, downFrame: f});
        const target = (i + 1) * interval;
        while (f < target) {
            machine.run(1);
            f++;
            if (machine.peek8(0x837c) >= 0x20) pulses.push(f - 1);
        }
        held = held.filter((h) => {
            if (f - h.downFrame >= holdSpan) {
                for (const [c, r] of h.cells) cols[c][r] = false;
                return false;
            }
            return true;
        });
    }
    for (let i = 0; i < 10; i++) { machine.run(1); f++; }
    return {row: (machine.screen()[1] || '').trimEnd(), pulses};
}

module.exports = {cellsFor, glitch, bouncedPress, rollTraced};