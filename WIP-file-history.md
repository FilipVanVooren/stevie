# WIP — file history

Branch `options-file`, on top of "Remove the SKIPBROWSER settings option".
Status: **feature complete and verified**; the picker can now also delete entries
(third part below), open follow-ups at the end.

## Goal

A settings-file option that remembers the last files you worked on. Tracking
is **on by default** (`HISTORY = OFF` switches it off again): Stevie keeps the
device + filename of the ten most recent files it loaded or saved, in
`DSK1.STEVHIST`. The name of that file is itself an option:
`HISTFILE = DSK2.OLDSTUFF`.

## What was built

| Option | Kind | Variable | Default |
| --- | --- | --- | --- |
| `HISTORY` | flag | `cfg.hist.enabled` | `ON` |
| `HISTFILE` | string | `cfg.hist.fname` | `DSK1.STEVHIST` |

Both are ordinary rows of the `cfg.settings` table, so they are parsed, applied
and written back by the existing code; only the *history itself* is new.

**RAM** (`cfg.hist.struct`, `>aa00`, 748 bytes — see `docs/devs/memory-map.md`):
enabled flag, entry count, history file name, the path currently being
recorded, and ten length-prefixed paths, most recent first. It sits in page 0
like the settings struct, so bank 2 can test `@cfg.hist.enabled` without a
vector; it has to stay below `tv.clip.fname` (`>f7f0`).

**File format** (DIS/VAR 80): two remark records, then one path per record.
`cfg.load` reads it back at startup, so the list grows across sessions. The
reader skips remarks and blank lines and trims blanks around a path, so a
hand-edited file works — same tolerance rule as the settings file.

**Behaviour**: a load, insert or save that ended without an error is recorded;
a failure is not. Re-opening a file moves it to the front instead of listing it
twice (letters compared case-insensitively, everything else as typed). The
tenth entry pushes out the eleventh. Writing the file reuses `cfg.line.*`, so
the record layout matches what `fm.savefile` and `cfg.save` produce.

## Decisions worth keeping

- **One routine opens both files.** `cfg.file.open` took the settings name
  hard-coded; it now reads `@cfg.fname.ptr` and falls back to
  `@cfg.set.filename`. The history is a second *settings-family* file, not a new
  I/O path — that kept bank 2 at one BLWP through vector slot 20.
- **The history list lives in bank 5** with the rest of the settings code; bank
  2 only has `fm.history`, a stub that calls vector slot 20. Bank 5 had ~2.4 KB
  free, bank 2 could spare 36 bytes.
- **`cfg.line.read` grew `@cfg.keepcase`.** The settings parser uppercases the
  work line because keys are matched case-insensitively; paths must keep their
  case (network devices have mixed-case directories). The flag is off by
  default, set only around reading history records — and cleared again by
  `cfg.hist.init`, so a later settings read is uppercased as before.
- **Dedupe by moving, not by skipping.** Recording an entry already in the list
  shifts the entries above it up one slot and re-inserts at the front; that is
  what makes "most recent first" stable when you bounce between two files.
- **Nothing is written when HISTORY is off** — no read, no file, no write. An
  option that creates a file while switched off would be indistinguishable from
  one that does not work.

## Files touched

