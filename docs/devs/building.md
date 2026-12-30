# Building Stevie

## Requirements

* Docker with an `easyxdt99` image, **or** `xas99.py` on `$PATH`. Override the image with
  `IMAGE=easyxdt99:3.6.5-cpython3.14-slim build/build.sh`.
* A sibling Spectra2 checkout at `../spectra2`. Its `src/`, `src/modules/` and `src/equates/`
  are on the assembler include path; the build mounts the parent directory of both repos at
  `/workspace`.
* `python3` for the vector-registry guard that `build.sh` runs before assembling.
* `zip`/`unzip`, plus a GROM image at `build/bin/phm3055g3.bin`, only for `buildrpk.sh`. That
  file is not tracked in git.

## Entry points

The entry points live in `build/`; everything they call lives in a subdirectory. All scripts
resolve their own location, so they can be run from any working directory.

```sh
build/build.sh                # assemble 16 banks + concatenate cartridge image
build/build.sh 2480 3080      # one or more VDP modes (2480/3080/6080; 4880 dropped - see below)
build/buildone.sh 5           # re-assemble a single bank, relink the image
build/buildrpk.sh 3080        # cartridge image + RPK package
```

| Path | Kind | Contents |
| --- | --- | --- |
| `build/lib/` | helper | Shell helpers sourced by the entry points: `helper.sh` (logging), `assemble.sh` (xas99 / easyxdt99 container wrapper), `concat.sh` (banks -> cartridge image) |
| `build/tools/` | helper | Python tools: `gen_vectors.py` (cross-bank vector/stub generator and build guard), `vector_report.py` (slot occupancy, dead slots, dangling calls), `bank_report.py` (per-bank headroom report from the listings) |
| `build/bin/` | output | Per-bank `.bin` files, cartridge images, RPK payload files |
| `build/list/` | output | xas99 listings; input for `build/tools/bank_report.py` |
| `build/.buildinfo/` | output | Generated build-date assembly files (on the assembler include path) |
| `build/vector-registry.txt`, `build/stub-raw/` | input | Source of truth for the generated trampoline layer; see [function-bank-overview.md](./function-bank-overview.md) |

Each VDP mode produces its own image: `stevie24_8.bin`, `stevie30_8.bin`,
`stevie60_8.bin` (mode 4880 was dropped - see *Restoring VDP mode 4880* below). When a FinalGROM SD-card volume is mounted at `/Volumes/FINALGROM`, the
scripts also install the image there (`STEVIEC.bin`, plus `STEVIEG.bin` in the RPK flow) and
skip that copy otherwise.

## Trampoline commands

`build/tools/gen_vectors.py` owns the cross-bank trampoline layer and runs as a build guard:
`build.sh` calls `check` before assembling and aborts when `src/modules` drifted away from
`build/vector-registry.txt`.

```sh
python3 build/tools/gen_vectors.py check            # src matches the registry?
python3 build/tools/gen_vectors.py generate         # re-render tables + stubs
python3 build/tools/gen_vectors.py extract          # re-read src after moving code
python3 build/tools/gen_vectors.py convert-lean     # shrink pass-through stubs
python3 build/tools/gen_vectors.py compact --reap   # drop dead slots, close gaps,
                                                    # rewrite call sites, move ceilings
python3 build/tools/vector_report.py                # who uses which slot
python3 build/tools/bank_report.py                  # free bytes per bank
```

`compact` rewrites registry, generated files, `stub-raw/*.blk` and hand-written farjump
triples in one pass; it aborts rather than guess when a reference cannot be attributed to a
bank. Geometry, stub forms and the rebalancing playbook:
[function-bank-overview.md](./function-bank-overview.md).

## Definition of done

```sh
python3 build/tools/gen_vectors.py check   # registry and generated files agree with src
build/build.sh 2480 3080 6080               # every remaining mode must assemble
python3 build/tools/bank_report.py         # no bank past its ceiling, no new TIGHT bank
python3 build/tools/vector_report.py       # no dangling references or dead slots
tests/run.sh                               # behaviour tests on an emulated console
```

