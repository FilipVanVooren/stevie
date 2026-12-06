# WIP — Settings file (work-in-progress state, safe to delete when done)

Feature: menu option in the **Options** dialog that writes a settings file, and loading
that file at startup from DSK1. Branch `options-file`; the modules were committed as
`d38fbe93`, everything below is uncommitted work on top of that commit.

## Debug session (lockup on startup) — root cause

`tests/run.sh --no-build boot` reproduces: blank screen, js99er logs `Setting odd PC`, CPU ends up in the
console GPL loop. Traced with a scratch tracer (records every fetched instruction, disassembles it at
fetch time, resolves the global image offset to `bank N label+delta` via the xas99 symbol tables, halts
the CPU on the first violation). Findings, in order of execution:

1. **The DSR status tests in the three cfg modules are inverted.** Spectra2's convention (all `fh.*`
   modules, `fio_level3.asm`): after `file.open` / `file.record.read` / `file.record.write`,
   `coc @wbit2,tmp2` + **`jne` = no error**, fall through/`jeq` = error. The cfg code treated
   `jne` as "error". With no DSK1 present the open *fails*, cfg called it a success, then the read
   returns EOF/error and cfg calls it "a record was read".
2. **Consequence: a 64 KB runaway copy.** The failed read leaves `@fh.reclen = 0`; `xpyv2m` with a
   count of 0 does `DEC R6 / JNE` → 65536 iterations (verified: 196 608 instructions). Its destination
   runs through the whole address space, and every write in >6000->7fff is a **cartridge bank switch**
   (js99er `Cartridge.writeROM`: `bank = (addr>>1) & 15`). It ends with bank F mapped, then `B *R11`
   returns to `cfg.line.read.copy+24` (>6da8, a *bank 5* address) → executes empty ROM → illegal
   opcodes → CPU wanders into console ROM/GROM → blank screen.
3. Minor: the uppercase loop in `cfg.line.read` compares `ci tmp0,>6100`/`>7a00` with a stale LSB in
   tmp0 (MOVB only sets the MSB), so **'z' is never uppercased** (`>7aXX > >7a00`).

Fixed: inverted tests in `cfg.file.open`, `cfg.line.read`, `cfg.save.record`; `clr tmp0` before the
`movb` in the uppercase loop; empty record (reclen 0) no longer reaches `xpyv2m`.

## Debug session (options ignored, save hung) — root cause

The lockup was gone but nothing was applied: a file could set the three *string* options and
nothing else, and menu Options → Save settings froze the editor. Traced instruction by
instruction (`/tmp/trace.cjs --disk --startat 5,6e10 --full`, `--watch >a210`), four bugs:

1. **`cfg.apply.store` stored into the pointer, not through it** —
   `mov tmp2,@cfg.var.ptr` wrote the value into the settings struct field at >a960. Every flag,
   number and lineterm therefore vanished (strings worked because `cfg.apply.string` did load
   the pointer first). Now `mov @cfg.var.ptr,tmp0 / mov tmp2,*tmp0`. This was *the* reason
   options had no effect.
2. **`cfg.line.parse.key` truncated the work line to the key** (`bl @cfg.line.setlen`), so the
   value length — computed as `cfg.line + @cfg.linelen − separator` — was always 0. Nothing
   after the separator could ever match. The key is now measured without shortening the line.
3. **`cfg.line.puts` and `cfg.line.putnum` returned with `b *r11` after calling out with `BL`**
   (`cfg.line.put`, `mknum`), which left R11 pointing at their own return instruction: the save
   path looped on `B *R11` forever (82 670 fetched instructions of one opcode). Both now use
   `.pushregs 0` / `.popregs 0`. Any routine that returns with `b *r11` must not call anything
   with `bl` — the same trap as the `.pushregs` mismatch noted below.
4. **`cfg.save.line` wrote pointer values instead of option values**: the flag test compared the
   address (`ci tmp0,0` after `mov @cfg.var.ptr,tmp0`) so every flag saved as ON, and MKNUM got
   the address of the variable, saving `FONT = 41032` (>a048) instead of `FONT = 1`. Fixed for
   flag, number and lineterm (`mov *tmp0,…`); `@cfg.number` is no longer used.

Also fixed while here:

* `COLORSCHEME` accepted 12, one past the color scheme table (indices 0-11, ^z cycles 1..11) —
  now `tv.colorscheme.entries-1`, and the remark says the number is what ^z shows.
* Leading blanks before a key are skipped (`   linelen = on` works); a line like `= on` still
  has no key and is ignored.
* Checked and **not** a bug: `MOVB *Rn+` steps by **one** (byte auto-increment), as the copy
  loops in `cfg.line.put`, `cfg.apply.string.copy` and spectra2's `copy_cpu_cpu.asm` assume.
* Also not a bug: `tv.ruler.visible` reads back as >0001 instead of >ffff after boot —
  `fb.calc.scrrows.handle.ruler` does `abs @tv.ruler.visible`, which writes the absolute value
  back. Non-zero is "on" everywhere, so tests must not compare flags with >ffff.

## Status right now

* `build/build.sh 2480 3080 4880 6080` **assembles clean**, `gen_vectors.py check` passes,
  `vector_report.py` shows no dead/dangling slots.
* `tests/run.sh` (all four modes): **27/27 pass** — including the seven cases in
  `tests/cases/settings.test.cjs`, which boot with and without DSK1.STEVCFG, check every kind
  of option where Stevie keeps it, verify a locked boot refuses typing and unlocks again, save
  through menu Options → S, read the records back and boot again from what was written.
* Bank headroom after the change: **bank 5 = 2418 B free** (70 % full), **bank 1 = 130 B**
  (TIGHT, as it was before this feature); banks 0 and 7 are TIGHT too and untouched.
* Feature is functionally complete; what is left is the version bump and the docs (below).

## Decisions made

* **File = `DSK1.STEVCFG`**, DIS/VAR 80. No "." in the filename (TI OS reserves it as
  directory separator) and ≤ 8 characters, hence STEVIECFG → `STEVCFG`.
* Format: one option per line `KEY = VALUE   # remark`; a `#` anywhere starts a remark;
  blank lines ignored; unknown keys / out-of-range values ignored silently.
  Reader uppercases each line, so table keys are uppercase and matching is exact.
* **Options covered** (key → variable → kind):
  autoinsert→@edb.autoinsert, linelen→@tv.show.linelen, clock→@tv.clock.state,
  ruler→@tv.ruler.visible, autounpack→@tib.autounpk, locked→@edb.locked (flag);
  font→@tv.fontidx (num 1-2), colorscheme→@tv.colorscheme (num 1-11, the number ^z shows);
  lineterm→@tv.lineterm (kind lineterm: "OFF" or ASCII code → >ff00|code);
  device→@tv.devpath, clipboard→@tv.clip.fname, printer→@tv.printer.fname (string).
* **Home = bank 5**. File I/O uses the RAM-resident primitives (`file.open`,
  `file.record.read/write`, `file.close`, `xpy*`) in a private loop, because Stevie's
  callbacks (`fm.callbacks.*`) only work when caller and callback live in the *same* bank.
  Exception found: **`file.vmem` is NOT RAM-resident** for Stevie
  (`skip_fio_memprep equ 1` in `equ.rom.build.asm`; it lives in bank 2 = vec.13), so a
  stub is required — that is the only reason bank 5 needs one to bank 2 for this code.
* Startup order in `main.asm`: `tv.init` → `tv.reset` → **`cfg.load`** → … Verified that
  `tv.init` (in `tv.asm`) sets colorscheme=1, lineterm=>000d, autoinsert/linelen/
  skip.browser = off and never touches `tv.ruler.visible` (RAM cleared ⇒ off).
* **`cfg.load` must run after `tv.reset`**, because `tv.reset` ends with `clr @edb.locked`:
  loading the options first made `LOCKED = ON` impossible (the reset undid it on every boot).
  Nothing else in `tv.reset` (`cmdb/edb/find/idx/fb/errpane.init`) reads an option; the only
  reader is `fb.init` → `fb.calc.scrrows`, which uses `@tv.ruler.visible` to size the pane and
  is re-run by every consumer (`pane.vdpdump` et al.), so the ruler still boots on (asserted in
  `settings.test.cjs`).
* `LOCKED` sets `@edb.locked` only — it does **not** call `edb.lock`, whose "Editor locked"
  message belongs to a key press. Feedback at boot comes from the locked icon in the status
  line (`pane.botline`) and the message Stevie shows when a key is pressed while locked;
  menu **Unlock** (`^u`) restores editing, and loading/creating a file clears the lock (that is
  pre-existing `tv.reset` behaviour).