| File | Change |
| --- | --- |
| `src/modules/equ.asm` | `cfg.hist.*` constants, the `>aa00` struct, three new work fields in `cfg.struct`, `cfg.keepcase` at `>a044` |
| `src/modules/data.cfg.asm` | `HISTORY` / `HISTFILE` table rows + key and remark strings |
| `src/modules/cfg.hist.asm` | **new**: init, store/copy/equal/entry/move (primitives), find/remove/insert/add (list), save/load (file) |
| `src/modules/cfg.file.asm` | name to open from `@cfg.fname.ptr` |
| `src/modules/cfg.load.asm` | `cfg.hist.init` before parsing, `cfg.hist.load` after it; `cfg.keepcase` around the history read |
| `src/modules/fm.callbacks.edb.asm` | `fm.history` + calls after a successful load / insert / save |
| `src/stevie_b5.asm` | `copy "cfg.hist.asm"` |
| `build/vector-registry.txt`, `src/vectors-bank2-stub.inc`, `src/vectors-bank5-table.inc` | slot 20 = `cfg.hist.add`, regenerated |
| `tests/harness/stevie.cjs` | `openFile()` (+ `machine.openFile`), `historyList()` (+ `machine.history`), two new `OPTIONS` entries |
| `tests/harness/disk.cjs` | `diskFiles()` for multi-file DSK1 images, `snapshot()` to boot again from what Stevie wrote |
| `tests/cases/history.test.cjs` | **new**: 9 cases (see verification) |
| `tests/cases/settings.test.cjs` | defaults and the "one line per option" list now include both options |
| `README.md`, `docs/devs/*`, `tests/README.md` | documented; version bumped to 2.2.10 |

## Definition of done — all run, all passing

```
IMAGE=easyxdt99:3.6.5-cpython3.14-slim build/build.sh 2480 3080 4880 6080   # clean
python3 build/tools/gen_vectors.py check        # src matches registry
python3 build/tools/bank_report.py              # bank 5: 1120 B free (86.1 %)
python3 build/tools/vector_report.py            # section D empty
tests/run.sh --no-build 2480 3080 4880 6080     # 36/36 in every mode
```

`tests/cases/history.test.cjs` covers: on by default and recording; `HISTORY =
off` and nothing written; the
files that were loaded appear most-recent-first; re-opening moves instead of
duplicating; only ten entries are kept; a failed load is not recorded;
`HISTFILE` redirects the file and the default name stays absent; the list
survives a reboot (`disk.snapshot` → second boot); a hand-written file is read
tolerantly; menu **Options → Save settings** writes `HISTORY = ON` and
`HISTFILE = …` back.

Three bugs were only visible in tests that go through the real flow, worth
remembering:

* `cfg.hist.equal` returned its result in `tmp2`, which the caller had also
  been using as a loop counter — the flag now sets and clears the result
  explicitly on every path.
* `cfg.hist.move` copies **TMP0 → TMP1**; `cfg.hist.remove` passed destination
  first, so removing an entry copied it *downwards* and duplicated it three
  times instead of shifting the list up. Insert looked fine because its
  argument order happened to be right.
* The history reader trimmed the length for leading blanks but stored from the
  start of the work line, producing `   DSK1.` out of `   DSK1.AAA`. Now the
  first character is remembered in `@cfg.hist.src`.

## Second part: the picker (menu File → History)

Recording without recall is half a feature, so follow-up 1 below is now built.

### Decisions

- **Own dialog, not the catalog browser.** The ask was "maybe reuse browser logic" and one
  column, because a TIPI path with subdirectories runs far past the twelve characters a catalog
  column fits. `pane.filebrowser` lays out a packed list of fixed-size records in columns and
  pages; one column is its `cat.maxcol=1` case, but it reads `@cat.*` state that belongs to a
  real catalog (file types, sizes, dates, AU map). Faking all of that costs more than drawing ten
  rows. The new dialog uses the same screen area (`pane.brrow` .. `pane.botrow-3`, one path per
  row) and reuses what is genuinely shared: `pane.colorscheme.load`, `dialog.cursor.on/off`,
  `mem.sams.dialogs.on/off`, `cmdb.cmd.set` and the dialog keymap machinery.
- **The selection lives in `@cmdb.dialog.var`.** That field exists for per-dialog state (a free
  word inside `cmdb.struct`), so no new RAM was claimed and nothing else can use it. It holds a
  row number, base 0.
- **The chosen path is offered in the command line.** ENTER is then the ordinary
  `edk.act.cmdb.load` action — no load code duplicated, and the "Load completed" message plus
  history recording come for free. Typing still replaces the selection: `edk.key.process` clears
  the command on an ordinary printable key *before* running any action, and a digit does not
  reach the picker's keymap at all, so paging keys cannot eat what the user types.