`tests/run.sh` assembles the image, boots it in js99er headless and asserts what the
editor draws; see [tests/README.md](../../tests/README.md) for setup (one-time js99er
checkout) and how to write a case. It covers the flows that are cheap to drive from
the keyboard; interactive or hardware-specific behaviour (real FinalGROM99 media,
disk devices, F18a GPU effects) is still verified by loading `build/bin/stevie*_8.bin`
(or an RPK from `buildrpk.sh`) in classic99 or js99er and exercising the changed flow
in every affected VDP mode. When functions are added or moved, refresh
[function-table.md](./function-table.md) (and [function-bank-overview.md](./function-bank-overview.md)
when a bank gains code or a vector slot).

## Version string

One version, five places — the cartridge menu and the About dialog are what a user sees,
the ROM header is what the FinalGROM menu and `tests/cases/navigation.test.cjs` read:

| Place | What |
| --- | --- |
| `src/modules/data.dialogs.asm` | three `txt.stevie` menu headers + the About line |
| `src/modules/rom.header.asm` | three `stri 'STEVIE <ver>-<mode>'` cartridge-menu entries |
| `README.md` | the `Version …` line under the title |

The strings are length-fixed (`text` is padded, `stri` pads to its length byte), so a bump
never moves ROM addresses. Then rebuild all remaining modes: `build/build.sh 2480 3080 6080`.

## Restoring VDP mode 4880

VDP mode 4880 (PICO9918 48×80) was dropped from the source tree on user
directive (branch drop-vdp-4880 off dev@eea4f93e): no real use, resources
saved. Per owner directive the scripts keep NO 4880-specific code path:
`build/build.sh` / `build/buildrpk.sh` reject it through the generic
unsupported-mode error, and `tests/run.sh` treats `4880` like any unknown
argument. The mode cannot be assembled until the blocks below are
reinstated. Mechanical
restore recipe (all content recoverable from history at `eea4f93e`):

1. Recreate the two dedicated files:
   ```sh
   git show eea4f93e:src/modules/equ.vdp.4880.asm    > src/modules/equ.vdp.4880.asm
   git show eea4f93e:src/modules/data.help.4880.asm  > src/modules/data.help.4880.asm
   ```
2. Re-insert the six `.ifeq vdpmode, 4880 ... .endif` blocks at their former
   positions — diff against history to place them exactly:
   ```sh
   git diff eea4f93e -- src/modules/equ.vdp.asm src/modules/data.dialogs.asm \
       src/modules/main.asm src/modules/data.vdpmodes.asm src/modules/rom.header.asm \
       src/stevie_bf.asm
   ```
   Sites: `equ.vdp.asm` (copies `equ.vdp.4880.asm`), `data.dialogs.asm`
   (`txt.stevie` banner line), `main.asm` (`txt.nof18a` PICO variant),
   `data.vdpmodes.asm` (`stevie.80x30` VDP#0 byte `>0c`), `rom.header.asm`
   (`stri 'STEVIE <ver>-48'`), `stevie_bf.asm` (copies `data.help.4880.asm`).
3. Build scripts: re-add the plain `4880` assignment branch to `setbin()` of
   `build/build.sh` and `build/buildrpk.sh` (`git show eea4f93e:build/build.sh`
   has both); re-add the deleted committed image
   `git checkout eea4f93e -- build/bin/stevie48_8.bin` (or just rebuild).
4. Harness/tests: re-add `'4880': {image: 'stevie48_8.bin', vdp: 'PICO9918',
   rows: 48}` to `MODES` in `tests/harness/config.cjs`; put `4880` back in the
   accepted-modes list of `tests/run.sh`; restore
   the tall-mode gate in `tests/cases/preview.test.cjs` and the
   `DROP_REFERENCES['4880']` pin (`git show eea4f93e:tests/cases/kbd-timing.test.cjs`
   holds the measured values); refresh `tests/README.md` mode lists.
5. Docs: revert the format counts/table in `README.md` and `docs/user-manual.md`
   (+ regenerate the PDF: `node tests/manual/pdf.cjs`).
6. Verify: `./build/build.sh 2480 3080 4880 6080` assembles all four modes
   error-free, then `tests/run.sh 2480 3080 4880 6080`.
