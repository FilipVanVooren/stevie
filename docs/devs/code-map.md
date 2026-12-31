# Code map

Where code lives, how the pieces call each other, and what a change usually touches.
For what lives in which ROM bank see [function-bank-overview.md](./function-bank-overview.md);
for addresses see [memory-map.md](./memory-map.md) and [sams.md](./sams.md);
for SAMS buffer/page allocation see [buffer-memory.md](./buffer-memory.md).

## Layout

```text
src/stevie_b<N>.asm   one main file per ROM bank: equates, macros, then copy directives
src/modules/          one module per file (bare filename is on the include path)
src/macros/           .pushregs / .popregs / .pushparms / .popparms
src/assets/           font and character pattern data
build/                see building.md
docs/devs/            this documentation
```

## How it runs

* The cartridge image is 16 × 8 KB banks mapped at `>6000`. Bank 0 boots, relocates the
  Spectra2/Stevie library to high RAM (`ram.resident.asm`) and branches to `main.stevie`
  (bank 1). Banks 1-7 hold the bulk of the code; banks 8-F are mostly stubs, data and help.
* `main.stevie` configures VDP, SAMS and editor state (`tv.init`, `tv.reset`), installs the
  keyboard hook, optionally loads the most recent file of the history (`RESUME = ON`) and starts
  the Spectra2 task manager (`tmgr`).
* Each frame's KSCAN calls `edkey.keyscan.hook`. Autorepeat state lives in bank 8; new presses
  and repeats go to `edkey.key.process`, which looks the key up in the keymap tables and jumps
  to an `edk.act.*` handler. Pane redraws are driven by the `task.*` tasks.
* Each bank file asserts its own size ceiling:

  ```asm
          .ifge   $, >7f88          ; >7f60 in banks 3 and 4 (they carry the island)
          .error  'Aborted. Bank N cartridge program too large!'
          .endif
  ```

## Calling across banks

A call site calls a *stub label*. The stub loads the target vector into `@trmpvector` (scratch
pad, so it survives the switch) and jumps through `rom.farjump` to the owning bank, which
returns through its own vector table. Slots 1-32 live in every bank's table at `bankx.vectab`;
slots 33-52 live in an optional island at `bankx.exttab` (>7F60), present only in banks 3 and 4.
All addresses are equated in the generated `src/modules/equ.rom.build.asm`.

The trampoline saves the caller's tmp0-tmp3 but **overwrites tmp0-tmp2 with its own parameters**
before it jumps to the target: a cross-bank entry point must take parameters in the `@parm`
block, and a callee cannot read the caller's ROM - after the switch, caller-bank addresses read
as the target bank's bytes. See [function-bank-overview.md](./function-bank-overview.md),
*The farjump tmp-register contract*, for the full story (the favorites feature's boot crash came
from exactly this).

To expose a function to other banks:

1. Define the label in its module and add `copy "<name>.asm"` to the owning bank file.
2. In `build/vector-registry.txt`, add `slot <N> <label>` under `@vectors bank<owner>` and a
   stub record under `@stubs bank<caller>` for each calling bank:
   `stub <label> bank<owner> vec.<N> lean form=jmp`. Use `inline variant=plain|regs|exitlabel`
   when the call site must do work after returning, `raw <name>.blk` for irregular bodies.
3. Run `python3 build/tools/gen_vectors.py generate`, then build and run `check`.

Never hand-edit `rom.vectors.bank[1-f].asm`, `rom.stubs.bank[1-7].asm` or
`equ.rom.build.asm`: block order in those files fixes ROM addresses. The two exceptions that
stay hand-written are `rom.vectors.bank0.asm` (equ-based boot vectors) and `rom.stubs.bankx.asm`
(conditional SAMS stubs).

## Module prefixes

| Prefix | Responsibility | Examples |
| --- | --- | --- |
| `main`, `rom.header`, `rom.crash` | boot, cartridge header, crash banner | `main.stevie` |
| `edk.*` | keyboard actions; `.fb.*` editor pane, `.cmdb.*` command pane | `edk.fb.del.asm`, `edk.cmdb.file.save.asm` |
| `edb.*` | editor buffer: lines, blocks, find, lock | `edb.block.copy.asm`, `edb.find.search.asm` |
| `idx.*` | line index in SAMS pages | `idx.insert.asm`, `idx.pointer.asm` |
| `sams.idx.*` | bank 6 index reorg drivers (chunked slot shift) and index clear | `sams.idx.reorg.asm` |
| `fb.*` | frame buffer: cursor math, insert/replace, refresh | `fb.cursor.down.asm`, `fb.refresh.asm` |
| `pane.*` | panes, status rendering, color schemes | `pane.topline.asm`, `pane.colorscheme.load.asm` |
| `tv.*` | editor-wide state, init/reset, toggles, utilities | `tv.set.font.asm`, `tv.reset.asm` |
| `vdp.*` | VDP patterns, fonts, cursor TAT, line color | `vdp.dump.patterns.asm` |
| `fm.*` / `fh.*` | file manager operations and callbacks / low-level read-write, DSR link, EA5 | `fm.savefile.asm`, `fh.file.read.edb.asm` |
| `cmdb.*` | command buffer line, presets, prompts | `cmdb.cmd.set.asm` |
| `cfg.*` | settings file: load/save/parse, file history, favorites list | `cfg.load.asm`, `cfg.fav.asm` |
| `dialog.*` | dialog runtime and individual dialogs | `dialog.find.asm`, `dialog.file.open.asm` |
| `mem.*` | SAMS layout and page setup | `mem.sams.setup.asm` |
| `tib.*` | TI-Basic session bridge and uncruncher | `tib.uncrunch.prg.asm` |
| `cart.*` | FinalGROM 99 cartridge manager/runner | `cart.fg99.run.asm` |
| `task.*` | background tasks: clock, cursor blink, pane draw | `task.clock.asm` |
| `data.*`, `equ.*` | ROM tables, strings, equates (`*.build.asm` is generated) | `data.strings.asm` |
| `ram.resident.asm` | RAM-resident helpers callable from every bank | — |
| `rom.vectors.bankN.asm`, `rom.stubs.bankN.asm` | **generated** trampoline tables and stubs | — |

