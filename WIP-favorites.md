# WIP — FAVORITES: files and directories flagged by the user

Branch `favorites`, on top of master (`cbf94b96`).
Status: **feature complete, behaviour tests landed, guards and the full suite green in
all four VDP modes**; manual verification is still pending — see *What remains* at the end.

## Goal

A user-curated list of files and directories, flagged from the file picker and opened
from their own dialog. Unlike `HISTORY`, nothing is recorded automatically: with no file
loaded or saved the list stays as it is.

| Option | Kind | Variable | Default |
| --- | --- | --- | --- |
| `FAVORITES` | string | `cfg.fav.fname` (`>fa00` struct, `+2`) | `DSK1.STEVFAVS` |

The gesture: **F1 in the dialog "Open file"** flags or unflags the selected path; menu
**File → Hist/Favs** (F) opens the dialog "Favorites", where ENTER opens the selected
path, FCTN/E and FCTN/X move the selection and **F1 drops** the selected entry. Up to 20
paths of up to 60 characters; a directory is flagged as `DSK1.SUBDIR.` (trailing period)
and entered as such.

## What was built

### The list and its file — `cfg.fav.asm` (bank 6)

RAM: `cfg.fav.struct` at `>fa00-ff1f` (1312 bytes) — count (`>fa00`), the file name
(`>fa02`, 62 bytes), the list (`>fa40`, 20 × 62 length-prefixed paths, in the order
flagged) and the walk state (`>ff18` index, `>ff1a` walk, `>ff1c` steps, `>ff1e` src).
The old FREE area `>fa00-ffff` (1536 bytes) shrank to `>ff20-ffff` (224 bytes). Only the
cfg family writes the structure — which is what makes `cfg.fav.fname` a safe target for
a settings-table entry (the comment in `equ.asm` says it outright).

File: DIS/VAR 80, one path per record, two `#` remark lines on top, rewritten after every
flag or unflag. Reading skips blank lines and remark lines, drops the blanks around a
path and keeps the case as written (directories on network devices can be mixed case), so
the file survives hand editing. A missing favorites file is not an error: the list starts
empty and the first flagged path creates it.

Vectors, bank 6 slots 12-15: `cfg.fav.toggle` (flag/unflag a path), `cfg.fav.drop`
(remove the picker selection), `cfg.fav.init` (install the default file name),
`cfg.fav.load` (read the file into RAM). `init`/`load` are called by `cfg.load` (bank 5),
`toggle` by the F1 action, `drop` by the picker.

### The F1 action — `edk.cmdb.fav.toggle.asm` (bank 2, slot 18)

Builds the path of the catalog selection with `fm.browse.fname.set`, calls
`cfg.fav.toggle` and shows the result — *Added to favorites* / *Favorite removed* /
*Favorite list full* — as a one-shot overlay message on the top line, the same pattern as
the file-operation messages. The keymap in bank 1 reaches the action through a lean stub
that saves a return address, so the action returns instead of branching to the keyboard
hook exit.

### The picker — `dialog.fav.asm` (bank 3, slot 49)

No drawing code of its own: it sets `@cmdb.dialog` to `id.dialog.fav` (36) and reuses the
dialog.hist code. `dialog.hist.asm` gained `dialog.list.count` and `dialog.list.base`,
which dispatch on `@cmdb.dialog` and work on the favorites list when that dialog is
active — drawing, selection and command-line handling are shared with the history picker,
and both lists have the same entry size. ENTER copies the selected path into the command
line, so ENTER stays the ordinary `edk.act.cmdb.load` action and typing still replaces the
selection; FCTN/1 goes through `dialog.hist.delete`, which drops from `cfg.hist` (bank 5)
or `cfg.fav` (bank 6) depending on the active dialog.

### The settings option

`FAVORITES` is an ordinary row of the `cfg.settings` table (after `HISTFILE`), so menu
**Options → Save settings** writes it back like every other option. `cfg.fav.init`
installs `DSK1.STEVFAVS` *before* the settings file is read, so a `FAVORITES` option in
that file overwrites the default. The default file name and the remarks written on top of
the favorites file live in `cfg.fav.asm` — the module that owns the file — not in
`data.cfg.asm`.