* `cfg.load` re-dumps the font at the end (only when the file was opened) via `tv.set.font`.
* New variable `tv.fontidx` (base 1) in core1 free space; set by `tv.set.font`.

## Done (this session, on top of `d38fbe93`)

| File | Change |
| --- | --- |
| `src/stevie_b5.asm` | copies added: `cfg.line/cfg.file/cfg.save/cfg.load/cfg.apply/edk.cmdb.cfg.save` after "Miscelaneous functions", and `copy "data.cfg.asm"` under "Program data" (replaces "Not applicable"). |
| `build/vector-registry.txt` | `@vectors bank5` now 19/48: `slot 18 cfg.load`, `slot 19 edk.act.cmdb.cfg.save`. `@stubs bank1`: `stub cfg.load bank5 vec.18 lean form=jmp` + same for vec.19 — **lean, not inline**: bank 1 already has `helper bank5` and 14 lean stubs to bank 5, so 10 B/stub instead of 18 B (bank 1 is tight). `@stubs bank5`: `stub cmdb.dialog.close bank1 vec.6 lean form=jmp`, `stub file.vmem bank2 vec.13 lean form=jmp` (both join an existing helper group) and `stub tv.set.font bank6 vec.7 inline variant=plain` (one-off; a new helper would cost 18 B). |
| generated files | `rom.vectors.bank5.asm`, `rom.stubs.bank1.asm`, `rom.stubs.bank5.asm` via `gen_vectors.py generate` — never hand-edited. |
| `src/modules/data.cfg.asm` | settings table rewritten (see xas99 gotcha below); comment added in the table header explaining why entries are not column-aligned. |
| `src/modules/cfg.load.asm` | fixed silently-broken `mov @fh.reclen,@cfg.linelen` (via tmp2). |
| `src/modules/cfg.save.asm` | fixed 3 silently-broken memory→memory MOVs (`@cfg.var.ptr`→`@parm1`, `@cfg.var.ptr`→`@cfg.number`, `@cfg.linelen`→`@fh.reclen`) and the invalid `andi @cfg.number,>00ff`. |
| `src/modules/cfg.apply.asm` | restructured + stack bug fixed (see below). New section order: `cfg.line.parse` → `cfg.apply.flag/.number/.string/.lineterm/.store` → `cfg.value.match` → `cfg.parse.number`. Added `cfg.line.parse.exit.early` (`.popregs 4`) **immediately above** `cfg.line.parse` and retargeted the three early checks (empty line, no `=`, empty key) to it. |
| `src/modules/data.keymap.actions.asm` | "Dialog: Options": `byte key.uc.s, id.dialog.opt` / `data edk.act.cmdb.cfg.save` after the `key.uc.l` entry. |
| `src/modules/data.dialogs.asm` | `txt.info.config` = `'Auto-Insert   Clipboard   Clock   Font   Line-Length   Save settings'` (68 chars) with `pos.info.config byte 0,14,28,34,41,55,>ff`; `txt.info.conflock` = `'Clipboard   Clock   Font   Line-Length   Save settings'` (54) with `pos.info.conflock byte 0,14,20,27,41,>ff`. |

### Done (second session: making it actually work)

| File | Change |
| --- | --- |
| `src/modules/cfg.apply.asm` | `cfg.apply.store` stores through `@cfg.var.ptr`; `cfg.line.parse.key` measures the key without truncating the work line and skips leading blanks (`cfg.line.parse.key.skip`). |
| `src/modules/cfg.line.asm` | `cfg.line.puts` and `cfg.line.putnum` save R11 (`.pushregs 0` / `.popregs 0`); `cfg.line.putnum` documents `@parm1` as the number, not a pointer. |
| `src/modules/cfg.save.asm` | flag/number/lineterm read the *value* of the option variable instead of its address. |
| `src/modules/data.cfg.asm` | colorscheme maximum is `tv.colorscheme.entries-1`; remarks document the ranges. |
| `tests/harness/memory.cjs` | `poke8` was dead code calling a non-existent `setByte`; now a read-modify-write of the enclosing word (js99er only exposes `writeWord`). |
| `tests/harness/stevie.cjs` | `OPTIONS` table + `machine.option(name)` for the twelve settings-file options (flags as boolean, TI strings decoded). |
| `tests/harness/symbols.cjs` | new: looks labels up in `build/list/*.lst`, so the addresses in `OPTIONS` are checked against the image under test. |
| `src/modules/main.asm` | `bl @cfg.load` moved after `bl @tv.reset` (see the startup-order note above) with a comment saying why. |
| `src/modules/data.cfg.asm` | new option `LOCKED` → `@edb.locked` (flag) + remark; 13 options now. |
| `tests/cases/settings.test.cjs` | new: 7 cases (address guard, no file, empty disk, every kind of option, junk/tolerance, locked boot incl. unlock, save + reload round trip). |

