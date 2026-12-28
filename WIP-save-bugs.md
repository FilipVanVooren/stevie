# WIP — save bugs (cursor jump + size-dependent save break)

Last updated: 2026-12-12 (session after "Fix save cursor jump" commit 9a0005e1,
branch `options-file`). Two reports came in together:

1. *Saving to the IDE device breaks with a file I/O error when the editor
   buffer has a certain size.*
2. *After a save the cursor moves to the top of screen or top of file instead
   of keeping its position in the file and frame buffer.*

Bug 2 is **fixed and regression-tested**. Bug 1 is **not reproducible headless**
(js99er has no IDE emulation), but a headless analogue on the Myarc device pins
it to the DSR side; what is needed from the hardware is listed at the end.

Deep technical detail lives in `docs/devs/file-io-diagnostics.md` (the
2026-12-12 section); this file is the resume point.

## State at a glance

| piece | state |
|---|---|
| Cursor/view kept across save (and print, block-to-clip) | **fixed** — `fb.keep.cursor`, commit 9a0005e1 |
| Regression cases | **2 new** in `tests/cases/fileio.test.cjs`, 59/59 in all four modes |
| Key-action return convention documented | **done** — `function-bank-overview.md` |
| TI FDC save path at size | **proven clean** to 3300 lines (~138 KB), byte-identical |
| Myarc save past ~30720 bytes | **reproduced** — DSR-side limit, documented |
| IDE card failure | **open** — needs hardware data (see below) |

## Bug 2 — the cursor jump (fixed)

**Symptom.** Open a file, move the cursor into the middle (the view scrolls
with it), save: the view keeps its top line, but the cursor lands on the top
row of the screen, column 0 — "line 14" instead of "line 41" after a save at
line 41.

**Root cause.** The save exit jumped to `edkey.fb.goto.toprow` with the
pre-save `@fb.topline` and a row offset of 0. `goto.toprow` *places* the
cursor (`fb.row = 0`, `clr @fb.column`); it does not keep it. Nothing in the
file path had moved the cursor — the exit threw the position away. (The
frame-buffer rebuild part of the old exit *was* needed: the save unpacks every
record into row 0 of the frame buffer.)

**Fix.** `fb.keep.cursor` (new, bank 4, vector slot 42, lean stub in bank 1 —
bank 1 has 54 B free after it):

- rebuilds the frame buffer at `@parm1` (the pre-save top line) via `fb.refresh`;
- restores the derived state: `fb.calc.pointer`, `edb.line.getlength2`;
- repositions the VDP cursor: `@wyx = fb.row<<8 | fb.column`;
- leaves `fb.row`/`fb.column` alone — the file path never touches them.

The three exits that leave the editor buffer alone — save
(`edk.act.cmdb.save.exit`), print (`edk.act.cmdb.print.exit`), block-to-clip
(`edk.act.fb.clip.save.exit`) — now `bl @fb.keep.cursor` and end with
`b @edkey.keyscan.hook.debounce`.

**The trap that cost two debug cycles.** Key actions run inside the TMGR
keyboard user hook, which pre-loads `r11 = hookok` (== `tmgr1`, the hook's
exit). An action that needs a cross-bank function must `bl` the stub and end
with `hookok` itself. A *tail* branch into the stub (`b @stub`) makes the
trampoline return via `r11` into the key processor, skipping the hook exit:
the machine keeps running, but the hook state is inconsistent — later
keystrokes get swallowed and editor state corrupts in ways that look
unrelated. A balanced no-op call reproduced it exactly (typing after a save
did nothing). Documented in `function-bank-overview.md`, section "Returning
from a key action".

**Tests.** `tests/cases/fileio.test.cjs`:

- *a save keeps the cursor and the view where they were* — walks until the
  view scrolls (the modes run 24–60 rows, a fixed press count cannot cover
  them), saves, asserts cursor + `fb.topline` + every editor row (row 0 is the
  message pane and legitimately shows the new filename), then that typing
  still lands on the cursor's line;
- *full-width and empty lines round-trip intact* — 80-column lines and empty
  lines, the shapes that broke naive record handling.

Print and clip carry the same fix; the harness has no printer, so only save
is covered by a case.

## Bug 1 — the size-dependent save break (open, DSR-side)

**Why it is open.** js99er offers `NONE`/`TIFDC`/`MYARC`/`GENERIC` — no IDE
card. The IDE failure itself cannot be reproduced headless.

**What the sweep showed** (`tests/probe-ide-save.cjs`, every size against
every device):

| device | 700–3300 lines, 41-byte records |
|---|---|
| TIFDC | ok at every size, byte-identical (±138 KB) |
| GENERIC | ok at every size |
| MYARC | **corrupt past ~30720 bytes** |

**The Myarc failure, precisely:**

- the first records are always correct; corruption starts at ~30720 bytes of
  file data = **120 sectors of 256 bytes**, whether the records are 11, 21 or
  42 bytes wide (3000×10, 1500×20 and 733×41 all break at the same byte
  offset);
- the file then holds garbage (sector-link-looking bytes, empty records): a
  1024-line save comes back as 10201 records, and Stevie reads those 10201
  back itself — the file on disk really is broken, not the harness's parser;
- the threshold does not move when the target disk already holds data — it is
  not free space;