### The vector island widened: 16 → 20 slots

Bank 3 needed a 17th island slot for `dialog.fav` (slot 49), so `bankx.exttab` moved
from `>7f68` to `>7f60` (slots 33-52, 40 bytes) and the banks-3/4 `.ifge` ceilings moved
with it. Bank 5 exported the five parm-block routines `cfg.fav` may call across banks:
`cfg.line.read` (23), `cfg.line.clear` (24), `cfg.file.open` (26), `cfg.file.close` (27),
`cfg.save.record` (28). The slots the WIP had allocated for the string helpers
(`cfg.line.puts`, 25; `cfg.hist.copy/equal/move/store`, 29-32) returned to TRAP when the
helpers became bank-local copies (below).

## The lesson: farjump overwrites tmp0-tmp2

Recorded prominently in [function-bank-overview.md](docs/devs/function-bank-overview.md),
*The farjump tmp-register contract*. A cross-bank call runs through `rom.farjump`, which
saves the caller's tmp0-tmp3, **overwrites tmp0-tmp2 with its own parameters** (bank
address, vector, bank id) before `bl *target`, and restores them only on the way back.
So:

1. cross-bank entry points must take parameters in the `@parm` block (RAM), never in tmp
   registers;
2. a cross-bank routine cannot read the caller's ROM — the caller's ROM addresses read as
   the *target* bank's bytes after the switch.

The WIP's `cfg.fav` broke both rules: it called the bank-5 string helpers
(`cfg.hist.copy/store/equal/move` and `cfg.line.puts`) with parameters in tmp0-tmp2, and
the helpers stored characters at the address farjump had left in tmp0 — memory corruption,
and the boot crash every test hit. The helpers also could not read bank-6 ROM strings (the
default file name, the remarks on top of the favorites file). The fix: `cfg.fav.asm` keeps
bank-local copies of the five routines it needs (`cfg.fav.copy/store/equal/move/puts`,
local copies of `cfg.hist.copy/store/equal/move` and `cfg.line.puts/put`) and calls bank 5
only for the operations that take their input in the parm block.

## Defects found in the WIP, and their fixes

The first favorites commit crashed on boot in every test. The fixes landed
with the feature — the original history, the WIP commit and its fixes as
separate commits, is preserved on the `favorites-pre-squash` branch:

1. **tmp-register helpers across banks** — the lesson above: bank-local
   copies of the five string helpers, parm-block calls only. This is what took the ROM
   from "boot crash in every test" to green.
2. **The menu row no longer fit.** `txt.info.file` grew to 79 characters
   with the added Favorites choice, but `pane.cmdb.draw` pads the menu row to 76 and
   `tv.pad.string` crashes on an overlong string - opening the File menu crashed the ROM.
   "Catalog" is shown as "Cat" and History and Favorites are combined into
   "Hist/Favs" - one label, two keys, marked like Insert/Append marks I and A -
   so the three blanks between the choices stay and the line fits in 74
   (58 in the locked variant); `pos.info.file`/`pos.info.filelock` mark the
   columns.
3. **The overlay-message pointer was clobbered.**
   `edk.act.cmdb.fav.toggle` kept the message pointer in tmp0 across `bl @hchar` and
   `bl @at`: hchar draws through `yx2pnt`, which leaves the VDP address in tmp0, so
   `xutst0` got a garbage pointer and the message after F1 was unreadable. The choice is
   now made after both calls, from `@outparm1`, which they do not touch.
4. **The lists were only read with a settings file.** `cfg.load` jumped
   straight to its exit when `DSK1.STEVCFG` could not be opened, skipping `cfg.hist.load`
   and `cfg.fav.load` — an unread list is a list the first recorded file or flagged path
   rewrites from an empty RAM list. Both loads now run on both paths (`cfg.load.nolist`);
   the font dump stays on the parsed path only. History gains the same fix: without a
   settings file its defaults stand and the list at the last shutdown comes back.
