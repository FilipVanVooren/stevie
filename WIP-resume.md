# WIP — RESUME: load the most recent file at startup

Branch `resume-on-startup`, on top of master (`cbf94b96`).
Status: **feature complete and verified**; pending items at the end.

## Goal

Two settings-file options that work together:

| Option | Kind | Variable | Default |
| --- | --- | --- | --- |
| `RESUME` | flag | `cfg.hist.resume` (`>ada0`, free pool) | `OFF` |

`RESUME = ON` opens the most recent file of the file history automatically at
startup. It is **off by default** — it changes what the editor shows when it
boots, like `AUTOLOCK` — and it does nothing while `HISTORY` is off, because
the list is only read then, so there is nothing to resume.

The escape hatch: **a space bar held down while Stevie boots skips the
resume** and starts with an empty editor.

## What was built

### The option (commit `e21a1c3f`)

`RESUME` is an ordinary row of the `cfg.settings` table, so `cfg.line.parse`
applies it and menu **Options → Save settings** writes it back like every
other option. The flag is `cfg.hist.resume`, in the free pool at `>ada0` —
not inside `cfg.hist.struct`: the struct's tail (`>acec`) abuts the
replace/search buffers (`edb.rpl.str`), which the RESUME work initially did
not account for — the favorites merge found the overlap and moved the flag
(see WIP-favorites.md). `tv.init` clears it — RAM is cleared at boot anyway,
the clear documents the default.

The load runs at the **end of the boot path**: `main.asm` calls `fm.resume`
(bank 2, vector slot 19, lean stub in bank 1) after the task slots are
registered and the keyboard hook is installed. The block itself lives in
`fm.resume.asm` (bank 2, with the file manager) — the favorites merge
overflowed bank 1, which had only 22 free bytes. It does:

1. `RESUME` on? history tracked? list non-empty? — otherwise exit;
2. one `rkscan` + space check (below);
3. `@parm1` = first entry of `cfg.hist.list`, `bl @fm.loadfile` (bank 2
   slot 1, local), `bl @fb.cursor.top` (RAM-resident).

That is the state a manual load runs in, so the progress indicator, the
"Load completed" message, the history re-recording and the AUTOLOCK behaviour
all come from `fm.loadfile` itself — nothing is duplicated. A file that is
gone reports its I/O error through the normal callback and Stevie boots into
an empty editor.

### The space-bar skip (commit `ac7af95c`)

The kernel scans the keyboard only once `tmgr` runs, so the boot path's one
scan is what sees a key held during the initialisation:

```asm
        bl    @rkscan               ; scan the matrix right now
        szc   @wbit11,config        ; consume the ANYKEY flag
        movb  @>8375,tmp0           ; code of the key held, >ff when none
        srl   tmp0,8
        ci    tmp0,key.space        ; >20
        jeq   main.resume.exit      ; space held -> empty editor
```

