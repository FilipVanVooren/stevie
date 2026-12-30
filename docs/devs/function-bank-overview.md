# Stevie subroutines by bank

This overview is intentionally at the assembly-subroutine level, not the file level. A single file may contain many labels, and the same logical routine can be reached from several banks via the ROM stub / far-jump mechanism.

## Generated trampoline layer (do not hand-edit)

The cross-bank call layer is generated from a single registry:

- `build/vector-registry.txt` — source of truth for every vector slot
  (`rom.vectors.bank[1-f].asm`) and every cross-bank stub block
  (`rom.stubs.bank[1-7].asm`), including block order (which fixes ROM addresses).
- `build/stub-raw/*.blk` — verbatim bodies of irregular stub blocks referenced by the registry.

Workflow: edit the registry (or re-run `extract` after moving code), then run
`python3 build/tools/gen_vectors.py generate`. `build/build.sh` runs
`gen_vectors.py check` before assembling and aborts when `src/modules` drifted
from the registry. Exceptions that stay hand-written: `rom.vectors.bank0.asm`
(equ-based boot vectors) and `rom.stubs.bankx.asm` (conditional SAMS stubs).

### The farjump tmp-register contract (read before writing a cross-bank caller)

A cross-bank call runs through `rom.farjump`. The trampoline saves the
caller's tmp0-tmp3, then **overwrites tmp0-tmp2 with its own parameters** (the
bank address, the vector, the bank id) before it branches `bl *target`; the
caller's values come back only on the way out. Four consequences, the first
two learned the hard way by the favorites feature (WIP commit `d5960cb7`,
fixed in `04d74e4d`), the third by the file-preview work, the fourth by the
index reorg:

1. **Cross-bank entry points must take their parameters in the `@parm` block
   (RAM), never in tmp registers.** The WIP's `cfg.fav` (bank 6) called the
   history string helpers (`cfg.hist.copy/store/equal/move` and
   `cfg.line.puts`, bank 5) with parameters in tmp0-tmp2; the helpers received
   the trampoline's own values and stored characters at the address farjump
   had left in tmp0 - memory corruption, and the boot crash every test hit.
2. **A cross-bank routine cannot read the caller's ROM.** After the bank
   switch, a caller-bank ROM address reads as the *target* bank's bytes. The
   WIP's helpers could not read the bank-6 strings they were asked to store:
   the default favorites file name and the remarks on top of the favorites
   file.
3. **A `lean`/`trmp` stub stored in `@trmpvector` must never run inside
   another stub's far-jump window.** Every `_trampoline.bank3` invocation opens
   with `bl @pane.cursor.hide`; while `pane.cursor.hide` lived in bank 1 that
   was a direct branch, but once it moved to bank 6 the trampoline's own call
   became a stub far jump that overwrote `@trmpvector` - so the dialog stub's
   pending vector was replaced by the cursor-hide vector and every keymap
   dialog action landed on the wrong bank 3 slot (F9 opened the Run dialog).
   Stubs called from inside a trampoline window must pass their vector
   directly (`inline variant=plain`), never through `@trmpvector`.
4. **Resident code that delegates to another bank must carry the caller's
   bank in the parm block.** The RAM-resident index stubs
   (`idx.entry.insert` / `idx.entry.delete`, `ram.resident.asm`) far jump to
   the bank 6 reorg drivers (`sams.idx.reorg.asm`, slots 23/24) - bank 0 has
   no room for the chunking logic. The far jump's source bank must be the ROM
   bank of the *stub's caller* (banks 2, 4 and 5), not the resident bank the
   stub assembles in, so each caller parks its own bank write address in
   `@parm3` and the complex path passes it on as the far jump's source bank
   (`tmp2` via `xrom.farjump`). `idx.init` uses the same pattern to reach
   `sams.idx.clear` (slot 25) and return to `tv.reset` in bank 7.

That is why `cfg.fav.asm` keeps bank-local copies of the five string helpers
it needs (`cfg.fav.copy/store/equal/move/puts` - local copies of
`cfg.hist.copy/store/equal/move` and `cfg.line.puts/put`) instead of calling
the bank-5 originals, and calls bank 5 only for the routines that take their
input in the parm block: `cfg.line.read` (slot 23), `cfg.line.clear` (slot
24), `cfg.file.open` (slot 26), `cfg.file.close` (slot 27) and
`cfg.save.record` (slot 28). The slots the WIP had allocated for the string
helpers (`cfg.line.puts`, slot 25; `cfg.hist.copy/equal/move/store`, slots
29-32) returned to TRAP.

### Table geometry: 32 main slots + an optional 20-slot island

Every bank exposes its vector table at a fixed address, so a call site only
needs *(bank, slot)*. The addresses are equated once, in
`src/modules/equ.rom.build.asm`; `gen_vectors.py` reads them back and refuses to
generate if they overlap or collide with the ROM-id signature:

| island | address | size | contents |
|---|---|---|---|
| `bankx.exttab`  | >7F60 | 40 B | extension slots **33-52**, only in banks that need them |
| `bankx.vectab`  | >7F88 | 64 B | main slots **1-32**, in every bank |
| `bankx.vdptab`  | >7FC8 | 32 B | per-bank VDP mode table |
| (ROM id)        | >7FEA |  8 B | `'ROM#N'` signature |
| `bankx.crash.showbank` | >7FF0 | 16 B | crash banner |

Slots 1-32 are addressed as `vec.N`; slots 33-52 as `bankx.exttab+<2*(N-33)>`
(`gen_vectors.py` emits and rewrites both spellings). A bank without an island
may therefore use code space up to >7F88; a bank with one must stop at >7F60.
Each bank asserts its own ceiling:

```asm
        .ifge   $, >7f88          ; >7f60 in banks 3 and 4 (they carry the island)
        .error  'Aborted. Bank N cartridge program too large!'
        .endif
```

