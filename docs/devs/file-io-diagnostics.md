# File I/O diagnostics

Notes from investigating a report of intermittent *I/O error* messages while
loading and saving a large source file (±3300 lines, TI Invaders by Stuart
Conner) from an IDE card. The message showed `I/O error code: 5` during the
operation, `I/O error code: 0` when repeating it immediately afterwards, and
nothing at all on the third attempt.

Short version: **the number in "I/O error code:" was not the status code of the
DSR**, so neither 5 nor 0 identified what actually went wrong, and a line of 80
characters was written as an 81-byte record. Both are fixed and pinned by `tests/cases/fileio.test.cjs`;
the last sections list what was changed alongside them and what else in this
path is worth a look before the hardware report is chased further.

## Records longer than the PAB declares

`fh.file.write.edb` appended the line termination character to the record it was
about to write ("1b: Write line termination character") and incremented the
length — without comparing that length with the 80 bytes the PAB header declares
(record length in `data.pab.tpl.asm`). A line of exactly 80 characters therefore
became an **81-byte record**:

```js
machine.openFile('DSK1.WIDE');                     // WIDE holds a line of 80 characters
machine.saveFile('DSK2.WIDE', {lineTerm: true});   // F6 in the save dialog
disk.records(machine, 'WIDE', {drive: 'DSK2'})[1].length;   // was 81
```

`file.record.write` passes that length to the DSR as the character count in PAB
byte 5. The emulated DSR accepts the record and truncates it on the way back, so
the round trip silently lost the termination character of every full-width line.
A real DSR is allowed to *reject* a write whose character count exceeds the PAB
record length instead - which turns "save this file" into an I/O error at the
first 80-column line and leaves a file behind that other software (and Stevie
itself) cannot read back cleanly.

Why it shows up with big files: assembler sources are routinely padded to column
80, so a small test file never contains the trigger while a real one almost
always does. Line termination is off by default and is toggled with F6 in the
Save (and Print) dialog, so the same file could save cleanly twice in a row and
fail in between.

**Fixed** in `fh.file.write.edb.asm`:

* the terminator is skipped when the line already fills the record - the last
  character of text wins over the terminator, because dropping a character from
  the user's buffer is the worse of the two losses;
* the length handed to the DSR is clamped to `fh.rec.length` before the record
  is copied to VDP, so no caller can push a longer record through.

`fh.rec.length` (80) is now the single definition of the DIS/VAR 80 record
length: the PAB templates in `data.pab.tpl.asm` and `data.cfg.asm` write it into
byte 4, and the writer compares against it.

## Status codes

The DSR reports a status in **bits 5-7 of VDP PAB byte 1** (`io.err.*` in
spectra2's `equates/fio.equ`: 0 = no error/bad device name … 5 = end of file,
7 = file error). From there the code took two routes to the message pane, and
both lost it.

1. **The route through spectra2.** `_file.record.fop`
   (`spectra2/src/modules/fio_level3.asm`) handed back `tmp0 = r0`, which is
   whatever `dsrlnk` left in the caller's R0:

   * a DSR that finishes an operation and signals the error in the PAB returns
     "handled" (`INCT R11` + `RT`), and `dsrlnk.dsrscan.dsr.a` puts the code in
     the **high byte** of the caller's R0 — the low byte stays whatever R0 held,
     which is the address of PAB+9 (`fh.vpab + 9` = >2589);
   * a DSR that returns with a plain `RET` is treated as "not my device", so
     `dsrlnk` keeps scanning the remaining DSR chains and finally reports
     `dsrlnk.error.nodsr_found`, which stores **0**. The code the DSR wrote in
     the PAB is never read.

   Measured with a missing file, where the DSR does report 7 (`fileError`):

   ```
   GENERIC  PAB byte1 =>f4 code= 7 shown= 0
   TIFDC    PAB byte1 =>f4 code= 7 shown= 0
   ```

2. **The route through Stevie.** `@fh.pabstat` was written with two incompatible
   conventions, and read as if there were one: some callers stored the raw
   `tmp0` (code in the high byte, address byte in the low byte), others shifted
   and masked it to a plain 0…7. It is displayed as a 16-bit unsigned number by
   `fm.callbacks.edb.asm`, `fm.callbacks.ea5.asm` and `edk.cmdb.cfg.save.asm`, so
   the user saw the sum of both halves:

   | Situation | `@fh.pabstat` | Shown |
   | --- | --- | --- |
   | successful load, last read hit end-of-file | >0589 | 1417 |
   | successful operation still in progress | >2589 | 9609 |
   | device-level error (missing file, write protected, …) | >00xx | 0…255 |

   A failed **open** was worse still: none of the `file.open` calls in
   `fh.file.read.edb`, `fh.file.write.edb` or `fh.file.read.mem` stored the code
   at all, so a file that could not be opened reported the code of whatever ran
   before it - usually 0.

**Fixed** by reading the status once, where it is actually written:

* `_file.record.fop.pab` reads VDP PAB byte 1 with `xvgetb`, masks bits 5-7 and
  returns the code right aligned in `tmp0`. That works no matter how the DSR
  left its status or which register `dsrlnk` ended up touching, and it is the
  same reading `fh.file.delete.asm` already used. The opcode and mode bytes are
  rewritten before every operation, so the byte always starts out clean.
* One convention everywhere: `@fh.pabstat` holds that 0…7 code. The `srl tmp0,8`
  in `fh.file.read.edb`, `fh.file.read.mem`, `cfg.file`, `cfg.load` and
  `cfg.save` is gone - it turned the code into 0 - and the three `file.open`
  calls now store the code of a failed open.
* `@fh.ioresult` still answers "did the DSR signal an error at all"; only the
  *which* was broken.

So `I/O error code:` now shows a code from `io.err.*`. Note that it is the code
of the operation that failed: after a failure Stevie closes the file, and
closing writes a fresh opcode and mode into the PAB, so the byte in VDP memory
no longer holds the original status by the time the message is on screen.

## Also changed on the way through

* **SAMS windows after a write.** The read path restores them after closing the
  file; the write path never called `mem.sams.setup.stevie`, and neither did the
  FCTN-4 break path of the reader. Both now do, right after the close and before
  the callback - which also means the save dialog runs with the standard layout,
  like the load dialog. The break path of the writer did not close the file at
  all; it does now.
* **The cached DSR entry.** `_file.record.fop` takes `dsrlnk.reuse` whenever
  `@dsrlnk.savcru` is non-zero, and only open/close/delete/load cleared it. An
  error now clears it in `dsrlnk.error.io_error`, so the operation after a
  failure scans the cards again instead of going straight back to an entry that
  just reported trouble. "The second attempt fails immediately, the third works"
  is the shape of that kind of state.
* **A card ROM left switched on.** `dsrlnk.reuse.init` reported "no DSR found"
  with the card ROM still open when its >4000 signature check failed, which
  hides the ROM of any other device from the next scan. It now takes the
  `nodsr_found_off` entry that switches it off again.
* **Headroom before a page switch.** `fh.file.read.edb.check_setpage` reserved a
  fixed 82 bytes for the record it was about to read; the number is now
  `fh.line.size` (record length + length word), so it moves with the record
  length. The reader also clamps a record to `fh.rec.length` before copying it
  into the editor buffer, which is what makes that reservation provable.

## Still worth a look on real hardware

Not reproduced, found while reading the same path:

* **VDP addresses.** `fh.vpab` (>2580) is shared with the sprite attribute table
  (`sprsat`) — harmless while sprites stay off (`main.asm` turns them off) —
  and the DSR allocates its own buffers downwards from the disk buffer header
  Stevie installs at >37d8 (`spectra2/src/modules/fio_memprep.asm`, three files
  for a TI FDC). Three files reach ≈>33d7, above the font at >2900 but inside
  the pattern area. A DSR that needs more per open file than the TI FDC does —
  an IDE card is the obvious candidate — moves that boundary down; worth
  measuring against a real HDX/IDEcc rather than guessing.
* **Dead code.** `@fh.offsetopcode` ("data buffer in CPU RAM", PAB opcode +>40)
  is only ever cleared; nothing has set it since FastMode was removed
  (a6bb7535). Both branches in `fh.file.read.edb.asm` are dead, so every device
  goes through the VDP record buffer. Either restore the device detection or
  drop the branches.
* **The reported failure itself.** With the code on screen now telling the truth
  (and `@fh.ioresult` still available at `fh.struct + 58`), a repeat of the
  original test on hardware is worth doing: an intermittent *device error* (6)
  points somewhere else than *out of space* (4) or *file error* (7).

## Reproducing

```sh
tests/run.sh fileio                                  # all cases, default mode
STEVIE_TEST_BIG_LINES=3300 tests/run.sh fileio       # the reported file size
node --test tests/cases/fileio.test.cjs              # no assemble step
```

One caveat when building disk images for these tests: js99er loses
end-of-file on DIS/VAR files whose records exactly fill a sector (record
lengths 31 and 63, where length + count byte divides 256). The emulated DSR
then keeps handing back records and Stevie reads until "Index full." — there is
no other signal to stop on. What raises "Index full." and why it can appear
while SAMS pages are still free: [buffer-memory.md](buffer-memory.md). `tests/cases/fileio.test.cjs` therefore uses a
record width that never fills a sector.

---

# 2026-12-12 session — the save cursor jump (fixed) and the size-dependent save break (Myarc reproduced, IDE still open)

Two reports came in together: *saving to the IDE device breaks with a file
I/O error when the editor buffer has a certain size*, and *after a save the
cursor moves to the top of screen or top of file instead of keeping its
position*. The second one is fixed and regression-tested; the first one has a
headless repro on a different non-TI-FDC DSR, which narrows it down a lot.

## The cursor jump — fixed

**Symptom.** Open a file, move the cursor into the middle of the file (the
view scrolls with it), save: the view keeps its top line, but the cursor lands
on the top row of the screen, column 0 — the user sees "line 14" instead of
"line 41" after a save at line 41.