`rkscan` (spectra2 `keyb_rkscan.asm`, in every bank's runlib — `rom0_kscan_on
= 1`) reads the keyboard matrix through the console KSCAN and leaves the held
key's code at `>8375`. The scan runs only when a resume would actually
happen (after the three checks above), so a boot without `RESUME` pays
nothing for it.

**The ANYKEY consume is the subtle part.** `rkscan` sets the ANYKEY flag for
a key it finds. Left set, the first frame after `tmgr` takes the repeat
module's *fresh press* path and types the held key into the buffer — the
first version of this feature did exactly that (cursor at 1:2, dirty buffer,
and the next `^O` tripping the unsaved-changes dialog). Clearing the flag
right after the scan makes the first frame take the *held key* path instead,
where repeat is not armed and nothing is emitted. A held space therefore
never reaches the buffer, however long it is held.

### The harness

- `input.cjs`: `holdKey(machine, name)` holds a key down across any number of
  frames (a `press()` releases long before the boot scan); `releaseKeys`
  lets go.
- `stevie.cjs`: `bootStevie({holdKey: 'space'})` holds the key from before
  Stevie's first frame until the UI is up.
- `stevie.cjs`: `machine.stevie` (mode geometry) is set **before** the ready
  wait, not after it. Screen reads fall back to the rows the VDP exposes, and
  in the 60-row mode that hides the help line — which a startup that draws a
  file has no "[New file]" top line to fall back on. Without this the 6080
  resume cases timed out on boot detection while the editor was fine.

## Decisions worth keeping

- **Default OFF, and gated on HISTORY.** The option changes the boot
  experience; opting in is the settings file's job. HISTORY off means the
  list is never read, so "resume the most recent file" has no meaning — the
  boot path checks both flags and the entry count.
- **The load is `fm.loadfile`, unmodified.** Everything a manual load does
  (busy indicator, "Load completed", history re-record, AUTOLOCK) is the
  right behaviour for a resume too; re-implementing any of it would be a
  second thing to keep in sync.
- **One scan, at the decision point, only when it can matter.** The keyboard
  is not scanned during the rest of the boot and nothing buffers presses, so
  a held key is seen exactly once — by this scan. Scanning earlier (or in a
  loop) would widen the window for a tap but costs boot time and complexity
  for a gesture that is documented as "hold the space bar".
- **The key is not "consumed" from the matrix.** Firmware cannot unpress a
  physical key, and should not pretend to: the ANYKEY consume makes the held
  key inert for the first frames, and the repeat module's release path clears
  everything when the user lets go. A key pressed *again* after the boot is
  an ordinary press.
- **A chord leaks its remaining edges, accepted.** FCTN+X is two press edges;
  one scan consumes one, and the other reaches the editor as an ordinary
  keypress after the boot (a cursor-down, nothing more). The gesture is a
  single key; chasing multi-edge chords would mean owning the console KSCAN's
  edge state, which is not worth it. Documented in the commit message.

## Files touched

| File | Change |
| --- | --- |
| `src/modules/equ.asm` | `cfg.hist.resume` — moved to the free pool at `>ada0` by the favorites merge (the struct tail at `>acec` is `edb.rpl.str`); the struct stays 748 bytes |
| `src/modules/tv.asm` | default off, next to the HISTORY default |
| `src/modules/data.cfg.asm` | `RESUME` table row after `HISTORY`, key and remark strings |
| `src/modules/main.asm` | the boot-path call: `bl @fm.resume` at the end of the boot path |
| `src/modules/fm.resume.asm` | **new** (favorites merge): the resume block moved out of main.asm when bank 1 overflowed — three checks, `rkscan` + ANYKEY consume + space check, `fm.loadfile` + `fb.cursor.top` (bank 2, vector slot 19) |
| `tests/harness/input.cjs` | `holdKey` / `releaseKeys` |
| `tests/harness/stevie.cjs` | `holdKey` boot option; `machine.stevie` geometry before the ready wait; `resume` in OPTIONS |
| `tests/cases/resume.test.cjs` | **new**: 9 cases (see verification) |
| `tests/cases/settings.test.cjs` | `RESUME` in the defaults, the written-back option list and the save/reload round trip |
| `README.md`, `docs/user-manual.md` | the option and the space-bar gesture |
| `docs/devs/memory-map.md` | `cfg.hist.struct` stays 748 bytes (`>aa00-aceb`); `cfg.hist.resume` and `cfg.hist.pending` in the free pool from `>ada0` |
| `docs/devs/function-bank-overview.md` | the boot-path resume in the `main.stevie` entry and the `fm.resume` bullet in bank 2; `RESUME` in the `cfg.hist` entry |
| `docs/devs/function-table.md` | `main.continue` calls `fm.resume`; `fm.resume` row |
| `docs/devs/code-map.md` | the boot path mentions the resume |

## Definition of done — all run, all passing

```
IMAGE=easyxdt99:3.6.5-cpython3.14-slim build/build.sh 2480 3080 4880 6080   # clean
tests/run.sh --no-build 2480 3080 4880 6080     # 105 cases, all pass in every mode
```

(one case skips by design outside 3080 — the picker column layout; it is
mode-dependent and predates this branch). Bank headroom: bank 1 went from 94
bytes spare at master to 48 at the tip (the two commits together cost about
46–50 bytes depending on the VDP mode — worth knowing before the next feature
that needs a trampoline there); bank 5 from 728 to 672.

`tests/cases/resume.test.cjs` covers: the file loads with `RESUME = ON`
(top line and buffer); the default, `RESUME = OFF`, `HISTORY = OFF` and a
missing history file all keep the empty buffer; a missing file reports its
I/O error and the editor stays usable; a held space bar skips the resume, is
not typed (cursor stays at 1:1) and leaves the history as it was; a held
cursor-down key does not skip the resume; the resumed file stays the most
recent one; menu Options writes `RESUME = ON` back.

## Bugs hit while building it

- **The 60-row mode could not see the help line during boot.** `isReady`
  falls back to `machine.text()`, which read only the rows the VDP exposes —
  30 of the 60 — until `machine.stevie` existed. A startup that loads a file
  has no "[New file]" top line, so both signals were missing and the boot
  "timed out" on a perfectly healthy editor. Fix: set `machine.stevie`
  before the ready wait.
- **The held space was typed into the buffer.** See the ANYKEY note above —
  the first version left the flag set and the first post-boot frame emitted
  the key. The cursor-position assertion in the test is what caught it (the
  screen assertions alone passed).
- **A concurrent agent's cleanup wiped shared edits.** The favorites work
  that shared this checkout restored `equ.asm` and `data.cfg.asm` to master
  mid-session, taking the uncommitted RESUME edits in them along; the commits
  on `resume-on-startup` were the recovery source. Lesson: with a shared
  checkout, commit early — the index-surgery + `update-ref` compare-and-swap
  pattern used here keeps a feature branch safe regardless of what the tree
  does.

## Pending

- **Version bump not done.** Still 2.2.10. The convention (see
  `WIP-file-history.md`) is to bump when the feature lands. Places:
  `README.md`, `src/modules/rom.header.asm` (the four `STEVIE 2.2.10-*`
  strings), `src/modules/data.dialogs.asm` (five title strings),
  `docs/user-manual.md` ("describes version").
- **Rebuilt ROM images and listings are not committed.** `build/bin` and
  `build/list` in the working tree were rebuilt from this branch's source and
  pass the full suite, but the repo keeps image rebuilds in their own commit
  (e.g. `308918ea`). Do that at merge time — and rebuild from the final
  merged source if anything else lands first.
- **Merge considerations with the favorites feature.** The other in-flight
  work on this checkout (currently absent from the tree) touches the same
  files: `equ.asm` (it adds `cfg.fav.struct` at `>fa00` and moves the vector
  extension island), `data.cfg.asm` (its `FAVORITES` row goes after
  `HISTFILE`, the `RESUME` row after `HISTORY`), the `stevie_b*.asm` include
  lists and `cfg.load.asm`. The conflicts are mechanical, but re-run the
  whole guard set afterwards: `gen_vectors.py check`, `check_structs.py`,
  the bank report and all four test modes.
- **Optional test additions** (not blocking):
  - `RESUME = ON` together with `AUTOLOCK = ON` — the resumed file should
    come up locked; the behaviour is inherited from `fm.loadfile` but no case
    exercises it.
  - `RESUME = ON` with `HISTFILE` pointing at another file — the resume reads
    the RAM list whichever file fed it; untested.
- **Known limitations, documented and accepted** (see Decisions): a quick tap
  that ends before the boot scan is not seen (nothing buffers presses during
  the boot — the gesture is *hold* the space bar); a held chord leaks its
  remaining press edges to the editor as ordinary keypresses.