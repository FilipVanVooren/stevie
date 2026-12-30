# Stevie test harness

Behaviour tests that run the real cartridge image on an emulated TI-99/4A. There is
no unit-test framework for 65 000 lines of TMS9900 assembly; instead the image built
by `build/build.sh` is booted in [js99er](https://github.com/Rasmus-M/js99er-angular),
keys are pressed, and the screen that the VDP would show is read back and asserted.

Everything runs headless in Node — no browser, no wall-clock waiting. Frames are
stepped explicitly, so a test that passes twice sees the same machine state.

## One-time setup

```sh
git clone https://github.com/Rasmus-M/js99er-angular.git ../js99er   # sibling of this repo
(cd ../js99er && npm install --legacy-peer-deps)                     # Angular's own peer pins conflict
npm install                                                          # in tests/, installs jsdom
```

The checkout defaults to `../js99er` (a sibling of the `ti994a` workspace); point
`JS99ER_HOME` somewhere else if you keep it in another place. The harness loads
js99er's TypeScript sources through its own `ts-node`, the same way js99er's
`tools/*-test.cjs` scripts do, and instantiates `src/assets/wasm/index.wasm` (the VDP
scanline renderers) with Node's WebAssembly API.

## Running

```sh
tests/run.sh                 # assemble 3080, then run all cases
tests/run.sh 2480 3080       # several VDP modes (all three remaining are covered)
tests/run.sh --no-build 2480 3080 6080
tests/run.sh --no-build      # use the images already in build/bin
tests/run.sh editing         # one case file (tests/cases/editing.test.cjs)

# from the repository root
STEVIE_TEST_MODE=6080 node --test tests/cases/       # one mode, no build step
STEVIE_TEST_VERBOSE=1 node --test tests/cases/       # stream js99er's own log

# from this directory
cd tests
npm test                                             # node --test cases/, default mode
node --test cases/navigation.test.cjs                # a single case file
```

A full run is 26 cases and takes a couple of seconds per mode. Failures print the
screen the emulator rendered, so there is rarely a reason to re-run under
`STEVIE_TEST_VERBOSE=1` first.

Cases are plain `node:test` files (`*.test.cjs`); assertions come from Node plus
`tests/harness/assert.cjs`, which puts the screen dump in the failure message.

## Configuration

Everything is opt-in; with no configuration at all the harness assembles `3080`,
boots `build/bin/stevie30_8.bin` on an F18A + 1 MB SAMS console and runs silently.

### Environment

| Variable | Default | Effect |
| --- | --- | --- |
| `JS99ER_HOME` | `<repo>/../../js99er` | js99er checkout; must contain `src/app/emulator/classes/ti994a.ts` and `node_modules/ts-node`. Errors name both paths if wrong. |
| `STEVIE_TEST_MODE` | `3080` | VDP mode under test: `2480`, `3080`, `6080` (4880 was dropped - see `docs/devs/building.md`). Selects the image in `build/bin`, the hardware (F18A or PICO9918) and the row count used to read the screen. `run.sh` sets it per mode. |
| `STEVIE_TEST_VERBOSE` | unset | `1` streams js99er's own log (VDP mode switches, SAMS writes, GPU start) on stderr. The last messages are in every failure message either way. |
| `STEVIE_TEST_BIG_LINES` | `1200` | records in the big file of `cases/fileio.test.cjs`. Set it to a reported file size (`3300`) to reproduce what a user saw; the cases then take about three times as long. |

The harness sets `TS_NODE_TRANSPILE_ONLY` and `TS_NODE_COMPILER_OPTIONS` itself
(CommonJS output, decorators on) before loading js99er's sources; overriding them
from the shell will break the TypeScript require hook.

### Per machine

`bootStevie(options)` — and the underlying `createMachine(options)` in
`harness/machine.cjs` — take:

| Option | Default | About |
| --- | --- | --- |
| `mode` | `STEVIE_TEST_MODE` | as above |
| `image` | `build/bin/stevie<mode>_8.bin` | any cartridge image, e.g. a `buildrpk.sh` payload |
| `vdp` | from the mode table | `F18A`, `PICO9918`, `TMS9918A`, `V9938` |
| `ram` | `SAMS1M` | Stevie needs SAMS; `32K`/`NONE` only for harness experiments |
| `disk`, `disks` | `NONE` | `GENERIC`/`TIFDC`/`MYARC` plus `disks: {DSK1: buffer}` for file-I/O cases |
| `tipi`, `sound` | off | TIPI mode / PSG enabled |
| `loadCartridge`, `boot` | true | false gives a bare console (see `cases/harness.test.cjs`) |
| `timeout` | 900 frames | how long to wait for the editor during boot |
| `menuEntry` | any | assert which cartridge-menu number started Stevie |

### Key timing

`harness/input.cjs` exports `DEFAULTS = {hold: 6, gap: 10}` — frames a key stays
down and stays up. A press must span several Spectra2 keyboard scans on both
sides, and the tall modes burn more work per frame, so shrinking these values
makes cases fail intermittently rather than faster. Individual calls accept
`{hold, gap}` when a case really needs it.

### Adding a VDP mode

One entry in `MODES` in `harness/config.cjs` (image name, hardware, rows), and the
mode added to the accepted list in `tests/run.sh` (`2480 | 3080 | 6080`).
`build/build.sh` must know it too (its `4880` branch stays as a loud dormancy
error - restoring that mode is documented in `docs/devs/building.md`).

## How a test looks

```js
const {bootStevie} = require('../harness/stevie.cjs');
const machine = bootStevie({mode: '3080'});   // console menu → Stevie, empty buffer

machine.type('hello');                        // through the emulated key matrix
machine.screen()[1];                          // 'HELLO' - read from VDP RAM
machine.cursor();                             // {line: 1, col: 6} - status line
machine.press('f9');                          // TI function keys: fctn + digit
machine.waitForText('Main Menu');
```

## Files on disk, and what Stevie remembers

File-I/O cases need a DSK1. `harness/disk.cjs` builds DIS/VAR 80 images with js99er's own
parser and reads records back:

```js
const disk = require('../harness/disk.cjs');

const machine = bootStevie({disk: 'TIFDC',
                            disks: {DSK1: disk.diskImage('STEVCFG', ['linelen = on'])}});
machine.press('f9').type('o').type('s');      // menu → Options → Save settings
machine.waitForText('Settings saved');
disk.flushWrites(machine);                    // writes flush on a 2 s virtual timer
disk.records(machine, 'STEVCFG');             // what Stevie wrote, trailing blanks kept
disk.hasFile(machine, 'STEVCFG');             // catalogue check
disk.emptyDiskImage();                        // formatted DSK1 with no files
disk.diskFiles({STEVCFG: ['history = on'],    // several files on one DSK1
                AAA: ['first line']});
disk.snapshot(machine);                       // the drive as a buffer, to boot again from it
```

Opening and saving files are keyboard work in three steps each, so they live in the harness:
`machine.openFile('DSK1.AAA')` and `machine.saveFile('DSK2.SAVED', {lineTerm: true})`
(`openFile` / `saveFile` in `harness/stevie.cjs`) type the path in the dialog — F3 clears the
device the dialog prefills, F6 toggles the line termination character — and wait for
"Load completed" / "Save completed". Waiting for that text alone is not enough: a one-shot
task clears it after about a second, which in the tall modes can pass before the first check.
Both throw with the message pane as soon as Stevie reports a failure ("Failed loading file:
…", "I/O error code: …") instead of timing out on a completion line that never comes, and
both allow `FILE_TIMEOUT` frames rather than the 600 of `machine.waitFor`, because a
thousand-line file runs for thousands of frames. What the failure said stays readable with
`machine.ioFailure()` (the message lines) and `machine.ioErrorCode()` (the number Stevie
prints — see [file-io-diagnostics.md](../docs/devs/file-io-diagnostics.md) for why that is
not the status code of the DSR). `machine.fileState()` reads the editor line count and the
two file-handle status words, and `machine.peekVdp8(address)` reaches the PAB Stevie keeps
in VDP memory, where the DSR actually wrote its status.

The settings file is also observable where Stevie keeps it — `machine.option(name)` from
`harness/stevie.cjs` reads one of the fourteen options (`lineLength`, `font`, `device`,
`autoLock`, `history`, …) as a boolean, number or string. The addresses behind it live in
`OPTIONS` and are compared with the assembler's own symbol table (`harness/symbols.cjs`) by a
case, so a moved struct fails a test instead of asserting on the wrong memory. Flags are "on"
when non-zero: Stevie writes >ffff but `fb.calc.scrrows` normalises the ruler flag to >0001.

## Layout

| Path | About |
| --- | --- |
| `run.sh` | entry point: checks prerequisites, assembles, runs the cases per mode |
| `harness/config.cjs` | where js99er and the images live, VDP mode table, `STEVIE_TEST_MODE` |
| `harness/dom.cjs` | headless DOM: jsdom globals, canvas stub, virtual timers |
| `harness/wasm.cjs` | instantiates js99er's VDP wasm with an imported memory |
| `harness/machine.cjs` | builds the console (SAMS + F18A/PICO9918), steps frames, helper wiring |
| `harness/stevie.cjs` | Stevie-specific boot: title screen → cartridge menu → editor |
| `harness/screen.cjs` | character grid, colours, status line, cursor position from VDP RAM |
| `harness/input.cjs` | key matrix driver: named keys, chords, typing, alpha lock |
| `harness/memory.cjs` | peek/poke through the CPU address decoder, VDP RAM and raw SAMS pages |
| `harness/disk.cjs` | DIS/VAR 80 disk images: build a DSK1, read records Stevie wrote back |
| `harness/symbols.cjs` | label → address from `build/list/*.lst`, to guard copied addresses |
| `harness/log.cjs` | js99er's own log in a ring buffer, for failure messages |
| `harness/assert.cjs` | screen assertions that fail with a screen dump |
| `cases/` | the tests themselves: `settings.test.cjs` for the options file, `history.test.cjs` for the recent-files list (recording, the ten-entry cap, `HISTFILE`, reading the list back after a reboot, the **File → Recent files** picker), `fileio.test.cjs` for loading and saving files that are big enough to matter |

## Notes and sharp edges

* **Frames, not milliseconds.** `machine.run(n)` steps n frames of TI time; key
  presses are held for a few frames and released for a few, which is how Spectra2's
  KSCAN loop notices them. Timers on the emulated `window` never fire on their own.
* **Keys are TI keys.** Stevie binds most actions to `fctn` + key; `harness/input.cjs`
  names them (`f9`, `home`, `del`, `down`) and `combo('ctrl+g')` handles control chords.
  Letter case follows the emulated alpha lock (`machine.alphaLock(true|false)`).
* **Rows come from the mode.** `harness/config.cjs` maps each VDP mode to its row
  count (24/30/60) and Stevie's rows are read from the name table even where the
  emulated VDP reports fewer text rows, which is what the tall modes need.
* **What the screen says.** The name table is read straight from VDP RAM, so text
  appears in Stevie's own font encoding — upper case ASCII for normal text, and box
  or icon glyphs render as `·` in dumps.
* **Reading Stevie internals** (SAMS pages, the Spectra2 CONFIG word, option variables) is
  available through `harness/memory.cjs` and `machine.option`, but prefer screen
  observations: they survive a refactor of the memory map. Addresses a case does need belong
  in `harness/stevie.cjs`, where `harness/symbols.cjs` can check them against the listing.
* **Writes reach a disk image late.** Stevie closing a file does not update the image;
  js99er flushes it through a 2 s virtual timer, so call `disk.flushWrites(machine)` before
  `disk.records(...)`. Timers only advance when the harness runs frames or `machine.clock`.
* **A disk image is not a real disk.** js99er loses end-of-file on DIS/VAR files whose
  records exactly fill a sector — a record length where length + count byte divides 256,
  so 31 and 63 — and then keeps handing records back; Stevie reads until "Index full.",
  because nothing tells it to stop. `cases/fileio.test.cjs` uses a record width that never
  fills a sector, so a failure there is Stevie's and not the image's.
* **"I/O error code:" shows a DSR status code** (0…7, `io.err.*` in spectra2's
  `equates/fio.equ`) - the bits 5-7 of VDP PAB byte 1 that Stevie stored for the
  operation that failed. It is not the state of the PAB at the moment the message
  is on screen: Stevie closes the file after a failure, and closing rewrites that
  byte. Background: [docs/devs/file-io-diagnostics.md](../docs/devs/file-io-diagnostics.md).
* js99er reaches its own private fields here (`vdp.nameTable`, `keyboard.columns`,
  `memory.sams`); if an update renames one, the harness fails loudly at that call.
