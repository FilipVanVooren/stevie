# WIP — Settings file (work-in-progress state, safe to delete when done)

Feature: menu option in the **Options** dialog that writes a settings file, and loading
that file at startup from DSK1. Started from a clean tree; nothing committed yet.

## Decisions made

* **File = `DSK1.STEVCFG`**, DIS/VAR 80. No "." in the filename (TI OS reserves it as
  directory separator) and ≤ 8 characters, hence STEVIECFG → `STEVCFG`.
* Format: one option per line `KEY = VALUE   # remark`; a `#` anywhere starts a remark;
  blank lines ignored; unknown keys / out-of-range values ignored silently.
  Reader uppercases each line, so table keys are uppercase and matching is exact.
* **Options covered** (key → variable → kind):
  autoinsert→@edb.autoinsert, linelen→@tv.show.linelen, clock→@tv.clock.state,
  ruler→@tv.ruler.visible, skipbrowser→@tv.skip.browser, autounpack→@tib.autounpk (flag);
  font→@tv.fontidx (num 1-2), colorscheme→@tv.colorscheme (num 1-12);
  lineterm→@tv.lineterm (kind lineterm: "OFF" or ASCII code → >ff00|code);
  device→@tv.devpath, clipboard→@tv.clip.fname, printer→@tv.printer.fname (string).
* **Home = bank 5** (5294 B free; banks 0/1/7 are 97-98 % full). New code must not go to
  bank 1/2. File I/O is done with the RAM-resident primitives (`file.open`,
  `file.record.read/write`, `file.close`, `xpyv2m`) in a private loop, because Stevie's
  callbacks (`fm.callbacks.*`) only work when caller and callback live in the *same* bank —
  so `fh.file.read.mem` / `fh.file.write.edb` cannot be reused from bank 5.
* Startup order in `main.asm`: `tv.init` → **`cfg.load`** → `tv.reset` → … → colorscheme
  load → task setup. So ruler/colorscheme/lineterm/clock only need their variable set;
  later boot code consumes it (`edb.init` copies @tv.lineterm, `fb.init` +
  `pane.colorscheme.load` handle the ruler — the latter even calls `fb.ruler.init` itself).
* `cfg.load` re-dumps the font at the end (only when the file was opened) via `tv.set.font`.
* New variable `tv.fontidx` (base 1) in core1 free space; set by `tv.set.font`.

## Done

| File | Change |
| --- | --- |
| `src/modules/equ.asm` | settings-file constants (`cfg.key.width`=13, `cfg.value.col`=15, `cfg.string.max`=60, `cfg.line.max`=80, `cfg.entry.size`=10, `cfg.kind.*`, `cfg.ch.*`), `tv.fontidx equ core1.top+72` (core1.free1 moved to +74), new **word-aligned** struct `cfg.struct equ >a900` … `cfg.free = +112`, FREE section now starts at >aa00 |
| `src/modules/data.cfg.asm` | **new**: `cfg.fname` (`DSK1.STEVCFG`), PAB template, remark lines, `cfg.settings` table (5 words/entry: key,var,kind,max,remark; ends with `eol`), key strings, trailing remarks, `cfg.txt.on/off/one/zero`, `cfg.text.equal/hash/pad` |
| `src/modules/cfg.line.asm` | **new**: `cfg.line.clear/.setlen/.put/.puts/.putnum` (work line at @cfg.line + length in @cfg.linelen) |
| `src/modules/cfg.file.asm` | **new**: `cfg.file.open` (@parm1 = PAB byte 1, result @outparm1), `cfg.file.close` |
| `src/modules/cfg.save.asm` | **new**: `cfg.save`, `cfg.save.line`, `cfg.save.record` |
| `src/modules/cfg.load.asm` | **new**: `cfg.load` (open → read/parse loop → close → font), `cfg.line.read` (record → VDP→CPU, uppercase, truncate at 80) |
| `src/modules/cfg.apply.asm` | **new**: `cfg.line.parse`, `cfg.value.match`, `cfg.parse.number`, `cfg.apply.flag/.number/.string/.lineterm/.store` |
| `src/modules/edk.cmdb.cfg.save.asm` | **new**: action `edk.act.cmdb.cfg.save` (save → "Settings saved" message or error line + DSR code → close dialog) |
| `src/modules/tv.set.font.asm` | stores `@tv.fontidx = @parm1 + 1` |
| `src/modules/main.asm` | `bl @cfg.load` between `tv.init` and `tv.reset` |

`build/bin/*`, `build/list/*`, `build/.buildinfo/*` are dirty only because a baseline
`build/build.sh 3080` was run (works, ~2 s via docker easyxdt99).

## Remaining work