- **no I/O error is reported** — the DSR never signals anything.

**Reading.** Stevie's write loop is not implicated: it writes the same
records the same way on every device, the TI FDC takes 138 KB without a
hiccup, and the Myarc break is at a fixed *byte* offset in the file — where a
DSR-side sector-allocation limit lives. js99er's Myarc path is the real Myarc
DSR ROM dump running on the emulated WD177x, so the limit is in that ROM or in
the WD177x/DiskImage integration — both outside Stevie (js99er is read-only
for this project).

The user's IDE card *does* report an error, so its DSR is better-behaved than
the emulated Myarc one — same failure class though: a non-TI-FDC DSR that
breaks on large saves.

**What the hardware hunt needs** (the status code is honest since 2bd8d10d —
the "I/O error code:" line shows the DSR's `io.err.*` value):

1. The **error code** shown on the user's card: 4 = out of space,
   6 = device error, 7 = file error point at different places in the DSR.
2. The **file size in bytes** where the save starts failing — compare against
   the 30720-byte Myarc threshold above. A DSR with a ~30 KB DIS/VAR
   allocation limit would make the IDE failure the same bug family, and no
   Stevie change could fix it.
3. Whether the failure happens on **create or only on overwrite** of an
   existing file — an IDE DSR that cannot extend or truncate an existing
   DIS/VAR file fails exactly where a fresh one succeeds.

## Files touched (commit 9a0005e1)

| File | Change |
|---|---|
| `src/modules/fb.keep.cursor.asm` | **new**: keep view and cursor across file ops (bank 4) |
| `src/stevie_b4.asm` | `copy "fb.keep.cursor.asm"` after `fb.refresh.asm` |
| `build/vector-registry.txt` | bank 4 slot 42 + lean stub for bank 1 |
| `src/modules/rom.stubs.bank1.asm`, `src/modules/rom.vectors.bank4.asm` | generated |
| `src/modules/edk.cmdb.file.save.asm` | exit: `bl @fb.keep.cursor` + `hookok` |
| `src/modules/edk.cmdb.file.print.asm` | same |
| `src/modules/edk.fb.clip.asm` | same |
| `tests/cases/fileio.test.cjs` | two new cases (position kept; full-width/empty round trip) |
| `tests/probe-ide-save.cjs` | **new**: device-and-size sweep diagnostic |
| `docs/devs/file-io-diagnostics.md` | the 2026-12-12 session section |
| `docs/devs/function-bank-overview.md` | "Returning from a key action" section |
| `docs/devs/function-table.md` | row for `fb.keep.cursor` |

## Definition of done — run, all passing

```
IMAGE=easyxdt99:3.6.5-cpython3.14-slim build/build.sh 2480 3080 4880 6080   # clean
python3 build/tools/gen_vectors.py check        # src matches registry
python3 build/tools/vector_report.py            # dead slots = 0
python3 build/tools/bank_report.py              # bank 1: 54 B free, bank 4: 1452 B
./tests/run.sh --no-build 2480 3080 4880 6080   # 59/59 in every mode
node tests/probe-ide-save.cjs                   # the device sweep (Myarc corrupts past ~30720 B)
```

## Open follow-ups

1. **The IDE hardware data** (error code, failing byte size,
   create-vs-overwrite) — see above; until one of the three lands, the honest
   state is: the save path is proven clean on the TI FDC at every size
   tested, and the size-dependent failure is a DSR-side problem with the
   Myarc device reproducing it.
2. **The Myarc ~30 KB limit** is a js99er/Myarc-DSR matter, not Stevie's —
   worth reporting upstream (js99er runs the real DSR ROM, so the limit is
   either in the ROM or in the WD177x/DiskImage integration).3. Block-to-clipboard coverage RESOLVED on branch save-cursor-coverage,
   with a surprise worth keeping: the two "clipboard" paths are different
   mechanisms. The reachable one - ctrl+c (edk.act.block.copy ->
   edb.block.copy) - copies into an IN-MEMORY clipboard and restores view +
   cursor via fb.yxsave/fb.restore; it now has fileio.test.cjs case 'a
   block-to-clipboard keeps the cursor and the view where they were' (scrolled
   view, marker-word precondition so a vacuous no-block copy cannot pass,
   position words compared after the copy, source record count unchanged,
   typing still lands on the cursor line). The FILE-backed clip actions
   edk.act.fb.clip.save.1..3 - the ones whose exit carries the fb.keep.cursor
   call from 9a0005e1 - have NO keymap binding anywhere in data.keymap.actions
   (ctrl+1..^3 map to buffer jump), so nothing can reach them from the
   keyboard; their keep-cursor exit stays unexercised until someone wires a
   binding. PRINT remains uncoverable as a hardware-feasibility matter:
   Stevie prints through fm.savefile with id.file.printfile and a
   length-prefixed device/filename target (edk.cmdb.file.print.asm), yet
   js99er implements NO printer device at all - its emulator classes cover
   cartridge/cpu/Cru/disk drives/FDC variants/SAMS/SID/tape/... with zero
   'printer' references anywhere - so there is no device the harness could
   present or capture output from. Worth an upstream js99er issue next to the
   Myarc one; until such a device exists the fb.keep.cursor call site at
   edk.cmdb.file.print.asm stays unexercised by design, not by oversight.
