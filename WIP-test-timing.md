# WIP — test-suite timing observations

Last updated: 2026-12-23 (measurement session on branch `multi-file-buffer`;
**nothing was changed** — this is an observation log to seed a later speed-up
pass over `tests/`).

## Why

The suite feels slow even on fast hardware: `npm test` (`node --test cases/`,
mode 3080) measured **~82 s wall / ~5 m 52 s user CPU** on this machine
(~4.3× effective parallelism across case files). Below is where the wall time
actually goes, measured by timing individual files and micro-benchmarks against
the harness directly.

## Suite-level numbers

| Measurement | Value |
| --- | --- |
| `node --test cases/` (3080) | ~82 s wall, 5 m 52 s user CPU |
| Sum of per-file runs, one after another | ~324 s |
| Coldest possible step: cold `createMachine()` | ~1.28 s |
| Warm second `createMachine()` in same process | ~6 ms added |

## Per-file wall time (each file run alone, mode 3080)

| File | Seconds | | File | Seconds |
| --- | --- | --- | --- | --- |
| `bigidx` | 78.2 | | `picker` | 6.1 |
| `multifile` | 56.2 | | `resume` | 5.6 |
| `fileio` | 34.8 | | `settings` | 6.3 |
| `history` | 33.2 | | `blocks` | 4.3 |
| `replace` | 20.6 | | `shortcuts` | 4.0 |
| `linenum` | 17.1 | | `navigation` | 3.0 |
| `pool` | 15.5 | | `editing` | 2.5 |
| `favorites` | 14.4 | | `sams` | 1.6 |
| `preview` | 10.1 | | `boot` | 1.4 |
| `hscroll` | 7.3 | | `harness` | 1.4 |

The heavy hitters (`bigidx` 78 s, `multifile` 56 s) set the critical path:
`node --test` parallelises only *across* files, never within one, so the suite
cannot finish faster than its slowest single file.

## Micro-benchmarks (measured through the harness API)

| Operation | Wall time |
| --- | --- |
| One emulated frame (`machine.run(1)`) | ~1.69 ms — **flat**, identical in 3080 and 6080 |
| 600 frames (`waitFor` default timeout budget) | ~1.01 s |
| One key press event (hold 6 + gap 10 = 16 frames) | ~27.7–28.5 ms |
| `type('DSK1.STEVCFG')` (12 chars) | ~333 ms (~27.7 ms/char) |
| Full-screen text read (`machine.text()`) | 0.021 ms (3080), 0.035 ms (6080) |
| `statusLine()` scan | 0.016–0.023 ms |
| Harness module require (warm) | ~2.8 ms |

Reading the screen back is essentially free; **every millisecond goes to
stepping emulated frames**. There are no wall-clock sleeps anywhere in the
harness (virtual clock only), so all delays are frame counts × ~1.7 ms/frame.

## Where the time goes, structurally

1. **The key-timing model.** `input.cjs` holds every key down 6 frames and
   releases with a 10-frame gap (`DEFAULTS = {hold: 6, gap: 10}`) = 16 frames
   minimum per key event, and `type()` fires one full press/release cycle per
   character. Every dialog path, filename and search string typed in the cases
   pays ~27.7 ms per character before Stevie does any work.

2. **Fixed settle/idle margins baked into helpers.**
   - `openFile`: `run(20)` + `run(5)` + typing + `run(5)`, then
     `run(SETTLE * 5)` = 40 frames after completion — unconditional.
   - `saveFile`: `run(30)` + `run(10)` + `run(5)` + the same 40-frame tail.
   - `clearMessage`: polls up to 200 single-frame iterations.
   - `waitFor` defaults to a 600-frame timeout and `FILE_TIMEOUT` is 8000;
     a miss burns the whole budget at ~1.7 ms/frame.

3. **Frame-based waiting is inherently slow.** A legitimate big-file load runs
   thousands of frames (README: ~3000 frames for 1200 lines ≈ 5 s of pure
   emulation), and helpers add fixed waits on top of whatever the operation
   needs.

4. **Per-file cold start ≈ 1.3 s.** Each case file is its own Node process and
   re-pays: ts-node registering and transpiling js99er's TypeScript import
   graph, JSDOM construction, `@angular/compiler` JIT require, wasm
   instantiation. A second `createMachine()` in the same process costs ~6 ms,
   so this is one-time module/transpile cost per file, not per machine.
   ~23 files × ~1.3 s of startup alone.

## Caveats on the profiling method

- A CPU profile taken under `node --test` only samples the orchestrator
  process, not the per-file children, so function-level shares from `.cpuprofile`
  output are unreliable; the numbers above come from direct timing of harness
  calls instead.
- Within the small window that *was* sampled, the top consumers were the wasm
  F18A renderer (`drawScanline`, `drawTileLayer`, sprite buffer setup) ahead of
  the TMS9900 interpreter loop — i.e. the emulator paints pixels nobody looks
  at, while the harness reads the name table straight from RAM.

## Flakiness observed while timing

During a timed run, `resume.test.cjs:80` failed once with an assertion
comparing `'#1'` to `'DSK1.BBB'` — consistent with the README's warning that
shrinking the hold/gap margins makes cases fail intermittently. The margins
exist precisely to buy determinism at the cost of speed.

## Open questions for a future speed-up pass (not acted on)

- Are the global `hold`/`gap` defaults needed everywhere, or can per-call
  `{hold, gap}` shrink them (the API already accepts overrides) once verified
  across many repeated runs?
- Could helpers wait on conditions (status line settles) instead of fixed
  `run(N)` budgets?
- Can the per-process ~1.3 s startup be amortised (transpile cache, shared
  worker, or fewer processes)?
- Could the headless harness skip the GPU paint pass entirely, since it reads
  VDP RAM directly and never looks at pixels?
