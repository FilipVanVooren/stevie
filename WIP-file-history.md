# WIP — file history

Branch `options-file`, on top of "Remove the SKIPBROWSER settings option".
Status: **feature complete and verified**; open follow-ups at the end.

## Goal

A settings-file option that remembers the last files you worked on. When
`HISTORY = ON`, Stevie keeps the device + filename of the ten most recent files
it loaded or saved, in `DSK1.STEVHIST`. The name of that file is itself an
option: `HISTFILE = DSK2.OLDSTUFF`.

## What was built

| Option | Kind | Variable | Default |
| --- | --- | --- | --- |
| `HISTORY` | flag | `cfg.hist.enabled` | `OFF` |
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
| `README.md`, `docs/devs/*`, `tests/README.md` | documented; version bumped to 2.2.5 |

## Definition of done — all run, all passing

```
IMAGE=easyxdt99:3.6.5-cpython3.14-slim build/build.sh 2480 3080 4880 6080   # clean
python3 build/tools/gen_vectors.py check        # src matches registry
python3 build/tools/bank_report.py              # bank 5: 1120 B free (86.1 %)
python3 build/tools/vector_report.py            # section D empty
tests/run.sh --no-build 2480 3080 4880 6080     # 36/36 in every mode
```

`tests/cases/history.test.cjs` covers: off by default and nothing written; the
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

## Open follow-ups

1. **Nothing reads the history back through the UI.** The list is displayed
   nowhere and no key walks it. Recording without a recall is half a feature —
   the natural next step is a "Recent files" dialog (reuse the browser pane or
   a numbered command-buffer prompt) and, later, `STEVHIST` entries selectable
   from ^O's file-name field.
2. **The history is not trimmed when `HISTFILE` changes.** Two devices then
   hold two lists; each is read back only for the name currently configured.
3. **Ten is a constant** (`cfg.hist.max`). If it ever becomes an option, note
   that the list must keep fitting in page 0 below `>f7f0`.