`gen_vectors.py` owns that guard: `compact` rewrites it together with the table,
so the ceiling can never disagree with how many slots a bank actually declares.
Before 2026-11-22 the single table held 64 slots at >7F70 and every bank stopped
at >7F50; splitting it reclaimed 17 unreferenced slots and gave every non-island
bank 56 more bytes of code space (banks 3/4: 24 B).

`python3 build/tools/gen_vectors.py compact [--reap] [--force]` renumbers slots
so each bank's used slots are 1..N with no gaps (`--reap` first drops slots that
nothing calls), rewrites *every* reference — registry, generated files, raw
`.blk` bodies and hand-written farjump triples — and moves the `.ifge` ceilings.
It refuses to reap when a call site cannot be attributed to a bank. Read-only
census: `python3 build/tools/vector_report.py` (dead slots, island users,
duplicate targets, dangling references).

The island was widened from 16 to 20 slots (33-52) on 2026-12-15 for the
favorites feature: bank 3 needed a 17th island slot (slot 49, `dialog.fav`),
so `bankx.exttab` moved from >7F68 to >7F60 and the banks-3/4 `.ifge` ceilings
moved with it. The directory handover added below later took the next island
slot (50, `dialog.fav.to.open`). `gen_vectors.py` owns all three together, so
the island size, the equate and the guards cannot disagree.

Legend:
- Stevie function: editor logic, file management, dialogs, buffer operations, screen logic, etc.
- Spectra2 low-level function: ROM bridge, SAMS/VDP helpers, bank switching, crash/return plumbing, TI-Basic session glue.

### Stub forms and `convert-lean`

Pass-through cross-bank calls exist in two registry-recorded forms:

- `inline variant=plain` (fat, 18 B/stub): every stub embeds its own
  `bl @rom.farjump` with the target vector as immediate operands.
- `lean` (10 B/stub + one shared 18 B helper per *target* bank): the stub is
  just `mov @label.vector,@trmpvector` + `jmp _trampoline.bankN.ret`. The
  shared `_trampoline.bankN.ret` helper calls `rom.farjump` with `p1 =>ffff`,
  which makes farjump dereference `@trmpvector` *after* the bank switch
  (`trmpvector` lives in scratch pad, so it survives the switch). This is the
  form bank 1 and bank 6 originally used.

`python3 build/tools/gen_vectors.py convert-lean [--bank N] [--dry]` rewrites every
convertible stub (only `inline variant=plain`; exitlabel/regs/raw variants
keep their post-return processing) to the lean form, inserts the needed
`helper bankN` records and picks `form=jmp|bindirect` per stub based on the
measured distance to the helper (`b @helper` when the ±256 B branch range is
not enough). A *new* helper costs 18 B, so it is only emitted when at least
`MIN_STUBS_FOR_NEW_HELPER` (3) pass-throughs share that target bank and no
helper for it exists yet; otherwise the stub stays inline (cheaper). After
conversion run `generate`, a full build, and verify: zero diagnostics,
`check` passes, vector tables byte-identical, binary diff confined to
converted banks.

Converted 2026-11-22 (78 stubs total): bank 2 −162 B used (352→464 free),
bank 3 −138 B (2626→2700 free), bank 4 −46 B, bank 5 −72 B (5196→5238 free),
bank 7 −16 B. Bank 6 and bank 1 were already lean or cost-guarded.

### Returning from a key action: always `hookok`, never the stub's r11