- **Keys**: `^E`/`^X` move the selection and wrap around both ends, ENTER opens. No paging — ten
  paths need ten rows and the smallest mode (2480) has twelve rows of browser area.
- **The row is painted, not cursor-drawn.** `dialog.hist.mark` / `.unmark` fill the row with the
  scheme's selected colors using `yx2pnt` + `xfilv` and restore ink/paper afterwards; the text
  cursor stays at the end of the path in the command line (`cmdb.cmd.cursor_eol`).

### Files touched

| File | Change |
| --- | --- |
| `src/modules/dialog.hist.asm` | **new**: open, prev/next, pick (shared move), show (list), command, mark/unmark/paint, rowxy |
| `src/stevie_b3.asm` | `copy "dialog.hist.asm"` — bank 3 had room, bank 1 is at 98% |
| `src/modules/equ.asm` | `id.dialog.hist equ 35` (next free dialog id) |
| `src/modules/data.dialogs.asm` | title, hints, key strings, column header, empty-list message; `History` in both File menu variants plus the two marker positions that follow each item |
| `src/modules/data.keymap.actions.asm` | `h` in the File menu → `dialog.hist`; the dialog's own map (ENTER → `edk.act.cmdb.load`, FE/X → prev/next) |
| `build/vector-registry.txt` + generated bank 3 table / bank 1 stubs | slots 40, 41, 42. **Order matters**: the generated `_trampoline.bank3` helper has to stay within reach of every stub that jumps to it, so the new dialog stubs are listed after that group — same rule as bank 7's dialog stubs |
| `tests/cases/history.test.cjs` | four picker cases (list order, selection + wrap, ENTER loads and re-records, empty list explains itself) |
| `README.md`, `docs/devs/function-table.md`, `docs/devs/function-bank-overview.md`, `tests/README.md` | documented |

### Bugs hit while building it

- **`dect` subtracts two** (`DECT Rn, Rm` computes `Rm - 2*Rn`). Used for "index of the last row"
  it walked off the end of the list and drew a row of leftover VDP memory.
- **`MPY`/`DIV` take a register *pair*** (even register = high word, odd = low word). Computing
  `entry * 62` as `mpy tmp0,tmp1` read a garbage multiplicand and left the product's low half in
  `tmp2`. The picker walks the list instead: ten slots at most, no pair bookkeeping.
- **A far call through a vector brings nothing back in registers.** First attempt exported
  `cfg.hist.entry` (bank 5) for the picker to call; the trampoline jumps, so the pointer result is
  lost — and bank 1 would have had to switch SAMS pages to reach bank 5's workspace anyway. The
  walk is duplicated locally instead, with a comment saying why.
- **`pane.cmdb.draw` turns the dialog SAMS pages off** (`mem.sams.dialogs.off`) when the command
  buffer is drawn as part of a whole-pane refresh. Loading the color scheme before that left the
  list drawing in the wrong bank: header visible, paths missing, no crash. Re-enable the pages
  after the command line is set up.
- **`putlst` expects packed length-prefixed strings**; history entries are fixed-size slots with a
  separate length byte, so the loop calls `xutst0` itself and pushes its walk registers around it
  (`xutst0` clobbers temporaries).
- Comment continuations must use a leading `;` in column 1 (documented in
  `function-bank-overview.md`); a bare `* text` is parsed as an operand.

### Definition of done for this part

- `IMAGE=easyxdt99:3.6.5-cpython3.14-slim build/build.sh 2480 3080 4880 6080` — clean.
- `python3 build/tools/gen_vectors.py check` — src matches the registry.
- `python3 build/tools/vector_report.py` — section D empty, no dead slots.
- `tests/run.sh --no-build 2480 3080 4880 6080` — **40/40 in every mode**, 13 of them history
  cases (`history.test.cjs`).
- Bank report: bank 3 has ~2.1 KB free; **bank 1 is down to 84 bytes**, worth knowing before the
  next feature that needs a trampoline there.