5. **The picker's rows survived the close** (pre-existing, fixed on this
   branch). The pickers and the catalog draw their list over the editor
   rows, and those rows stayed behind when the dialog went away: the
   frame buffer dump that restores the editor is suspended while a
   dialog pane is visible — a full-screen dialog owns the editor rows
   while it is open. `cmdb.dialog.close` now marks the frame buffer
   dirty (and `dialog.main` does too — F9 opens the menu over a dialog
   instead of closing it first), so closing a dialog always dumps the
   editor over the rows the dialog drew. The rows stay visible above
   the menu until the menu closes; the suspension protects full-screen
   dialogs from the dump and stays as it is.

## Files touched

| File | Change |
| --- | --- |
| `src/modules/cfg.fav.asm` | **new**: the favorites list, its file, the bank-local string-helper copies (bank 6) |
| `src/modules/dialog.fav.asm` | **new**: the picker dialog (bank 3) |
| `src/modules/edk.cmdb.fav.toggle.asm` | **new**: the F1 action in the Open dialog (bank 2) |
| `src/modules/dialog.hist.asm` | `dialog.list.count`/`dialog.list.base` dispatch; show/command/delete serve both dialogs |
| `src/modules/cfg.load.asm` | `cfg.fav.init`/`cfg.fav.load`; both lists read on both paths |
| `src/modules/data.cfg.asm` | the `FAVORITES` option row and remark |
| `src/modules/data.keymap.actions.asm` | F in the File menu → `dialog.fav`; F1 in Open → `edk.act.cmdb.fav.toggle`; the picker's keys |
| `src/modules/data.dialogs.asm` | picker header/hint/keys/empty message, F1 in the Open-dialog keylist, the refit menu row |
| `src/modules/equ.asm` | `cfg.fav.struct` and its fields, `id.dialog.fav`, `cfg.fav.max/path.max/entry.size` |
| `src/modules/equ.rom.build.asm` | island at `>7f60`, slots 33-52 |
| `src/stevie_b2.asm`, `src/stevie_b3.asm`, `src/stevie_b6.asm` | the three copy directives; banks 3/4 ceilings `>7f60` |
| `build/vector-registry.txt` + generated vectors/stubs | the slots and stubs above |
| `src/modules/cmdb.dialog.close.asm`, `src/modules/dialog.main.asm` | mark the frame buffer dirty so the editor is dumped over the dialog (the pre-existing leftover fix, defect 5) |
| `docs/devs/*.md`, `docs/user-manual.md`, `README.md` | this documentation (user manual and README included) |

## How it was verified

- Guards: `gen_vectors.py check` and `check_structs.py` pass; all four VDP modes build;
  the vector report is clean.
- `bank_report.py`: no new tight banks. The tight banks (0, 1, 4 and 7, all >99% fill)
  were already tight before this branch; the feature's code went to banks 2, 3 and 6,
  which carry 390, 1114 and 3700 spare bytes on the branch listings. Bank 1 keeps 56
  bytes, bank 4 54 — worth knowing before the next feature that needs a trampoline
  there.
- Full test suite green in all four modes (108 cases at 3080, including the
  12 favorites cases).
- The ROM images and listings are rebuilt and committed alongside the feature.

## What remains

- **Behaviour tests landed**: `tests/cases/favorites.test.cjs`, 12 cases — the FAVORITES
  option and its round-trip through Save settings, F1 flag/unflag in the Open dialog with
  the overlay messages and the file mirror, the picker's empty state, list, FE/X selection,
  ENTER and F1 drop, the tolerant file read (also without a settings file — the
  the list-loading regression guard), the 20-entry cap and reboot persistence. The settings test
  and the harness OPTIONS map know the `FAVORITES` option.
- **Manual verification is pending**: per VDP mode in classic99/js99er, and on real
  FinalGROM media.
- **Version bump not done** — still 2.2.9, deliberately: no screen the manual stamps
  changed (the user manual and README were updated without a bump). Bump
  when the feature lands, per the convention in `WIP-resume.md`.