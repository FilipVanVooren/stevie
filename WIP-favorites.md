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

The gesture: **^K in the dialog "Open file"** flags or unflags the selected path
(F1 is the filename field's delete-character key and stays that - see *The flag key
moved from F1 to ^K* below); menu **File → Hist/Favs** (F) opens the dialog
"Favorites", where ENTER opens the selected path, FCTN/E and FCTN/X move the
selection and **F1 drops** the selected entry. Up to 20 paths of up to 60
characters; a directory is flagged as `DSK1.SUBDIR.` (trailing period) and
entered as such.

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

## The F1 double-fire: one press added and then immediately removed (fixed)

Found during manual verification. One press of F1 in the dialog "Open file"
showed *Added to favorites* and then, immediately, *Favorite removed* - and
the file ended up unflagged. The proposal on the table was to move the key off
F1 onto an unused Ctrl chord; the probes below show the key is not the trigger,
so the double-fire fix is in the action's file write. (The key moved to ^K
anyway - for a different reason, see the next section.)

### What the probes showed

`tests/probe-f1-double.cjs` replays press timings frame by frame and samples
`cfg.fav.count` (which changes by exactly one per toggle) plus the repeat state;
`tests/probe-hold-fast.cjs` compares a fast action against the toggle:

| press | result before the fix |
| --- | --- |
| F1, the harness's 6-frame hold | 1 toggle - what the committed cases always saw |
| F1 held 35 / 70 / 150 frames | 2 / 3 / 6 toggles, one every ~25-34 frames |
| Ctrl+Z (fast, not repeat-armed) held 100 frames | **1 fire** |
| Ctrl+Z tapped 3x | 3 fires, one per tap |

A fast action held for 100 frames fires once; the toggle, held, re-fires on a
~25-34 frame cycle. The cycle is the duration of the action's synchronous
`cfg.fav.save`: the write blocks TMGR for ~30 frames (the keyboard hook runs
inside TMGR), and a key still held when the block ends is re-delivered as a
fresh press - ANYKEY cannot tell "held across a block" from "pressed again".
Each re-delivery toggles the list again: added, removed, added... A deliberate
press (~0.5 s) outlasts one block, so the user sees exactly the reported pair
of messages. The harness never caught it because `press()` holds for 6 frames -
shorter than the block - and releases the key before the first re-delivery.
The delayed message in the probes (the overlay appearing ~30 frames after the
toggle) is the same story from the other side: the action drew it only after
the write finished.

### The fix: defer the write to a task

The key action must stay short; the write moves out of it:

- `cfg.fav.defer` (bank 6, new): sets `cfg.fav.pending` and re-arms TMGR slot 4.
  `cfg.fav.toggle` (both paths) and `cfg.fav.drop` call it instead of
  `cfg.fav.save`.
- `task.fav.save` (RAM-resident, new): slot 4's task, ~0.1 s period. It writes
  the list through `cfg.fav.save` (bank 6, vector slot 16) via `rom.farjump` -
  the `task.vdp.cursor` pattern - but **postpones the write while any key is
  held** (`>8375`), so the write lands after the press that caused it is
  released. Without that check a press longer than the slot period would
  re-enter the cycle at the slot period (the write's freeze re-delivers the
  held key). Multiple changes within the period coalesce into one write of the
  latest list; `cfg.fav.init` clears the flag at startup (the struct is RAM that
  is not zeroed at boot).
- `main.asm`: slot 4 registered (`>0406,task.fav.save`), BTIHI raised to `>0400`.

**Why a dedicated slot and not `@tv.task.oneshot`:** that slot holds a single
pointer shared by every overlay-message clear (find, lock, cfg.save, the
catalog callbacks...). A second message within the window would overwrite the
pending write and the favorites file would silently never be written. A
dedicated slot owns the write; the message one-shot stays independent.

**Side effect, for the better:** the overlay message is now drawn by the action
immediately instead of after the write, so it appears at press time.

**Known sibling, not fixed here:** `dialog.hist.delete` -> `cfg.hist.drop` /
`cfg.hist.save` (F1 in the *history* picker) has the same synchronous-write-
in-a-key-action pattern and the same re-fire exposure. *(Update: the drop half
is fixed - see *The history picker's F1 delete* below; `cfg.hist.add` remains
inline on purpose.)*

### Files touched