The UI is data-driven: dialog text, positions and key-marker colors are tables in
`data.dialogs.asm`; bindings are tables in `data.keymap.actions.asm`; colors come from
`data.colorscheme.asm`. Most visible changes are a table edit plus one handler.

## Conventions

* One module per file, one primary label per module, label prefix matches the file name. Start
  from `src/modules/template.asm` and keep its header block (`FILE` / `Purpose` / INPUT /
  OUTPUT / Register usage).
* Parameters in `@parm1`…`@parm9`, results in `@outparm1`…`@outparm7`. Preserve registers with
  `.pushregs`/`.popregs` (and `.pushparms`/`.popparms`) around calls. Only `tmp0`-`tmp3` are
  scratch; everything else must survive for the caller.
* Numbers: `>hex`, `^decimal`, plain decimal. Strings via `text` / `stri`. Scratch pad (`>83xx`)
  survives bank switches and holds the trampoline vector.
* Keep the GPL header in new files (see any `src/stevie_b*.asm`). Do not reformat untouched code.

## Where to start

| Task | Start here |
| --- | --- |
| Add, remove or rename a key | `data.keymap.actions.asm` (`keymap_actions.editor` / `.cmdb`; add to `keymap_repeat.actions` if it should auto-repeat) → handler `edk.act.*` in `edk.fb.*.asm` or `edk.cmdb.*.asm` |
| Update what the user sees for that key | `data.help.<mode>.asm` (all four modes) and `txt.keys.*` in `data.dialogs.asm` |
| Line, block or buffer semantics | `edb.*.asm`, `idx.*.asm`; the chunked slot shift itself lives in `sams.idx.reorg.asm` (bank 6) |
| SAMS page pool, FCB table, index-run relocation | [buffer-memory.md](./buffer-memory.md); `sams.pool.asm`, `edb.table.asm`, `edb.file.*.asm` |
| Cursor, scrolling, redraw | `fb.*.asm`, `pane.*.asm`, `task.vdp.panes.asm` |
| Colors, fonts, ruler | `data.colorscheme.asm`, `pane.colorscheme.load.asm`, `tv.set.font.asm`, `src/assets/FONT*`, `data.patterns*.asm` |
| File I/O, catalog, devices | `fm.*.asm`, `fh.*.asm`, `data.devices.asm`; UI in `dialog.file.*.asm` + `edk.cmdb.file.*.asm` |
| Favorites list, its file or the picker | `cfg.fav.asm` (bank 6: list, file, defaults), picker `dialog.fav.asm` + F1 action `edk.cmdb.fav.toggle.asm` (banks 9/2), option row in `data.cfg.asm`, keys in `data.keymap.actions.asm` |
| Dialog or menu text/layout | `data.dialogs.asm` with the runtime in `dialog.asm` |
| TI-Basic session or uncrunching | `tib.*.asm` (bank 7), token table `data.tib.tokens.asm` |
| FinalGROM cartridge handling | `cart.fg99.mgr.asm`, `cart.fg99.run.asm`, `dialog.cart.*.asm` |
| New module | copy `src/modules/template.asm` to `src/modules/<name>.asm`, add `copy "<name>.asm"` to the owning bank file |
| Call a routine from another bank | see *Calling across banks* above |

## Checklist for automated edits

1. Read this document and [function-bank-overview.md](./function-bank-overview.md) first. The
   bank a routine lives in is a deliberate decision.
2. Bank space is the binding constraint: banks 0, 1, 4 and 7 are currently >97% full. Run
   `python3 build/tools/bank_report.py` before adding code and prefer a roomy bank (5, 6, 8-9,
   A-F) unless locality demands otherwise.
3. Never hand-edit generated files (`rom.vectors.bank[1-f].asm`, `rom.stubs.bank[1-7].asm`,
   `equ.rom.build.asm`, `build/.buildinfo/*`); change the registry and regenerate.
4. Spectra2 is a separate repository at `../spectra2`. Low-level routines (`film`, `cpym2v`,
   `putstr`, `hchar`, `rom.farjump`, SAMS helpers, DSR link) live there: call them, do not
   reimplement or patch them from Stevie.
5. A feature is multi-file by design: keymap table → handler → dialog and help text →
   `function-table.md` → version bump (every place it appears: see
   [building.md](./building.md#version-string)). Changing only the handler leaves the UI
   inconsistent.
6. Screen-size-dependent data lives in `data.vdpmodes.asm`, `equ.vdp.<mode>.asm` and
   `data.help.<mode>.asm`; always build all four modes.