## Third part: dropping an entry (menu File → History, FCTN/1)

A stale path used to stay in `STEVHIST` until the tenth newer file pushed it
out. **FCTN/1** in the picker now drops the selected file from the RAM list and
rewrites the history file, so it is gone at the next startup too.

- **Key**: FCTN/1 (`key.fctn.1`, the harness calls it `del`). The TI has no DEL
  key, and FCTN/1 is already "delete character" in the editor — but the picker
  maps it in its own dialog scope, exactly like ENTER and FE/X.
- **`cfg.hist.drop`** (new, bank 5, vector slot 21, lean stub in bank 3): takes
  the index in `@parm1`, ignores an out-of-range index, calls the existing
  `cfg.hist.remove`, then `cfg.hist.save` — but only while `HISTORY` is on,
  because that is the only state in which the picker can show entries.
- **`dialog.hist.delete`** (bank 3, vector slot 43, stub in bank 1 where the
  keymap lives): drops the entry, then keeps the selection valid — the row above
  when the last row was dropped — and redraws via `dialog.hist.show`/`.mark`/
  `.command`. When the list empties it shows the "Nothing recorded yet" message
  and clears the command line (`cmdb.cmd.set` with a zero-length string,
  `txt.hist.none`), so ENTER cannot open a path that was just dropped.
  `dialog.hist.show` leaves the SAMS dialog pages on, so delete turns them off
  again before returning.
- Strings: hint `FE/X select file  ENTER open  F1 delete`, keys
  `F9 Menu  ENTER Open  FE/X Select  F1 Delete`, `col.keys.hist` grew the pair
  `34,2` (position and repeat count, see `pane.botline.keycolor`).

Bugs hit while building it:

- **`JGE` does not exist** on the TMS9900 — the signed branches are JEQ/JNE/
  JLT/JLE/JGT/JHE. "Index past the end?" became `c @cfg.hist.count,tmp0` +
  `jle` (exit).
- **A keymap entry in bank 1 needs a stub when its action lives in another
  bank.** `data dialog.hist.delete` in `data.keymap.actions.asm` (bank 1) failed
  to assemble until slot 43 and a `_trampoline.bank3` stub were registered —
  the same treatment `dialog.hist`/`.prev`/`.next` already had.
- **`cmdb.cmd.set` reads `@parm1`, not tmp0** — passing the empty string in
  tmp0 left the command line with whatever stale `@parm1` held (131 garbage
  characters). `mov tmp0,@parm1` first.

Definition of done: build clean in all four modes, `gen_vectors.py check`,
`vector_report.py` sections C/D empty, `bank_report.py` (bank 1 down to **66 B**
free — the new bank-1 stub cost 18 B; bank 3 has 2056 B, bank 5 888 B), and
`tests/run.sh --no-build 2480 3080 4880 6080` → **55/55 in every mode**, including
three new cases in `history.test.cjs`: drop the selected entry (list, redraw,
selection and the rewritten file), drop the last row (selection moves up), drop
every entry (empty message, cleared command line, ENTER keeps the dialog open,
the file ends up path-less).

Docs: `README.md` (File history), `function-table.md` (rows for `cfg.hist.drop`
and `dialog.hist.delete`), `function-bank-overview.md` (bank 3 picker bullet,
bank 5 history list and slot 21).

## Open follow-ups

1. ~~**Recall exists; editing it does not.**~~ done — see the third part above.
2. **The history is not trimmed when `HISTFILE` changes.** Two devices then
   hold two lists; each is read back only for the name currently configured.
3. **Ten is a constant** (`cfg.hist.max`). If it ever grows, the list must keep
   fitting in page 0 below `>f7f0`, and the picker needs paging: it draws from row
   0 with no scrolling because ten paths fit the twelve browser rows of 2480.
4. **Digits in the picker go to the command line on purpose** (typing a path must
   still work), so selecting an entry with `1`-`9` would need another modifier.