| File | Change |
| --- | --- |
| `src/modules/task.fav.save.asm` | **new**: the deferred-write task (RAM-resident) |
| `src/modules/ram.resident.asm` | copies `task.fav.save.asm` |
| `src/modules/cfg.fav.asm` | `cfg.fav.defer` (new); toggle/drop defer instead of saving; init clears the flag; remarks updated |
| `src/modules/equ.asm` | `cfg.fav.pending` (`>ff20`), `cfg.fav.free`/FREE shrink to `>ff22` (222 bytes) |
| `src/modules/main.asm` | slot 4 (`>0406,task.fav.save`), BTIHI `>0400` |
| `build/vector-registry.txt` + generated vectors | bank 6 slot 16 = `cfg.fav.save` (the farjump target) |
| `tests/cases/favorites.test.cjs` | 4 cases wait for the deferred write; 1 new case: a 90-frame hold toggles once |
| `tests/probe-f1-double.cjs`, `tests/probe-hold-fast.cjs` | **new**: the diagnostics above (scratch probes, not in the suite) |
| `docs/devs/function-table.md`, `function-bank-overview.md`, `memory-map.md` | the defer/task, slot 16, the struct range |

### Verified

`gen_vectors.py check`, `vector_report.py` (sections C/D empty), all four VDP
modes build clean, `bank_report.py` (bank 1 keeps 38 bytes - it was tight
before this branch; the slot-4 entry cost it a few bytes), and
`tests/run.sh --no-build 2480 3080 4880 6080` -> **108 passing + 1 mode-conditional
skip in every mode** (13 favorites cases, including the new hold regression).
The probes confirm: F1 held 100 frames -> exactly one toggle; the write lands
after the release.

## The flag key moved from F1 to ^K

Second finding from the same manual-verification pass: **F1 (FCTN/1) is the
delete-character key of the filename field** - `key.fctn.1, pane.focus.cmdb`
maps it to `edk.act.cmdb.del_char`, the same job it has in the editor and in
every other dialog's input line. The favorites flag had been bound in the
*dialog* scope (`key.fctn.1, id.dialog.open`), which wins the keymap walk - so
in the Open dialog F1 flagged instead of deleting a character, taking the
filename field's delete key away. The fix is to keep F1 for character
delete there and move the flag to a key nothing else uses.

**Why ^K:** it is free in every scope (editor, command buffer, all dialogs),
it is not a browser-reserved chord the way ^W (close tab) or ^T (new tab)
are, js99er only hands Ctrl+C/V back to the browser (`handledByBrowser`) so
other Ctrl chords reach the TI matrix, and the Open-dialog key line keeps its
width - "F1 Fav" and "^K Fav" are both two characters, so `col.keys.open`
(the colour pairs, F1 at position 19) needs no change.

| File | Change |
| --- | --- |
| `src/modules/data.keymap.actions.asm` | the Open-dialog entry moves to `key.ctrl.k`, with a comment saying why not F1 |
| `src/modules/data.dialogs.asm` | key line "F1 Fav" -> "^K Fav"; the empty-list message names ^K |
| `tests/cases/favorites.test.cjs` | Open-dialog presses use `combo('ctrl+k')`; new case: F1 in the Open dialog deletes a character and flags nothing |
| `tests/probe-f1-double.cjs`, `probe-hold-fast.cjs` | replay the Ctrl+K chord (the action is the same) |
| `docs/user-manual.md`, `README.md`, `function-bank-overview.md`, `cfg.fav.asm` remarks | the gesture reads ^K |

The Favorites picker keeps **F1 = drop** - it is a list dialog, its F1 does
not shadow a filename field, and the hint/key lines there document it.

**A pre-existing quirk found on the way:** `edk.act.del_char` was a **no-op at
the append position** - the cursor one past the last character, where typing
leaves it. Fixed on this branch - see *The del_char no-op at the append
position* below; the F1 case above no longer needs a cursor-left workaround.

**Verified:** all four VDP modes build clean, `vector_report.py` clean, and
`tests/run.sh --no-build 2480 3080 4880 6080` -> **109 passing + 1
mode-conditional skip in every mode** (14 favorites cases). The probes replay
the Ctrl+K chord: held 100 frames -> exactly one toggle.

## The del_char no-op at the append position (fixed)

Found while writing the F1 regression case above: at the append position -
the cursor one past the last character, where typing leaves it - F1 deleted
nothing. A clean worktree at HEAD (`e958b4d7`) reproduces it, so it predates
the favorites work. Both delete paths shared the defect:

- `edk.act.del_char` (editor, bank 1): its EOL path writes `>00` at the
  cursor and sets the row length to the column. At `column == length` the
  length assignment changes nothing and the `>00` lands past the end of the
  line - invisible. At `column == length - 1`, on the last character, it
  worked - which is why the existing cases never saw it.
- `cmdb.cmd.delete` (command line, bank 3): explicit -
  `c @cmdb.column,tmp3 / jhe exit` refuses to delete at `column >= length`.

**Fix** - step back onto the last character first, then the existing EOL
path does the right thing:

- `edk.fb.del.asm`: between the mid-line branch and the EOL path,
  `column == length` -> `dec tmp0` (pointer to the last char) +
  `dec @fb.column`, a named `edk.act.del_char.eol` label for the fall-through.
  Bank 1 drops to **22 bytes free** - the tightest number on this branch;
  worth knowing before the next bank-1 feature.