**Root cause.** The save (and print, and block-to-clipboard) exits jumped to
`edkey.fb.goto.toprow` with the pre-save `@fb.topline` and a row offset of 0:
that rebuilds the view at the right top line, but `goto.toprow` sets
`fb.row = 0` and clears `fb.column` — it *places* the cursor, it does not
*keep* it. Nothing in the file path had moved the cursor; the exit threw the
position away. (The save unpacks every record into row 0 of the frame buffer,
so the mirror does need a rebuild — that part of the old exit was right.)

**Fix.** New `fb.keep.cursor` (bank 4, vector slot 42, lean stub in bank 1):
rebuild the frame buffer at `@parm1` (the pre-save top line) and restore the
derived state — `fb.calc.pointer`, `edb.line.getlength2` — and the VDP cursor
(`@wyx = fb.row<<8 | fb.column`) — leaving `fb.row`/`fb.column` untouched.
The three exits that leave the editor buffer alone (save, print,
block-to-clipboard) now `bl @fb.keep.cursor` and end with
`b @edkey.keyscan.hook.debounce`.

**The trap that cost two debug cycles.** The exits used to *tail*-branch into
`goto.toprow`, which ends in `hookok` (== `tmgr1`, the TMGR keyboard-hook
exit). Replacing that with a tail branch into a cross-bank stub makes the
trampoline return via `r11` into the key processor instead of the hook exit —
the machine keeps running, but the hook state is inconsistent: keystrokes get
swallowed afterwards and editor state corrupts in ways that look unrelated.
A balanced no-op call reproduced it exactly. Key actions must call stubs with
`bl` and end with `hookok` themselves; documented in
`function-bank-overview.md` ("Returning from a key action").

**Tests.** `tests/cases/fileio.test.cjs`: *a save keeps the cursor and the
view where they were* (walks until the view scrolls — the modes run 24 to 60
rows — saves, asserts cursor, `fb.topline` and every editor row, then that
typing still lands on the cursor's line) and *full-width and empty lines
round-trip intact*. The print and clip exits carry the same fix; there is no
printer in the harness, so only save is covered by a case.

## Saving large files on a non-TI-FDC DSR — reproduced on Myarc, IDE still open

The IDE report itself cannot be reproduced headless: js99er offers
`NONE`/`TIFDC`/`MYARC`/`GENERIC`, no IDE card. So the sweep ran every size
against every emulated device (`tests/probe-ide-save.cjs`):

| device | 700–3300 lines (41-byte records) |
| --- | --- |
| TIFDC | ok at every size, byte-identical (±138 KB) |
| GENERIC | ok at every size |
| MYARC | **corrupt past ~30720 bytes** |

The Myarc failure is precise and reproducible:

- the first records are always correct; corruption starts at ~30720 bytes of
  file data = **120 sectors of 256 bytes**, whether the records are 11, 21 or
  42 bytes wide (3000×10, 1500×20 and 733×41 all break at the same byte
  offset);
- the file then holds garbage records (sector-link-looking bytes, empty
  records) — a 1024-line save comes back as 10201 records, and Stevie reads
  those 10201 back itself, so the file on disk really is broken, not the
  harness's parser;
- the threshold does not move when DSK2 already holds data — it is not free
  space;
- **no I/O error is reported** — the DSR never signals anything, the file is
  just wrong. (The user's IDE card *does* report an error, so their DSR is
  better-behaved than the emulated Myarc one — same failure class, though:
  a non-TI-FDC DSR that breaks on large saves.)

Stevie's write loop is not implicated: it writes the same records the same
way on every device, TIFDC and GENERIC take 138 KB without a hiccup, and the
Myarc break is at a fixed *byte* offset in the file, which is where a DSR-side
sector-allocation limit lives. js99er's Myarc path is the real Myarc DSR ROM
dump running on the emulated WD177x, so the limit is either in that ROM or in
the WD177x/DiskImage integration — both outside Stevie, and neither can be
patched from here (js99er is read-only for this project).

**What the IDE hunt needs next.** The status code is honest now (the
`I/O error code:` line shows the DSR's `io.err.*` value — commit 2bd8d10d):

1. A repeat on the user's hardware, recording the code: 4 = out of space,
   6 = device error, 7 = file error point at different places in the DSR.
2. The file size at which it starts failing, in bytes — compared against the
   30720-byte Myarc threshold above. A DSR with a ~30 KB DIS/VAR allocation
   limit would make the IDE failure the same bug family, and no Stevie change
   could fix it; the file would have to stay under the limit or the DSR get
   replaced.
3. Whether the failing file is *created* or *overwritten* by the save — an
   IDE DSR that cannot extend or truncate an existing DIS/VAR file fails
   exactly where a fresh one succeeds.

Until one of those lands, the honest state is: **the save path is proven
clean on the TI FDC at every size tested, the position bug is fixed, and the
size-dependent failure is a DSR-side problem with one emulated device
reproducing it.**