`build/bin/*`, `build/list/*`, `build/.buildinfo/*` are dirty from the verification runs.

### Done (third session: drop SKIPBROWSER)

| File | Change |
| --- | --- |
| `src/modules/data.cfg.asm` | removed the `SKIPBROWSER` table entry and its key/remark strings — 12 options left. `tv.skip.browser` stays in `equ.asm` as what it always was: parameter 3 of `fm.directory`. |
| `docs/devs/function-bank-overview.md` | the `data.cfg.asm` residency note now carries the rule the option broke (a settings entry's variable must belong to no one else) with the `tv.skip.browser` / `fm.directory` example, so the knowledge outlives this file. |
| `tests/harness/stevie.cjs` | dropped `skipBrowser` from `OPTIONS` (12 entries). |
| `tests/cases/settings.test.cjs` | dropped `skipbrowser` from the file under test, its assertions and `DEFAULTS`; the save case now asserts one line per option (all twelve) and round-trips every entry of `OPTIONS` instead of eight hand-picked names — a table row that is added or dropped fails there. |
| `tests/README.md` | "thirteen options" → twelve. |

### Done (fourth session: `LOCKED` became `AUTOLOCK`)

`LOCKED = ON` made the editor read-only at boot, which is not a useful preference: there was no
file in the buffer yet, and Stevie already locked every file it loaded. The option now says what
happens **when a file is loaded**, so the hardcoded `seto @edb.locked` in `fm.loadfile` became
conditional and the option got its own variable instead of writing the lock state itself.
Unlike the old unconditional lock, AUTOLOCK is **off by default** — protecting a freshly loaded
file is now something a settings file asks for.

| File | Change |
| --- | --- |
| `src/modules/equ.asm` | new flag `edb.autolock` (`edb.struct + 220`, >a5dc), `edb.free` moved to +222. It cannot be `edb.locked`: that is the *state*, cleared by `tv.reset` — which `fm.loadfile` calls in the middle of loading. |
| `src/modules/tv.asm` | `tv.init` sets the default (`clr @edb.autolock`: a loaded file stays editable unless the file says otherwise). Only there — `tv.reset` runs inside `fm.loadfile` and would undo a setting read from file, the same trap as the old `LOCKED`/`tv.reset` ordering. |
| `src/modules/fm.loadfile.asm` | `seto @edb.locked` replaced by a test of `@edb.autolock`: on → lock, off → clear. Bank 2 (+20 B). |
| `src/modules/data.cfg.asm` | table entry and key/remark renamed: `AUTOLOCK` → `@edb.autolock`, remark "LOCK THE EDITOR AFTER A FILE IS LOADED". Still twelve options; an old file's `LOCKED` line is now unknown and skipped, so such a file boots with the new default (no locking). |
| `src/modules/main.asm`, `cfg.load.asm` | boot-order comments rewritten: `cfg.load` stays after `tv.init`/`tv.reset` because those install the defaults. |
| `tests/harness/stevie.cjs` | `OPTIONS.locked` → `OPTIONS.autoLock` (>a5dc); `openFile()` note now points at AUTOLOCK. |
| `tests/cases/settings.test.cjs` | `DEFAULTS.autoLock = false`; three cases replace the locked-boot one: ON locks a loaded file (and menu Unlock restores editing), OFF leaves it editable, and no `AUTOLOCK` line — the default — leaves it editable too. The "every kind of option" case sets `autolock = off`, the save case expects an `AUTOLOCK` line (`= ON`, so the round trip has a non-default value to keep). Reading the lock itself uses `symbolAddress('edb.locked')`, since it is state and not a setting. |
| docs | `README.md` (Options paragraph), `function-bank-overview.md` (*`data.cfg.asm`* caveat), `memory-map.md` (`edb.struct` row), `tests/README.md`. |

Verified: `build/build.sh 2480 3080 4880 6080` clean, `gen_vectors.py check`, `vector_report.py`,
and `tests/run.sh --no-build 2480 3080 4880 6080` → **42/42 in all four modes**.
Not done on purpose: no AUTOLOCK entry in the Options dialog (it has no key binding and bank 1 is
the tightest bank); a settings file can still not lock an *empty* buffer, which was the point.

### Done (fifth session: readable settings file)

The saved file was hard to read: remarks followed the value after three blanks (so they never
lined up), the options started right below the header remarks, and a device or filename — up to 60
characters — pushed its remark past column 80 where `cfg.line.put` dropped it.

| File | Change |
| --- | --- |
| `src/modules/equ.asm` | new `cfg.rem.width = 25`: characters of "KEY = VALUE" written before a remark starts with "# ". |
| `src/modules/data.cfg.asm` | `cfg.text.hash` is now `"# "` (the blanks come from the padding), `cfg.text.pad` grew to 32 blanks — it must hold at least `cfg.rem.width` of them. |
| `src/modules/cfg.line.asm` | new `cfg.line.pad`: appends blanks until the work line reaches `cfg.rem.width`; a longer value simply pushes the remark right. `.pushregs 0`/`.popregs 0` because it calls `cfg.line.put` with `bl`. |
| `src/modules/cfg.save.asm` | header-remark loop renamed `cfg.save.remark` → `cfg.save.header` (the name is used by the new routine); a blank record between the header remarks and the first option; `cfg.save.line` pads and appends the inline remark, but leaves string values alone; new `cfg.save.remark` writes the remark of a `cfg.kind.string` entry on its own record at the remark column, followed by a blank record — that placement is superseded by the sixth session below. Bank 5: 186 B used, 936 B free. |
| `tests/cases/settings.test.cjs` | the save case now checks the layout too: blank line above the first option (with a remark above that), `#` at index 25 of every inline-remark line, and for DEVICE/CLIPBOARD/PRINTER/HISTFILE no `#` on the value line + remark line at column 25 + blank line after (the last two changed in the sixth session). It also asserts the two lists together cover every option line, so a new table entry has to be classified as short or long here. |
| docs | `README.md` (Options), `function-bank-overview.md` (`cfg.save*`), `function-table.md` (rows for `cfg.line.pad` and `cfg.save.remark`, call lists of `cfg.save`/`cfg.save.line`). |

Reading needed no change: `cfg.line.parse` drops everything from the first `#`, then trims the
trailing blanks, so a padded value, a remark-only line and a blank record were already ignored.
The round trip in the save case boots from what was written and compares every option.

Note: while this ran, another session working on the same checkout changed `cfg.txt.rem1` to
`"# STEVIE SETTINGS FILE (STEVCFG)"` and shortened the header comment above `cfg.fname` — kept as
it is, not part of this change. Its scratch files `tests/probe-matrix.cjs` and
`tests/repro-bigfile.cjs` are untracked and are not picked up by `tests/run.sh` (which only runs
`cases/*.test.cjs`.

### Done (sixth session: the remark of a long value goes above its key)

A remark below a 60-character value read as a continuation of it. It now sits **on the line above
the key, starting in column 1**, so the option line stays clean and the remark is unmistakably a
heading of its own:

```
LINETERM     = 10        # ASCII CODE OF LINE TERMINATOR, OR OFF
# DEFAULT DEVICE IN FILE DIALOGS
DEVICE       = DSK2.
# DEVICE AND FILENAME PREFIX OF CLIPBOARD
CLIPBOARD    = DSK1.CLIP
```

No blank line is inserted any more: the remark belongs to the option under it, and blank lines are
skipped by the reader either way.

| File | Change |
| --- | --- |
| `src/modules/cfg.save.asm` | the settings entry is split in `cfg.save.next` (moved out of `cfg.save.line`) so `cfg.save.remark` sees the kind and remark of the option it writes **above**; `cfg.save.remark` dropped `cfg.line.pad` (column 1) and the trailing blank record. Bank 5: 956 B free. |
| `src/modules/data.cfg.asm` | comments only: what the `remark` column of the table holds in each case, and where `cfg.text.hash` is written. |
| `tests/cases/settings.test.cjs` | the save case expects `saved[at - 1]` to start with `#` in column 0 for DEVICE/CLIPBOARD/PRINTER/HISTFILE instead of a remark at column 25 below plus a blank line. |
| docs | `README.md` (Options), `function-bank-overview.md` (`cfg.save*`), `function-table.md` (inputs of `cfg.save.line`, outputs of `cfg.save`, call list of `cfg.save.remark`). |

**Bug found on the way**: `cfg.save.remark` ran before the entry was split, so it tested the
`@cfg.kind`/`@cfg.rem.ptr` of the *previous* entry. The remark therefore appeared under the option
it belonged to — which hid the real defect: **the last entry of the table (`HISTFILE`) never got
its remark at all**, because there was no next iteration to write it. Splitting first fixes both;
the save case now fails loudly if an entry loses its remark (`saved[at - 1]` is undefined).

Verified: `build/build.sh 2480 3080 4880 6080` clean, `gen_vectors.py check`, `vector_report.py`,
`bank_report.py` (banks 0/1/7 TIGHT as before) and `tests/run.sh --no-build 2480 3080 4880 6080`
→ **42/42 in all four modes**.

### Done (seventh session: a blank line above the remark of a long value)

The remark above a long option was glued to whatever preceded it (usually the previous option's
line), so it did not read as a heading of its own. `cfg.save.remark` now writes a **blank record
first**, then the remark; the file shows a blank line before every such remark, and two long
options no longer sit flush against each other:

```
LINETERM     = 10        # ASCII CODE OF LINE TERMINATOR, OR OFF

# DEFAULT DEVICE IN FILE DIALOGS
DEVICE       = DSK2.

# DEVICE AND FILENAME PREFIX OF CLIPBOARD
CLIPBOARD    = DSK1.CLIP
```

The reader was already blank-line-tolerant, so nothing changed on the read side; the round trip
in the save case still boots from what was written.

| File | Change |
| --- | --- |
| `src/modules/cfg.save.asm` | `cfg.save.remark` writes a blank record before the remark record (with the usual `@outparm1` check between the two writes); header remarks of `cfg.save` and the table-header comment in `data.cfg.asm` updated. Bank 5: 944 B free. |
| `tests/cases/settings.test.cjs` | the save case now also asserts `saved[at - 2]` is blank for DEVICE/CLIPBOARD/PRINTER/HISTFILE. |
| docs | `README.md` (Options), `function-bank-overview.md` (`cfg.save*`). |

Verified: `build/build.sh 2480 3080 4880 6080` clean, `tests/run.sh --no-build 2480 3080 4880
6080` → **51/51 in all four modes**, `bank_report.py` (banks 0/1/7 TIGHT as before),
`vector_report.py` clean.

## Remaining work

0. ~~**TODO — drop the `SKIPBROWSER` option: it cannot do anything.**~~ done. The reason it
   could never work, kept in full in
   `docs/devs/function-bank-overview.md` → *`data.cfg.asm`*: `tv.skip.browser` (>a242) is
   parameter 3 of `fm.directory` parked in a global — `fm.directory.asm:62` writes it from
   `@parm3` on entry and `fm.directory.asm:323` is its only reader, so the first catalog
   operation overwrote whatever `cfg.load` stored. Only `fm.delfile.asm:59` (`seto @parm3`)
   sets it, to refresh a catalog after a delete without moving focus.
   *Rejected alternative*: make it real by having `fm.directory` keep `@tv.skip.browser` as a
   user default and treat `@parm3 = >ffff` as a forced skip only (bank 2 change, plus a case
   that presses SPACE in a file dialog and asserts the browser stays closed). Rejected because
   it changes an interaction every file dialog uses, for a preference nobody asked for.
   *Lesson to keep*: a settings entry must point at a variable nothing else owns — check who
   writes the target before adding it (same trap as `LOCKED` vs `tv.reset`, now documented in
   `function-bank-overview.md`). A white-box assertion right after boot is not proof: assert the
   behaviour, or run the flow that could overwrite it first.
1. **Trace tool** (scratch, `/tmp/trace.cjs`): `--startat 5,6ce6 --full --cartlog --watch >8320`;
   guards: odd PC, PC < >2000 after the cartridge was entered, fetch of a zero word in cart space
   (= executed empty ROM). Worth promoting into `tests/harness/` if more ROM bugs show up.
2. ~~Run it~~ ~~Tests~~ ~~tests/README.md~~ done: `tests/cases/settings.test.cjs` covers read,
   tolerance and the save round trip; `tests/harness/disk.cjs` builds and reads DIS/VAR 80
   images; `tests/README.md` documents `disk.cjs`, `symbols.cjs` and `machine.option`.
3. ~~Version bump 2.2.3 → 2.2.4~~ done in all five places: `data.dialogs.asm` (four menu
   headers + About), `rom.header.asm` (four cartridge-menu strings, which
   `navigation.test.cjs` asserts), `README.md`. The list of places now lives in
   `docs/devs/building.md` → *Version string* (pointed at from `code-map.md` rule 5), so the
   next bump does not need this file.
4. ~~Docs~~ done: `README.md` gained an **Options** paragraph; `function-table.md` has rows for
   `cfg.*` and `edk.act.cmdb.cfg.save`; `function-bank-overview.md` lists the bank-5 modules,
   slots 18/19 and the `data.cfg.asm` residency rule; `memory-map.md` shows >a900-a9ff as
   `cfg.struct`, >a048 as `tv.fontidx` and FREE now >aa00-adff. Help pages needed no change
   (they only list key bindings).
5. **Optional**: promote the trace tool (`/tmp/trace.cjs`, scratch and outside the repo) into
   `tests/harness/` if more ROM bugs show up: `--startat 5,6e10 --full --cartlog
   --watch >a210`; guards on odd PC, PC < >2000 after the cartridge was entered, and fetching
   a zero word in cart space (= executed empty ROM).
6. ~~**Definition of done** (run once more before deleting this file)~~ **ran clean on
   2026-12-04 after the SKIPBROWSER removal**: `gen_vectors.py check` (src matches registry),
   `build/build.sh 2480 3080 4880 6080` (no errors), `bank_report.py` (banks 0/1/7 TIGHT as
   before, bank 5 = 2418 B free), `vector_report.py` (no dead slots, no broken references,
   no duplicate targets), and `tests/run.sh --no-build 2480 3080 4880 6080` → **27/27 in all
   four modes**. A saved `DSK1.STEVCFG` was dumped and holds the twelve remaining options.
   Nothing but the optional items above is left, so this file can go.

## Assembly gotchas hit while writing this (keep in mind)

* **xas99 rejects a comma followed by two or more blanks** in an operand list
  (`data a,  b` → "Syntax Error"; one blank or none is fine). Column-aligned operand
  lists are therefore impossible — this is why `data.cfg.asm` is not aligned.
* **MOV memory→memory assembles silently into garbage** (no error!). e.g.
  `mov @>8300,@>8400` produces `c820 8300 8400`. Always go through a register:
  `mov @src,tmp0 / mov tmp0,@dst`. Four such sites existed in the cfg modules.
* Immediate destinations must be workspace-relative or register-indirect:
  `li @mem,imm`, `ai @mem,imm`, `andi @mem,imm` are all invalid — use a register.
  CLR/SETO/INV/NEG/SWPB/MOV/CMP/CB on `@abs` are fine.
* **Relative branches (all of B/JMP/JEQ/BL) reach only ±256 bytes** — xas99 reports
  "Out of range: LABEL +/- 0x8a". Two fixes used in `cfg.apply.asm`: put an extra exit
  stub (`.popregs`) directly **above** the routine for its early checks, and order the
  file so a dispatch falls through to its targets instead of jumping over other routines.
* `.pushregs N` / `.popregs N` must be paired on the *returning* path: a routine entered
  by `jmp` from a caller that pushed must return with `.popregs`, not `b *r11`. The
  `cfg.apply.*` tails returned with `b *r11` after `cfg.line.parse`'s `.pushregs 4`,
  leaking 12 bytes of stack per parsed line (crash after ~a dozen lines). Now fixed.
* Same family: **a routine that returns with `b *r11` may not call anything with `bl`** — the
  call overwrites R11 with its own return address, so the routine returns to itself and the CPU
  spins on one instruction (no crash, no screen change: this is what "Save settings" did).
  Add `.pushregs 0` / `.popregs 0`, which saves and restores only R11.
* `MOV` sets the condition codes from the *previous* destination value → never branch
  right after a `mov`; add an explicit `ci reg,0` / `c a,b`. (SRL/SLA/AI/DEC do set CC.)
* Word operands must be at **even** addresses (struct fields aligned accordingly).
* `coc @wbit2,tmp2` is the spectra2 file-I/O error test (EQ bit reset = error);
  `tmp0` = copy of VDP PAB byte 1 (`srl tmp0,8` for the 3-bit DSR code), `tmp1` = bytes read.
* `mknum` displays when config bit 0 (>8000) is set → `andi config,>7fff` before plain
  use; it destroys tmp0-tmp4 and needs a *pointer* to the number (`data parm1`).
* `mpy @const.10,tmpN` writes the low word into tmpN+1 (register pairs only).

## Dialog / pane facts learned

* The info line is rendered by `pane.cmdb.draw` through `tv.pad.string` padded to **76
  characters** — a longer string makes `tv.pad.string.panic` **crash the CPU**. Keep
  `txt.info.*` ≤ 76 chars (config is 68, conflock 54).
* `pos.info.*` = one byte per marker, 0-based column of the letter that is the **key**
  (not always the first letter: "Clock" is bound to `O`, so its marker sits on the `o`;
  in `txt.info.basic` the markers are on the digits). Terminated by `>ff`. The renderer
  adds +1 for the length-byte prefix, so the byte value equals the string index.
* Options dialog keys live in `data.keymap.actions.asm` under "Dialog: Options"
  (`a`, `c`, `o`, `f`, `l`, and now `s`); `dialog.opt.asm` picks the locked/unlocked info
  line + marker list (`!` is a real label in that file).

## Test harness notes (now verified by running)

* `bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskImage('STEVCFG', lines)}})` boots
  with a settings file; `disk.records(machine, 'STEVCFG')` after `disk.flushWrites(machine)`
  returns what Stevie wrote (records keep their trailing blanks).
* Opening the save dialog is `machine.press('f9').type('o').type('s')`; "Settings saved" is
  drawn on the top line and cleared by a one-shot task about a second later, so wait for it
  with `machine.waitForText(...)` right after the key press.
* A boot costs ~150 ms of wall clock (the first one, which loads the emulator, ~1 s): a case
  may boot several machines.

* Disks work through `createMachine({disk:'TIFDC', disks:{DSK1: buffer}})`; the TIFDC DSR
  is built into js99er (`TI_FDC_DSR_ROM`), no ROM file needed.
* Build a DIS/VAR 80 image with js99er's own parser:
  `new DiskImage('DSK1', () => {})`, `image.loadTIFile('STEVCFG', tifilesBytes, false)`,
  then `Buffer.from(image.getBinaryImage())`.
  TIFILES header: `[0]=7`, `"TIFILES"` at 1-7, sectors BE at 8-9, flags `>80` at >0A
  (bit7 = variable length), records/sector `3` at >0B, EOF offset `0` at >0C, record
  length `80` at >0D, name (10 chars, space padded) at >10. Body: per sector, records as
  `<len><bytes>`, pad the rest of the sector with `>ff`; a record never crosses a sector.
* **Writes are flushed by a 2 s virtual timer**: `DiskImage.writeSector` →
  `scheduleFilesUpdate()` → `window.setTimeout(…, 2000)`, and the harness replaces
  `setTimeout` with a virtual clock (`tests/harness/dom.cjs`). After Stevie saves, call
  `machine.clock.advance(2100)` before reading
  `machine.console.getDiskDrives()[0].getDiskImage().getFiles()['STEVCFG'].getRecords()`.

## Commands

```sh
IMAGE=easyxdt99:3.6.5-cpython3.14-slim build/build.sh 3080    # ~2 s, docker easyxdt99
python3 build/tools/gen_vectors.py generate && python3 build/tools/gen_vectors.py check
python3 build/tools/bank_report.py && python3 build/tools/vector_report.py
tests/run.sh --no-build            # 26 cases; js99er lives in ../../js99er
tests/run.sh --no-build settings   # only the settings-file cases
```