- `cmdb.cmd.asm`: the same check before the EOL/beyond guard
  (`dec @cmdb.column`; the guard re-runs and passes). Bank 3 has room.

Repeated F1 at the append position now deletes one character per press down
to the empty line; F1 on an empty line stays a safe no-op (sanity1). The
mid-line path is untouched. Cases: `editing.test.cjs` (repeat-delete +
empty-line no-op, self-contained via f8), and the favorites F1 case lost its
cursor-left workaround.

## The history picker's F1 delete: the same re-fire (fixed)

The "known sibling" from the double-fire section: `dialog.hist.delete` ->
`cfg.hist.drop` rewrote the history file synchronously inside the key
action - hold FCTN/1 in the "File history" picker and the same cycle drops a
second entry. Same fix as favorites, mirrored:

- `cfg.hist.defer` (bank 5): sets `cfg.hist.pending` and re-arms slot 5.
  `cfg.hist.drop` calls it instead of `cfg.hist.save`; `cfg.hist.init` clears
  the flag. The flag lives at `>ada0` - the first word of the free pool after
  the replace/search buffers (`edb.rpl.*`, `edb.srch.stru/case/cmpptr` occupy
  `>acec-ad9f`; the struct's own tail is taken). `memory-map.md` now shows
  that region honestly - it claimed `>acec-adff` was FREE.
- `task.hist.save` (RAM-resident, new): slot 5's task, ~0.1 s period, writes
  the list through `cfg.hist.save` (bank 5, vector slot 29) via `rom.farjump`
  - postponed while any key is held, exactly like `task.fav.save`. Two slots
  rather than one shared task: the two lists are independent and can be
  pending at the same time.
- `main.asm`: slot 5 (`>0506,task.hist.save`), BTIHI `>0500`.

`cfg.hist.add` (the record path, inside a load/save callback) still writes
inline on purpose: it runs inside a file operation that blocks anyway, and a
re-delivered key reloads the same file - idempotent, harmless. Noted in the
module remark.

Cases: the drop case waits for the deferred write by effect; a new case holds
FCTN/1 90 frames in the picker and asserts one entry dropped.

**Verified:** all four VDP modes build clean, `gen_vectors.py check`,
`vector_report.py` (0 dead slots), `check_structs.py` and `bank_report.py`
clean, and `tests/run.sh --no-build 2480 3080 4880 6080` -> **111 passing +
1 mode-conditional skip in every mode** (112 cases; the two new ones: the
editing del_char case and the history hold case).

## What remains

- **Behaviour tests landed**: `tests/cases/favorites.test.cjs`, 14 cases — the FAVORITES
  option and its round-trip through Save settings, ^K flag/unflag in the Open dialog with
  the overlay messages and the file mirror, the hold regression (one press toggles once,
  however long the key is held), F1 in the Open dialog being delete-character (not the
  flag), the picker's empty state, list, FE/X selection,
  ENTER and F1 drop, the tolerant file read (also without a settings file — the
  the list-loading regression guard), the 20-entry cap and reboot persistence. The settings test
  and the harness OPTIONS map know the `FAVORITES` option.
- **Manual verification is pending**: per VDP mode in classic99/js99er, and on real
  FinalGROM media. The F1 double-fire found in the first pass is fixed and
  regression-tested (the write is deferred, the key is irrelevant to the
  re-fire); the flag key has since moved to ^K so F1 stays the filename
  field's delete-character key. Both changes are regression-tested.
- **Version bump** — done: this branch lands as **2.2.11** (README, the four
  `STEVIE 2.2.11-*` ROM headers, the five title strings in `data.dialogs.asm`,
  the two version references in the user manual). Master's 2.2.10 came in with
  the RESUME merge.
- **The history picker's F1 delete** and **the `edk.act.del_char` append-position
  no-op** are both fixed on this branch (see the two sections above); the
  `cfg.hist.add` record path stays inline on purpose.
- **Bank 1 is down to 14 free bytes** - the del_char fix cost it 16, and the
  merged RESUME boot block would have cost another 60. The boot block moved to
  bank 2 (see the merge section below) instead of squeezing in. The next
  feature that needs a trampoline or action in bank 1 should move code out
  first (the rebalancing playbook is in `function-bank-overview.md`).

## Merging master (RESUME) for PR #107

Master merged the RESUME feature (PR #106) while this branch was in review,
so PR #107 conflicted. Merging `origin/master` in surfaced three things worth
recording beyond the mechanical conflict resolution (five files: the harness,
the settings test, and three docs; the rest were build artifacts).

- **A latent collision on master**: `cfg.hist.resume` was placed at
  `cfg.hist.struct +748` = `>acec` - exactly where `edb.rpl.str`, the
  replace/search buffers, live. RESUME off (the default) writes nothing, so
  master never hit it, but RESUME ON clobbered the buffers on every boot, and
  turning the history off after RESUME ON wrote two bytes past the struct into
  `tv.font.start`. Master's comment called the area FREE because the memory map
  had gone stale. Fixed here: the struct goes back to 748 bytes (`>aa00-aceb`),
  `cfg.hist.resume` moves to the free pool at `>ada0` (right after the
  replace/search buffers), `cfg.hist.pending` takes `>ada2`, and the history
  struct no longer grows. The harness option and the memory map follow.
- **Bank 1 overflowed**: master's boot-path RESUME block (~74 bytes, in
  `main.asm`) landed on a bank that the del_char fix had left with 22 free
  bytes - `Bank 1 cartridge program too large!`. Per the rebalancing playbook,
  the block moved out of bank 1 into bank 2 as `fm.resume` (vector slot 19,
  stub in bank 1), where `fm.loadfile` is local anyway. The stub must be
  `form=bindirect`: `form=jmp` emits a relative jump that is out of range from
  that position in bank 1. Bank 1 ends at 14 free bytes.
- **Verification**: all four VDP modes build clean, the vector and struct
  guards pass (0 dead slots, no stale `.free` markers), and the whole suite -
  now including master's nine RESUME cases - passes in all four modes.
## Directory favorites and the FCTN-Y shortcut

Two things came out of manual verification of the merged feature:

- **A directory favorite stayed stuck in the picker.** ENTER on one reads the
  catalog (`fm.directory`) and shows the browser - but the favorites dialog
  kept `cmdb.dialog = id.dialog.fav`, so FCTN-E/X and FCTN/1 still moved the
  favorites list (redrawing it over the catalog) and the picker chrome (header,
  hint, key line) stayed on screen. `fm.directory.browser` now checks for
  `id.dialog.fav` and calls `dialog.fav.to.open` (bank 3, vector slot 50 - the
  next free island slot; a `lean` stub in bank 2 with a `_trampoline.bank3.ret`
  helper, both from the registry), which switches the dialog ID and the pane
  chrome to the file dialog before the browser is drawn - the end state is
  exactly the one ENTER on a directory path in the Open dialog leaves behind.
  The switch lives in bank 3 because the dialog strings (`txt.head.open` and
  friends) sit on the SAMS dialog pages bank 2 cannot see; the first attempt
  inlined them in `fm.directory.browser` and the assembler rejected the five
  unknown symbols.
- **FCTN-Y opens the picker from the editor.** The list was reachable only
  through the menu chain (FCTN/9, F, F). A keymap entry
  (`key.fctn.y, pane.focus.fb -> dialog.fav`, 4 bytes in bank 1, reusing the
  existing bank-1 stub for `dialog.fav`) opens it directly; the editor scope
  keeps it from firing inside a dialog. The on-screen help lists it next to
  File history in all four VDP modes: 2480, 3080 and 4880 each give up one
  blank entry to make room (their page tables are exactly full - the entry
  counts in the page index match the column capacity to the byte), 6080 has
  room and its page-1 count goes 71 to 72. The user manual and README follow.

Tests: four new favorites cases - FCTN-Y opens the picker, FCTN-Y is ignored
inside the Open dialog, the help lists FCTN-Y (runs in all four modes), and the
directory handover end to end (ENTER on a `DSK1.` favorite -> catalog in the
Open dialog -> FCTN-X moves the browser selection -> ENTER opens the file).
js99er's TIFDC has no subdirectories, so the case uses the root catalog as the
"directory" - the handover code does not care which directory path it is.

**Bank 1 is down to 10 free bytes** - the keymap entry cost 4. Any further
editor key needs space freed first (rebalancing playbook in
`function-bank-overview.md`).

**The dirty-buffer gap is fixed** (follow-up in the same branch): the picker
path bypassed the "Unsaved changes" guard the Open dialog raises when it
opens, so loading from the favorites list with a dirty buffer silently
discarded the changes - and the history picker had the same gap. `dialog.fav`
and `dialog.hist` now raise `dialog.unsaved` when they open with a dirty
buffer, exactly like `dialog.open`: F6/SPACE proceed (the choice re-runs the
dialog action through `cmdb.action.ptr`), ENTER saves first, F9 backs out.
With the buffer clean (or acknowledged) by the time the picker is up, the
directory handover and its browser inherit the guard too. The guard sits at
the dialog entry, not at the load: `edk.act.cmdb.load` lives in bank 1 (10
bytes free) and is shared with the Open dialog, where the buffer is already
clean. Tests: two new favorites cases (the warning precedes the picker; F9
keeps the changes) and one history case.