1. **`src/stevie_b5.asm`** — add the copies (after "Miscelaneous functions", before Stubs):

   ```asm
        ;-----------------------------------------------------------------------
        ; Settings file DSK1.STEVCFG
        ;-----------------------------------------------------------------------
        copy  "cfg.line.asm"         ; Work line for the settings file
        copy  "cfg.file.asm"         ; Open/close the settings file
        copy  "cfg.save.asm"         ; Save options to the settings file
        copy  "cfg.load.asm"         ; Load options from the settings file
        copy  "cfg.apply.asm"        ; Apply an option read from the settings file
        copy  "edk.cmdb.cfg.save.asm" ; Action "Save options to settings file"
   ```
   and at "Program data": `copy "data.cfg.asm"`.

2. **`build/vector-registry.txt`** then `python3 build/tools/gen_vectors.py generate`:
   * `@vectors bank5` (currently 17/48): replace two `slot N TRAP` with
     `slot 18 cfg.load  Load options from settings file` and
     `slot 19 edk.act.cmdb.cfg.save  Save options to settings file`.
   * `@stubs bank1`: add stubs for the two new bank-5 entry points (bank 1 has <3 stubs to
     bank 5, so use `stub cfg.load bank5 vec.18 inline variant=plain` + same for vec.19).
   * `@stubs bank5`: add what the new code calls across banks
     (`stub file.vmem bank2 vec.13 …`, `stub tv.set.font bank6 vec.7 …`,
     `stub cmdb.dialog.close bank1 vec.6 …`; bank 5 already has `pane.errline.show`).
     Use `inline variant=plain` records for one-offs, then let `generate` render; run
     `check` + full build. Never hand-edit `rom.vectors.*` / `rom.stubs.*` / `equ.rom.build.asm`.

3. **Options dialog UI** (`src/modules/`):
   * `data.keymap.actions.asm`, section "Dialog: Options" (after the `key.uc.l` entry):
     `byte key.uc.s, id.dialog.opt` / `data edk.act.cmdb.cfg.save`.
   * `data.dialogs.asm`: extend **both** info lines and their marker lists —
     `txt.info.config`/`pos.info.config` (unlocked) and `txt.info.conflock`/`pos.info.conflock`
     (locked) — with `S Save settings`. Marker positions are 0-based columns of each option's
     first letter; compute them from the string (python) so they match exactly.

4. **Docs / version**:
   * `data.dialogs.asm` version bump (four menu headers + About line; README says 2.2.3).
   * `README.md` Features → Files: mention the settings file (`DSK1.STEVCFG`, `#` remarks).
   * `docs/devs/function-table.md`: add cfg.* rows (bank, registers, params);
     `docs/devs/function-bank-overview.md`: bank 5 list; `docs/devs/memory-map.md`:
     >a900 = settings struct (>a900-a9ff), >a048 = tv.fontidx, FREE now >aa00-adff.
   * Help pages (`data.help.*.asm`) need no change: they only list key bindings, and the
     Options dialog documents itself in its info line.

5. **Tests** (`tests/cases/config.test.cjs`, harness already supports disks):
   * Build a DSK1 image with js99er: `new DiskImage('DSK1',()=>{})`,
     `loadTIFile('STEVCFG', tifilesBuffer, false)` (TIFILES header), `getBinaryImage()`;
     boot with `createMachine({disk:'TIFDC', disks:{DSK1:img}})` (TIFDC DSR is built into
     js99er, no ROM file needed).
   * Read case: config with `ruler = on` → editor row 0 shows the ruler dots (compare with a
     boot without the file); colours via `machine.colors()` for `colorscheme = 3`.
   * Write case: `f9` (main menu) → `o` (Options) → `s` → expect "Settings saved", then read
     the record list back through `machine.console.getDiskDrives()[0].getDiskImage()
     .getFiles()['STEVCFG'].getRecords()` (writes are picked up by a 2 s virtual timer, see
     `tests/harness/dom.cjs`).

6. **Definition of done**: `python3 build/tools/gen_vectors.py check`,
   `build/build.sh 2480 3080 4880 6080`, `python3 build/tools/bank_report.py`,
   `python3 build/tools/vector_report.py`, `tests/run.sh`.

## Assembly gotchas hit while writing this (keep in mind)

* `li @mem,imm` and `ai @mem,imm` are **not** used anywhere in this codebase (LI/AI need a
  workspace-relative destination) — always `li tmp0,imm / mov tmp0,@mem` and
  `mov @mem,tmp0 / ai tmp0,n / mov tmp0,@mem`. CLR/SETO/INV/INC/DEC/MOV/C on `@abs` are fine.
* `MOV` sets the condition codes from the *previous* destination value → never branch right
  after a `mov`; add an explicit `ci reg,0` / `c a,b`.
* Word operands must be at **even** addresses (struct fields aligned accordingly).
* `coc @wbit2,tmp2 / jeq error` is the spectra2 file-I/O error test (EQ bit reset = error);
  `tmp0` = copy of VDP PAB byte 1 (`srl tmp0,8` for the 3-bit DSR code), `tmp1` = bytes read.
* `mknum` displays when config bit 0 (>8000) is set → `andi config,>7fff` before plain use;
  it destroys tmp0-tmp4 and needs a *pointer* to the number.
* `mpy @const.10,tmpN` writes the low word into tmpN+1 (register pairs only).