Key actions run inside the TMGR keyboard user hook (`edk.key.hook`), which
pre-loads `r11 = hookok` (== `tmgr1`, the hook's exit point). An action that
needs a cross-bank function must therefore call the stub with `bl` - the stub
and trampoline return to the action - and end the action itself with
`b @edkey.keyscan.hook.debounce` (= `hookok`).

A *tail* branch into the stub (`b @stub`, the pattern `goto.toprow`-style
exits used) is a trap: the trampoline's `b *r11` then returns into whatever
frame the key processor left in r11, skipping the hook exit. The machine does
not crash - it keeps running with the hook state inconsistent: later keystrokes
get swallowed and editor state corrupts in ways that look unrelated (found
2026-12-12 while fixing the save cursor position: a balanced no-op call broke
typing after a save, and only the missing `hookok` exit explained it).
`fb.keep.cursor` (bank 4, vec.42) is the first stub whose bank-1 callers use
the `bl` + `hookok` pattern; the three exits that used to tail-branch into
`edkey.fb.goto.toprow` (save, print, block-clip) are the reference fixes.

### Raw blocks (`build/stub-raw/`)

`extract` matches block bodies against the templates comment-insensitively,
so a pass-through stub whose comments were merely hand-worded differently is
still recorded as `inline`/`helper`, never as raw — re-rendering such a block
changes no ROM bytes. What remains in `stub-raw/` (7 blocks since 2026-11-22,
all in bank 1) are stubs with genuine *behavior*: pre-call guards or side
effects (`dialog.unsaved`, `_trampoline.bank3` cursor hide/show), post-return
logic (`fm.loadfile` unsaved-changes dialog), session setup (`tibasic1/2/3`,
`tibasic.uncrunch`) and `dialog.main` block-mode handling. Anything else that
lands in `stub-raw/` after an `extract` is a classification miss worth
checking.

## Bank headroom report

`python3 build/tools/bank_report.py` parses the xas99 listings in `build/list/` and
reports per bank: program segment end, bytes used, free bytes up to that bank's
ceiling (the extension island at >7F60 when it carries one, otherwise the main
vector table at >7F88 - i.e. exactly where its `.ifge` guard trips), whether the
bank has an island, and the largest contributing modules. Fixed AORG islands
(extension + main vector tables, the per-bank VDP mode tables at >7FC8, the
crash banner at >7FF0) are detected and excluded from the program segment. The
ceiling addresses are read from `equ.rom.build.asm` through `gen_vectors.py`, so
the report cannot silently disagree with the generator. Options: `--bank N`, `--top N`, `--json`. Run after a
build; use it before deciding where new code or data should go (banks 8-D are
the overflow pool).

## Data residency rules

A shared read-mostly table must have exactly one *runtime* home; extra ROM
copies are only allowed when they resolve labels for the copier/relocator code
that installs the runtime copy:

- `data.dialogs.asm` — canonical ROM copy in bank E (`dialogs`..`enddial`),
  copied to SAMS RAM pages #2/#3 at boot by `rom.dialogs2ram`. Bank 3 re-includes
  it under `aorg >b000` purely so dialog code assembles against the runtime
  addresses; bank 9 mirrors that scaffold for the pickers (same zero-cost
  trick - >b000 lies outside the saved bank window, so the include consumes no
  cartridge space). Do not add further copies; new banks reach dialogs through
  the SAMS window.
- `data.colorscheme.asm` — lives only in bank 4 (owner of
  `pane.colorscheme.index`, the sole reader of `tv.colorscheme.table`). Other
  banks cycle/read schemes through the vector stub. A stale second copy in
  bank 1 was removed on 2026-11-22 (bank 1 is the tightest bank).
- `data.vdpmodes.asm` — intentional per-bank copy: each bank must expose its
  video-mode table at the fixed address `bankx.vdptab` (>7FC8), so it is an
  AORG island, not program churn.
- `data.cfg.asm` — settings table (`cfg.settings`), key names and remarks; lives only in
  bank 5 with the code that walks it. Both directions read the same table: `cfg.line.parse`
  matches a key and applies the value to the entry's variable, `cfg.save.line` writes that
  variable back, so adding an option is one table entry (plus a remark string). One caveat:
  `cfg.load` must stay **after** `tv.init` and `tv.reset` in `main.asm`, since those install
  the defaults — options whose variable some init routine resets need their apply point
  checked against the boot order. `AUTOLOCK` therefore keeps its own flag `@edb.autolock`
  instead of reusing `@edb.locked`: the option says what should happen *when a file is loaded*,
  while `@edb.locked` is the current state — which `tv.reset` clears, and `fm.loadfile` calls
  `tv.reset` in the middle of loading. The second rule: an entry's variable must belong to no
  one else. `tv.skip.browser` is not a preference but parameter 3 of `fm.directory`
  parked in a global (`fm.directory.asm` writes it from `@parm3` on entry and is its only
  reader), so the first catalog operation overwrote whatever `cfg.load` stored — the
  `SKIPBROWSER` option was removed for that reason. Before adding an option, check who
  *writes* the target; a white-box assertion right after boot is not proof, assert the
  behaviour or run the flow that could overwrite it first. The favorites feature added
  `FAVORITES` (the favorites file name, `cfg.fav.fname`, `>fa02`): the option row sits in the
  table as usual, but the default file name and the remarks written on top of the favorites file
  live in `cfg.fav.asm` (bank 6), the module that owns the file, not in `data.cfg.asm`.
- Settings variables live in low RAM (SAMS page 0), which every bank can read: a routine in
  another bank may set and test them without a vector. The editor buffer is *not* reachable
  that way, hence the `edb.*` vectors. Page 0 ends where `tv.clip.fname` starts (`>f7f0`), so
  the settings struct (`cfg.struct`, `>a900`) and the file history (`cfg.hist.struct`, `>aa00`)
  have to stay below that - see [memory-map.md](memory-map.md) for the current layout. The
  favorites list (`cfg.fav.struct`, `>fa00-ff21`) sits in the same always-mapped RAM and
  follows the same ownership rule: the cfg family owns it - the settings table may point at
  `cfg.fav.fname`, and the "Favorites" picker (bank 3) reads `cfg.fav.count` and `cfg.fav.list`
  through direct addresses - so no vector is needed to read it from any bank.

## Rebalancing tight banks (playbook)

Measured 2026-11-22, after the vector-table split and slot compaction: banks
0/1/7 run at 97–98% fill (142–228 bytes free; the split added 56 B to each of
them). An audit found **no dead weight** there — the pressure is structural:

- Bank 0 hosts the RAM-resident runtime library copy plus bootstrap.
- Bank 1 is the editor core; keymap tables are referenced by immediate loads
  (`li tmp,keymap_actions.editor`) from `edk.key.process` in the same bank, so
  tables and dispatcher must stay co-resident.
- Bank 7 hosts the TI-Basic bridge as one cohesive cluster
  (`tib.session.*`, `tib.uncrunch.*`, `data.tib.tokens` via `tib.tokenindex`,
  `data.scrpad`/`data.sams.layout` via `mem.run.ea5`).

When a tight bank needs headroom, move a *cohesive cluster* to the overflow
pool (banks 8-D, ~7.7 KB free each) instead of scattering single modules:

1. Move the `copy "…"` lines of the whole cluster from e.g. `stevie_b7.asm` to
   `stevie_b8.asm` (keep relative order inside the cluster).
2. Update `owner=` for every exported vector of the cluster in
   `build/vector-registry.txt`; slots freed in the old bank may be re-used by
   functions moving in the opposite direction.
3. `python3 build/tools/gen_vectors.py generate`, then full `build/build.sh`.
4. Verify: zero assembler diagnostics, `gen_vectors check` passes, and binary
   diff shows changes only in the affected banks (plus shifted addresses).

Candidate clusters if needed: the TI-Basic bridge bank 7 → bank 8 (largest
single relief, ~2–3 KB); a set of `edk.*` keyboard handlers bank 1 → bank 9
(smaller win, each handler needs its own vector slot for the dispatcher).

Applied 2026-12-26: the hist/fav picker cluster (`dialog.hist.asm` +
`dialog.fav.asm`, ~900 B incl. the shared list helpers) moved bank 3 → bank 9,
together with their six vector slots and the two picker-only stub records that
left bank 3. This relieved the 4880/6080 bank-3 overflow: bank 3 went from 34 B
spare (overflowing in the tall modes) to 922 B, bank 9 absorbed ~1.1 KB of its
~8 KB. `gen_vectors.py` gained bank 9 as a stub bank (STUB_BANKS 1-9) for the
move.

## Shared / cross-bank symbols

These are the bank-agnostic routines that get reused from multiple banks and are the key low-level bridges between Stevie and the underlying Spectra2 runtime.

- `rom.farjump` — Spectra2 low-level: bank-switch trampoline used by stubs in every nonzero bank.
- `xrom.farjump` — Stevie resident entry (`rom.farjump.asm`, RAM): far jump with the parameters already in tmp0-tmp2 (target bank, target vector, source bank). Used by the resident index stubs and `idx.init` to delegate to the bank 6 reorg drivers.
- `mem.sams.setup.stevie` — Stevie / low-level bridge: the standard SAMS setup entry that is stubbed into many banks.
- `mem.sams.set.legacy`, `mem.sams.set.boot`, `mem.sams.set.stevie` — Spectra2 low-level: SAMS mode selection helpers.
- `cpu.crash.showbank`, `cpu.crash.showbank.bankstr` — Spectra2 low-level: bank-id crash display.
- `stevie.80x30` — Spectra2 low-level / config: VDP mode table selector.
- `tib.run`, `tib.run.return`, `tib.uncrunch`, `tib.uncrunch.prg` — Stevie + TI-Basic bridge: to/from TI-Basic session helpers.

## Bank 0 — bootstrap and startup

This is the cartridge entry point, with just a handful of real labels.

- RAM-resident runtime (`ram.resident.asm`, relocated to high RAM at boot and
directly callable from every bank - no vector needed): `rom.farjump.asm`,
  `fb.*`, `idx.asm`, `idx.insert.asm`, `idx.delete.asm`, `idx.update.asm`,
  `idx.pointer.asm`, `edb.asm`, `cmdb.asm`, `tv.*` helpers. The index stubs
  (`idx.entry.insert` / `idx.entry.delete`) and `idx.init` delegate the heavy
  lifting to bank 6 via `xrom.farjump` (vector slots 23-25), passing the
  caller's bank write address in `@parm3` - see *The farjump tmp-register
  contract*, consequence 4.
- `rom.program1` — Spectra2 low-level: startup/ROM program entry.
- `mem.sams.setup.stevie` — Stevie bridge: SAMS setup entry used via stubs.
- `mem.sams.set.legacy`, `mem.sams.set.boot`, `mem.sams.set.stevie` — Spectra2 low-level: memory mode setup.
- `stevie.80x30`, `tibasic.32x24`, `edasm.32x24` — Spectra2 low-level / config: VDP and session config selectors.
- `cpu.crash.showbank.bankstr` — Spectra2 low-level: crash screen bank string.

## Bank 1 — editor core, keyboard engine, and command actions

This is the largest Stevie bank; most of the actual editor behavior is here.

### Main entry / setup

- `main.stevie`, `main.continue` — Stevie function: main editor loop/boot path. The last boot
  step is the `RESUME` option: `main.asm` calls `fm.resume` (bank 2, vector slot 19, lean stub
  in bank 1 - the editor core had no room for the block after the favorites work), and with
  `RESUME = ON` and a tracked history it hands the most recent entry of `cfg.hist.list` to
  `fm.loadfile` (bank 2 slot 1, local there) and parks the cursor with `fb.cursor.top`. It runs
  after the task slots are registered, so the load shows the same progress and "Load completed"
  message as a manual one. Before the load, one `rkscan` (spectra2, in every bank's runlib)
  reads the keyboard matrix: the kernel scans it only once `tmgr` runs, so this is the scan that
  sees a key held during the boot, and a held space bar skips the resume.
- `mem.sams.setup.stevie`, `mem.sams.setup.stevie.exit` — Stevie bridge: SAMS startup helpers.

### Keyboard processing

- `edkey.keyscan.hook`, `edkey.keyscan.hook.clear`, `edkey.keyscan.hook.exit` — Spectra2 low-level: keyboard hook layer.
- `edkey.key.process`, `edkey.key.process.special`, `edkey.key.process.loadmap.editor`, `edkey.key.process.loadmap.cmdb` — Stevie function: keyboard dispatch.
- `edkey.key.check.next`, `edkey.key.check.scope`, `edkey.key.process.action`, `edkey.key.process.addbuffer`, `edkey.key.process.crash`, `edkey.key.process.enter`, `edkey.key.process.flash`, `edkey.key.process.exit` — Stevie function: action routing and command capture.

### Framebuffer editing actions

- `edk.act.left`, `edk.act.right`, `edk.act.home`, `edk.act.end` — Stevie function: cursor motion.
- `edk.act.pword`, `edk.act.nword`, `edk.act.scroll.left`, `edk.act.scroll.right`, `edk.act.ppage`, `edk.act.npage`, `edk.act.top`, `edk.act.bot`, `edk.act.up`, `edk.act.down` — Stevie function: word / page / screen movement.
- `edkey.fb.goto.toprow`, `edkey.fb.goto.offset`, `edkey.fb.goto.row`, `edkey.fb.goto.line`, `edk.act.goto`, `edk.act.goto.refresh` — Stevie function: line / cursor goto.
- `edk.act.del_char`, `edk.act.del_eol`, `edk.act.del_line` — Stevie function: delete character / line actions.
- `edk.act.ins_char.ws`, `edk.act.ins_line`, `edk.act.ins_line_after`, `edk.act.enter`, `edk.act.newline`, `edk.act.ins_onoff` — Stevie function: insert and newline logic.
- `edk.act.toggle.ruler`, `edk.act.toggle.ruler.on`, `edk.act.toggle.ruler.off` — Stevie function: ruler display toggle.
- `edk.act.quit` — Stevie function: exit editor.
- `edk.act.copyblock_or_clipboard`, `edk.act.fb.load.file` — Stevie function: clipboard / file-open action.
- `edk.act.block.mark`, `edk.act.block.reset`, `edk.act.block.copy`, `edk.act.block.delete`, `edk.act.block.move`, `edk.act.block.goto.m1` — Stevie function: block manipulation.
- `edk.act.fb.tab.prev`, `edk.act.fb.tab.next` — Stevie function: tab movement.
- `edk.act.goto.pmatch`, `edk.act.goto.nmatch`, `edk.act.find.reset` — Stevie function: find / match navigation.
- `edk.fb.char`, `edk.fb.char.overwrite`, `edk.fb.char.drawcursor`, `edk.fb.char.exit` — Stevie function: character insert/overwrite drawing.

### Command buffer and command-mode actions

- `edk.act.cmdb.left`, `edk.act.cmdb.right`, `edk.act.cmdb.home`, `edk.act.cmdb.end`, `edk.act.cmdb.clear` — Stevie function: command-buffer motion.
- `edk.act.cmdb.del_char`, `edk.act.cmdb.char`, `edk.act.cmdb.show`, `edk.act.cmdb.hide` — Stevie function: command editing and visibility toggles.
- `edk.act.cmdb.cfg.clip`, `edk.act.cmdb.file.new`, `edk.act.cmdb.load`, `edk.act.cmdb.insert`, `edk.act.cmdb.append`, `edk.act.cmdb.clip`, `edk.act.cmdb.save`, `edk.act.cmdb.print`, `edk.act.cmdb.file.delete`, `edk.act.cmdb.file.directory`, `edk.act.cmdb.file.run`, `edk.act.cmdb.pick.prev`, `edk.act.cmdb.pick.next`, `edk.act.cmdb.updir` — Stevie function: command-buffer file operations.
- `edk.act.cmdb.autoinsert`, `edk.act.cmdb.linelen`, `edk.act.cmdb.close.dialog` — Stevie function: toggles and dialog close logic.

## Bank 2 — file I/O and file-manager routines

This bank is all about reading and writing files, EA5 loads, directory browsing, and file-manager callbacks.

- `fh.file.common.asm` — the single DSR file protocol (harmonized 2026-12-13): `fh.cbs.assert`
  (callback validation), `fh.file.pab` (PAB template + descriptor), `fh.file.open`,
  `fh.file.read.rec`, `fh.file.write.rec`, `fh.file.close` and `fh.counter.add`. The high-level
  operations below are built on it instead of hand-rolling the protocol; bank 5 (settings/history)
  reaches it through the lean stubs on vector slots 14-17.
- `fh.file.read.mem`, `fh.file.read.edb`, `fh.file.write.edb` — Stevie function: file reading/writing into memory or editor buffer.
- `fh.file.load.bin`, `fh.file.load.ea5`, `fh.file.delete` — Stevie function: binary/EA5 load and file delete paths.
- `fm.loadfile`, `fm.insertfile`, `fm.savefile`, `fm.newfile`, `fm.delfile`, `fm.run.ea5` — Stevie function: file-management actions. After a load, insert or save that ended without an error, `fm.history` hands the name of the file to `cfg.hist.add` (vector slot 20, bank 5) when the history is switched on.
- `fm.resume` — Stevie function: the RESUME boot load (vector slot 19; stub in bank 1) - the
  checks, the space-bar skip and the `fm.loadfile` call, moved here from `main.asm` when the
  favorites merge overflowed bank 1 (see the `main.stevie` entry in bank 1).
- `edk.act.cmdb.fav.toggle` — Stevie function: F1 in the dialog "Open file"; flags or unflags the selected file or directory in the favorites list (`cfg.fav.toggle`, vector slot 12, bank 6) and shows the result as a one-shot overlay message on the top line. Vector slot 18; the keymap in bank 1 reaches it through a lean stub that saves a return address, so the action returns instead of branching to the keyboard hook exit.
- `fm.clock.read` — Stevie function: clock-related file-manager note/indicator.
- `fm.browse.fname.set`, `fm.browse.fname.prev`, `fm.browse.fname.next`, `fm.browse.updir`, `fm.directory` — Stevie function: file-browser navigation. `fm.directory` also hands a catalog it read for the favorites picker over to the file dialog (`dialog.fav.to.open`, bank 3), so the picker's keys do not fight the browser.
- `fm.loadsave.cb.indicator1`, `fm.dir.callback1`, `fm.load.ea5.cb.indicator1`, `fm.clock.read.cb.stopflag`, `fm.delfile.callback1` — Stevie function: callback handlers.
- `edb.line.unpack` — Spectra2 low-level / bridge: editor-buffer line unpack helper.

## Bank 3 — dialogs and command UI

This bank contains the dialog runtime and the command/pane helpers that draw and handle overlays.

- `dialog`, `dialog.main`, `dialog.file`, `dialog.cart.type`, `dialog.cart.fg99`, `dialog.help` — Stevie function: dialog framework and specific dialogs.
- `dialog.open`, `dialog.save`, `dialog.append`, `dialog.insert`, `dialog.delete`, `dialog.print`, `dialog.run`, `dialog.opt`, `dialog.opt.clip`, `dialog.font`, `dialog.clipboard`, `dialog.unsaved`, `dialog.basic`, `dialog.shortcuts`, `dialog.goto`, `dialog.find` — Stevie function: concrete dialog handlers.
- The "Recent files" and "Favorites" pickers (`dialog.hist.asm`, `dialog.fav.asm`) moved to
  bank 9 on 2026-12-26 to relieve this bank's 4880/6080 overflow - see *Banks 8-9 and A-F*
  for their vectors, callers and dependencies. Extension-island slots 40-43 and 49-50 are
  TRAP-filled; the bank-1 show/navigation stubs and the bank-2 handover stub now target
  bank 9 vectors 1-6 through `_trampoline.bank9`.
- `pane.show_hintx`, `pane.cmdb.draw`, `pane.cmdb.statlines` — Stevie function: pane and status display helpers.
- `cmdb.refresh_prompt`, `cmdb.cmd.clear`, `cmdb.cmd.set`, `cmdb.cmd.preset`, `cmdb.cfg.fname` — Stevie function: command-buffer management.
- `fm.lineterm`, `tv.clock.toggle`, `tv.autoinsert.toggle`, `tv.linelen.toggle` — Stevie function: editor toggles.
- `tibasic.am.toggle` — Stevie / TI-Basic bridge: toggle AM mode.
- `tv.clock.start` — Spectra2 low-level / bridge: clock-start helper.

## Bank 4 — framebuffer, pane rendering, and cursor drawing

This bank is mostly the text engine and pane redraw logic.

- `fb.cursor.top`, `fb.cursor.topscr`, `fb.cursor.bot`, `fb.cursor.botscr`, `fb.cursor.up.cursor`, `fb.cursor.down`, `fb.cursor.home` — Stevie function: cursor positioning.
- `fb.insert.line`, `fb.insert.char`, `fb.replace.char`, `fb.null2char` — Stevie function: framebuffer mutation.
- `fb.tab.prev`, `fb.tab.next`, `fb.goto.toprow`, `fb.goto.nextmatch`, `fb.goto.prevmatch` — Stevie function: tab and search-result navigation.
- `fb.ruler.init` — Stevie function: ruler initialization.
- `fb.colorlines`, `fb.vdpdump`, `fb.scan.fname`, `fb.hscroll` — Stevie function: rendering and scanning helpers.
- `fb.restore`, `fb.refresh`, `fb.get.nonblank` — Stevie function: redraw and refresh helpers.
- `pane.cmdb.hide`, `pane.cmdb.show`, `pane.topline`, `pane.botline`, `pane.botline.busy.on`, `pane.errline.drawcolor` — Stevie function: pane rendering and error line display.
- `error.display` — Stevie function: error pane output.
- `pane.colorscheme.cycle`, `pane.colorscheme.index`, `pane.colorscheme.load`, `pane.colorscheme.botline`, `pane.filebrowser`, `pane.filebrowser.hilight`, `pane.filebrowser.colbar` — Stevie function: colorscheme and file-browser pane logic.
- `edb.line.pack.fb` — Spectra2 low-level bridge: pack editor line into framebuffer state.

## Bank 5 — editor buffer operations, blocks, search, and pane display state

- `edb.clear.sams` — Stevie function: clear SAMS-backed editor buffer state.
- `edb.line.del`, `edb.line.copy` — Stevie function: line operations.
- `edb.block.mark.m1`, `edb.block.clip`, `edb.block.reset`, `edb.block.delete`, `edb.block.copy`, `edb.block.match` — Stevie function: block-manipulation routines.
- `edb.lock`, `edb.unlock` — Stevie function: buffer locking.
- `edb.find.init`, `edb.find.search`, `edb.find.scan.showbusy` — Stevie function: find / scan engine.
- `pane.clock.time` — Stevie function: clock display pane.
- `fm.clock.on`, `fm.clock.off` — Stevie function: clock toggle.
- `tv.flash.screen` — Stevie function: transient screen flash action.
- `tv.clock.start` — Spectra2 low-level bridge: clock start helper.
- `cfg.load`, `cfg.line.read` — Stevie function: read `DSK1.STEVCFG` at startup and apply it
  (vector slots 18; stubbed into bank 1 for `main.asm`). It installs the default file names with
  `cfg.hist.init` (bank 5, a local call) and `cfg.fav.init` (slot 14, bank 6) before opening the
  settings file, and
  reads both lists afterwards - on **both** paths, settings file present or not
  (`cfg.load.nolist`): a list that is not read is a list the first recorded file or flagged path
  rewrites from an empty RAM list. The font dump stays on the parsed path only.
- `edk.act.cmdb.cfg.save` — Stevie function: "Save settings" action of the Options dialog
  (vector slot 19; writes the file through `cfg.save`).
- `cfg.save`, `cfg.save.line`, `cfg.save.remark`, `cfg.save.record` — Stevie function: write
  the options back. An inline remark starts at `cfg.rem.width` (the blanks are added by
  `cfg.line.pad`); an option with a string value gets a blank record and its remark on the record
  above its key, starting in column 1, because that value alone can be 60 characters long. The
  settings entry is
  split in the loop of `cfg.save`, before `cfg.save.remark`, so the remark written there belongs
  to the option that follows it and not to the previous one.
- `cfg.file.open`, `cfg.file.close` — Stevie function: thin adapters onto the shared protocol
  (`fh.file.open` / `fh.file.close`, bank 2, via vector slots 14/17); the settings file's own copy
  of the PAB template is gone. The name comes from `@cfg.fname.ptr`, so one routine opens
  `DSK1.STEVCFG`, the history file and the favorites file alike. One bank trap is worth remembering: `cfg.fname` is a
  bank-5 ROM address, but `fh.file.pab` reads the descriptor while bank 2 is mapped - so
  `cfg.file.open` copies the default name into the RAM buffer `fh.name.buf` (`fh.struct+224`)
  before every default open, the same pattern `cfg.hist.init` uses for the history default.
  Reading a bank-5 address from bank-2 code yields garbage (the DSR then fails with
  `io.err.bad_device_name`, `@fh.pabstat = 0`).
- `cfg.hist.load`, `cfg.hist.save`, `cfg.hist.init`, `cfg.hist.add`, `cfg.hist.drop`,
  `cfg.hist.defer`, `cfg.hist.entry`, `cfg.hist.find`, `cfg.hist.insert`, `cfg.hist.remove` —
  Stevie function: the file history (vector slot 20 for `cfg.hist.add`, stubbed into bank 2 where
  the file callbacks live; vector slot 21 for `cfg.hist.drop`, stubbed into bank 3 where the
  picker lives - it drops the entry the picker selected; vector slot 29 for `cfg.hist.save`, the
  farjump target of the RAM-resident `task.hist.save`). A drop defers the file write to TMGR
  slot 5: `cfg.hist.defer` sets `cfg.hist.pending`, and `task.hist.save` writes the list -
  postponed while any key is held, so a held FCTN/1 drops one entry, not two (the re-fire the
  favorites flag had - see the bank 6 bullet). The record path (`cfg.hist.add`) still writes
  inline: it runs inside a file operation that blocks anyway, and a re-delivered key reloads the
  same file, which is harmless.
  `HISTORY` (on by default, `HISTORY = OFF` switches it off) records every file that was loaded or
  saved, most recent first, capped at ten entries; `HISTFILE` names the file (`DSK1.STEVHIST`). Re-opening a file moves it to the front
  instead of listing it twice, and the file is read back by `cfg.load` at startup.
  `RESUME` (off by default) makes the boot path load the most recent entry itself — the boot
  block is `fm.resume` (bank 2, slot 19; `main.stevie` calls it through a bank 1 stub); the
  flag is `cfg.hist.resume`, in the free pool at >ada0 (the struct's tail abuts the
  replace/search buffers at >acec).
- `cfg.line.read`, `cfg.line.clear`, `cfg.file.open`, `cfg.file.close`, `cfg.save.record` are
  also entry points for `cfg.fav` (bank 6): vector slots 23, 24, 26, 27 and 28. These are the
  bank-5 routines `cfg.fav` may call cross-bank - they take their input in the parm block, which
  the farjump contract allows (see *The farjump tmp-register contract*). The string helpers the
  WIP had exported for the same purpose (`cfg.line.puts`, slot 25; `cfg.hist.copy/equal/move/store`,
  slots 29-32) returned to TRAP when `cfg.fav` switched to bank-local copies (slot 29 has since
  been reused for `cfg.hist.save`).
- `cfg.line.parse`, `cfg.apply.flag`/`.number`/`.string`/`.lineterm`/`.store`,
  `cfg.value.match`, `cfg.parse.number` — Stevie function: parse one line and store the value
  in the option variable; unknown keys and out-of-range values are ignored.
- `cfg.line.clear`/`.setlen`/`.put`/`.puts`/`.putnum` — Stevie function: 80-character work line
  shared by the reader and the writer.

## Bank 6 — VDP, fonts, and display helpers

This bank is more display- and hardware-oriented than the main editor banks.

- `vdp.dump.patterns`, `vdp.dump.font`, `vdp.colors.line` — Stevie function: display/debug routines.
- `vdp.cursor.tat`, `vdp.cursor.tat.fb`, `vdp.cursor.tat.cmdb`, `vdp.cursor.tat.cmdb.hide` — Stevie function: cursor tracking / VDP state helpers.
- `tv.set.font` — Stevie function: set current font.
- `cfg.fav.toggle`, `cfg.fav.drop`, `cfg.fav.init`, `cfg.fav.load` — Stevie function: the
  favorites list and its file (vector slots 12-15; `cfg.fav.save` is slot 16). The list is
  `cfg.fav.struct` (`>fa00-ff21`: entry count, file name, 20 length-prefixed paths, list walk
  state, deferred-write flag), mirrored in a DIS/VAR 80 file - `DSK1.STEVFAVS` by default, one
  path per record, hash lines are remarks. `toggle` flags or unflags a path (^K in the Open
  dialog), `drop` removes the picker selection (F1 in the "Favorites" dialog), `init` installs
  the default file name and `load` reads the file at startup (called by `cfg.load`). A change
  does **not** rewrite the file inline: `cfg.fav.defer` sets `cfg.fav.pending` and re-arms
  TMGR slot 4, and the RAM-resident `task.fav.save` writes the list through `cfg.fav.save`
  (slot 16) - postponed while any key is held, so the write lands after the press that caused
  it is released. A synchronous write inside the key action used to block TMGR for ~30 frames
  and a held key was re-delivered as a fresh press when TMGR resumed, toggling the list again
  (the F1 double-fire). The list manipulations keep **bank-local copies** of the five string
  helpers they need (`cfg.fav.copy/store/equal/move/puts`) instead of calling the bank-5
  originals - see *The farjump tmp-register contract* above.
- `pane.cursor.blink`, `pane.cursor.hide`, `cmdb.dialog.close` — moved here from bank 1
  (vector slots 17-19) when the file-preview work needed headroom in the editor core.
  **`pane.cursor.hide` is called from inside every `_trampoline.bank3` invocation** (the
  trampoline hides the cursor before its far jump), so its bank 1 stub must stay the
  `inline variant=plain` form: a `lean`/`trmp` stub would store into `@trmpvector` and
  clobber the vector the pending call is about to dereference. See *The farjump tmp-register
  contract* above.
- `fm.browse.preview`, `pane.filebrowser.preview`, `edk.act.filebrowser.preview` — the file
  preview of the catalog browser (vector slots 20-22): `^V` (pane.focus.cmdb scope) flips
  `pv.on`; the browser redraws as a single column with a preview pane on the right half, and
  `fm.browse.fname.set` arms TMGR slot 6 (`task.file.preview`, RAM-resident) on every
  selection change. The task far-jumps to `fm.browse.preview`, which drops stale requests,
  postpones while a key is held or `fh.fopmode` is busy, then reads DIS/FIX and DIS/VAR files
  through `fh.file.open` / `fh.file.read.rec` / `fh.file.close` (bank 2) and renders them
  record by record; every other file type gets a hint. The mode persists as the `PREVIEW`
  settings-file option (`pv.on`, default off).
- `sams.idx.shift.up`, `sams.idx.shift.down`, `sams.idx.clear` — the SAMS index
  reorg drivers (`sams.idx.reorg.asm`, vector slots 23-25). The resident
  `idx.entry.insert` / `idx.entry.delete` stubs and `idx.init` far jump here:
  bank 0 has no room for the chunking logic. The drivers shift the index slot
  tail in chunks of at most 8192 slots, each chunk inside its own five-page
  SAMS window - a generalisation of the old five-page `mapcolumn` window that
  capped the buffer at 10240 lines. The index now spans its full 32-page
  range (>20->3f); the file load cap is 65534 lines. Callers pass their bank
  write address in `@parm3` so the far jump returns to the caller's bank
  (consequence 4 of *The farjump tmp-register contract*). `sams.idx.clear`
  clears all 32 index pages on the first call after power-on (`@idx.booted`
  magic `>1234`) and only the pages the previous buffer used afterwards.
  See [sams.md](sams.md) *Index reorganisation*.
- `pane.colorscheme.index` — Stevie function: colorscheme index helper.
- `cursors` — Spectra2 low-level / data: VDP cursor pattern data.

## Bank 7 — TI-Basic bridge, memory layout, and SAMS plumbing

This is the most mixed bank: it contains the TI-Basic session logic, memory layout, and entry points that Stevie must call into when switching in and out of Basic.

- `rom.program1` — Spectra2 low-level: ROM header / boot vector.
- `_mem.sams.set.banks` — Spectra2 low-level: memory layout setup.
- `tv.reset` — Stevie function: reset screen/editor state.
- `tib.run`, `isr`, `tib.run.return` — Stevie + TI-Basic bridge: session execution and return path.
- `_v2sams`, `tib.uncrunch`, `tib.uncrunch.prepare`, `tib.uncrunch.prg`, `tib.uncrunch.token`, `tib.uncrunch.line.pack` — Stevie function: TI-Basic token unpacking and line conversion.
- `mem.run.ea5`, `cart.fg99.mgr` — Stevie function: run EA5 and FG99 cartridge tasks.
- `mem.sams.layout.boot` — Spectra2 low-level / config: SAMS layout boot data.

## Banks 8-9 and A-F — mostly empty / reserved / expansion banks

These banks do not carry the bulk of Stevie editor logic. They are mostly placeholder banks, stub banks, or support tables.

Bank 8 now holds `edkey.key.repeat`, the frame-paced keyboard autorepeat
engine, at far-jump vector 1. The normal key dispatcher remains in bank 1.

Bank 9 hosts the two file pickers, moved here from bank 3 on 2026-12-26 when
the multi-file buffer work pushed bank 3 past its guard in the 4880/6080 modes:

- `dialog.hist`, `dialog.hist.prev`, `dialog.hist.next`, `dialog.hist.delete`
  (vectors 1-4) and `dialog.fav`, `dialog.fav.to.open` (vectors 5-6). The
  "Recent files" picker (UI-renamed from "File history"; symbols keep the
  hist naming) opens via **`^Y`** or menu **File → Recent/Favorites** (E; H legacy)
  (H); the "Favorites" picker via **FCTN-Y** or the same entry's F. Both
  draw one path per row in the catalog-browser area and copy the selected path
  into the command line, so ENTER stays the ordinary load action; FCTN/E and
  FCTN/X choose and FCTN/1 drops the selection (`cfg.hist.drop`, bank 5 slot
  21, or `cfg.fav.drop`, bank 6 slot 13, with the file write deferred to the
  TMGR save tasks). `dialog.fav` has no drawing code of its own: it sets
  `@cmdb.dialog` to `id.dialog.fav` and reuses the history routines, which
  dispatch on `@cmdb.dialog` between the two lists (`dialog.list.count` /
  `dialog.list.base`). The lists themselves belong to `cfg.hist` (bank 5) and
  `cfg.fav` (bank 6); the pickers only read them. ENTER on a directory
  favorite reads the catalog and hands the screen to the file dialog through
  `dialog.fav.to.open`, called from `fm.directory.browser` via a bank-2 stub;
  the switch must run where the dialog strings are visible (SAMS pages #2/#3),
  which is why it travels with the picker instead of living in bank 2.
- Callers: the bank-1 keymap reaches the show/navigation entries through stubs
  that tail-jump `_trampoline.bank9` - the raw block
  `build/stub-raw/bank1-07-_trampoline.bank9.blk`, the cursor-hide/show twin
  of `_trampoline.bank3`; bank 2 uses the generated `_trampoline.bank9.ret`.
- Outbound stubs (registry `@stubs bank9`): `cmdb.cmd.set` / `cmdb.cmd.cursor_eol`
  (bank 3), `pane.colorscheme.load` (bank 4), `cfg.hist.drop` (bank 5),
  `cfg.fav.drop` / `pane.cursor.blink` (bank 6), `mem.sams.dialogs.on/off`
  (bank E). The bank also re-includes `data.dialogs.asm` at >b000 for label
  resolution (see *Data residency rules*).

- `data.bank8.asm`, `data.bank9.asm`, `data.banka.asm`, `data.bankb.asm`, `data.bankc.asm`, `data.bankd.asm`, `data.banke.asm` — Spectra2 low-level / data: reserved bank data.
- `rom.stubs.banka.asm`, `rom.stubs.bankb.asm`, `rom.stubs.bankc.asm`, `rom.stubs.bankd.asm`, `rom.stubs.banke.asm`, `rom.stubs.bankf.asm` — Spectra2 low-level: bank-specific stub vectors.
- `rom.vectors.bank8.asm`, `rom.vectors.bank9.asm`, `rom.vectors.banka.asm`, `rom.vectors.bankb.asm`, `rom.vectors.bankc.asm`, `rom.vectors.bankd.asm`, `rom.vectors.banke.asm`, `rom.vectors.bankf.asm` — Spectra2 low-level: far-jump vectors.
- `cpu.crash.showbank`, `cpu.crash.showbank.bankstr` — Spectra2 low-level: shared crash-bank display.

Bank F is a small exception because it holds help content and display content: 
- `dialog.help.content` — Stevie function: help panel text assembly.
- `dialog.help.maxpage` — Stevie function: help pagination data for the various screen modes.

## Practical summary

- The practical Stevie code is concentrated in Banks 1-5.
- Banks 6-7 contain the VDP/SAMS/TI-Basic bridge layer and a mix of low-level + editor tasks.
- Banks 8-F are mostly empty, stubbed, or data-only banks.
- The same routine can be reached from multiple banks because the cartridge uses a far-jump stub pattern, so bank membership is not a perfect one-to-one map to a single file or routine family.

In short: the real editor logic is mainly a set of Stevie subroutines such as `main.stevie`, `edk.act.*`, `edb.*`, `fb.*`, `dialog.*`, and `fm.*`, while the low-level plumbing is the Spectra2 layer (`rom.farjump`, `mem.sams.*`, `cpu.crash.*`, `vdp.*`, `tib.*`).
