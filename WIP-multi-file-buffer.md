# WIP — multiple files in the editor buffer (up to 10)

Branch `multi-file-buffer`, from `sams-index-scaling` @ `21c8c167` (v2.2.13).
Status: **implementation landed stage by stage — the live log is §11
onward** (M0-M2 done, M3/M4 open; latest entry §29). The open questions
were settled before coding began: the user adopted the plan's
recommendations for Q1-Q9 and added Q10 (slot-number indicator), all
recorded in §9; the Q1 sequencing decision is written back into
wip-sams-scaling.md §9.8. This file captures the design analysis and
the staging plan so the work can be resumed later.

Goal (user request): keep **up to 10 files in memory at the same time** — open
several DV80 files, switch between them without reloading, each with its own
edits, dirty state and view — built on the SAMS page allocator work of
[wip-sams-scaling.md](docs/devs/wip-sams-scaling.md) (the multi-file support
that section was designed for, §6.6.2 / §9.4 B1).

------------------------------------------------------------------------

## 0. Premise check — where the SAMS work actually stands

> **HISTORICAL SNAPSHOT — SUPERSEDED.** This section records the state of
> the tree when the WIP doc started (pre-M1); it is kept for the record
> only. Current state (verified §24/§25): `sams.pool.asm` IS the production
> allocator (alloc/free/freecnt/extend/allocix/allocg/init over a bitmap
> ledger) and every allocation path - loader grows, open/close/switch,
> index relocation - goes through it. The one piece still outstanding from
> the bullets below: `edb.hipage.alloc` remains a *bounded* resident bump
> (crash-on-bound instead of pool request) - see §25. Do not read the
> bullets as present tense.

The request was framed as "with the new SAMS memory allocator in place".
**The allocator is not in the code yet.** Verified against the tree and the
planning doc:

- No `sams.alloc` / `sams.pool` / `sams.free` exists in `src/` or in
  `../spectra2` (grep is empty).
- `edb.hipage.alloc.asm` is still the plain bump pointer (`inc
  @edb.sams.hipage` at each 4K boundary), and `fh.file.read.edb` has its own
  copy of the bump logic with the hard `ci tmp1,>00ff` capacity check.
- wip-sams-scaling.md is explicit: §13.5 "no production code changed yet",
  §14.4 "No production code changed", §15.4 lists "the allocator / undo /
  multi-file work of §6" under *what is deliberately NOT done*.

What **is** in place on this branch:

| Piece | State | Where |
| --- | --- | --- |
| Multi-pass index reorg (Phase 1): chunked 5-page window shifts, split index clear, 65534-line load cap | implemented | `sams.idx.reorg.asm` (bank 6), slots 23-25 |
| Large-card boot (js99er SAMS4M/SAMS16M) | tested | `tests/cases/sams.test.cjs` |
| File I/O tier 1 (single DSR protocol) | done earlier | `fh.file.common.asm` (bank 2) |
| RESUME, HISTORY, favorites, preview, catalog, settings | done earlier | `fm.resume`, `cfg.hist`, `cfg.fav`, ... |
| Run-list SAMS allocator | **designed, not implemented** | wip-sams-scaling.md §6, §13.3-13.4 |
| Chunked index + 2-word slots (I1), undo (B2), GC (B3), word addressing (D1) | designed / planned | wip-sams-scaling.md §9, §12 |

The user-chosen build order (**Order X**, wip-sams-scaling.md §9.8) is:
**Phase 0 → A (allocator + foundations) → I1 (index redesign) → B (B1
multi-file, B2 undo, B3 GC) → D (large cards).** Multi-file is B1, i.e. it was
sequenced *after* the allocator and the index redesign.

This plan therefore treats the allocator as a **hard prerequisite (stage M0)**
and designs multi-file on top of it. The sequencing question this raises —
does B1 really have to wait for I1? — is **settled by decision Q1 (§9):**
the order becomes **A → B1 → I1 → B2 → B3 → D**. B1's surface is
index-format-agnostic as long as the FCB keeps per-file index state opaque
(§3.1), and B2 (undo — the phase with real rework exposure) still lands
after I1. The decision is recorded in wip-sams-scaling.md §9.8.

------------------------------------------------------------------------

## 1. Goal & scope

### In scope

- Up to **10 DV80 files resident in SAMS simultaneously** (`>a500`-class state
  per file, page runs per file).
- **Switching** between open files without reloading; each buffer keeps its
  edits, dirty flag, lock state, line termination, insert mode, search/replace
  state and view position.
- **Open / close / new** as first-class operations; opening a file that is
  already open switches to its buffer (dedupe by name).
- **Slot numbers #1-#10 as in-memory file indicators** (user request, Q10):
  every buffer lives in a numbered slot; the number shows in the buffer-list
  dialog and the top status line, digit keys in the dialog jump straight to
  a slot, and messages (quit confirmation, delete refusal) reference slot
  numbers.
- **Reclaim on close**: a closed file's SAMS pages go back to the pool.
- **Reload from disk** (decision Q6) as a manual reclaim action: drop a
  buffer's runs and re-load its file — prompt first, it discards edits.
- Graceful **memory exhaustion**: "SAMS full" on load/grow instead of a crash.
- Integration with the existing file features: history, RESUME, favorites,
  catalog picker, file preview, delete, save-as, quit.
- Test coverage for the new flows (new case file + harness helpers), full
  existing suite green in all four VDP modes at every stage.

### Out of scope (v1)

- **Undo** (B2) and **compaction/GC** (B3) — later phases (decision Q8 keeps
  B3 after B1); their interaction with multi-file is noted where relevant
  (§4, §8).
- **>1 MB addressing** (D1: word-addressed mapper, 2-word index slots). Until
  D1, text pages are still 8-bit index-addressable (≤ page `>ff`), so larger
  cards do not add capacity for multi-file — see §3.7.
- Cross-buffer cut/paste/block operations (clipboard stays buffer-independent
  as today; block ops stay within the active buffer).
- Multi-file **session resume** (restoring several open files at boot) —
  decision Q7: a later feature. RESUME keeps its current meaning (decision
  Q7): open the most recent history file.
- Swapping buffers to/from disk (SAMS is the only backing store; a buffer is
  either in memory or closed).
- Per-file search-result caches (the shared results index is invalidated on
  switch — §4).

------------------------------------------------------------------------

## 2. Current state — the single-file machine

Everything below is grounded in the code as of this branch; addresses and
ranges per `docs/devs/memory-map.md` and `docs/devs/sams.md`.

### 2.1 SAMS geometry and windows

- 1 SAMS "page" = 4 KB. 1 MB card = 256 pages (`>00`->`>ff`); js99er models
  4 MB = 1024 pages, 16 MB = 4096 pages.
- The CPU sees **eight 4 KB windows** (`>2000`, `>3000`, `>a000`, `>b000`,
  `>c000`, `>d000`, `>e000`, `>f000`), each mapping exactly one SAMS page via
  the mapper registers at `>4000 + regNo*2`. The `tv.sams.*` fields
  (`>a200`+, 8 words) are the **shadow table** of the current mapping — the
  single source of truth used to restore windows (`mem.sams.set.stevie`,
  `_sams.idx.mapwindow.off`, `mem.sams.dialogs.off`).
- Editor-mode layout: locked `>00`, `>01` (resident code), `>04` (working
  RAM `>a000-afff`), `>05`/`>06`/`>07` (framebuffer / catalog / heap+favorites
  +preview), **`>b000` ← one index page (`>20`->`>3f` range), `>c000` ← one
  text page (`>40`->`>ff` range)**. Dialogs temporarily map `>02`/`>03` into
  `>b000`/`>c000`; the index reorg temporarily maps five consecutive index
  pages across `>b000`->`>f000` and restores from the shadow.
- **There is no spare window.** All eight are committed; anything that needs
  to look at other SAMS content must temporarily remap a window (as
  `_sams.idx.mapwindow.on/off` and `mem.sams.dialogs.on/off` already do).

### 2.2 The single-file state

| Structure | RAM | What it holds | Per-file today? |
| --- | --- | --- | --- |
| `edb.struct` | `>a500` (222 B used, 34 B free) | everything about *the* buffer: pointers, `lines`, `dirty`, `next_free.ptr`, ins/autoinsert, block marks, filename (80 B inline + ptr), filetype ptr, `sams.page/lopage/hipage`, lineterm, search state (`srch.*`), replace state (`rpl.*`), `locked`/`autolock`, `special.file`, view backups | it *is* the file |
| `idx.struct` | `>a600` (8 B used, ~248 B free) | `sams.page/lopage/hipage` + `booted` (global magic) | yes (except `booted`) |
| `fb.struct` | `>a300` (197 B used) | framebuffer view of the active buffer: `topline`, `row`, `column`, `vwco`, dirty flags, ruler/colorize state | view of the file |
| `fh.struct` | `>a400` (236 B used) | the file-handle for the *current operation* (PAB, callbacks, `sams.page/hipage` mirror, KB counter) | per-operation — reusable across files |
| `cmdb.struct` | `>a700` | command pane — independent of the editor buffer | no |
| `cfg.hist.struct` | `>aa00` (748 B) | history: 10 most-recent paths | no (global) |
| favorites / preview | `>fa00` / `>ff22` (SAMS `>07`) | global lists / preview state | no |

`edb.top = >c000`, `idx.top = >b000`, `edb.size = idx.size = 4096` — the
resident structs address the *currently mapped* pages, so all line access is
window-relative.

**Free RAM is the scarce resource:** ~615 B total, scattered — idx tail
(~248 B), `>ada0-adff` (~96 B), cfg tail (132 B), fb tail (59 B), edb tail
(34 B), tv tail (26 B), fh tail (20 B). A per-file struct table of 10 × ~230 B
(≈ 2.3 KB) **does not fit in RAM** — this rules out the naive "table of structs
in RAM with per-access indirection" reading of §6.6.2 (§3.1).

### 2.3 The hot path (why window state is per-file state)

Reading line N:

1. `idx.pointer.get` → `_idx.samspage.get`: index page =
   `idx.sams.lopage + N/2048`; if not already mapped, `xsams.page.set` it into
   `>b000` (tracking `idx.sams.page`, `idx.sams.hipage`, `tv.sams.b000`), read
   the slot at `@idx.top + 2*(N%2048)`.
2. Slot = `[MSB: 8-bit text page | LSB: offset×16]`; the caller (e.g.
   `edb.line.mappage`) maps that text page into `>c000` (tracking
   `tv.sams.c000`, `edb.sams.page`) and reads the line at `>c000 + LSB*16`.

So **two windows are dynamically re-mapped constantly**, and "which page is
where" is exactly the state that differs per file. The reorg drivers map five
index pages at once (`_sams.idx.mapwindow.on`, anchored at a page-aligned slot
base within the file's index) and restore all five windows from the shadow
afterwards.

### 2.4 The file lifecycle today

- **Boot**: `mem.sams.setup.stevie` (boot layout; `edb.sams.page/lopage/hipage`
  ← `>40` from the shadow) → `tv.init` → `tv.reset` → `fm.resume` (if enabled).
- **Load** (`dialog.open` → `fm.loadfile` → `fh.file.read.edb`): if
  `edb.dirty`, refuse (`outparm1`) and let the caller show `dialog.unsaved`
  (F6/SPACE proceed, ENTER save). Otherwise: clear screen, reload colorscheme,
  **`tv.reset`** (= `cmdb.init` + `edb.init` + `edb.find.init` + `idx.init` +
  `fb.init` + `errpane.init` + unlock — the buffer is *replaced*), copy the
  filename, then the record loop: read record into `edb.next_free.ptr`,
  `idx.entry.update`/`insert` per line, bump `fh.sams.hipage` at 4K boundaries,
  capacity-checked against `>ff` ("Index full." path) and `>fffe` lines.
  Every exit path ends with `mem.sams.setup.stevie` ("Restore SAMS windows") —
  **this is what resets the windows and `edb.sams.*` back to the canonical
  boot state between loads** (and what keeps `idx.init`'s lopage derivation —
  it reads `tv.sams.b000` — correct: `>20` after the reset).
- **New** (`fm.newfile`): `edb.clear.sams` (clears `lopage..hipage`
  contiguously, resets to `lopage`) + `tv.reset`.
- **Save** (`fm.savefile` → `fh.file.write.edb`): optional filename change,
  record loop out of the buffer, `edb.dirty ← 0`.
- **Insert/append file** (`fh.file.read.edb` with `fh.line ≠ >ffff`): same
  reader, inserting at a line into the *current* buffer.
- **History**: recorded by `fm.callbacks.edb` after a successful
  load/insert/save (`cfg.hist.add`, dedupe-by-move, 10 paths).
- **Quit** (`tv.quit`): far-jump to bank 7 → `mem.sams.set.legacy` → monitor.
  (Verify during M3 how the current quit flow treats a dirty buffer; the
  multi-file version must check *all* buffers — §3.8.)
- **Special files**: TI-Basic programs are uncrunched into the buffer with
  `edb.special.file` set (`tib.uncrunch.prg`), with `edb.bk.fb.topline/row`
  view backups; `fb.calc.scrrows`, `pane.errline`, `pane.vdpdump`,
  `tib.session.return` branch on the flag.
- **External programs / TI-Basic sessions**: windows are remapped (external
  `>10`->`>13` VDP copies; legacy/basic layouts), SAMS *contents* survive;
  return path is `mem.sams.set.stevie` from the `tv.sams` shadow. TI-Basic
  session dumps are hardcoded at the top of the card (`>f3`->`>fe`, scratchpad
  `>ff`) — see the verification item in §8.

### 2.5 The allocator status quo (what M0 replaces)

- Text pages: bump pointer (`edb.hipage.alloc` during edits, the loader's own
  copy during loads), never freed; `edb.clear.sams` is the only reclaim and it
  runs on *new file*, not on load.
- Index pages: fixed range `>20`->`>3f`, base = whatever `tv.sams.b000` holds
  at `idx.init` time (canonically `>20` after the boot-layout reset).
- No free-page tracking, no reuse, no per-file ranges, no coalescing.
- Contiguity assumptions that any replacement must keep honoring:
  `edb.clear.sams` iterates `lopage..hipage` as a contiguous range; the reorg
  window maps five *contiguous* pages from the file's index base; index page =
  `lopage + line/2048`.

------------------------------------------------------------------------

## 3. Design

### 3.1 Core strategy: activate-slot swap (not per-access indirection)

wip-sams-scaling.md §6.6.2 sketches "a table of structs with a current-file
pointer; every `edb.*`/`idx.*` access goes through the current base" and calls
it "the largest single refactor in the effort". Reading the code carefully,
**per-access indirection is the wrong shape here**:

- 10 × (edb 222 B + idx 6 B + view ~10 B) ≈ 2.4 KB of structs do not fit in
  the ~615 B of scattered free RAM (§2.2).
- Putting the structs in SAMS would place *every* editor access (`@edb.lines`
  is read dozens of times per keystroke path) behind a window map — the editor
  is access-heavy; that is a performance disaster, and the window budget
  (§2.1) cannot even hold ten structs.

Instead: **the resident `edb.struct`/`idx.struct`/view state stay exactly
where they are and remain the *active file's workspace*.** All the hundreds of
`@edb.*`/`@idx.*` access sites (measured: 85 `edb.block.m*`, 49 `edb.lines`,
31 `edb.dirty`, 30 `edb.locked`, ... across 114 modules) **keep
working unchanged**. Each open file additionally gets a **file control block
(FCB)** — a snapshot of that state — in a table in SAMS. Opening, closing and
switching files copy snapshots in and out of the resident structs.

This is a generalization of machinery that already exists: today's
"load a file" flow is already *deactivate current buffer (tv.reset) → reset
windows to canonical (mem.sams.setup.stevie) → initialize for the new file
(edb.init/idx.init) → map the new file's pages*. Multi-file replaces "reset to
canonical single-file state" with "activate slot N", keeping the same shape.

Trade-off to watch: with a swap design, **the set of per-file state must be
complete** — a field that is per-file but not snapshotted leaks across files.
The inventory in §3.3 is the checklist; the test plan (§7) includes a
cross-contamination case (edit both buffers, switch back and forth, verify
every observable field).

### 3.2 The file control block (FCB) table

**Layout** — one slot per file, ~256 B each (word-aligned):

| Field | Size | Notes |
| --- | --- | --- |
| `edb` snapshot | 222 B | byte image of `edb.struct`; `filename.ptr` stays valid (points at the inline 80 B buffer inside the image); ROM-string pointers (`filetype.ptr`, `txt.newfile`) are constants |
| `edb.next_free` (page, offset-in-run) | 4 B | the resident `next_free.ptr` is a `>c000`-window address — invalid across files; store offset-from-run-base, recompute on activate |
| index state: `lopage`, `hipage`, `page` | 6 B | `idx.booted` stays global (resident) |
| view state: `fb.topline`, `fb.column`, `fb.vwco` (+ cursor row/col if not derived) | ~8 B | restored on activate; full redraw follows |
| bookkeeping: slot state, text run (start, len), index run (start, len), flags (dirty snapshot, locked snapshot, special flag) | ~14 B | 16-bit page numbers per D4 (wip-sams-scaling.md §9.0) |

10 slots + a small header (count, current slot, magic) ≈ **2.6 KB — fits one
4 KB SAMS page** with room to grow.

**Slot numbering (Q10)** — slot *i* is buffer **#(i+1)**: numbers 1-10 are
derived from the slot index, fixed while the slot is occupied, assigned from
the first free slot on open (dense numbering) and released on close. Numbers
are runtime-only — SAMS is volatile, nothing persists across boots. The
active slot's number also lives in one resident RAM word (free pool `>ada4`,
next to `cfg.hist.resume`/`cfg.hist.pending`), written by activate/open/close
and read by `pane.topline` and the quit/delete messages without touching the
SAMS table on every redraw.

**Location** — a **fixed system page `>1f`**, outside the pool (§6.4 of
wip-sams-scaling.md keeps `>00`->`>1f` as the system region; `>1f` is
unassigned today — `>08`, `>09`, `>0e`, `>0f`, `>14`->`>1e` are also unused,
`>10`->`>13` are the external-program VDP copies). Rationale: the table must
exist before any allocation and be findable by every flow (dedupe on open,
quit check, switcher UI) without allocator bookkeeping. Alternative considered:
pool-allocate the table page at init — rejected as unnecessary indirection
(fixed address also survives pool exhaustion).

**Access** — the table is SAMS-resident, so reading/writing it needs a window.
No window is free (§2.1), so the table module gets a **temporary remap helper**
(`edb.table.map` / `edb.table.unmap`): map the table page into `>b000` (shadow
*not* updated — the mapping is transient), do the slot copy/walk, restore the
window from the shadow. All table consumers are flow-level (switch, open,
close, quit, switcher dialog, dedupe) — never per-keystroke — so the remap
cost (a few CRU writes) is irrelevant. This mirrors the existing
`mem.sams.dialogs.on/off` and `_sams.idx.mapwindow.on/off` pattern.

**Module** — new `edb.table.asm` (or `fm.filetable.asm`): init, slot alloc,
snapshot save/load, walk, map/unmap helper. Placement: overflow pool **bank 8
or 9** (~7.7 KB free each; the established home for new cohesive clusters —
`function-bank-overview.md` "Rebalancing tight banks"), with lean vector stubs
in the consuming banks (2: fm flows, 3: dialogs, 5: edb/find, 7: tv/reset/quit
callers). Banks 0/1/2/4/7 are TIGHT (2-218 B free) — **no new code there
without a rebalancing move first** (§9.7 standing consideration).

### 3.3 Per-file state inventory (the snapshot checklist)

Per-file (snapshotted in the FCB):

- `edb.struct` in full — it is small enough that swapping the whole struct is
  safer than swapping a subset (no "forgot a field" class of bug). Notables:
  `dirty`, `locked`, `lineterm`, `insmode`, `autoinsert`, block marks,
  filename+filetype, `srch.*` (search state travels with the buffer),
  `rpl.*` (replace state), `special.file`, `bk.fb.topline/row`.
- Index window state (`idx.sams.page/lopage/hipage`); **not** `idx.booted`
  (global: "full clear happened at least once" — stays in the resident struct).
- View state: `fb.topline`, `fb.column`, `fb.vwco` (restore previous view per
  buffer; the redraw itself is a full `fb.refresh` + colorize on activate, as
  after a load today).
- Run bookkeeping: text run, index run, next-free offset, slot state.
- `fh.sams.page/hipage` are per-*operation* mirrors — set from the active
  slot's run when a file operation starts (the loader already uses this
  pattern); not snapshotted.

Global (stay resident, not snapshotted):

- `tv.sams.*` shadow (current mapping — restored/re-pointed by activate),
  `tv.*` config, `fb` framebuffer contents + shared state (redrawn on
  activate), `cmdb` pane, `cfg.*`/history/favorites/preview, `idx.booted`,
  search **results index** (`>f100`->`>f6ff`, SAMS `>07`): one result set,
  shared — **invalidated on switch** (`edb.srch.matches ← 0`); per-file result
  caches are a noted follow-up.
- Active slot number — one resident word (`>ada4`, free pool, §3.2), written
  by activate/open/close; read by the top status line and messages.
- Clipboard (`tv.clip.*`) — buffer-independent text, unchanged.

### 3.4 Page runs per file (on top of the M0 allocator)

Each open file owns two **contiguous** runs from the pool (pool = `>20`->`>ff`,
224 pages ≈ 896 KB on a 1 MB card — the table page `>1f` is a system page and
does not shrink it):

- **Index run** — allocated at open: 1 page minimum (2048 lines), extended
  (if the next pool page is free) as the line count crosses page boundaries;
  otherwise the graceful "Index full." path (reuses today's message). The run
  stays contiguous from `lopage` so `page = lopage + line/2048` and the reorg
  window anchoring keep working unchanged.
  - *Reorg window vs small runs:* `_sams.idx.mapwindow.on` always maps five
    pages from a page-aligned base. For a file with < 5 index pages the window
    simply extends past the run into neighboring pool pages — **mapping is
    harmless** (the copy range is bounded by the file's actual slots, which
    live inside its run); no driver change needed. Verified against the chunk
    fit proof in wip-sams-scaling.md §15.1 (`cur_hi - base ≤ 10238`).
- **Text run** — allocated lazily at first record (1 page), grown per 4K
  boundary exactly like `edb.hipage.alloc` today but bounded by the run/pool;
  growth failure → the existing "Memory full" callback path
  (`fh.file.read.edb.memfull`), per file.
- **COW orphans**: as today, a grown line is appended and the old version is
  orphaned. **Nothing reclaims orphans until B3 (GC)** — with 10 files,
  orphan pressure arrives sooner than with one. v1 mitigations: close (full
  reclaim), and the "reload file from disk" action (decision Q6 — drop the
  buffer's run, re-load; discards edits). Flagged in §8.
- **Close**: `sams.free` both runs (coalescing per §6.5), clear the slot.
- Allocation policy: first-fit over the run list (§6.5); runs stay small
  (tens) because allocations are large and few.

### 3.5 The activate sequence (switch A → B)

One routine (`edb.file.activate`, bank 8/9), the generalized replacement for
"reset to canonical state":

1. Snapshot active slot A: resident `edb`/`idx`/view state → table slot A
   (table mapped temporarily); store A's current index page and text page.
2. Load slot B from the table: restore resident structs; recompute
   `next_free.ptr` from the stored offset; set `current = B` and the
   resident slot-number word (§3.2).
3. Map windows: `>b000` ← B's index current page, `>c000` ← B's text current
   page; update `tv.sams.b000/c000`, `edb.sams.page`, `idx.sams.page`.
   (Unmap the table before or after — no editor access happens in between.)
4. Restore view state (`fb.topline/column/vwco`); full redraw: `fb.refresh` +
   colorize + panes — same code path a load uses today.
5. Status/err panes: `pane.topline` (filename, dirty marker, lock),
   `pane.botline`, errpane — all read the resident structs, so they update
   automatically; verify the dirty marker and the `*` indicator.

No dirty-prompt on switch: an inactive dirty buffer is *preserved*, not
destroyed — this is the main UX win over today's "dirty blocks load". Prompts
stay on: close-with-edits, quit-with-edits, reload, and save-as over a
different name (existing flows).

**New file / first open optimization** (decision Q4): if the active buffer is
an untouched "New file" (no run allocated, not dirty), reuse its slot instead
of adding one — both for the first open (matches today's "load replaces the
empty buffer" expectation) and for ^N; otherwise take a free slot.

**`idx.init` caveat**: today `idx.init` derives `idx.sams.lopage` from
`tv.sams.b000` — correct only because the load flow resets windows to the boot
layout first. Activate must establish B's mapping (step 3) *before* any
`idx.init`-style clear runs for B, or `idx.init` must take the lopage
explicitly from the slot. Cleanest: give `sams.idx.clear`/`idx.init` an
explicit per-file lopage parameter (small resident change; bank 0/7 are tight —
stub it if needed).

### 3.6 Load / save / insert flow changes

- `fm.loadfile`: the `edb.dirty` early-exit **goes away for switching** —
  loading file B while A is dirty no longer destroys anything. New flow:
  dedupe check (open? → activate that slot) → find/reuse slot → allocate runs
  → load into the slot (below) → activate. The unsaved-changes dialog remains
  for the destructive operations only (close, quit, reload, save-as-over).
- `fh.file.read.edb`: target buffer = the new slot. Changes: capacity check
  `ci tmp1,>00ff` → per-run capacity (allocator: no room → `memfull`
  callback); `fh.sams.page/hipage` seeded from the slot's text run; the exit
  `mem.sams.setup.stevie` ("restore windows") becomes "restore windows to the
  *active slot's* mapping" (activate-style restore, not boot layout) — or is
  dropped in favor of the activate epilogue. The line cap stays `>fffe` (1-word
  slots, 32-page... per-file index run: cap = min(run pages × 2048, 65534)).
- `fh.file.write.edb`: unchanged in shape — saves the active buffer via the
  hot path; its exit window-restore gets the same treatment.
- Insert/append (`fm.insertfile`): semantics unchanged — inserts another
  file's records at a line *of the active buffer* (reads into the active
  buffer's text run). It does not create a buffer.
- `fm.savefile` / save-as: operate on the active slot; save-as writes under a
  new name and updates the slot's filename (history records it; the old name's
  buffer, if any, is unaffected).
- `fm.newfile` (decision Q4): if the active slot is an untouched "New file",
  reuse it (view reset only); otherwise free its runs (if any) and alloc
  fresh into a new slot — `tv.reset` (with the explicit-lopage fix),
  "New file".
- **Close** (new): dirty → prompt (save / discard / cancel); free runs; clear
  slot; activate a remaining slot (most-recently-used; if none left, an empty
  "New file" buffer).
- **Reload** (new, decision Q6): re-load the active buffer's disk file —
  free its runs, re-allocate, re-load; prompt first (discards edits). The
  manual reclaim path while B3 (GC) is out of scope.
- **File delete** (`dialog.file.delete` / `fm.delfile`, decision Q3): refuse
  to delete a file that is open in a buffer — check the table first, message
  names the slot ("file is open in buffer #3", Q10). "Allow and keep the
  in-memory copy" is a later option.
- **Quit**: walk the table (one temporary map), collect dirty slots; if any,
  a confirmation listing them **by slot number** ("#2 DSK1.A, #5 DSK1.B have
  unsaved changes" — new dialog strings, Q10) before `tv.quit`. Verify the
  current single-file quit behavior during M3 and keep it a superset.

### 3.7 Capacity math (the honest picture)

- Pool on a 1 MB card: `>20`->`>ff` = **224 pages ≈ 896 KB** (the system
  region `>00`->`>1f` stays outside it — locked core `>00`/`>01`, dialogs
  `>02`/`>03`, working RAM `>04`, catalog/heap `>05`->`>07`, external-program
  VDP copies `>10`->`>13`; the table takes the unused system page `>1f`).
- Per-file cost: index 2 B/line (1 page = 2048 lines = 4 KB); text = line
  bytes, 16-byte aligned (~82 B for an 80-char line → ~96 B stored), plus COW
  orphans until GC.
- Worked examples (1 MB card, no GC):
  - 10 × 1000-line 80-col files: 10 × (96 KB text... ≈ 24 pages + 1 index
    page) ≈ 250 pages — **does not fit** (pool is 224). Realistic 1 MB
    ceiling ≈ 8-9 such files, or 10 × ~900 lines, or any mix summing to ~220
    pages.
  - 10 × 200-line files: ≈ 10 × (5 pages + 1) ≈ 60 pages — comfortable.
- **10 is a slot-count cap, not a memory guarantee.** When the pool runs dry:
  loads fail with "SAMS full" (existing memfull path), edits that grow the
  buffer fail the same way instead of today's `>ff` crash. The switcher dialog
  should show free pool pages (`sams.freecnt` per §6.4) so the user sees the
  pressure.
- **Larger cards do not help yet.** Text pages must stay ≤ `>ff` because index
  slots carry an 8-bit page field (wip-sams-scaling.md §11.1); 4/16 MB cards
  only pay off after D1 (word addressing + 2-word slots). v1 multi-file is
  therefore a 1 MB-layout feature on all cards — same as today.

### 3.8 UI sketch (detail in stage M2)

- **Buffer list dialog** (new, bank 3 with the other dialogs — decision Q5):
  ten rows, one per slot, each prefixed with its number — `#1 DSK1.A *` ...
  `#10 (free)` (Q10: all ten slots shown, free ones marked, so the numbers
  are a stable reference — **superseded by §22: the row count follows
  `edb.table.limit`, a lower FILES cap shows fewer rows**); name, dirty marker (`*`), lock marker, line count;
  keys: ENTER switch, **digit keys 1-9 and 0 (= #10) jump straight to that
  slot** (in-dialog selection via the dialog's own key handler — no global
  keymap entry needed), F6/close, F9 back; footer shows free SAMS pages.
  Data comes from one temporary table map (§3.2).
- **File menu**: new "Files"/"Switch" entry + "Reload" entry (decision Q6)
  (menu line already has room? verify — `txt.info.file` is 65 chars used of
  80); the Open/Hist/Favs/Cat flows gain the dedupe behavior.
- **Keyboard**: global direct-switch keys are **not** an option as first
  drafted — every Ctrl+digit and FCTN+digit combination is already bound
  (pane focus and dialog actions in `data.keymap.actions`), and plain digits
  type text; the dialog's in-dialog digit selection (above) is the direct
  access path. A global shortcut stays a possible future refinement only if
  a free combination turns up; bank 1 keymap tables are tight (2 B) anyway.
- **Status line**: `pane.topline` shows the active filename + modified marker
  (reads resident structs) — extended with the **active slot number** in a
  fixed 3-column field at column 0 (Q10): `#1 DSK1.A...` / `#10DSK1.B...`
  (single-digit numbers space-padded), the filename starting at column 3,
  read from the resident slot word (§3.2). Placement settled in M2: the
  leading field can never collide with the search message (which replaces
  the whole line), the M1/M2 block markers (column 52+) or the line-count
  display (column 74).
- **Quit**: §3.6.

------------------------------------------------------------------------

## 4. Feature integration matrix

| Feature | Interaction | v1 behavior |
| --- | --- | --- |
| HISTORY | records successful load/save/insert per filename | unchanged; opening from the history picker dedupes (switch if already open) |
| RESUME | opens most recent history file at boot | unchanged — becomes "opens it as a slot"; multi-file session restore is out of scope (decision Q7) |
| Favorites | picker opens files | unchanged + dedupe |
| Catalog browser / `dialog.file.open` | typed/filename open | unchanged + dedupe; dirty buffer no longer blocks opening a *second* file |
| File preview (`task.file.preview`, `fh.file.read.mem` → RAM) | independent of buffers | unchanged; note: preview shows the *disk* version, possibly stale vs an open buffer — acceptable, noted |
| File delete (`fh.file.delete`) | deleting a file open in a buffer | decision Q3: refuse while open (v1), message names the slot (Q10); "allow + keep in-memory copy" is a later option |
| TI-Basic programs (`edb.special.file`, uncrunch) | special-file buffer mode | decision Q2: special file occupies a slot, flagged, hidden from the switcher; TI-Basic session flows unchanged |
| External programs / EA5 run | windows remapped, SAMS contents survive; return via `tv.sams` shadow | unchanged — shadow holds the active slot's mapping; buffers persist across sessions |
| TI-Basic session dumps | hardcoded `>f3`->`>ff` at top of card | unchanged in v1; **verification item** (§8) + §6.4 already plans pool-relative dumps — coordinate with M0 |
| Clipboard / block ops | buffer-independent / within active buffer | unchanged; cross-buffer paste out of scope |
| Search / replace | `srch.*`/`rpl.*` in `edb` (snapshotted); results index shared (`>f100`->`>f6ff`) | state per buffer ✓; results invalidated on switch (`srch.matches ← 0`); per-file caches = follow-up |
| Settings (`cfg.*`, AUTOLOCK etc.) | global options | unchanged; per-buffer `locked` snapshots with the struct; no new settings in v1 (10 = constant) |
| Lock/unlock (`edb.lock`/`unlock`) | per-buffer flag | snapshots with the struct; switcher shows the lock marker |
| Line termination / insert mode / ruler / font / colorscheme | per-buffer `lineterm` snaps with struct; ruler/font/colorscheme are global view settings | unchanged (global settings stay global) |
| bigidx (12000-line file) | one buffer can still use a 6+ page index run | supported; reorg window per §3.4 |
| SAMS4M/16M cards | boot + run unchanged | regression-tested (sams.test.cjs pattern) with 2+ files open |

------------------------------------------------------------------------

## 5. Staging

Standing process for every stage (wip-sams-scaling.md §9.7 + building.md):
`gen_vectors.py check` + `generate` after registry changes, `bank_report.py`
before/after (banks 0/1/2/4/7 are TIGHT), full suite **141 cases × 4 VDP
modes** green, docs updated at stage end (`memory-map.md`, `sams.md`,
`function-table.md`, `code-map.md`, `function-bank-overview.md`).

**M0 — prerequisite: the run-list allocator (wip-sams-scaling.md §13.4) —
LANDED, see §11.1 for what shipped and the deviations from the sketch
below.** Pool init over `>20`->`>ff` + table page `>1f` reservation;
`sams.pool.init/alloc/free/freecnt` (bank 6 or pool bank); wire
`edb.hipage.alloc` + the loader's bump logic + `edb.clear.sams` + index range
management onto the pool (sequential/contiguous behavior first, free+coalesce
ready but unused); TI-Basic dump pages pool-relative **or** explicitly deferred
(§8 verification item). Accept: suite green, behavior-preserving on 1 MB,
`freecnt` visible (debug peek or status line), SAMS4M/16M boot unchanged.
*This stage is the bulk of the risk and is already designed — §13.3.*

**M1 — file table + activate core (no UI yet).** Refined by the §11.2
design analysis (per-file blocks + resident bound check — decision B).
`edb.table.asm` (bank 8/9 +
stubs): slot alloc/free, snapshot save/load, map/unmap helper;
`edb.file.activate` (§3.5); `fm.loadfile`/`fm.newfile` reworked onto
slots+runs; close (programmatic — no dialog yet); dedupe-on-open in the fm
flows; quit check walks the table. Accept: two files can be opened, switched
between (via a temporary debug hook or the simplest UI), edits preserved,
runs reclaimed on close; suite green.

**M2 — UI.** Buffer list dialog + File menu entry + free page count;
slot numbers #1-#10 in the dialog, the top status line and messages (Q10);
digit-key jump in the dialog; dirty markers/lock markers in the list;
quit-with-N-dirty confirmation (numbered list); `idx.init` explicit-lopage
cleanup. Accept: a user can open, switch (dialog + digit jump), close and
quit through the menus alone; slot numbers visible everywhere a buffer is
referenced; suite green.

**M3 — integration & edge flows.** History/favorites/catalog dedupe paths;
preview-vs-buffer note; delete refusal (decision Q3); special-file slot
approach (decision Q2) implemented; external-program/TI-Basic round-trips
with buffers open; save-as; insert/append unchanged-behavior verification.
Accept: integration cases green; suite green.

**M4 — hardening.** Memory-exhaustion behavior (load fail, grow fail,
switcher shows pressure); "reload file" action (decision Q6); stress:
10 mixed-size files, big file + small files, orphan pressure observation;
final docs; version bump to 2.3.0 + multi-file section in the user manual
(decision Q9, via the user-manual skill). Accept: full suite × 4 modes, new
multi-file case file green, bank report clean.

Per decision Q1, the build order around this feature is **A (M0) → B1
(M1-M4) → I1 → B2 → B3** — the index redesign follows multi-file; undo and GC
still land on the new index (wip-sams-scaling.md §9.8 update note).

------------------------------------------------------------------------

## 6. Bank & RAM budget

- **RAM**: v1 adds **no standing resident RAM** — the table lives in SAMS
  (`>1f`); resident structs keep their addresses and sizes; `idx.struct` may
  grow a couple of words for the explicit-lopage parameter (it has ~248 B
  free). Free-RAM pool (~615 B scattered) is untouched.
- **ROM/banks**: new clusters go to the overflow pool (banks 8/9, ~7.7 KB
  free each) per the rebalancing playbook: `edb.table`/`edb.file.activate`
  (bank 8), buffer-list dialog (bank 3, 1042 B free — verify; else bank 9
  with stubs), menu/keymap entries (bank 1 is at 2 B — any addition needs a
  rebalancing move first, or the keymap entry rides an existing action),
  loader/fm changes (banks 2/5 — small deltas; bank 2 has 218 B).
  Vector slots: new entries in `build/vector-registry.txt`, regenerated via
  `gen_vectors.py`.
- **SAMS**: one page for the table — the unused system page `>1f`; the pool
  (`>20`->`>ff`, 224 pages on 1 MB) is unchanged.

------------------------------------------------------------------------

## 7. Test plan

Harness (`tests/harness/`):

- `machine.openFile`/`saveFile` exist; add `switchFile(name)` (drives the
  buffer-list dialog or the chosen key), `fileList()` (reads the table page —
  needs a SAMS read helper: map `>1f` into a window via a test hook, or assert
  through the UI only), `closeFile(name)`, `freePages()`.
- `machine.fileState()` peeks the resident structs — keeps working (they are
  the active buffer); extend with the table page once the helper exists.

New case file `tests/cases/multifile.test.cjs`:

1. Open A, edit, open B (dirty A no longer blocks), verify B loads; switch
   back to A — content + dirty marker + view position preserved.
2. Cross-contamination sweep: set every observable per-file field
   (lineterm, lock, insmode, block mark, search string, filename) in A and B,
   switch, assert no leakage (§3.1's risk, tested).
3. Close a clean file → pool `freecnt` rises; close a dirty file → prompt;
   discard → reclaimed.
4. Dedupe: open A, open A again from the catalog/history/favorites paths →
   switches to the same slot (single entry in the list).
5. 10-slot cap: 11th open refused gracefully.
6. Memory pressure: fill the pool with small files → load fails with the
   memfull message, no crash; grow a buffer past its run → same.
7. bigidx interaction: a 12000-line file (reuse bigidx's image pattern) + a
   small file open simultaneously; reorg in the big file while the small one
   is resident; switch round-trip.
8. Quit with two dirty buffers → confirmation; save/discard paths.
9. SAMS4M/SAMS16M boot with two files open (sams.test.cjs pattern).
10. RESUME/HISTORY regression: resume still opens the most recent file;
    history dedupe-by-move still works with buffers open.
11. Slot indicators (Q10): open three files — the dialog shows #1-#3
    occupied and #4-#10 free; digit keys jump to the right buffer (0 = #10);
    the top line shows the active "(#n)"; the delete-refusal message names
    the slot; the quit confirmation lists dirty buffers by number.

Regression: all 141 existing cases × 4 modes after every stage — the swap
machinery must be transparent to single-file flows (they exercise it on
every load).

------------------------------------------------------------------------

## 8. Risks

1. **M0 is the real gate.** Multi-file cannot land before the allocator; M0
   itself touches every SAMS page access (edb, idx, layout, dumps) — the
   wip-sams-scaling.md staging (§13.4) is the mitigation. If M0 slips, nothing
   here moves.
2. **Snapshot completeness** — the swap design's one structural risk (§3.1):
   a missed per-file field leaks across files. Mitigation: §3.3 inventory as
   the checklist + the cross-contamination test (case 2).
3. **Orphan pressure without GC.** Ten COW-editing buffers grow monotonically
   until the pool dries; B3 (GC) stays out of scope (decision Q8). Mitigations:
   close + reload reclaim (decision Q6), freecnt display.
4. **TI-Basic dump pages vs editor range.** Dumps are hardcoded `>f3`->`>ff`,
   which overlaps the editor range `>40`->`>ff` *on paper*; how today's Stevie
   avoids the collision is unverified (dumps may only exist while a session is
   parked, or the ranges may be managed somewhere not yet read). Multi-file
   raises editor-range pressure. **Verify during M0**; §6.4 already plans
   pool-relative dumps — if the verification shows real overlap, pool-relative
   dumps move into M0.
5. **Bank headroom.** Banks 0/1/2/4/7 run at 97-100% fill; any hot-path
   change there needs a rebalancing move first (playbook exists). The plan
   keeps new code in banks 3/8/9 + small deltas in 2/5.
6. **Window-shadow consistency during activate/switch.** The table remap and
   the page remaps must leave `tv.sams.*` consistent with reality at every
   exit path (including error paths mid-switch). Mitigation: single
   activate routine with one epilogue; dialog/reorg restore paths already
   proven (`mapwindow.off`, `dialogs.off`).
7. **`idx.init` lopage derivation** (tv.sams.b000) silently breaks if activate
   ordering regresses — the explicit-lopage change (M2) removes the hidden
   coupling; until then it is a tested invariant.
8. **Special-file/TI-Basic flows** are the least-understood corner (§4) —
   isolated in M3; decision Q2 (slot, flagged, hidden) settled.

------------------------------------------------------------------------

## 9. Decisions (user)

The nine questions below were put to the user, who **adopted the plan's
recommendations for all of them**; Q10 followed as a user request and is
adopted as specified. Recorded here so this document stands alone; Q1 is
additionally written back into wip-sams-scaling.md §9.8.

| # | Question | Decision | Lands in |
| --- | --- | --- | --- |
| Q1 | Sequencing vs Order X | **A2 → B1 → I1 → B2 → B3 → D** — multi-file follows the allocator directly; the index redesign (I1) follows B1; undo (B2) — the phase with real rework exposure — still lands after I1. B1 stays index-agnostic by keeping per-file index state opaque (§3.1). | §0, §5, wip-sams-scaling.md §9.8 |
| Q2 | Special files (TI-Basic programs) | **Table slot with a "special" flag, hidden from the switcher** — uniform machinery; TI-Basic session flows unchanged. | §3.2, §4, M3 |
| Q3 | Deleting a file open in a buffer | **Refuse while open** (v1) — `dialog.file.delete`/`fm.delfile` check the table first; "allow + keep in-memory copy" is a later option. | §3.6, §4, M3 |
| Q4 | "New file" (^N) UX | **Reuse the active slot when it is an untouched "New file"** (no run allocated, not dirty); otherwise take a free slot. | §3.5, §3.6, M1 |
| Q5 | Switcher UI | **Buffer-list dialog** (name, dirty/lock markers, line count, free SAMS pages) — matches the existing dialog idiom across all VDP modes; direct switch keys remain an optional refinement. | §3.8, M2 |
| Q6 | "Reload file from disk" | **Yes, in v1** — manual reclaim of a buffer's runs while B3 (GC) is out; prompt first (discards edits). | §1, §3.6, §3.8, M4 |
| Q7 | RESUME scope | **Most recent file only (as today)** — multi-file session restore (session file + run re-allocation at boot) is a later feature. | §1, §4 |
| Q8 | GC (B3) pull-forward | **No — B3 stays after B1**, as planned; orphan pressure is mitigated by close + reload (Q6) and the freecnt display. | §1, §8 |
| Q9 | Version/release | **2.3.0 on merge**, plus a **multi-file section in the user manual** (user-manual skill) at M4. | §5 M4 |
| Q10 | Slot-number indicator (user follow-up) | **#1-#10 as in-memory file indicators**: every buffer lives in a numbered slot (index+1, first-free assignment, runtime-only); numbers shown in the buffer dialog (all ten rows, free marked; superseded — §22 trims the row count to the FILES cap), the top status line and messages (quit, delete refusal); digit keys in the dialog jump straight to a slot — global Ctrl/Function+digit shortcuts are unavailable (all combinations already bound, §3.8). | §1, §3.2, §3.3, §3.5, §3.6, §3.8, §4, §5 M2, §7 |

------------------------------------------------------------------------

## 10. Relation to wip-sams-scaling.md

This document is the **B1 design** of wip-sams-scaling.md §9.4, expanded to
implementation depth, plus the M0 prerequisite (A2, §13.3-13.4) and the
integration analysis the scaling doc did not cover (RESUME/HISTORY/favorites/
preview/TI-Basic/quit). Where the two documents touch the same ground
(allocator design, ordering), wip-sams-scaling.md remains the source of truth
for the allocator itself; this file owns multi-file. The Q1 sequencing
decision is recorded there (§9.8 update note); Q2-Q9 are multi-file-local and
live in §9 above.
------------------------------------------------------------------------

## 11. Progress

### 11.1 M0 — run-list allocator: LANDED (branch `multi-file-buffer`)

What shipped:

- **`src/modules/sams.pool.asm`** (new, bank 6) — the pool core:
  `_sams.pool.sync` (rebuilds the free run from the current buffer state),
  `sams.pool.alloc` (first fit + split; advances `@edb.sams.hipage` to the
  allocated page), `sams.pool.free` (prefix-merge coalesce; crashes on
  invariant violations instead of mis-managing pages), `sams.pool.freecnt`
  (resyncs, so always fresh). Vector slots 26-28; stubs in bank 2 (the
  loader) and bank 5 (`edb.clear.sams`).
- **Pool struct** at `>a608` — the idx.struct tail (verified unused;
  `idx.free` moved to `>a62c`): `runcnt`, `free.cnt`, `runs[8]` (start,len),
  16-bit page numbers (D4). No init/valid marker: sync rebuilds the struct
  before any read, so its content before the first operation is simply
  irrelevant — which is also why there is no boot-order coupling.
- **M0 geometry**: the pool is the editor range `>41->ff` (191 pages).
  Page `>40` is the buffer's fixed base page — the boot layout maps it and
  the loader/pack paths write into it without allocating, so it is never
  pool-managed. The index range `>20->3f` stays statically reserved; M1
  reconfigures the pool for the shared `>20->ff` range with per-file runs.
- **Wiring**: `fh.file.read.edb` growpage → `sams.pool.alloc` (the old
  `ci tmp1,>00ff` capacity check folds into pool exhaustion — the "Memory
  full" trigger point is unchanged); `edb.clear.sams` →
  `sams.pool.free(>41, hipage->40)` before the boundary reset.
- **The resident path is untouched**: `edb.hipage.alloc` keeps its bump
  pointer. Bank 1 has no room for a stub (2-12 B free), and the resync
  absorbs the resident bump — every pool operation rebuilds the run from
  `@edb.sams.hipage` first. The resync is the M0 consistency adapter; M1
  drops it when per-file runs make the struct authoritative. (At that
  point the bank-1 question resurfaces in the M1 context — flagged there.)
- **Tests**: `tests/cases/pool.test.cjs` (4 cases × 4 modes): load
  allocates consistently (invariants: one run, run.len == freecnt,
  run.start == hipage+1, freecnt == >ff - hipage); new file restores the
  full pool; reload reuses the same pages; and a `poke16`-simulated
  resident bump (buffer grown without the pool) is absorbed by the resync —
  the consistency mechanism, tested deterministically.

Deviations from the original M0 sketch (§5) and why:

1. **No `sams.pool.init`, no table page `>1f` yet.** Sync makes the pool
   self-initializing (no boot-path change — bank 1 has no room for one);
   the table page arrives with M1's file table, where it is needed.
2. **Index range statically reserved, not pool-wired.** On-demand per-page
   index allocation would touch the Phase-1 clear logic (`idx.init` /
   `sams.idx.clear` — hard-won §15.2 behaviour: boot-full/lazy split,
   shadow-table restore); M1 reworks the idx flow anyway (explicit
   per-file lopage), so per-file index runs land there instead.
3. **Resident `edb.hipage.alloc` kept, pool wired around it (resync).**
   The alternatives all needed bank-0/bank-1 bytes that do not exist
   (76 B / 2-12 B free): an inline alloc in resident code, a boot-time
   init copier, or a bank-1 stub for the pack path. The resync adapter
   costs nothing where it matters and is provably consistent (pool tests).
4. **TI-Basic dump pages: verified overlapping, deferred with a plan.**
   The session dumps (`>f3`->`>f7` + `>ff`) do overlap the editor range
   `>40->ff`; the trigger is narrow (buffer past ~page `>f2` — a
   ~7600-line 80-col file — plus a parked session). The dump region's page
   usage is tangled (auxiliary backups at `>f700` sit inside session 2's
   VRAM range `>f7`->`>fa`), so reserving it cleanly means untangling that
   first. M0 preserves behaviour exactly (the pool ends at `>ff`); the fix
   (reserve `>f3`->`>ff` from the pool, or pool-relative dumps) is
   scheduled with M1's pool rework.

Accept status: **suite green — 145 cases × 4 modes, 0 failures** (141
existing + 4 new; the 1 skip outside 3080 is the usual mode-specific
skip). Behaviour preserved on 1 MB (the existing suite is the evidence —
including the deliberate keep of the load-accumulation quirk: consecutive
loads grow from the previous top; per-file runs in M1 end it). `freecnt`
visible (peek `>a60a`, or the `sams.pool.freecnt` routine — M2's switcher
uses it). SAMS4M/16M boot unchanged (sams.test.cjs green in the suite).
Bank impact: pool core + stubs + wiring cost ~390 B across banks 6/2/5;
banks 0/1/7 untouched (the resident path was deliberately left alone).

### 11.2 M1 — design analysis: the resident-bump tension (decision-ready)

M1 is the largest stage (file table + activate + load rework + close +
dedupe + quit + pool reconfig). Before any code, one structural question
has to be settled, because it shapes the whole stage.

**The tension.** M0 keeps the resident growth path (`edb.hipage.alloc`,
RAM; its hot caller `edb.line.pack.fb` lives in bank 1) on its bump
pointer, and the pool stays consistent through *resync*: every pool
operation rebuilds the free run from `@edb.sams.hipage` first. That works
for one buffer whose top is a single word. It does **not** extend to ten
files: with per-file text runs, the pool must never hand out a page the
resident bump might still grow into, and the resident bump cannot consult
the pool — bank 1 has 2-12 B free (no room for a stub) and the resident
region has 76 B (no room for inline pool logic). M1 has to break this tie
deliberately; the resync adapter is M0-only scaffolding.

**Options considered.**

- **A — bank-1/0 rebalance + pool-managed growth.** Move a cohesive
  cluster out of bank 1 (playbook: an `edk.*` handler → bank 9) to free
  ~30-70 B, route the pack-path growth through a bank-6/8 driver via a
  stub, and let every growth go through the pool. *Cost:* the rebalance is
  the riskiest kind of change here (a bank move once caused 69
  regressions); the allocator also needs a contiguous-run **extend**
  operation (first-fit alone can return a page that is not adjacent to a
  run's end). *Upside:* no per-file size caps — a file grows until the
  pool is exhausted, exactly like today.
- **B — per-file blocks + a resident bound check (chosen).** Each file's
  text is a contiguous **block** allocated when the file is opened/loaded
  (bank code — it has room). The resident bump stays, but is **bounded by
  the block's end page**, cached in a couple of resident RAM words (idx
  tail / `>ada0` pool): `edb.hipage.alloc` gains a ~10 B bound check
  (fits the 76 B resident headroom) and never grows past the block. On
  exhaustion it takes the existing crash path — which is *today's* behavior
  for a pathological buffer (past `>ff` the xsams assert crashes), so the
  exhaustion UX is unchanged, not new. No bank-1 bytes, no rebalance, no
  resident pool access.

**Decision: B.** It dissolves the bank-1 problem without touching bank 1,
keeps every exhaustion path consistent with today's behavior, and the only
new cost — a per-file size cap — is inherent to "10 files in 896 KB"
regardless of mechanism (the pool simply has to be shared). Option A stays
on the table if the caps prove too tight in practice; B does not foreclose
it (the pool and the table are the same either way).

**Block lifecycle (B).**

1. *Open:* allocate a provisional text block (a few pages) + a 1-page
   index run from the pool (first fit, contiguous).
2. *Load:* the loader grows the text into the block; if the file outgrows
   it mid-load, the loader (bank code) extends the block — contiguous
   extend if the next pool page is free, else a further first-fit run.
   At EOF the index run is right-sized to `ceil(lines/2048)` + slack (the
   line count is known then); unused text headroom is kept as edit slack.
3. *Edit:* the resident bump grows the text within the block (bound
   check); index page activation (`_idx.samspage.get`, resident) is
   bounded by the index run's end (~10 B resident check, same 76 B budget).
   Exhaustion on either path → the existing crash/"Index full" behavior.
4. *Close / reload (Q6):* free the block + index run back to the pool
   (coalesce), clear the slot.

**Pool reconfig (with B).** The pool becomes the shared range
`>20->f2` (211 pages): the index range is no longer statically reserved
(per-file index runs), and **`>f3->ff` is reserved** for the TI-Basic dump
region — reserving it (rather than untangling the dumps' page usage, §11.1
deviation 4) keeps the pool from ever handing out a dump page, which is
the safe half of that problem; pool-relative dumps remain a later option.
The `>1f` table page stays outside the pool (below `>20`). The M0 resync
adapter and `sams.pool.alloc`'s hipage side effect go away with B: the
pool struct becomes authoritative (real multi-run state), and the
resident paths only ever bump within a cached block.

**Allocator additions B needs.** A contiguous *extend* (give me the page
after `run_end` if it is free, else fail) for block/index growth, and
first-fit *alloc* unchanged. Both live in bank 6; the resident bound checks
read the cached block ends, not the pool.

**M1 work breakdown (each step ends with the full suite green × 4 modes).
**

1. Pool shrink + dump reservation — **LANDED (loader path)**: the pool
   ends at `>f2` instead of `>ff` (reserve `>f3->ff` for the TI-Basic dump
   region — §11.1 deviation 4). The pool no longer hands dump pages to the
   editor, so the **loader** (the main path that places big buffers) can no
   longer put the editor buffer on top of a parked session's dumps; editor
   capacity 191 → 178 pages and the "Memory full" trigger moves from `>ff`
   to `>f2`. *Residual:* the resident edit path (`edb.hipage.alloc`) has no
   bound yet and can still (narrowly — many overflow edits on a ~178-page
   file) grow into `>f3->ff`; step 3's resident bound check closes that.
   Index stays statically reserved; the contiguous `extend` operation lands
   with step 4, its first consumer.
2. `edb.table.asm` (bank 8/9 + stubs): table page `>1f`, slot
   alloc/free, FCB snapshot save/load (the §3.3 inventory), map/unmap
   helper.
3. Resident bound checks: `edb.hipage.alloc` (text block end) and
   `_idx.samspage.get` (index run end), cached block ends in resident RAM;
   suite green (single-file behavior unchanged — the block covers the
   whole editor range as today).
4. The coupled core: shared pool `>20->f2` (index no longer statically
   reserved), per-file index runs + text blocks, `edb.file.activate` (§3.5),
   `fm.loadfile`/`fm.newfile` onto slots+blocks, drop the resync adapter
   and the alloc hipage side effect. (Steps 2-3 land ahead of this as
   green, tested pieces; this step wires them together.)
5. Close (programmatic), dedupe-on-open, quit check walks the table.
6. Docs (memory-map/sams/function-table/code-map) + the TI-Basic dump
   reservation verified against a parked session.

**Open risks.** (i) The per-file text cap is a real UX change for huge
files when many are open — the switcher (M2) should show free pages and
per-file usage; if it bites, option A is the escape. (ii) Fragmentation:
blocks are allocated/freed at file granularity — long sessions could
fragment the pool and fail an *extend* that a compactor would satisfy;
B3 (GC/compaction) is the eventual answer, and reload/close are the v1
mitigations. (iii) The resident bound checks eat into the same 76 B
budget — measured, not assumed (bank report after step 3).

### 11.3 M1 step 2 — FCB table foundation: LANDED (branch `multi-file-buffer`)

`edb.table.asm` (bank 8, vector slots 2-5) — the per-file file-control-block
table the multi-file buffer snapshots into (design §3.2). Dead code until
step 4 wires the activate/load rework; it lands green as an isolated piece,
per the work-breakdown rule (each step ends with the suite green × 4 modes).

**Layout.** SAMS page `>1f` (outside the pool, which starts at `>20`): an
8-byte header (magic `>5a73` / count / cur) + 10 × 256-byte slots; slot *i*
is buffer #(i+1) (Q10), runtime-only. Each slot: a 222-byte byte image of
`edb.struct` (carries `next_free`, `sams.page/lopage/hipage`, `dirty`,
`locked`, `special.file`, the inline filename buffer), plus `idx.sams.*`
(3 words), the fb view state (`topline/column/vwco`), the text-block end
(`txend`, for step 3's bound check), and page-run bookkeeping (`txstart/
txlen`, `ixstart/ixlen`, written once at open). dirty/locked/special are
*not* mirrored — they live inside the snapshot (read them at slot+offset).

**Access discipline.** The table is a SAMS page, so its fields are
window-relative offsets from `>b000`, not CPU addresses (the first equate
draft got this wrong — the assembler caught it). Every entry remaps the
`>b000` index window to `>1f` (`_edb.table.enter`), operates, then restores
`>b000` from the `tv.sams.b000` shadow (`_edb.table.exit`) — the reorg
window discipline. The header is lazily magic-initialized (no boot-order
coupling, no bank-1 change). Table ops are flow-level and must not run
under a SAMS dialog (a remap + shadow restore would clobber the dialog's
`>b000`); M1 callers satisfy this, and the M2 switcher must close before
it switches.

**Routines.** `alloc` (first-free, dense numbering; marks state, bumps
count), `free` (clears state, decrements, deactivates `cur` if it was the
active slot), `save` (resident → slot: the 222 B image + idx/view/txend),
`load` (slot → resident, sets `cur` and the resident slot-number word
`edb.slot.num` at `>ada4`). The enter/exit helpers save r11 around their
`xsams.page.set` calls (a bare BL would clobber the caller's return address).

**State.** Full suite 145/145 × 4 modes — dead code, no behavior change
(the 3 skips outside 3080 are the known picker-layout cases). `gen_vectors`
check passes. Bank 8 grew ~610 B (7132 B spare). Stubs + callers land with
step 4; the reference docs (memory-map `>1f`, function-table slots) follow
with step 6, once the table is live.

### 11.4 M1 step 3 — resident text bound: LANDED (index bound deferred to step 4)

`edb.hipage.alloc` (resident) now bounds the bump: before a page bump
commits, the new `hipage` is checked against `sams.pool.last` (>f3); growing
past the last text page (>f2) into the TI-Basic dump region takes the
(previously unreachable) `edb.hipage.alloc.crash` path. This closes step 1's
narrow residual - the loader was pool-bounded, but resident editing could
still creep into `>f3->ff` on a ~178-page file. The check sits before any BL
in the call (so r11 still holds the caller address the crash path saves) and
lives in the relocated resident region (>37f6) - per-bank ROM headroom is
unchanged (banks 1/4/7 identical to before). In the single-file model the
"block" is the whole editor range, so the bound is the pool end; step 4
caches a per-file block end in a resident word and bounds against that.

The index-run bound (`_idx.samspage.get`) is deferred to step 4: it cannot
fire in the single-file model (32 index pages = the 65536-line maximum) and
its bound becomes per-file with step 4's index runs - cleaner to introduce
it there than rework it now.

**State.** Suite 145/145 × 4 modes - behavior-preserving (the bound only
fires at the pool edge; the huge-buffer cases confirm no premature firing).

### 11.5 M1 step 4A — single-file on the bitmap pool: LANDED

The M0 run-list allocator is replaced by the byte-per-page free bitmap
(§12.1). `sams.pool.asm` (bank 6) now exposes `alloc` / `free` / `extend`
(new, vector slot 29) / `freecnt` / `init` (new) over a 211-byte bitmap at
`>a60a`; the run list, its sorted-run invariant and the `runmax` ceiling are
gone. `sams.pool.init` seeds the boot state from `sams.idx.clear`'s
first-call-after-power-on branch (same bank - a direct `bl`, no stub): the
index range `>20->3f` stays **statically reserved** (32 pages, M0 semantics)
and slot 0's text base `>40` is allocated, leaving `free.cnt = 178` (the M0
`POOL_FULL`). `sams.pool.free` counts only pages that were actually marked,
so `free.cnt` stays exact even though the resident bump consumes pages
without marking them (4A single-file model - nothing else allocates them).
The loader (`fh.file.read.edb`) grows the text run through `sams.pool.extend`
instead of `alloc`; a new `_fh.file.read.edb.abort` helper returns the partial
pages on the memory-full / interrupt / I/O-error paths. `edb.clear.sams`
frees the whole text run and resets the resident bound words. The resident
segment is **unchanged** (see the bin-packing constraint below), so per-bank
ROM headroom is untouched.

**Two loader bugs found and fixed during validation** (both in the new abort
helper, both caught by the suite): (1) the helper was inserted into the EOF
callback's fall-through path, so a successful load ran it and then `b *r11`
looped forever - the editor froze after every load; (2) the helper relied on
`r11` surviving its `bl @mem.sams.setup.stevie`, but `bl` reloads `r11`, so
the abort paths looped on themselves - fixed with a proper `r11` save/restore
frame. The helper now lives at the end of the module, out of the fall-through.

**Bank-0 8K bin-packing constraint (critical for any future resident code).**
Bank 0's 8K cartridge image holds `[boot stub: 226 B][xorg >2000 resident
segment][vectors @>7F8A + data$ + vdpmodes: ~174 B]`; the resident segment
must therefore end at or below **>3E70** or it overwrites the vector table in
the image (the cart then crashes at boot with a corrupt `vec.N`). The committed
build sits at exactly **>3E70 - zero headroom**. The `.ifge $, >4000` assert
in `stevie_b0.asm` checks the wrong limit. This is why 4A keeps the resident
segment byte-identical: per-page bitmap marking in the resident bump /
`_idx.samspage.get` does **not** fit, and is deferred to 4B (where the bitmap
is rebuilt from the FCB run table on activate - bank 8/9 code, no resident
cost). The `edb.block.end` / `idx.run.end` bound words are seeded and reset
but not yet read in 4A.

**State.** Suite 146/146 × 3080, 145 pass + 1 known skip × 2480/4880/6080
(the pool cases were rewritten for the bitmap: boot seed, load marks the run,
new file restores 178 free, reload reuses pages, and a bump-grown buffer is
handled exactly by the next free). Bank 0 / bank 1 binaries byte-identical to
before; banks 2/5/6 carry the change.

### 11.6 M1 step 4B.1 — activate machinery + bitmap rebuild: LANDED (dormant)

The bank-8 half of 4B lands as a **dormant prerequisite**: the machinery is
built, linked and vector-registered, but no flow calls it yet, so single-file
behaviour is byte-for-byte unchanged. New module `edb.file.asm` (bank 8) adds:

- `edb.file.activate` (bank 8 **vector slot 6**) — the §3.5 swap minus the
  redraw: `edb.table.save(cur)` → `edb.table.load(target)` →
  `_edb.file.rebuild` → window remap (`>b000` ← `idx.sams.page`, `>c000` ←
  `edb.sams.page`, both shadows synced so the next `_edb.table.exit` restores
  the *new* index page). The target slot rides in `tmp4` (which
  `_edb.table.enter/exit` and `save/load` never touch — they clobber only
  tmp0-3) and the active index travels through `@parm1` (RAM) across the
  enter/exit pair.
- `_edb.file.rebuild` — clears the 211-byte bitmap, walks the ten slots, and
  marks each in-use slot's text run `[txstart, txstart+txlen-1]` + used extent
  `[txstart, txend]` and index run `[ixstart, ixstart+ixlen-1]` + used extent
  `[ixstart, idxhi]`, then recomputes `free.cnt = count - marked`. The slot
  pointer lives on the stack across `_edb.file.mark` (which clobbers every
  tmp). Marking is idempotent and an inverted/empty range (`end < start`, e.g.
  an uninitialised used extent of 0) is skipped, so the used extents may be
  passed unconditionally.
- `_edb.file.mark` — stores `>0100` over `bitmap[start-base .. end-base]`
  (the sams.pool high-byte MOVB convention).

`edb.table`'s lazy init now **seeds slot 0 as the boot buffer** so the table
is not empty at first access: `state =>ffff`, `txstart =>40 / txlen 1 / txend
=>40`, `ixstart =>20 / ixlen 32 / idxhi =>20`, `count 1`, `cur 0`. The records
mirror the 4A bitmap seed exactly, so a rebuild reproduces the 33-page state
(`free.cnt = 178`); `txend`/`idxhi` are seeded too because rebuild reads them
and a 0 would mark a bogus range. **4B.2 replaces the 32-page index
reservation with a per-file run** and shrinks these (and `sams.pool.init`'s
seed) to match.

**Redraw via a bank-8 stub — 4B.2a LANDED.** `fb.restore` lives in bank 4.
The generator only emitted stubs for banks 1-7 (the 8-f stub files were empty
placeholders), so `STUB_BANKS` now includes bank 8 and a new `@stubs bank8`
registry section generates `rom.stubs.bank8.asm` (which `stevie_b8.asm` now
copies in place of the shared empty `banka.asm`): a `fb.restore` stub plus the
shared bank-4 tail-jump helper. `edb.file.activate` therefore completes the
full §3.5 sequence — after the window remap it sets `@parm1` to the cursor
(RAM survives the farjump) and `bl @fb.restore`, so activate is self-contained.
Banks 9-f keep the empty `banka.asm`/`bank<X>.asm` placeholders until they
need stubs.

**State.** Still dormant — nothing calls `activate` (vec.6 is registered but
no flow jumps to it) and the lazy-init seed only fires on the first table
access, which never happens yet. Suite green × 4 with zero behaviour change:
146/146 × 3080, 145 pass + 1 known skip × 2480/4880/6080. `gen_vectors check`
+ `check_structs` green; `vec.6` resolves to `edb.file.activate` and activate's
`bl @fb.restore` resolves to the bank-8 stub (>6542 in the 3080 build). Bank 8
free space 6642 B (was 7130 at 4A; the module, the larger seed and the stub
cost ~490 B); banks 0/1/2/4/7 unchanged (66/2/124/24/142).

**Next — 4B.2b (the vertical-slice wiring).** Wire `fm.loadfile`
(dedupe → Q4 slot → run alloc → activate → load → save). That needs bank-2
stubs for `edb.file.activate` / `edb.table.*` (registry `@stubs bank2`) and
the bank-2 delta kept inside its 124 B (the slot-prepare logic belongs in
bank 8/9). Switch the index to per-file runs (shrink slot 0's `ixlen` and
`sams.pool.init`'s seed; `_idx.samspage.get`'s bound → the active slot's
index-run end with a graceful "Index full." - via a resident word activate
writes, not resident code growth, per the §11.5 bin-packing constraint).
`fm.newfile` Q4, `edb.clear.sams` freeing text **and** index runs,
close/dedup/quit (step 5), and `tests/cases/multifile.test.cjs`.

### 11.7 M1 step 4B.2b-1 — per-file index seed: LANDED

First increment of the 4B.2b wiring: the boot state moves from the 4A
static index reservation to the per-file run model (§12.5 / §12.7).
`sams.pool.init` now marks just two pages - slot 0's index base `>20`
(bitmap[0]) and text base `>40` (bitmap[32]) - leaving `free.cnt = 209`
(was 178). Slot 0's FCB run record follows: `ixlen` 32 → 1, so a rebuild
reproduces the two-page seed exactly. The index range `>21->3f` is no
longer reserved; in single-file it stays safe because nothing calls
`sams.pool.alloc` (the loader grows the text run through `extend`, which
only ever takes pages above `>40`, and there is no `sams.pool.alloc`
stub in any bank). `edb.clear.sams` needs no change yet - it frees text
`>41..hipage` and keeps the base, which stays consistent with the
two-page seed; freeing per-file *index* runs (§12.6) arrives with the
multi-file wiring. `pool.test.cjs` follows the new numbers
(`POOL_FULL = 209`, `IX_LAST = >20`). Suite green × 4: 146/146 × 3080,
145 pass + 1 known skip × 2480/4880/6080. Bank 6 free 3340 B (the seed
code shrank); banks 0/1/2/8 unchanged.

**4B.2b remaining** (one coupled effort, committed at green boundaries):
the bank-8 slot-prepare helper (dedupe → Q4 slot → `sams.pool.alloc` text
+ index runs → init → activate) and its stubs; index-run *growth* (the
loader `extend`s the index run and maintains `ixlen`) plus the resident
bound via `idx.run.end`; the `fm.loadfile` rewire; `fm.newfile` Q4;
`edb.clear.sams` freeing text **and** index runs; and
`multifile.test.cjs`.

### 11.8 M1 step 4B.2b-2..5 — the prepare machinery: LANDED (dormant)

Increments 2-4 landed first (their commit messages carry the detail):
the FILES runtime cap (`edb.table.limit`, boot default 10, the
table sized for `edb.table.max` = 10 slots), the dedupe lookup building
blocks (`_edb.file.eqname` / `_edb.file.find`, bank 8), and the bank-8
stubs `edb.file.prepare` needs (`sams.pool.alloc` vec.26, `sams.pool.free`
vec.27, `tv.reset` vec.7 — the `@stubs bank8` registry section generates
`rom.stubs.bank8.asm`; the generator's STUB_BANKS grew bank 8 in 4B.2a).

**4B.2b-5 — `edb.file.prepare` (bank 8, vector slot 7): the open flow's
slot-prepare half (§12.5), dormant until the `fm.loadfile` rewire.**
INPUT `@parm1` = the length-prefixed filename descriptor; OUTPUT
`@outparm1` = the prepared slot (the caller loads into it), `>ffff`
(already open — its slot is activated, the caller skips the load), `>fffe`
(failed — table full or pool exhausted, nothing allocated).

Sequence:

1. Snapshot the outgoing buffer into its slot (`cur = >ffff` → skip) —
   its edits are preserved, not destroyed.
1b. Rebuild the pool bitmap **before any allocation**: save(cur) refreshed
   the active slot's `txend`/`idxhi` to the true tops, and the resident
   bump and `_idx.samspage.get` consume pages without marking them (the 4A
   model) — the rebuild is what keeps a later `pool.alloc` from handing out
   pages the active buffer already grew into.
2. Dedupe via `_edb.file.find`; a hit activates that slot
   (`edb.file.activate` — full switch incl. redraw) and reports "skip the
   load".
3. Q4: reuse slot 0 when it is the table's only slot, the resident is not
   dirty and `edb.filename.ptr` still points at `txt.newfile` (edb.init's
   New-file pointer — a loaded buffer repoints it at the inline name
   buffer). Otherwise `edb.table.alloc`.
4. Carve the runs: `sams.pool.alloc` 1 page for text, 1 for index; record
   `txstart/txlen=1/txend`, `ixstart/ixlen=1/idxhi` in the slot (the run
   record is written once at open; `table.save` never touches it). Index-
   alloc failure returns the text run (`sams.pool.free` — the stub that
   was the last uncommitted piece when the previous session died) and
   releases the slot.
5. Zero the new index run through >b000 (`_edb.file.prepare.ixclear`, the
   loop discipline of `sams.idx.clear`'s lazy path) — the per-file
   replacement for the single-file clear range.
6. Point the resident at the new runs **before** `tv.reset`: shadows
   `tv.sams.b000/c000` = ixstart/txstart, windows mapped, `edb.sams.*` =
   txstart (idx.init derives lopage from the shadow — §12.4's explicit-
   lopage problem dodged by ordering), then the `idx.clear.skip` one-shot
   and `tv.reset`. The fresh buffer is cleared dirty/autoinsert (edb.init
   leaves them; prepare may run with the outgoing buffer dirty).
7. `edb.table.save(slot)` + `edb.table.load(slot)` (mark active) +
   `_edb.file.rebuild` again — this time marking the new slot's run
   records, so the caller's load `extend`s from a marked base and
   `free.cnt` stays exact (the bitmap stays a derived cache of the FCB run
   records).

Supporting changes (all behavior-preserving — the suite is the evidence):

- **`idx.clear.skip`** (`>a6e6`, free idx tail past `edb.table.limit`): a
  one-shot that makes `sams.idx.clear` skip its page loop **after** the
  booted test (the power-on full clear never sees it — RAM garbage after
  power-on must not skip it; `sams.pool.init` seeds it to 0). The
  single-file `lopage..hipage+1` range would wipe other open files' index
  runs (or leave the new run uncleared) once runs are per-file; prepare
  zeroes the new run itself (exact range — no margin page, which could
  belong to another file, and no full-clear fallback) and sets the flag.
  The skip path still resets `idx.sams.hipage` and restores the windows
  from the shadows (`_sams.idx.clear.restore`).
- **`edb.table`'s lazy init zeroes slot 0's edb image** (film, 222 B)
  before seeding it: `_edb.file.find` compares every in-use slot's inline
  filename, and an uninitialised image could "match" on garbage — a
  zeroed length byte never matches a real filename.
- Register discipline prepare needs: tmp4 carries the slot across every
  call (the table helpers, the pool stubs and film clobber only tmp0-
  tmp3); the caller's descriptor rides the stack and is restored at exit
  (the pool stubs use `@parm1` as scratch).

**State.** Suite green × 4 — 146/146 × 3080, 145 pass + 1 known skip ×
2480/4880/6080. Still dormant: no flow calls prepare yet (the fm.loadfile
rewire is next); the skip flag is seeded 0 and no existing flow touches
the table. Bank impact: bank 8 6368 → 5744 B spare (prepare + ixclear +
the film zeroing), bank 6 1760 → 1738 (skip check + seed); banks 0/1/2/4/
7 unchanged. `gen_vectors check` + `check_structs` green; vec.7 resolves
to `edb.file.prepare`.

Two assembler gotchas hit on the way (xas99 3.6.5): **two label-only
lines in a row are invalid** ("Invalid continuation for label" — a
label-only line defers to the next statement, so the ixclear entry and
its loop head merged into one label), and **`b`/`bl` take `@symbol`
targets only** (a bare symbol parses as a register — "Invalid register";
`jcc`/`jmp` accept bare symbols).

**4B.2b remaining** (updated): the `fm.loadfile` rewire (the bank-2 stub
for `edb.file.prepare` + the post-load `edb.table.save`, inside bank 2's
126 B; the caller-side dirty gates — `edk.fb.file.load`'s dialog.unsaved
— come with the M3 integration), index-run growth (the loader extends the
index run and maintains `ixlen`) + the resident bound via `idx.run.end`,
`fm.newfile` Q4, `edb.clear.sams` freeing text **and** index runs, and
`multifile.test.cjs`.

### 11.9 M1 step 4B.2b-6 — per-file text mechanics: LANDED (single-file behavior preserved)

The text side of the run model, ahead of the `fm.loadfile` rewire so the
loader can place a second file's text anywhere in the pool:

- **Text base per file**: the loader's grow (`check_setpage` →
  `sams.pool.extend`) and abort (`_fh.file.read.edb.abort`), and
  `edb.clear.sams`'s free, take the base from `@edb.sams.lopage` instead
  of the `sams.tx.base` constant — >40 in the single-file model (the
  suite is the evidence), the slot's `txstart` once multi-file loads run.
  LI→MOV @ is 4→4 bytes, so bank 2 barely moved (126 → 130 B spare).
- **The resident text bound is live**: `edb.hipage.alloc` now bounds the
  bump against `@edb.block.end` instead of the `sams.pool.last` constant.
  The swap is CI-immediate → C-workspace — both 4 bytes — which matters:
  the resident segment sits at its 8K bank-0 bin limit (>3E70, zero
  headroom, §11.5) and cannot grow. Verified in the b0 listing: every
  address identical, the only object-code change is `0284`→`8804` at the
  bound site. (`CI` in xas99 takes register+immediate only — the
  workspace compare is `C`; `c tmp0,@edb.lines` proves the 4-byte form.)
- **`edb.block.end` meaning** (M1 4B): the highest page the active file's
  bump may grow into (exclusive) = the first pool page **marked** above
  the active slot's saved text top (`txend`) — i.e. the next open file's
  run — or the pool end when nothing is marked above. `_edb.file.rebuild`
  computes it for the active slot after every marking pass (activate,
  both prepare rebuilds); `sams.pool.init` and `edb.clear.sams` seed the
  pool end (single-file semantics). The pages the bump itself consumed
  stay unmarked (4A model) — the next save+rebuild pair captures them
  (save refreshes `txend` to `edb.sams.hipage`), and every `pool.alloc`
  is preceded by exactly that pair (prepare steps 1/1b), so an alloc can
  never hand out a bumped page and the bump can never reach another
  file's run. `cur = >ffff` (no active slot) → pool end.
- `idx.run.end` seed fixed to the index-run end exclusive (>21) — still
  unread; the index bound arrives with the ixensure wiring.

**Known gap, deferred deliberately**: `edb.clear.sams`'s block-end reset
to the pool end is single-file-correct only — once multi-file runs are
live, a ^N with other files open must rebuild the bound from the run
table instead (a stale >f3 would let the bump grow into a neighbor).
That fix rides with the `fm.newfile` Q4 / `edb.clear.sams` index-free
increment, which reworks that path anyway.

**State.** Suite green × 4 — 146/146 × 3080, 145 pass + 1 known skip ×
2480/4880/6080. Banks: 2 126→130, 8 5744→5642 (the rebuild's block-end
computation); 0/1/4/6/7 unchanged; b0 resident segment byte-layout
identical. gen_vectors check + check_structs green.

**4B.2b remaining** (updated): index-run growth — the loader ensures the
active slot's index run covers each line's page as the line count crosses
boundaries (a bank-8 `edb.file.ixensure` helper: extend + `ixlen`
maintenance, failure → the loader's memfull/"Index full." path; the
reorg's one-slot-past margin needs the run to carry +1 slack page) —
then the `fm.loadfile` rewire, `fm.newfile` Q4 + `edb.clear.sams`
index-free + the block-end rebuild noted above, and
`multifile.test.cjs`.

### 11.10 M1 step 4B.2b-7 — index-run growth: LANDED (single-file behavior preserved)

The index side of the run model, so a second file's index run can be
carved anywhere in the pool without the resident index path walking into
a neighbor:

- **`edb.file.ixensure`** (bank 8, vec.8; bank-2 stub + `helper bank8`):
  the loader calls it at every 2048-line boundary (`fh.line & >07ff == 0`,
  first record included). Needed pages = `line/2048 + 2` — the page
  holding the line plus **one margin page**: the reorg drivers shift one
  slot past the last line and can touch the page above the last used one
  when the line count is an exact multiple of 2048 (sams.idx.clear's +1
  margin, per file). Growth is `sams.pool.extend` page by page (the bank-8
  stub for vec.29 joins the registry this step), `ixlen` is committed to
  the FCB slot — the run record stays the authority the rebuild marks
  from. Pool exhausted → `@outparm1 = 0` → the loader's memfull path
  ("Index full."). The DIV uses _idx.samspage.get's proven pattern
  (quotient in tmp1).
- **`edb.file.ixfree`** (bank 8, vec.9; bank-5 stub): `edb.clear.sams`
  calls it on both paths after the text free — the index run shrinks to
  its base page (`ixlen = 1` in the FCB), mirroring the boot seed so the
  rebuild reproduces it. Without it the pool tests caught a leaked margin
  page after ^N (208 !== 209); with it the ledger is exact again.
- **Loader call site** (bank 2, `checkempty`): boundary check + ixensure
  + memfull branch, ~28 B — bank 2 now 72 B spare (the rewire still
  fits; watch it).

**Three register-clobber bugs of the same class, found by audit before
they shipped** (the WIP's recurring hazard — table helpers, the pool
stubs and film clobber tmp0-tmp3; only tmp4 and stack/ RAM are safe
across them):

1. `ixensure` computed `needed` (tmp1) *before* `_edb.table.enter`, which
clobbers it — the growth loop then compared against garbage and extended
the index run until the pool was exhausted (every load died with "Index
full."; the suite caught it immediately: 40 fails).
2. `ixensure` kept the `&ixlen` field pointer in tmp3, which the loop's
extend result clobbered — the commit would have written `ixlen` through a
garbage address. Both now ride the stack (`[needed]`, `[&ixlen]`).
3. `edb.file.prepare` used txstart/ixstart (tmp1/tmp2) *after*
`ixclear`'s film loop had clobbered them — dormant (nothing calls
prepare yet) but fatal the moment the rewire lands. Fixed by reordering:
the window/shadow/edb.sams setup now runs **before** the index zeroing
(shared `_edb.file.prepare.windows` tail for both the new-slot and Q4
paths) — the shadows must name the new pages before tv.reset anyway, and
the skip-path window restore re-points >b000 after ixclear left it on the
last cleared page.

**The duplicate-slot registry trap (twice-burned, now impossible).**
`edb.file.ixfree`'s first runtime exercise crashed the machine: the crash
screen decoded to `rom.farjump.bankswitch.failed1` (resident >3144) — the
null-vector assert — because bank 8's `vec.9` was **0**: the registry had
*two* slot-9 lines (`ixfree` + a leftover `TRAP`) and the generator keeps
the last — while `gen_vectors.py check` passed, because registry and src
were "consistently" wrong. A bank-2 slot-20 duplicate (harmless, both
TRAP) was found by the same scan and removed. **`load_registry` now
exits on duplicate slot lines** — the check that would have caught both
the old session's slot 7/8 duplication and this one.

Crash-screen decoding note (useful next time): "System crashed near" =
@>fff6 = r11 at crash; "Caller address near" = @>ffce = the saved r11 the
crashing path stored; `ROM#N` = the bank mapped at crash time. Bank 8's
code ends >6AAC, so a ">7870" caller was bank 5 (clear.sams' stub
trampoline), not bank 8.

**State.** Suite green × 4 — 146/146 × 3080, 145 pass + 1 known skip ×
2480/4880/6080. Banks: 2 130→72 (ixensure stub + call site), 5 350→322
(ixfree stub + call), 8 5446→5340 (ixfree); 0/1/4/6/7 unchanged. gen_vectors
generate + check (now duplicate-aware) + check_structs green.

### 11.11 The fm.loadfile rewire — design notes (not started)

The increment where multi-file goes live for opening. Bank 2 is the
crunch: **72 B spare**, and the rewire needs ~40 B net. Design settled
here so the code lands without re-exploration:

- **New flow** (fm.loadfile): `bl @edb.file.prepare` → `@outparm1`:
  `>fffe` = failed (show the memory-full message, exit), `>ffff` =
  already open and activated (exit, no load), else = the prepared slot →
  screen clear + colorscheme + filename copy + `fh.file.read.edb` as
  today. The dirty early-exit goes away (prepare step 1 preserves the
  outgoing buffer). The caller-side dirty gates (`edk.fb.file.load`'s
  dialog.unsaved) stay for now — M3 integration removes them; note today's
  cmdb LOAD on a dirty buffer is a *silent* no-op (the early exit, ignored
  by the caller) — the rewire incidentally fixes that (prepare proceeds).
- **The slot across the load**: no register/stack juggling —
  `edb.slot.num` (resident, = cur+1, set by prepare's `table.load`) gives
  the slot after the load: `mov @edb.slot.num,tmp0 / dec tmp0`.
- **Two more single-file-oriented exits in `fh.file.read.edb`** (§12.6,
  found while budgeting this): the EOF path and the abort helper both end
  with `bl @mem.sams.setup.stevie` — the *boot layout* restore
  (>b000<->>20, >c000<->>40). Wrong once a second file loads at txstart
  ≠ >40: the exit would point >c000 at slot 0's base. Fix: one bank-8
  helper (`edb.file.loaddone`: restore the windows to the active slot's
  mapping from the resident idx.sams.page/edb.sams.page + shadows, then
  `table.save(cur)` so the loaded state lands in the FCB — the switcher
  (M2) and activate (save→load) both need an up-to-date FCB; without the
  save, activating a loaded-but-never-saved slot would load its
  prepare-time fresh state). Bank 2: replace the existing
  `mem.sams.setup.stevie` call sites with the new stub — same bl size,
  stub ~10 B each. The abort path gets the window restore but *not* the
  save (the aborted slot's FCB is the prepare-time state — consistent,
  zombie-but-coherent; reclaim rides with close/reload).
- **Budget**: prepare stub+call+handlers ~40 B, loaddone stubs ~20 B,
  dirty-gate removal ~-14 B → net ~+46 B → bank 2 lands ~26 B spare.
  If it overflows: the rebalancing playbook (move a cohesive cluster to
  bank 9, 8000 B free) — or move the failure handler into prepare.
- **Accept**: two files openable+switchable (via a temporary hook or the
  cmdb LOAD path — the picker still has the dirty gate), edits preserved
  across a switch, `multifile.test.cjs` first cases green, suite × 4.

### 11.12 The run-adjacency flaw and `sams.pool.allocix` — LANDED (dormant)

Tracing the first real multi-file open through the allocator (§12.1's
"both start via first-fit and grow by contiguous extend") exposed a flaw
the plan did not anticipate: **first-fit packs runs tight, and both run
types grow UPWARD through extend**. A second file's index run lands
directly above its text run (the natural first-fit result), so the
loader's first text extend targets a marked page → memfull → **a second
file longer than one page can never load**. The "further first-fit run"
fallback in §11.2 decision B cannot rescue it either: contiguity is
hard-required (§12.1 — the bump advances hipage by 1, the index resolves
`lopage + line/2048`).

**Fix — `sams.pool.allocix`** (bank 6, vec.30; bank-8 stub; prepare's
index allocation switched to it): descending first-fit, one page — the
mirror image of `alloc`. Index runs cluster at the **top** of the pool
while text runs ascend from the **bottom**; a text run's upward growth
meets free pages until the pool nearly fills, and the two families meet
only at graceful exhaustion (the per-file caps the plan already accepts
as risk (i), with option A as the escape). Interactions checked:

- `edb.block.end` (the bump bound, §11.9) = the first marked page above
  the active text top — typically a top-allocated index run: the bump
grows freely up to it and no farther. Correct by construction.
- `ixensure` grows a top-allocated index run upward through extend,
  bounded by the pool edge (>f3) → graceful "Index full." once the top
  space runs out. v1 consequence: a >2048-line file opened when the pool
  top is crowded fails gracefully — the bigidx-multi-file case (§7 case
  7) may need a fuller strategy (e.g. per-run growth reservations); noted
  for M4.
- Slot 0's seed and every single-file flow are untouched: allocix is
  called only from prepare, which stays dormant until the rewire.
- The fail path is unchanged: allocix returns 0 → the text run goes back
  (`sams.pool.free`) → the slot is released → >fffe.

**State.** Suite green × 4 (dormant — no behavior change: 146/146 ×
3080, 145 + 1 skip × 2480/4880/6080). Bank 6 1738→1626, bank 8
5340→5338 (the prepare switch). gen_vectors + check_structs green.

**4B.2b remaining** (updated): the `fm.loadfile` rewire (§11.11 design:
prepare call + dirty-gate removal + `loaddone`/`winrestore` replacing the
boot-layout exits in `fh.file.read.edb`, bank 2 ~26 B spare after) — the
increment where multi-file goes live — then `fm.newfile` Q4,
close/dedup-on-open wiring, and `multifile.test.cjs`.

### 11.13 M1 step 4B.2b-8 — the `fm.loadfile` rewire: LANDED (multi-file goes live)

The increment where multi-file goes live (§11.11 design), plus the
reclamation fixes the live suite demanded before it could land green:

- **The rewire** (bank 2): `fm.loadfile`'s dirty-gate + `tv.reset` give
  way to `bl @edb.file.prepare`; the exit branches on `@outparm1` —
  0 → load, >ffff → switched (skip the load), >fffe → failed (prepare
  already reported it). In `fh.file.read.edb` the boot-layout exits
  become the per-file ones: EOF → `edb.file.loaddone` (winrestore + FCB
  snapshot), abort → `edb.file.winrestore`.
- **The bank-1 raw stub trap — the re-open crash.** `stub-raw/
  bank1-01-fm.loadfile.blk` still carried the single-file "Unsaved
  changes" dialog branch keyed on the OLD `@outparm1` convention
  (>FFFF = buffer dirty). The rewire re-purposed `@outparm1` as a status
  code, and MOV leaves the flags alone, so the stub's stale test took the
  dialog path on a switched (>ffff) open; `dialog.unsaved` remaps SAMS
  pages 2/3 and left the stack inconsistent — the next keyscan's
  stack-leak assert crashed at `>617E` (bank 1's `bl @cpu.crash`). The
  dialog is obsolete here (prepare snapshots the outgoing buffer's edits
  into its slot, so opening never destroys unsaved work), so the branch
  is deleted, not re-keyed. **Lesson: a raw stub's hand-written logic is
  part of the call contract — changing a convention means auditing every
  raw stub that reads the parameter.**
- **The stale inline filename — one root, two failures.** `edb.init`
  points `edb.filename.ptr` at `txt.newfile` but never clears the inline
  buffer (`edb.filename` @ >a526), and `fm.loadfile`'s "Change filename"
  stages the target name into that buffer *before* the load. prepare's
  step 1 `save(cur)` re-snapshots the resident into the slot *before*
  dedupe — so a stale inline name makes the next open's `find` match and
  switch onto a slot whose file was never (re)loaded:
  - **^N then re-open the same file** (pool): the pages were freed but
    the slot still named the old file. Fixed at the source — `edb.init`
    now clears the inline buffer — plus **`edb.file.reseed`** (bank 8,
    vec.12; bank-5 stub), which `edb.clear.sams` calls after `ixfree` to
    reset the active slot's FCB to a clean New file (name length byte
    cleared, both runs shrunk to their base pages) so the rebuild and the
    Q4 reuse path see a first-class boot buffer.
  - **A failed load, retried** (fileio): the abort path left the staged
    name resident, so the retry dedupe-matched the aborted slot instead
    of reloading. `_fh.file.read.edb.abort` now reverts it (inline buffer
    cleared, pointer back to `txt.newfile`).
- **History on switch**: the switched path skips the load, so callback3
  never runs — `fm.loadfile` now calls `cfg.hist.add` itself there
  (parm1 is still the descriptor prepare restored), keeping "re-open
  moves the file to the history front" true.
- **A visible table-full refusal**: prepare's table-full path returned
  >fffe silently; it now routes through `fail.out` (the resource-full
  message). The 11-file history test cannot open an eleventh file (the
  runtime cap is 10 and FILES parsing was still a deferred follow-up), so
  it seeds ten entries through STEVHIST and opens the eleventh — the list
  still trims to ten, preserving the push-out coverage.

**State.** Suite green × 4 — 146/146 × 3080, 145 + 1 skip ×
2480/4880/6080. Banks 1/2/4 stay LOW (bank 2 = 12 after the abort-path
name revert is the tightest); bank 8 = 5032 absorbed the reseed helper;
bank 9 (8000 free) remains the rebalancing reservoir. gen_vectors +
check_structs green.

**4B.2b remaining**: close/dedup-on-open wiring for the other fm flows
and `multifile.test.cjs` (§3.3 observables).

### 11.14 The FILES config option — LANDED (the open-file cap becomes user-settable)

The runtime cap on simultaneously open files (`edb.table.limit`, seeded to
`edb.table.limit.def` = 10 at boot) is now a settings-file option, **FILES**
(the name for the parameter earlier notes spelled FiLEBUFFERS). One table
entry in `data.cfg.asm` does the work:

    data  cfg.key.files, edb.table.limit, cfg.kind.number
    data  edb.table.max, cfg.rem.files  ; Files open at once 1-10

`cfg.kind.number` with max = `edb.table.max` (10) buys the range clamp for
free: `cfg.apply.number` rejects anything below 1 or above the maximum and
keeps the current setting, so FILES is accepted in 1..10 and an out-of-range
value leaves the boot default of 10 standing.

**Boot ordering is what makes the override stick.** `main.asm` runs
`mem.sams.setup.stevie` → `tv.init` → `tv.reset` → `cfg.load`. `tv.reset`
reaches `sams.idx.clear`, whose power-on branch calls `sams.pool.init` — the
established "seed resident multi-file state" point — which seeds
`edb.table.limit` to 10. `cfg.load` runs *after* that, so a FILES line
overrides the seed; nothing re-seeds afterwards (`sams.pool.init` only runs on
the power-on branch, never on a later `tv.reset`). The ordering trap the
AUTOLOCK comment in `main.asm` warns about (a boot routine clearing the option
variable after the config read) does not bite here, because the seed precedes
the config read.

**Test.** `settings.test.cjs` gains "FILES sets the open-file cap, clamped to
1-10" (FILES = 8 → 8, = 10 → 10, = 12 → default 10, = 0 → default 10),
`DEFAULTS.files = 10`, and the Options round-trip classifies FILES among the
short options (its remark shares the value line, padding to `cfg.rem.width`).
The harness `OPTIONS` map gains `files` at `edb.table.limit` (>a6e4); the
address-guard test ties that to the listing.

**Rename.** The `FiLEBUFFERS` comments in `sams.pool.asm` and `equ.asm` now
say FILES; the cap they describe is unchanged.

**State.** Suite green × 4 — 147/147 × 3080, 146 + 1 skip ×
2480/4880/6080. Bank 5, where `data.cfg.asm` assembles, went 308 → 256 spare
for the new entry; banks 1/2/4 stay LOW as before. gen_vectors + check_structs
green.

**Remaining**: close/dedup-on-open wiring for the other fm flows and
`multifile.test.cjs` (§3.3 observables).

### 11.15 multifile.test.cjs + the edit-preservation blocker — RESOLVED by §11.16

> **Resolved** (§11.16): the loss was the uncommitted framebuffer row —
> `fb.insert.char` edits only the framebuffer and the switch flow never
> packed it, so `fb.restore`'s redraw overwrote the edit. `_edb.file.flushrow`
> now packs it before the snapshot, the `dialog.open` gate is removed, and
> both deferred cases are un-skipped and green × 4. The investigation below
> is kept as the record of how the root cause was found.

`multifile.test.cjs` lands the first end-to-end checks of the live multi-file
model. Two pass:

- **each open file activates its own slot** - ALPHA/BETA/GAMMA open into three
  distinct slots, observed through the resident `edb.slot.num` (>ada4); the FCB
  table itself is in a SAMS window the harness cannot peek at rest.
- **re-opening an open file activates its slot instead of duplicating it** -
  open ALPHA, open BETA, re-open ALPHA and `edb.slot.num` returns to ALPHA's
  slot (the dedupe check in `edb.file.prepare`), with no new pool pages.

The two dirty-buffer cases are **skipped**, and the reason is the important
part of this increment.

**The dirty prompt contradicts the design - but removing it is not safe yet.**
§3.5/§3.6 say opening a file from a dirty buffer should switch without a
prompt, because `edb.file.prepare` snapshots the outgoing buffer ("the
unsaved-changes dialog remains for the destructive operations only"). But
`dialog.open` (bank 3) still checks `edb.dirty` and raises `dialog.unsaved`
before the open dialog is ever shown - a single-file gate the 4B.2b-8 rewire
missed (it removed the gate from `fm.loadfile` and the bank-1 raw stub, but
not this dialog-layer copy). Deleting that check was implemented and tested
(the "switching from an edited buffer does not prompt" case passed with it
gone) - **and then reverted**, because of the finding below.

**Edits do not survive a switch.** A probe (open ALPHA, type a marker, open
BETA, re-open ALPHA) shows the buffer reverts to its on-disk content:

    open ALPHA   -> slot=1 free=208 line1="ALPHA LINE ONE"
    type MARKER  -> slot=1 free=208 line1="MARKERXYZALPHA LINE ONE"
    open BETA    -> slot=2 free=207
    open ALPHA   -> slot=1 free=207 line1="ALPHA LINE ONE"   <- edit gone

Dedupe and the slot bookkeeping are correct (the slot returns to 1, the pool
free count is unchanged, `hipage` is restored) and there is no disk reload (no
"Load completed", no new pages) - the edited text simply is not where the
activate path restores from. This is the resident-bump tension §11.2 flagged:
the FCB snapshot carries the run pointers and view state, but the edited text
is not preserved across the switch.

**Sequencing.** With preservation broken, `dialog.open`'s prompt is the safety
net that stops a dirty switch from silently destroying edits. Removing the
prompt before preservation works would turn "dirty blocks load" into silent
edit loss - worse than the single-file behaviour. So the prompt stays, and the
two skipped cases are the regression tests for the day the prompt is removed
*together with* the preservation fix. The preservation bug is the blocker for
the §3.5 UX win and the next multi-file increment to tackle.

**State.** Suite green × 4 - 151 tests: 149 + 2 skip × 3080, 148 + 3 skip ×
2480/4880/6080 (the two skips are the deferred dirty-buffer cases; the third
in the non-3080 modes is the pre-existing known skip). No bank moved (the
dialog.open change was reverted; bank 3 back at 998). gen_vectors +
check_structs green.

**Remaining** (as of the checkpoint): the edit-preservation bug (blocker —
landed as §11.16), close/dedup-on-open wiring for the other fm flows, and
finishing `multifile.test.cjs` once preservation lands (the two deferred
cases are now un-skipped and green).

**Resume state (checkpoint before the OS-update reboot).** Branch
`multi-file-buffer`, tree clean apart from the intentionally untracked
`build/bin/stevie.bin`. Everything is committed: 43c3177f (the FILES option)
+ 7059fab4 (multifile.test.cjs + the edit-preservation blocker) + this
checkpoint. Build green × 4, suite 151 green × 4.

**The edit-preservation probes** are kept in `scratch/multifile/` (`/tmp` is
wiped on reboot): `probe-type3.cjs` is the slot/free/hipage/line tracker that
produced the table above, `probe-type2.cjs` reproduces the loss end-to-end
(type a marker, switch away and back), `probe-screen.cjs` dumps the screen
after each open. **Caveat: they assume the `dialog.open` prompt is removed** -
each types into a buffer and then opens another file, which with the prompt
restored raises "Unsaved changes" and times out (verified after the revert).
Re-applying that 4-line removal is a prerequisite for running them, and is
part of the preservation fix anyway.

**Where the blocker investigation stands.** Established: dedupe + slot
bookkeeping + pool accounting are all correct across the switch (the slot
returns to its index, no pages are freed or allocated, no disk reload
happens); only the edited *text* reverts. Not yet established: whether the
typed text lives in the resident editor buffer or the SAMS text run, and
which side of the swap drops it. The immediate next step is static - trace
what `save(cur)` snapshots into the FCB against what the activate path
restores (`_edb.file.prepare.windows` maps >c000 from the slot's `txstart`;
`edb.file.loaddone` finalises a load) - to find why the edited page state
does not survive. The fix then re-removes the `dialog.open` prompt, and the
probes + the two skipped multifile cases verify it.

### 11.16 The edit-preservation fix — LANDED (branch `multi-file-buffer`)

**Root cause — the dirty framebuffer row.** The typed text never reaches the
SAMS text run until the current row is *packed*. `fb.insert.char` edits only
the framebuffer and sets `fb.row.dirty`; `edb.line.pack.fb` is the only
framebuffer → text path, and it runs when the cursor leaves the row
(`fb.cursor.*`, `edk.fb.goto`, `edk.fb.mod`, `fb.hscroll`, `fb.insert.line`)
or when a save/print/find flow packs first. The switch flow never packed:
`edb.table.save` snapshots the edb image, `idx.sams.*`, the view state and
`txend` — pointers and bounds, not the row — and the target's `fb.restore` →
`fb.refresh` rebuilds the framebuffer from the target's text, overwriting the
uncommitted row. That is why the §11.15 probe showed correct slot/pool/hipage
bookkeeping, no disk reload, and still lost the edit: the edit died in the
framebuffer, never in the run. It is the same class of miss as the
`dialog.open` gate 4B.2b-8 left behind — a single-file-era flow assumption
the rewire did not carry over.

**Fix (two parts).**

1. **`_edb.file.flushrow`** (`edb.file.asm`, bank 8): if `fb.row.dirty` is
   set, call `edb.line.pack.fb` and clear the flag — the same code path any
   cursor-leave pack uses. The window state at call time is the outgoing
   buffer's (the open dialogs map their SAMS pages only while building the
   pane and restore from the shadow before returning — the edb.table
   "open-after-dialog-close" contract), and `edb.hipage.alloc` inside the
   pack is the same bounded resident bump typing already uses. Called at the
   top of `edb.file.prepare` (before the snapshot) and at the top of
   `edb.file.activate` (covers future direct callers, e.g. the M2
   buffer-list dialog; the second flush is a no-op). New bank-8 stub for
   `edb.line.pack.fb` (bank1 vec.3) via the vector registry (`helper bank1`
   + `stub ... lean form=jmp`); bank 8 spare 5030 → 4972.
2. **`dialog.open`'s "Unsaved changes" gate removed** — the reverted 4-line
   removal from §11.15. With preservation in place a dirty switch is safe by
   design (§3.5/§3.6: the dialog remains for the destructive operations
   only). Bank 3 spare 998 → 1008.

**Verification.** `probe-type3` (the §11.15 tracker) now shows the edit
surviving the round trip — `open ALPHA#2 -> slot=1 free=207 hipage=64
line1="MARKERXYZALPHA LINE ONE"` — and `probe-type2` confirms end-to-end;
the probes run as-is now that the prompt is gone. The two deferred
`multifile.test.cjs` cases are un-skipped and pass. Suite green × 4 — 151
tests: 151 pass × 3080, 150 + 1 skip (the pre-existing known skip) ×
2480/4880/6080. gen_vectors + check_structs green; bank report unchanged
elsewhere (banks 0/1/2/4/7 tight as before).

**Still open** (updated after §11.17). The `dialog.fav` / `dialog.hist`
gates are gone — the pickers open straight away from a dirty buffer and
their ENTER goes through fm.loadfile, so dedupe + flushrow apply (§11.17's
predecessor commit). `edk.act.fb.load.file` carries a stale gate but is
dead code (no keymap/vector/source reference) — the M3 special-file work
will deal with that flow. The quit all-buffers check stays M2.5 (§2.4/
§3.8); mind that `edk.act.cmdb.proceed` clears edb.dirty (trap 4 in
§11.17).

### 11.17 M2/M3 kickoff — bank 1 rebalance + the delete guard (Q3): LANDED

**Why the rebalance.** The M2 buffer-list dialog needs ~14 dialog-scope
keymap entries (digits, ENTER, FE/X, F6) plus stubs — and the keymap lives
in bank 1, co-resident with its dispatcher by design
(function-bank-overview.md). Bank 1 had **26 B free**. The playbook answer:
move a cohesive `edk.*` cluster to the overflow pool.

**What moved.** `edk.fb.del.asm` (del_char/del_eol/del_line) and
`edk.fb.mov.word.asm` (pword/nword) bank 1 → **bank 8** (vec.14-18). Both
are referenced from the keymap and the repeat table only (both bank 1), so
the move is transparent to callers through the generated bank-1 stubs.
Bank 1: 26 → **432 B free**; bank 8: 4124 B free. (Bank 9 was the first
choice, but banks 9-f carry empty stub placeholders by design —
`STUB_BANKS = 1-8` in gen_vectors.py — so code with outbound calls must
live in banks 1-8.)

**The exit conversions — the hard part.** The moved actions ended with
`b @edkey.keyscan.hook.debounce` (= `hookok` = `tmgr1`): a frameless tail
jump that only works bank-1-local (keymap dispatch leaves r11 = hookok).
Cross-bank dispatch (stub → trampoline) needs a proper return, so the
actions now carry `.pushregs 0`/`.popregs 0` frames — r11 survives their
internal `bl` calls. **Trap:** the first attempt used bare `b *r11` exits;
the last internal `bl` clobbers r11 with its own return point, so `b *r11`
jumped back into the action's tail — an infinite self-loop that froze the
machine after up/del (23 suite failures caught it). `edk.act.home`/`up`
(bank 1, now called cross-bank from del_line via `bl` + stub) got the same
frames; their exits are `.popregs 0` — safe for every caller (keymap
dispatch: r11 = hookok; bl callers: a proper return). del_line's tail
calls to home/up became `bl` + fallthrough/`jmp exit2`.

**The task.vdp.cursor trap.** pword/nword call `@task.vdp.cursor` — a
hand-written RAM-resident farjump trampoline that passes `bankid` (the
resident copy's FIXED bank identity) as the return bank and exits via
TMGR's `slotok`. Called from bank 8, the farjump returns to the wrong
bank → wild execution → blank screen. Fix: call the target directly —
`@vdp.cursor.tat` (bank 6 vec.5) through the generated bank-8 stub (its
trampoline passes the CALLER's bankid). The generated stub is the proven
cross-bank mechanism, and slotok lands in the same TMGR loop as the
standard action exit (hookok = tmgr1).

**The delete guard (Q3).** `fm.delfile.guard` (bank 8, vec.13) checks the
FCB table via `_edb.file.find` before any delete; on a hit it refuses with
**"File is open in buffer #N"** (Q10 numbering) on the error line and
returns >ffff. The descriptor rides the stack across the lookup because
the table helpers clobber @parm1 (edb.file.prepare saves it the same way).
`edk.act.cmdb.file.delete` now calls the guard; the old bank-1 fm.delfile
stub was repurposed for it (net-zero bank-1 bytes). Message build: the
RAM-resident prefix (data.strings lives in the resident runtime) + hand
appended digits.

**Traps recorded for M2/M3.**

1. `error.display` copies `len` bytes TOTAL (length byte + len-1 chars) —
   a dynamic message must set len = char count + 1. Corollary: `stri`
   emits len = char count, so stri messages through error.display lose
   their last character — pre-existing quirk, observed, not fixed.
2. Characters are MSB-aligned; `movb` stores the high byte; `A op1,op2`
   leaves the sum in **op2** (pack.fb's align16 relies on that). Building
   '0'+N: `sla N,8` + `li '0'` + `a N<<8,'0'`.
3. After a delete, the "File deleted" overlay is brief (~10-15 frames) and
   the directory refresh that follows transiently blanks the screen and
   reports **"No Device/Disk/Path"** (the catalog read comes back empty
   after a delete — pre-existing delete-flow behaviour, reproduced with
   the guard bypassed; the system recovers by ~frame 120). Tests must wait
   for the editor redraw, not assert straight after.
4. `edk.act.cmdb.proceed` (the unsaved dialog's proceed) clears edb.dirty
   — legacy "accept the loss" semantics. Harmless for the open/picker
   flows (gates gone), a hazard for the New/Run/quit reworks (M2.5/M3).
5. `edk.act.fb.load.file` (bank 1) is dead code — no keymap, vector or
   source reference — with a stale dirty gate; left untouched, the M3
   special-file work will deal with that flow.
6. `build.sh` exits 0 even when assembly fails ("Skipping to next mode") —
   always confirm the binary mtime or the error line; a stale binary
   silently runs old code (cost one confused test cycle).
7. `gen_vectors.py extract` does not scan `data` references (the keymap
   tables) — moving keymap-referenced code needs hand-written registry
   records (vector slots + stubs).

**Tests.** multifile.test.cjs +2: the delete refusal (numbered message,
buffer intact) and the guard's proceed path ("File deleted", editor
redrawn). Suite green ×4 — 153 tests: 153 pass × 3080, 152 + 1 skip
(pre-existing) × 2480/4880/6080. gen_vectors + check_structs green.

**M2/M3 plan (next up).** Each increment ends suite-green ×4.

- **M2.1** status-line slot tag (§3.8: "DSK1.A (#2)" after the filename) —
  pane.topline is bank 4 (20 B free): build the tag in a bank-8 driver or
  find bank-4 headroom; placement vs the M1/M2 markers to confirm.
- **M2.2** buffer-list dialog (§3.8/Q5): ten rows from the FCB table via a
  bank-8 row driver, dirty/lock markers, line counts, free SAMS pages in
  the footer; ENTER switches (edb.file.activate), digit keys jump (needs
  the bank-1 keymap headroom the rebalance just created), F6 closes the
  selected buffer, F9 back. Bank 3 (1032 B) or bank 8/9 with stubs.
- **M2.4** close (programmatic, §3.6): dirty → prompt (save/discard/cancel
  via the existing unsaved dialog + proceed mechanics), free both runs,
  clear the slot, activate another (or an empty New file). The dialog's
  F6 rides with M2.2.
- **M2.3** File-menu entry ("Buffers", B — F is taken by Favs; the menu
  string has room: 65→74 of 80) + the dialog keymap entries.
- **M2.5** quit-with-N-dirty (§3.6): walk the table, confirmation listing
  dirty buffers by slot number, then tv.quit — replaces the current
  single-buffer gate; mind trap 4 (proceed's clr-dirty).
- **M2.6** `idx.init` explicit lopage (§12.4) — small resident change.
- **M3** integration: special-file slot + hidden from the switcher (Q2);
  save-as updates the slot's filename; external-program/TI-Basic
  round-trips with buffers open (tests); insert/append unchanged-behaviour
  verification; preview-vs-buffer note (docs); the redundant dirty gates
  in dialog.fav/hist are already gone (§11.16's note is stale on those two
  — done); delete refusal LANDED here (§11.17).

### 11.18 M2.2 (part 1) — `edb.file.bufrow`, the buffer-list row formatter: LANDED

The first M2 building block: a bank-8 driver that formats one row of the
buffer-list dialog from an FCB slot. Vector slot 19 (registry), 372 B of
bank 8 (spare now 3752). Not called by anything yet — the dialog (M2.2b)
rides next and exercises it end-to-end.

**Interface.** `@parm2` = slot index (0-based); output is the fixed
`edb.diag.rowbuf` (= `fb.free`, >a3c5, 49 of the 59 free fb-tail bytes).
No pointer parameter — the buffer is a known equate, which also lets the
clear run as `bl @film data edb.diag.rowbuf,>20,49` (film takes inline
operands, so a runtime pointer would not work anyway).

**Fixed-column layout — the key decision.** The obvious design (a character
counter, variable-width fields, markers right after the name) fights the
register clobbering: `xpym2m` and `tv.uint16.unpack` both destroy
tmp0–tmp2, and the counter would have to ride the stack through every
call. Instead the row is a **fixed-column layout** (ls -l style):

```
[1]    '#'
[2..3] slot number, left-aligned ("1 " / "15")
[4]    ' '
[5..32]  filename, truncated to edb.diag.namemax (28)
[33..34] " *" when dirty, else "  "
[35..36] " L" when locked, else "  "
[37]    ' '
[38..42] line count (edb.lines + 1), right-aligned
[43..48] " lines"
```

The length byte is **always 48** — fields are space-padded and trailing
spaces are invisible on screen — so no counter exists at all and every
field assembles independently at a fixed offset. `film` clears the row to
spaces first, so the buffer is reusable across rows with no stale content.
Free slots short-circuit to `"#N (free)"` (the length byte still says 48;
the rest stays blank). Aligned columns also scan better than ragged rows
when name lengths vary.

**Register discipline.** tmp4 = &slot, recomputed after every call (the
table helpers and film keep @parm but clobber tmp0–tmp3); @parm2 survives
everything except the SAMS pool stubs, which this path never touches.
The name is copied **while the window is mapped** (the FCB's inline name
dies with it); dirty/locked are written straight from the mapped reads;
the line count (lines+1) rides the stack across `@_edb.table.exit`, then
goes through `tv.uint16.unpack` (RAM-resident via ram.resident.asm —
directly callable, no stub) with the number in `@parm1` (bufrow does not
use parm1 as input). The unpacked digits land in `uint16.unpacked`
(`[len][digits]`, left-aligned, ≤5) and are copied right-aligned into
[38..42] with a byte loop — the code does not depend on whether trimnum
pads the remainder.

**Traps recorded (assembler idioms, all caught by buildone):**

1. Unconditional branch to a label is `jmp label` — a bare `b label`
   parses as an invalid register. (`bl @label` for calls; conditional
   jumps take bare labels.)
2. There is no `pop` mnemonic. Pop a word with `mov *stack+,R`, or
   discard with `ai stack,2` (the guard's idiom).
3. `.popregs N` **returns by itself** (`mov *stack+,r11; b *r11`) — do
   not add `b @xr` after it; `@xr` is not a symbol.
4. `tv.uint16.unpack` input is the **value** in @parm1 (`mov val,@parm1`),
   not a pointer; pane.topline.asm is the working reference (it even
   overwrites the length byte with 5 for fixed-width display).
5. `movb tmp2,*tmp1` stores the **high** byte — characters in registers
   are MSB-aligned (>2300 = '#'), memory bytes are plain.

**Strings/equates.** `txt.bufs.free` '(free)' and `txt.bufs.lines` ' lines'
added to data.strings.asm (rides ram.resident.asm → present in every
bank; the guard already proves bank 8 can reference them). New equates:
`edb.diag.rowbuf equ fb.free`, `edb.diag.namemax equ 28`.

**Tests.** Suite green ×4 — 153 tests: 153 pass × 3080, 152 + 1 skip
(pre-existing) × 2480/4880/6080. gen_vectors + check_structs green; the
under-128-spare warning is the pre-existing bank 2 (10 B) / bank 4 (20 B).

**Next (M2.2b).** The dialog itself: model on dialog.hist.asm (bank 3,
1032 B free) — pane + header + ten rows via `edb.file.bufrow` (vector 19
stub into bank 3) + free-SAMS-pages footer; ENTER switches (must close
before triggering — the edb.table.asm "not while a dialog is mapped"
contract), digits jump, F6 closes (rides with M2.4), F9 back. Then M2.3
menu entry, M2.4 close, M2.5 quit, M2.1 status tag.

### 11.19 M2.2b — the buffer-list dialog: LANDED (four bugs fixed on the way)

`dialog.bufs.asm` (bank 3, id 37, File menu → B) is live: ten rows from
`edb.file.bufrow`, the free-SAMS-pages footer, FCTN E/X move (wrapping),
digit keys 1-9/0 jumping straight to a slot (Q10), the selected slot's full
filename in the command line so ENTER rides `edk.act.cmdb.load` →
`fm.loadfile` → prepare's dedupe → `edb.file.activate` (the switch), and F9
closes. The window discipline follows the file header's plan: the dialog
pages go OFF before the rows run (the rows format through the >b000 table
window, and a table remap + shadow restore would clobber dialog-page
strings), so the rows and the footer work from RAM (`edb.diag.rowbuf`,
`rambuf+24`/`+32` — RAM strings in data.strings.asm). The command path
(`edb.file.name`) maps the table window itself — safe because the dialog
pages are already off (the shadow restore points >b000 back at the index
page).

**Four bugs found and fixed — all in code this branch landed, none caught
by the suite because the dialog had no test until now:**

1. **`edb.file.name`'s state branch was inverted** (`jne` where `jeq` was
   meant). `edb.fcb.state` is >ffff = *in use*; the test fell through to
   the free path for in-use slots, so every slot reported >ffff and the
   command line stayed empty — ENTER never switched. `bufrow`'s identical
   test (`jeq inuse`) was right; the copy in `name` was not. Fixed to
   `jeq`. Lesson: the same two-line test exists in two modules — when one
   is new, diff it against the proven copy.
2. **CONFIG bit 0 leaks out of spectra2's `xpym2m` and `mknum` paints
   digits over the screen.** `mknum` checks CONFIG bit 0 ("display the
   number at the current YX") and, when set, *draws* the 5 digits at
   `@wyx` before returning (and clears the bit). spectra2's `xpym2m`
   odd-address path (`cpyodd`) sets bit 0 as a word-copy flag and **never
   clears it** — and the Stevie idiom `txt.X+1` (skip the length byte)
   makes the source address odd, so *every* string copy built that way
   leaks the bit. The buffer dialog was the first flow to call
   `tv.uint16.unpack` (→ `mknum`) right after an odd `xpym2m` with `@wyx`
   still on a screen row — every row suffix copy leaked the bit and the
   next row's unpack painted the count digit(s) over the previous row
   (`#1  DSK1.ALPHA` → `      3SK1.ALPHA`, the footer's count over the
   last row, …). `tv.uint16.unpack` is convert-only by contract (callers
   display `@uint16.unpacked` themselves), so the fix is there: clear
   bit 0 before `mknum`, once, for every caller. hist/fav never hit this
   (their rows are plain strings — no unpack in the loop). **Residual
   exposure, noted not fixed:** `pane.topline`'s direct `mknum` calls
   (search-hit counters) and any future `mknum` user can still inherit a
   leaked bit; the clean root fix is in spectra2 (`cpyodd` clearing the
   bit after the copy), which is a shared dependency — left alone.
3. **`sams.pool.allocix`'s descending scan started at `bitmap - 1`.**
   `a tmp1,tmp0` leaves the sum in **op2** (tmp0), not tmp1 — so the scan
   pointer stayed at `sams.pool.bitmap` and `dec` made it `bitmap-1`
   (>a609 — the **low byte of free.cnt**). The scan read free.cnt's bytes
   as bitmap: with freecnt=208 the byte at >a609 is >d0 ("allocated"),
   >a608 is >00 ("free") — "found" at bitmap[-2] → page = base + (-2) =
   **>1e, below the pool** — every second-and-later file's index run
   landed on system page >1e, and the mark wrote **bitmap[-2] = the
   free.cnt word**. With freecnt's low byte >00 (e.g. freecnt=256) the
   "index run" would have landed on **>1f — the FCB table itself**. The
   editor kept working (>1e is unused, the index functions there; rebuild
   recomputed freecnt from the marked count, masking the corruption),
   which is why the suite stayed green — caught only by reading the FCB
   table raw (see the harness note below). Fixed by swapping the operands
   (`a tmp0,tmp1`); index runs now land at the pool top (>f2) as designed
   (§11.12). The A-leaves-sum-in-op2 rule has now burned three modules
   (this, a debug capture, and — per §11.17 — pack.fb relies on it);
   it belongs in the standing traps list.
4. **`fh.file.read.edb.eof` snapshotted the FCB before the line-count
   adjustment.** The EOF path ran `edb.file.loaddone` (FCB snapshot) and
   *then* `dec @edb.lines` ("load file, one-time adjustment") — so the
   FCB captured the loader's transient count (initial 1 + records) and
   only the resident got adjusted. Harmless in the single-file world (no
   FCB); with multi-file the **last-opened file's dialog row showed
   lines+2** (the count is only corrected when the file becomes the next
   open's outgoing buffer). Fixed by moving the adjustment before
   loaddone — a pure reorder of the existing block (both paths still
   converge on the callback), **zero net bytes**, which matters: bank 2
   has 12 B spare and the first attempt (duplicating the temp1 read) blew
   the bank's `.ifge` guard.

**Tests.** `multifile.test.cjs` +4: the dialog lists every slot (number,
name, adjusted line count — the bug-4 regression, free slots numbered,
footer count); ENTER switches to the selected buffer (bug-1 regression —
the command line must carry the name); digit jump + F9 close; and the
pool-range case (bug-3 regression) reading the FCB table white-box. Suite
green × 4 — 157 tests: 157 pass × 3080, 156 + 1 skip × 2480/4880/6080
(the known picker-layout skip).

**Harness notes (cost a full debugging cycle — recorded so the next
session does not repeat it):**

- **`build/buildone.sh <bank>` rebuilds only `bin/stevie.bin`; the test
  harness and the probes boot the per-mode image** (`bin/stevie30_8.bin`
  for mode 3080, see `tests/harness/config.cjs` MODES). After editing
  source, a probe run against a `buildone`-only build tests the **old**
  binary — the "corruption" that opened this investigation was the stale
  bisect build. Use `build/build.sh <mode>` (or run.sh's build) before
  any probe.
- **The FCB table is readable white-box**: `machine.memory().sams.ram`
  (the Memory object's `sams` field is TS-private but JS-accessible;
  `getCardById('SAMS')` returns null — a harness gap), page >1f at
  offset 0x1f000; slot i at 8 + i*256, fields per `edb.fcb.*` equates.
  `peek16` (readWord with CPU context) is the reliable peek; `peek8`
  (getByte, no CPU) matched it in every check made here.

**Known open, harmless:** `rambuf+32` (and the footer region) read
0x1717 at boot and after loads, briefly 0x0101 between frames — writer
unidentified (nothing in the load path references rambuf+24+; frames
did not write it in the boot-state stability check). Harmless to the
dialog: `edb.file.name` overwrites rambuf+32 with the filename and
`cmdb.cmd.set` consumes it in the same keypress, before any frame can
run. Worth one look before M4 (a stray writer into rambuf is a latent
corruption risk for whatever else lands there).

**Remaining M2:** M2.1 status-line slot tag (`pane.topline`, bank 4 =
18 B — needs a bank-8 driver or headroom); M2.4 close (dirty prompt +
run free + slot clear); M2.5 quit-with-N-dirty (walk the table, numbered
confirmation; mind trap 4 — `edk.act.cmdb.proceed` clears edb.dirty);
M2.6 `idx.init` explicit lopage. **M2.3 (File-menu entry + dialog
keymap) is done in this tree** — the `uc.b` keymap entry, the menu string
(`New  Open  Save  Buffers  Ins/App  …`, 68 of 76 chars) and the dialog
keymap entries all ride with the dialog.

### 11.20 M2.4 — per-slot close: the bank-8 core LANDED (dormant); the prompt design is settled

The user settled the M2.4 design question: **the close prompt needs
per-slot handling.** The core routines are written, registered and
assembling, but **dormant — no flow calls them yet**, so single-file
behaviour is byte-for-byte unchanged (the suite is the evidence). The
dialog wiring (F6 + the confirm + tests) is the next increment; the
design below is settled so the code lands without re-exploration.

**Why the prompt must be per-slot (the settled question).** The existing
"Unsaved changes" dialog (`dialog.unsaved`, id 101) answers F6/SPACE with
`edk.act.cmdb.proceed`, which **clears the resident `edb.dirty`** and then
re-executes the action saved in `cmdb.action.ptr`. That works when the
blocked operation is on the *active* buffer, but close targets the
*selected* slot, which may be **inactive** — its dirty flag lives in its
FCB snapshot (`edb.fcb.edb + 6`), not in the resident `edb.dirty`. So
`proceed` would clear the wrong flag, the re-executed close would still
see the slot dirty, and the prompt would loop forever. The prompt
therefore has to read the selected slot's dirty from the table and apply
the outcomes (discard / save / cancel) to that slot — not lean on
`proceed`'s resident-dirty clear.

**The two bank-8 routines (this increment, dormant).**

- **`edb.file.slotsDirty`** (vec.22): INPUT `@parm2` = slot; OUTPUT
  `@outparm1` = `>ffff` in use + dirty, `0` in use + clean, `>fffe` free.
  Reads `edb.fcb.state` (>ffff = in use, the `bufrow` convention) and the
  snapshot's dirty byte. The prompt asks this instead of `edb.dirty`.
- **`edb.file.close`** (vec.21): INPUT `@parm1` = slot. Three cases
  (§3.6 / M2.4):
  - **A. not active** → free its text + index runs (`sams.pool.free`),
    `edb.table.free` the slot. The active buffer is untouched — no switch.
  - **B. active, others remain** → **activate the next in-use slot FIRST,
    then** free the closed slot's runs and release it. Two reasons the
    activate must come first: `edb.table.save` has **no `>ffff` guard**
    (releasing the active slot before the next is in would leave `activate`
    snapshotting through a `>ffff` slot index), and `activate`'s flushrow /
    save still touch the closed slot's runs (freeing them first would write
    into pages already back in the pool). The next slot is the first
    in-use slot other than the closed one — **"first in-use", not the
    §3.6 "most-recently-used"**: MRU needs per-slot tracking the FCB does
    not carry; first-in-use is deterministic and testable, MRU is a noted
    refinement.
  - **C. active and the last slot** → a New file: `edb.clear.sams` (frees
    the runs, reseeds the FCB) + `tv.reset`. The slot stays as the clean
    New-file buffer, mirroring `fm.newfile`.

  The run values and the case flags ride the stack across the table exit,
  the pool frees and the activate (all of which clobber tmp0-tmp3 and
  @parm1/2); tmp4 (the slot) survives them. Stack (bottom→top):
  `[txstart][txlen][ixstart][ixlen][was_active][is_last]`, popped
  `is_last, was_active, ixlen, ixstart, txlen, txstart` — `was_active` is
  read only *after* the frees, the run values only *after* the case-B
  activate. The stack is popped balanced on every path (case C drops the
  five remaining words with `ai stack,10`).

**Traps recorded (the recurring ones, again).**

1. **`A op1,op2` leaves the sum in op2** — it bit the case-B scan the same
   way it bit `sams.pool.allocix` (§11.19 bug 3): `a tmp1,tmp0` to compute
   `&slot` left the sum in tmp0 and the scan read the wrong field. The
   scan now reads `a tmp0,tmp3` so the sum lands in tmp3. This is the
   third module burned by it — it belongs in the standing traps list at
   the top of the WIP.
2. **`edb.table.save`/`load` have no `>ffff` slot guard** — a `>ffff` slot
   index wraps and writes through slot 0. Any "release the active slot"
   path must activate the replacement *before* releasing (case B's order).
3. **Bank 3's vector slots are full (52/52)** — the F6 action could not be
   a new bank-3 dialog vector. The wiring therefore routes F6 to the
   *existing* `dialog.bufs.key` action (vec.52, already stubbed in bank 1)
   and handles close/confirm inside its `@keycode1` dispatch — no new
   bank-3 vector. F9 is likewise rerouted to `dialog.bufs.key` so the
   confirm mode can tell "cancel the confirm" (F9 in confirm) from "close
   the dialog" (F9 normally).

**Stubs wired (generated, dormant).** bank 8: `edb.file.close` (vec.21),
`edb.file.slotsDirty` (vec.22), `edb.clear.sams` (bank 5 vec.1 — case C).
bank 3: `edb.file.close`, `edb.file.slotsDirty` (for `dialog.bufs` to
call once wired). Bank 8 spare 3630 → 3218 B; bank 3 250 → 230 B.

**Status.** Build green (3080 + the other three modes); suite green × 4 —
the routines are dormant (no caller), so behaviour is unchanged: 157
tests, 157 pass × 3080, 156 + 1 skip × 2480/4880/6080. `gen_vectors`
generate + check and `check_structs` green.

**The wiring plan (next increment — M2.4b).** Each step ends suite-green
× 4:

1. **Keymap**: `key.fctn.6, id.dialog.bufs → dialog.bufs.key` (new) and
   reroute `key.fctn.9, id.dialog.bufs` from `edk.act.cmdb.close.dialog`
   to `dialog.bufs.key` (bank 1 has 346 B spare — the entries fit).
2. **`dialog.bufs.key`**: at the top, if the confirm flag is set, F6 =
   discard (close the selected slot), F9 = cancel (clear the flag,
   redraw); otherwise F6 = the close/confirm dispatch below and F9 =
   `cmdb.dialog.close` (the normal close).
3. **F6 dispatch**: `edb.file.slotsDirty(selected)` → free: redraw (nothing
to close); clean: `edb.file.close(selected)` + redraw; dirty: set the
   confirm flag + a static RAM confirm hint (`txt.bufs.confirm`,
   data.strings.asm — "Unsaved — F6 discard, F9 cancel") + redraw. The
   selected slot is already highlighted, so the confirm hint need not
   name it. **Save-and-close is deferred** (its activate+save+close chain
   is its own increment); for v1 the dirty prompt offers discard/cancel.
4. **Confirm flag**: a resident word in the free pool (`>a6e8`, past
   `idx.clear.skip`), 0 = normal, `>ffff` = confirm pending; cleared on
   every exit from the dialog and on both confirm outcomes.
5. **Tests** (`multifile.test.cjs`): close an inactive clean buffer (pool
   freecnt rises, the active buffer untouched, no switch); close the
   active buffer with one other open (the other activates); close the last
   buffer (a New file comes up); dirty slot → F6 → confirm → F9 cancel
   (buffer intact) and → F6 discard (buffer gone). The white-box FCB read
   (`memory().sams.ram`, §11.19) asserts the slot state + run pages.

### 11.21 M2.4b — the close wiring: LANDED (multi-file close is live); three dormant-core bugs fixed by the first live test

The §11.20 wiring plan, as built, plus the bugs the first live exercise of
the dormant close core exposed. **The plan deviated in three places** (all
forced by what the code turned out to do, recorded here so the next session
does not re-derive them).

**What shipped.**

- **Keymap** (bank 1, 346 → 336 B spare): `key.fctn.6, id.dialog.bufs →
  dialog.bufs.key` (new) and the F9 entry rerouted from
  `edk.act.cmdb.close.dialog` to `dialog.bufs.key` (the confirm-cancel
  needs the dispatch). ENTER still rides `edk.act.cmdb.load`.
- **`dialog.bufs.key`** (bank 3): confirm-pending states at the top
  (F6 discard / F9 cancel / everything else swallowed - the hint names
  exactly those two keys, and moving or switching under a pending confirm
  would act on a slot the user is not looking at); normal-mode F6 dispatch
  via `edb.file.slotsDirty` (free → no-op, clean → `edb.file.close` +
  redraw, dirty → confirm flag + hint swap + redraw); F9 →
  `cmdb.dialog.close`. The confirm flag is `dialog.bufs.confirm`
  (`>a6e8`, resident word past `idx.clear.skip`), **cleared on dialog
  open** - ENTER bypasses the key action (it rides `edk.act.cmdb.load`),
  so a stale flag can only enter through that path.
- **Confirm hint**: `txt.bufs.confirm` 'Unsaved changes - F6 discard, F9
  cancel' - a **dialog-page string** (data.dialogs.asm), not the RAM string
  the plan sketch said: it is read by `pane.cmdb.draw` while the dialog
  pages are mapped (the same window the header/rule read), and the
  resident string segment has **no bank-0 headroom** (§11.5 bin-packing) -
  a new data.strings.asm entry would overflow it. The keys line gained
  'F6 Close' (markers `col.keys.bufs` recomputed: 0,5,14,4,27,3,37,2,40,5,
  47,2) and the hint line 'F6 close'.
- **Dialog-ID leak fix** (`edk.act.cmdb.load`, bank 1): the load path now
  clears `@cmdb.dialog` before `pane.cmdb.hide`. The dialog ID lingered
  after ENTER (verified by probe: `cmdb.dialog=0x25` post-switch) -
  dialog-scoped keys kept dispatching to the hidden dialog (digits would
  jump a phantom selection; since M2.4b, F6 would close a phantom slot).
  Pre-existing and shared by dialog.hist/fav (same ENTER route) - the fix
  covers all of them. The early exits ('.' directory, empty command) keep
  the dialog - only a real load consumes the command line.
- **Tests** (`multifile.test.cjs` +8 = 18): the §11.20 list, plus the
  ENTER dialog-ID clear, the stale-confirm-cleared-on-open case, and a
  100×80-char (3-page) close that reclaims the **whole used extent** - the
  leak regression (below). Suite green × 4: **165 tests** - 165 pass ×
  3080, 164 + 1 known skip × 2480/4880/6080.

**The trampoline trap - the F9 that closed and re-opened itself.** The
first live F9 closed the dialog (`cmdb.dialog=0`, `fb.status.dirty` set)
but the dialog rows stayed on screen and the pane stayed 'visible'. Root
cause, traced with PC/ state probes: the bank-1 stub for
`dialog.bufs.key` used **`_trampoline.bank3` - the dialog-SHOW trampoline**
whose tail is `b @edk.act.cmdb.show` (it exists so the dialog-show actions
get their input pane painted after the rows draw). After any key action it
re-shows the pane - harmless for digits/FCTN E/X (the dialog stays open -
the same pattern as dialog.hist.prev/next/delete), **fatal for F9**: the
re-show undid `cmdb.dialog.close`, and `pane.vdpdump` **skips the
framebuffer dump while `cmdb.visible ≠ 0`** (cmdb pane visible + not dirty
→ early exit), so the editor never redraws over the dialog rows. The old
F9 worked because it rode a bank-1 action (no trampoline).

Fix: the stub now rides **`_trampoline.bank3.ret`** (the plain return
trampoline, registry `form=bindirect` - the bank-1 copy is 0x80 words from
the stub, out of `jmp`'s range; `dialog.fav.to.open` proves the helper
exists). Consequence: the trailing `pane.cmdb.show` no longer paints the
command line after digit/FE-X jumps (`cmdb.cmd.set` only writes the
buffer) - `dialog.bufs.command` now sets `@cmdb.dirty` itself, and the
frame loop's `pane.vdpdump → pane.cmdb.draw → cmdb.refresh_prompt` paints
it (plain redraw; the pane is already colorized - the 1timeonly
re-colorize was waste). The dialog-OPEN action (vec.51) keeps the show
trampoline - that trailing show is how a dialog's pane first appears.

**Three dormant-core bugs the first live test caught (§11.20's code had
never run).** All in `edb.file.asm` (bank 8), all fixed:

1. **The activate target contract.** Case B passed the next slot in **tmp4**
   ('target rides tmp4' - the §11.20 note misread §11.6: activate's input
   is **`@parm1`**; it reads `@parm1` into tmp4 on entry). Result:
   self-activation of the slot being closed, then the close freed its runs
   and released it **while it was still the active slot** - the exact
   `>ffff`-guard hazard §11.20 warned about, reached through the back door.
   Fix: `mov tmp1,@parm1` before the table exit (enter/exit clobber only
   tmp0-3, so @parm1 survives).
2. **The close leaked the grown text pages.** The frees freed the text run
   by `txlen` - the **carve-time value (1)**, which nothing ever updates:
   the loader grows the run through `sams.pool.extend` tracking
   `@fh.sams.hipage`/`@edb.block.end` (bank 2 has no room for a table
   write), and only `save` refreshes `txend`. Every file longer than one
   text page (~42 80-col lines) leaked its grown pages on close. Fix: the
   frees read the run record **fresh** (case A: current since the
deactivating save - an inactive slot cannot be edited; case B: the
   activate's flushrow+save refreshed `txend` to the resident top) and free
   the **used extent** `[txstart, txend]` (`s tmp1,tmp2; inc tmp2` - the S
   difference lands in op2, the A-rule's sibling). The new 3-page test
   case is the regression. (Case C is unaffected: `edb.clear.sams` frees
   from the resident state.)
3. **slotsDirty read a stale snapshot for the active slot.** The FCB
   snapshot's dirty byte is only as fresh as the last save - typing since
   then leaves it clean, so the first live dirty-close test closed the
   active dirty buffer straight away (case C → New file) instead of
   confirming. Fix: the **active slot's truth is the resident `edb.dirty`**
   (`c tmp0,@parm2` against `edb.tbl.cur`); an inactive slot's truth is its
   snapshot. This is the §11.20 per-slot-prompt rationale, completed: the
   prompt asks the table for inactive slots and the resident for the
   active one.

**Traps recorded.**

1. **`jmp` has a short range; `b @` is the long form.** The close routine
   outgrew `jmp edb.file.close.exit` (±0x80) after the frees grew it -
   'Out of range' at assembly. Use `b @label` for long jumps (the stubs'
   form). Related: a registry `form=jmp` stub whose helper is >±128 words
   away fails the same way - `form=bindirect` (`b @helper`) for those.
2. **build.sh exits 0 on assembly failure (trap 6 again)** - the out-of-
   range build above ran the suite against the stale binary and produced a
   full round of misleading failures. Always confirm the bank report / mtime
   after a build.
3. **Bank 3 is now TIGHT: 78 B spare (2480/3080), 32 B (4880/6080)** - the
   confirm/dispatch code + the dialog-page strings. The next bank-3 change
   needs a rebalancing move first (playbook). Candidate: move
   `dialog.bufs.showfooter` (the free-pages footer, ~70 B) to a bank-8
   driver the way `edb.file.bufrow` moved to bank 8 - the rows/footer are
   the cohesive cluster; the key dispatch must stay (it orchestrates
   dialog-local state). Banks 1/8/9/f absorbed the rest (1: 336, 8: 3178,
   e: 4048); banks 0/2/4/7 untouched.
4. **The dialog-show trampoline's trailing show is load-bearing for
   command-line paint** - any future in-dialog key action that changes the
   command line on a `.ret`-trampoline action must set `@cmdb.dirty`
   (dialog.bufs.command does).

**Status.** Suite green × 4 - 165 tests (165 × 3080; 164 + 1 known skip ×
2480/4880/6080). gen_vectors generate + check (duplicate-aware) +
check_structs green. `edb.file.close`/`slotsDirty` are no longer dormant -
the buffer dialog's F6 is the live caller.

**Remaining M2:** M2.1 status-line slot tag (pane.topline, bank 4 = 18 B -
needs a bank-8 driver or headroom); M2.5 quit-with-N-dirty (walk the table,
numbered confirmation; mind trap 4 - `edk.act.cmdb.proceed` clears
edb.dirty); M2.6 `idx.init` explicit lopage. **M3** integration: special-file
slot + hidden from the switcher (Q2); save-as updates the slot's filename;
external-program/TI-Basic round-trips with buffers open; insert/append
unchanged-behaviour verification; preview-vs-buffer note (docs).

### 11.22 M2.1 — the status-line slot tag: LANDED (branch `multi-file-buffer`, uncommitted)

The top status line now shows the active buffer's slot number right after
the filename (Q10): `DSK1.A (#2)`, `[New file] (#1)`. The tag belongs to
the filename display - search-message mode (`Find: ...`) shows no tag.

**What shipped.**

- **`edb.file.slottag`** (new module `src/modules/edb.file.slottag.asm`,
  **bank 6**, vec.31) - no inputs; reads resident state only and draws
  ` (#N)` (space, paren, hash, digit(s), paren) at column = filename
  length via `xutst0`. Slot number from `edb.slot.num` (the resident
  mirror - the driver never maps the FCB table), validity-checked
  1..`edb.table.max` (an out-of-range word draws nothing rather than a
  garbage tag). Digits built by hand in the `fm.delfile.guard` /
  `edb.file.bufrow` idiom (N is 1..10, so one or two; `A` leaves its sum
  in op2, `movb` stores the high byte, characters MSB-aligned); the
  length byte is written through the cursor register (there is no
  absolute `movb` form in this codebase - grep is empty).
- **Placement rule.** The tag must fit the padded-filename region
  (columns 0..49): skip when `x + taglen > 50`. The M1 marker starts at
  52 and the overlay-message region is 50..71, so the tag never collides
  with the markers or the one-shot "Load completed" overlay (probe
  verified both live). Names longer than ~44 columns show no tag rather
  than collide - a degenerate case, graceful.
- **The search-mode check lives in the driver**, not at the call site:
  `abs @edb.srch.matches; jne exit` - the same test `pane.topline` uses
  to pick the branch, so both branches (file and search) can fall
  through the shared tail and the bank-4 delta stays a single `bl` with
  no mode branch. Documented in the module header.
- **Bank-4 call site** (`pane.topline.asm`, after the padded filename's
  `xutst0`, before the M1/M2 markers): `bl @edb.file.slottag` - the
  generated stub (`stub edb.file.slottag bank6 vec.31 lean form=jmp`,
  registry `@stubs bank4`) rides the **existing** `_trampoline.bank6.ret`
  already in bank 4's stub file.
- **Boot seed**: `sams.pool.init` now seeds `edb.slot.num = 1` (the boot
  buffer is slot 0 = buffer #1) next to the `edb.table.limit` seed - the
  established "seed resident multi-file state at boot" point. Every
  switch/open refreshes the mirror through `edb.table.load`; nothing else
  writes it.

**The bank-6 deviation (settled, do not re-derive).** The §11.17 sketch
said "bank 8 driver", but `pane.topline` reaches the driver through a
generated bank-4 stub, and a bank-8 target would need a new
`_trampoline.bank8.ret` (~14 B) plus the stub (~7 B) plus the call site
(~4 B) ≈ 25 B against bank 4's measured 18 B headroom - it does not fit,
and a rebalancing move (the §11.21 trap-3 discipline) is disproportionate
for a 4-character tag. Bank 6 already has a trampoline in bank 4's stub
file, so the marginal bank-4 cost is stub + call ≈ 14 B. The driver
touches neither SAMS nor the FCB table, so bank 6's low-level character
fits; the module header records the reasoning. (Note: the §11.17/§11.19
"bank 4 = 20 B" figure was a stale-listing artifact - see the trap below;
the measured baseline is 18 B, and the decision is the same either way.)

**One bug, caught by the probe before the suite.** The closing paren was
never written - the length byte said 5 but only 4 characters were
stored, so `xutst0` copied a stale `rambuf` byte and the tag rendered
`(#3.` instead of `(#3)`. Fixed by writing `>2900` after the digit(s) on
both branches. Lesson: a forward-built length-prefixed string needs a
"every character written" audit against the length byte - the guard and
`bufrow` copies end with a length fixup over a known-filled buffer;
this module builds forward and had no such backstop.

**Bank impact** (build.sh spare metric; baseline measured by a
same-tree stash rebuild - see the trap below): bank 4 **18 → 4 B**
(14 B: stub ~10 + call 4) - bank 4 is now the tightest bank in the
project; **any future bank-4 change needs a rebalancing move first**
(playbook; bank 8/9 is the reservoir). Bank 6 **1624 → 1440 B**
(168 B: driver ~160 + seed 8). Banks 0/1/2/3/5/7/8 untouched.
`gen_vectors` generate + check and `check_structs` green.

**Trap (build artifacts lag the source).** The committed
`build/list/*.lst` and `build/bin/*` were modified-but-uncommitted from
the previous session, so the first `bank_report.py` comparison ran
against a stale baseline (it showed bank 4 "20 free" and phantom
bank 1/3/f drift with no source change behind them). A bank-impact
comparison is only meaningful after a **same-tree rebuild**: stash the
change, build, report, pop (`git stash -u` + `git checkout -- build/`
before popping when the baseline build touched tracked artifacts).
Distinct from trap 6 (build.sh exits 0 on assembly failure): here the
tree was fine, the listings were old.

**Probe** (`scratch/multifile/probe-slottag.cjs`, 3080): boot
`[New file] (#1)`; ALPHA/BETA/GAMMA `( #1)/(#2)/(#3)`; digit jump +
ENTER switches back to ALPHA `(#1)`; search mode `Find: LINE ...` draws
no tag; a no-match search restores `DSK1.ALPHA (#1)`; closing GAMMA and
BETA leaves `DSK1.ALPHA (#1)` - slot numbers stay stable per Q10 (the
close path reactivates a remaining slot; numbers are fixed while a slot
is occupied). Probe caveat: the digit jump only *selects* a slot (the
name rides the command line); ENTER performs the switch - the M2.2b
contract, easy to misread when writing cases.

**Suite green × 4 — 165 tests**: 165 pass × 3080, 164 + 1 known skip ×
2480/4880/6080 - identical to the M2.4b baseline. The tag sits inside
columns 0..49, so every existing top-line assertion is unaffected:
`openFile`'s `startsWith` (tag trails the name), history/resume's
`split(' ')[0]`, boot's `toplineLineCount` (trailing-digit regex still
matches the line count at column 74), and the `Load completed` overlay
at 50+.

**Remaining M2** (updated): **M2.1 test cases** - the probe covers the
flows ad-hoc; `multifile.test.cjs` should lock them in (boot tag
`[New file] (#1)`; three opens → `(#1)/(#2)/(#3)` on the top line; dialog
switch → tag follows the slot; search mode → no tag; close → numbers
stable). M2.5 quit-with-N-dirty (walk the table, numbered confirmation;
mind trap 4 - `edk.act.cmdb.proceed` clears `edb.dirty`). M2.6 `idx.init`
explicit lopage (§12.4). **M3** integration: special-file slot + hidden
from the switcher (Q2); save-as updates the slot's filename;
external-program/TI-Basic round-trips with buffers open; insert/append
unchanged-behaviour verification; preview-vs-buffer note (docs).

**Resume state (checkpoint).** Branch `multi-file-buffer`, previous HEAD
`5a095871` (M2.4b). The M2.1 change is **committed** on this branch:
new `src/modules/edb.file.slottag.asm` (+ call site in
`pane.topline.asm`), `sams.pool.asm` (+ boot seed of `edb.slot.num`),
`src/stevie_b6.asm` (+copy line), `build/vector-registry.txt` (bank6
slot 31 + bank-4 stub), regenerated `rom.stubs.bank4.asm` /
`rom.vectors.bank6.asm`, rebuilt `build/bin/*` + `build/list/*`, and the
probe under `scratch/multifile/` (`probe-slottag.cjs`). Commit message:
`M2.1: status-line slot tag (#N) after the filename`. Bank 4 is now at
**4 B spare** - the tightest bank in the project; any future bank-4
change needs a rebalancing move first (playbook; bank 8/9 is the
reservoir).

**Remaining M2** (updated): M2.1 **test cases** - the probe covers the
flows ad-hoc; `multifile.test.cjs` should lock them in (boot tag
`[New file] (#1)`; three opens → `(#1)/(#2)/(#3)` on the top line;
dialog switch → tag follows the slot; search mode → no tag; close →
numbers stable). M2.5 quit-with-N-dirty (walk the table, numbered
confirmation; mind trap 4 - `edk.act.cmdb.proceed` clears `edb.dirty`).
M2.6 `idx.init` explicit lopage (§12.4). **M3** integration: special-file
slot + hidden from the switcher (Q2); save-as updates the slot's
filename; external-program/TI-Basic round-trips with buffers open;
insert/append unchanged-behaviour verification; preview-vs-buffer note
(docs).

### 11.23 M2.1 test cases + the bank-4 rebalance: LANDED

Two coupled changes, committed together on `multi-file-buffer`:

**The dedupe-on-open bug (root cause of the failing M2.1 case).**
`_edb.file.find` computed `&slot` with the operands the wrong way round.
In this codebase `A rA,rB` leaves the sum in the SECOND operand (the
digit-build idiom in `slottag`/`bufrow`/`guard` proves it: those render
correct digits, which an op-1 destination could not), so after
`a tmp0,tmp1` the base sat in tmp0 and the offset in tmp1 - and the
loop's next `mov tmp0,tmp1` copied the bare base over the runner. Every
iteration compared against **slot 0's** name: the dedupe only ever
matched a file living in slot 0, and re-opening any other file
duplicated it into a fresh slot (probe: digit '2' + ENTER showed
`DSK1.BETA (#4)` with the table holding BETA twice). The fix holds
`&slot` in tmp3, rebuilt from the stack index at the head of each block,
so both the state check and the eqname setup address the intended slot.
The trap is recorded in the module header.

**Test cases.** `multifile.test.cjs` gains the M2.1 section the checkpoint
asked for (boot tag `(#1)`; three opens -> `(#1)/(#2)/(#3)`; dialog
switch -> tag follows the slot; search mode -> no tag, no-match restores
it; close -> numbers stable) plus a regression case the earlier flows
never covered: re-opening a file that lives in a NON-ZERO slot (BETA, #2,
while GAMMA #3 is active) must activate its original slot and leave the
table at three files. That case is what exposed the find bug - every
earlier dedupe test happened to re-open the file in slot 0.

**The bank-4 rebalance.** With the tag feature bank 4 sat at **4 B spare**
(and did not assemble at all in the tall modes: the mode-conditional
growth put its last word exactly on the >7f60 island boundary). The
playbook answer, same as the bank-1 move: evict a cohesive, low-coupling
module to the reservoir. `fb.get.nonblank` (one caller - `edk.fb.mod`,
bank 1; proper `.pushregs 2`/`.popregs 2` frame; its own calls target
resident routines only) moved bank 4 -> bank 8, vec.8 -> vec.23, freeing
86 B: bank 4 **4 -> 90 B spare**, bank 8 absorbs it at 3088 B spare.
Bank 4 is still flagged LOW (< 128 B), so the next addition needs another
move first.

One generator wrinkle worth remembering: the registry's `form=jmp` emits
`jmp _trampoline.bankN.ret`, whose direct-branch displacement does not
reach a helper ~400 bytes away (xas99: `Out of range: +/- -0x18d`).
`form=bindirect` (`b @_trampoline...`) does - every long-distance stub in
the file uses it. The moved entry rides the bindirect form like its
bank-4 neighbours.

**Suite green x4 - 171 tests**: 171 pass x 3080, 170 + 1 known skip x
2480/4880/6080 - the same shape as the M2.4b baseline (the skip is the
pre-existing mode-specific case), now with the six M2.1/dedupe cases
included.

**Remaining M2** (updated): ~~M2.1 test cases~~ DONE (this section).
M2.5 quit-with-N-dirty (walk the table, numbered confirmation; mind trap
4 - `edk.act.cmdb.proceed` clears `edb.dirty`). M2.6 `idx.init`
explicit lopage (section 12.4). **M3** integration: special-file slot +
hidden from the switcher (Q2); save-as updates the slot's filename;
external-program/TI-Basic round-trips with buffers open; insert/append
unchanged-behaviour verification; preview-vs-buffer note (docs).

**Resume state (checkpoint).** Branch `multi-file-buffer`. Uncommitted on
top of `9d8b705d` (M2.1): the `_edb.file.find` fix
(`src/modules/edb.file.asm`), the M2.1 + dedupe test cases
(`tests/cases/multifile.test.cjs`), the bank-4 rebalance (copy line
`stevie_b4.asm` -> `stevie_b8.asm`, registry slot 23 + bindirect form,
regenerated `rom.vectors.*` / `rom.stubs.*`, rebuilt `build/bin/*` +
`build/list/*`). Commit message:
`M2.1 test cases: lock in the slot-tag flows + the dedupe-on-open fix;
bank-4 rebalance (fb.get.nonblank -> bank 8)`.

### 11.24 Quit-gate hardening - the hardware lockup fix: LANDED

**Symptom (real hardware).** With buffers loaded/changed, triggering the
quit action left the machine in a state where the host environment died
mid-startup - only the first line of the title screen was drawn, then the
system locked up. Emulator probes reproduced the two underlying defects:
the confirmation could be bypassed entirely (machine departed with edits
pending, no dialog), and the handoff could inherit a stale window mapping
(the >b000 window still pointed at the table page or another transient
page when the mapper went off).

**Root cause.** Two gaps in the departure path:

1. The gate trusted the walker's count alone. A scan that reported zero
   dirty slots - on a stale temporary map, or after the walker's own exit
   left the shadow inconsistent - walked straight into tv.quit and
   destroyed the pending edits unasked.
2. Nothing re-synced the window registers before the handoff. Whether the
   legacy-table write inside set.legacy takes effect depends on mapper
   state; master never hit this because every single-file flow ended with
   `mem.sams.setup.stevie`, so the registers always held canonical values
   at trigger time. The multi-file flows map pages dynamically and some
   exits skipped the restore.

**Fix (all in the resident gate, `src/modules/edk.fb.misc.asm`).**

- Both dirty sources must agree on "clean" before Stevie may leave: the
  table scan runs first, then the resident `edb.dirty` flag is re-checked;
  either reporting dirty raises the confirmation. An edited buffer can no
  longer be destroyed without asking, whatever the walker returned.
- Every exit path now converges on `edk.act.quit.final`, which calls
  `edb.file.winrestore` (bank 8 vec.10, registered in the stub registry)
  before `tv.quit`. The registers and the tv.sams shadows are rewritten
  from the resident structures, so the host environment always sees the
  active file's mapping - never a half-mapped window.
- Registry: `@stubs bank1` gained the `edb.file.winrestore` block
  (trmp form, `_trampoline.bank8.ret` helper); regenerated
  `rom.stubs.bank1.asm` (+ the other stub/vector files, unchanged content).

**Assembler gotcha #3** (xas99 3.6.5): `b`/`bl` take `@symbol` targets
only - a bare symbol after `b` parses as a register ("Invalid register").
`jcc`/`jmp` accept bare symbols. (Same rule as §11.8 gotcha #2; it bit
again here.)

**Verification.** All four VDP modes assemble clean (bank 1: 206 B spare).
Suite parity: 167 pass / 8 fail - identical to the pre-fix baseline (3
gating-engine chord tests, 3 stale tag-format assertions, version-string
mismatch, broken debug-frame-stack script); zero new failures. The deeper
chord-dispatch unreliability itself remains the deferred §13 task.

### 11.25 Slot tag moved to the column-0 field: LANDED

**Change.** The tag no longer trails the filename - it owns the leading
3 columns of the top status line, left-aligned: `#1 DSK1.A...` /
`#10DSK1.B...` (single-digit numbers space-padded, so the field is always
fully overwritten and can never leave stale characters behind). The padded
filename now starts at column 3 (`pane.topline` sets x=3, PAD length 50).

**Why.** A fixed field removes the whole placement problem the trailing tag
had: no fit check against the filename length, no risk of colliding with
the M1/M2 markers or the overlay message. It also simplifies the driver -
it no longer reads the filename struct at all (the old code fetched the
length byte just to compute its x position).

**Driver (`src/modules/edb.file.slottag.asm`, bank 6 vec.31).** The
length-byte read, the filename-length x computation and the fit check are
gone; the build always emits a 3-column field ('#' + digit(s) + pad space
when single-digit) and displays it at @wyx = 0. The search-mode no-op and
the slot-validity checks are unchanged. Bank 6 shrinks (the removed code
outweighs the added pad write); bank 4 is untouched (still the single `bl`
through the stub). The vec.31 table comment and the call-site banner in
`pane.topline.asm` were reworded to match.

**Tests.** multifile.test.cjs `assertTag` now asserts the leading field
(`#N ` / `#NN`) plus the filename after it; the search-mode suppression and
dialog-row assertions are unchanged. The three stale tag-format assertions
(resume/history cases expecting a bare filename) remain failing exactly as
before - they predate the tag feature entirely.

### 11.26 M2.2 buffer-dialog rework for long paths - the 80-column table: LANDED

The buffer-list dialog (sketched in §3.8, first landed in M2.2) was drawn
for short names: a 50-column frame, a 28-character filename field
(`edb.diag.namemax`), and a `" lines"` suffix after each row's count. Long
DSK1.SUBDIR-style paths were clipped and the suffix wasted the right-hand
columns. This stage widens the table to the full screen and tidies the row.

**Layout.** `dialog.bufs.head` 0 -> 2 and `dialog.bufs.first` 2 -> 4 move
the whole table down two rows (the top two rows stay blank); `width`
50 -> 78 and `namemax` 28 -> 60 widen it. Each row is now 78 chars drawn at
column 2, so it spans the full 80-column screen. The line count is
right-aligned at the far right (base `rowbuf+74`, the `5 - len` padding
unchanged) and the `" lines"` suffix is gone - `txt.bufs.lines` is removed
from `data.strings.asm` (the row was its only consumer). The dirty `*` and
locked `L` markers move to `rowbuf+65` / `+67` to sit under the header's
`*` / `L` columns, and `txt.bufs.columns` in `data.dialogs.asm` becomes an
exact 79-char string aligned to those columns. A blank row is left between
the last slot and the footer: `edb.diag.footrow` 12 -> 15 (first 4 + 10 rows
+ 1 blank).

**The row buffer had to move.** A 78-char row is 79 bytes (length + chars).
The old home, `fb.free` (= fb.struct+197, >a3c5..>a3ff), is only 59 bytes -
the equ.asm note "free up to 256" is misleading; fb.struct is 256 B total and
its tail is 59 B. A 79-byte row there overflowed 20 bytes into `fh` (>a400),
whose first 32 bytes are the dsrlnk workspace. The suite stayed green only
because the dialog runs while fh is idle - a latent corruption, not a fix.
`check_structs.py` cannot see it: it validates named fields against their
own struct's `.free` marker, not an implicit scratch buffer's span.

The replacement is the replace/search region's free tail. `edb.rpl.free`
(= free.acec+184, >ada4) is marked "**free** up to >adff (92 bytes)", but
its first word is NOT free: `edb.slot.num` (the resident active-slot mirror,
rewritten on every buffer switch) is `equ >ada4` - the "free" marker is
stale. The bytes above it, >ada6..>adff (90 B), carry no symbol and no raw
reference, and neither the value stack (>a800..>a8ff; sp2.stktop >a900
growing down) nor cpu.scrpad2 (>ae00) reaches them. So the row buffer is now
`edb.rpl.free + 2` = >ada6, using 79 of the 90 free bytes (>ada6..>adf4,
11 to spare) and staying clear of edb.slot.num. equ.asm records why, and
warns to keep that tail >= 79 bytes if the replace/search struct ever grows.
The row equates also moved below `edb.rpl.free` so the reference resolves -
xas99 does not do forward equate references.

**Driver.** `edb.file.bufrow` (bank 8) formats the row: `film` clears the
79 bytes with spaces, the length byte is 78 for putat, the count is
right-aligned at +74 with no suffix copy, and the markers moved to +65 / +67.
`dialog.bufs.show` (bank 3) is unchanged apart from the head/first/width
equates.

**Tests.** multifile 29/29. The three `/DSK1.X\s+3 lines/` row assertions
relaxed to `/DSK1.X\s+3/` (the suffix is gone). Full suite 168/176 - the
same eight pre-existing failures as the §15 / M2.5 baseline, no regressions.
Bank report: no overflow (bank 3 spare 120, bank 8 spare 1712).

## 12. Step 4 — implementation plan (the coupled core)

**Goal.** Up to 10 files open at once, each owning its own SAMS pages and
switchable without losing edits. This is the biggest, most coupled change in
the plan; it is staged as two suite-validated increments (4A, 4B) below.

### 12.1 The run model

The pool becomes the shared range `>20->f2` (211 pages; `>f3->ff` stays
dump-reserved, `>1f` stays the FCB table). Each file owns two **contiguous**
runs, recorded in its FCB slot (`txstart/txlen`, `ixstart/ixlen`): an **index
run** and a **text run**. Both start via first-fit and grow by *contiguous
extend* — the page immediately after the run's end, if free. Contiguity is
hard-required: the resident bump advances `hipage` by 1, and the index resolves
`page = lopage + line/2048`. Growth failure is graceful and per file
("Index full." via `txt.memfull.load`, "Memory full" via the loader callback).
New pool op: `sams.pool.extend` (give me `run_end` if free, else 0).

**Pool representation (revised during 4A): byte-per-page free bitmap.** The
run-list free pool from M0 is replaced by one RAM byte per pool page over the
shared range `>20->f2` (211 bytes at `>a60a`): `0` = free, `>0` = allocated.
`alloc(N)` scans for N consecutive zero bytes and marks them; `free` clears a
range; `extend` checks the single page above a run. This removes the run list,
the sorted-run invariant, the 4-case coalescing walk *and* the `runmax` ceiling
entirely - the bitmap absorbs fragmentation inherently, so ten open files can
never overflow the free-list bookkeeping (the run list's `runmax=8` would).
`free.cnt` is still maintained for the O(1) "SAMS: N free" display. SOC/SZCB
(the 990 set/clear-bit ops) are available if a packed form is ever wanted, but
byte-per-page keeps alloc/free as plain byte loops - no bit-index arithmetic,
which is where subtle off-by-ones hide. The per-file *contiguous runs* recorded
in each FCB slot are unchanged; only the pool's internal free-page tracking
changed.

### 12.2 Boot + the New-file tangle (resolved)

At boot the editor holds one empty line, and the boot window layout is
`>b000<->20` (index), `>c000<->40` (text base). To preserve both the boot
layout and the single-file capacity, **slot 0 (the New-file buffer) is seeded
at boot with index run `{>20,1}` + text run `{>40,1}`**, and the pool is
initialized with free runs `{>21->3f}` (31p) + `{>41->f2}` (178p). Slot 0's
runs then grow into the adjacent free space exactly as today (index `>20->3f`,
text `>40->f2`), so single-file behaviour and capacity are unchanged. This
replaces the M0 resync-from-hipage init: **the pool struct is authoritative
from boot** (no magic, no resync).

**4A revision (as built).** Seeding `{>20,1}` + `{>40,1}` with the index run
growing page-by-page would require `_idx.samspage.get` (resident) to mark
each index page it activates - resident code that does not fit (the §11.5
bin-packing constraint). 4A therefore seeds the **whole index range `>20->3f`
as statically reserved** (32 pages marked, M0 semantics) plus the text base
`>40`, giving `free.cnt = 178`. The text run still grows page-by-page via the
loader's `extend` (bank 2/6 code - free to mark). Per-file index runs and
per-page index marking move to 4B, where the bitmap is **rebuilt from the FCB
run table on activate** (bank 8/9 code) instead of marked incrementally from
resident code. Single-file capacity and behaviour are unchanged either way
(the index still spans `>20->3f` = 65536 lines).

### 12.3 Resync removal + resident bounds

`sams.pool.sync` and `sams.pool.alloc`'s hipage side effect go away. Alloc /
extend / free maintain the run list; the resident bump only ever consumes pages
*inside* an allocated run, so it never touches the pool and the struct stays
consistent. Two resident RAM words in the idx tail (`>a62c` text-block end,
`>a62e` index-run end) cache the active file's bounds, refreshed by
activate/load. `edb.hipage.alloc` (step 3) bounds against the cached text end
instead of the constant pool end; `_idx.samspage.get` gains the matching
index-run-end check (the deferred step-3 bound) → graceful "Index full.".

**4A revision (as built).** The two bound words (`edb.block.end >a6de`,
`idx.run.end >a6e0`) are seeded by `sams.pool.init` and reset by
`edb.clear.sams`, but **not yet read** in 4A: the resident bump keeps bounding
against the constant pool end (`sams.pool.last`), and the index-run-end check
is deferred with the per-page index marking (same bin-packing constraint,
§11.5). The resident bump and `_idx.samspage.get` do **not** mark the bitmap
in 4A - that is safe because the single-file model has no other allocator, and
`sams.pool.free` counting only marked pages keeps `free.cnt` exact. 4B makes
the bounds live (activate refreshes them from the FCB) and rebuilds the bitmap
from the run table, at which point the resident marking becomes unnecessary.

### 12.4 `idx.init` explicit lopage

`idx.init` derives `idx.sams.lopage` from `tv.sams.b000` — only correct because
the load flow resets to the boot layout first. Step 4 gives `idx.init` /
`sams.idx.clear` the active file's index-run start as an explicit lopage
(bank 0/7 are tight — stub the clear helper via bank 6 if the bytes do not fit).
Activate must establish the mapping *before* any per-file clear runs.

### 12.5 Open vs switch (increment 4B)

- **First open** reuses the untouched New-file slot 0 (Q4): it is already the
  active resident state, so load-into-slot-0 (runs grow from `{>20}`/`{>40}`)
  then save. No remap needed — the boot layout already matches slot 0.
- **Later open** takes a free slot, `activate`s it (snapshot A → load B's fresh
  state → remap `>b000`/`>c000` to B's current pages → redraw), then loads +
  saves. Dedupe first: if the file is already open, just activate that slot.
- **Switch** between open files is pure `edb.file.activate` (bank 8/9) — no
  reload, no dirty prompt (an inactive dirty buffer is preserved, not lost).
  Prompts stay on close / quit / reload / save-as-over.

### 12.6 Loader + clear rework

`fh.file.read.edb`: capacity check becomes per-run (allocator exhaustion →
the memfull callback); `fh.sams.page/hipage` seed from the slot's text run; the
exit `mem.sams.setup.stevie` boot-layout restore becomes an activate-style
restore to the active slot's mapping. `edb.clear.sams` frees the file's actual
runs (text + index, via `sams.pool.free` with coalesce) instead of the pool
prefix. `fm.newfile` applies Q4 (reuse an untouched New-file slot; else free
runs + fresh slot).

### 12.7 Staging

- **4A — single-file on runs:** pool reconfig (`>20->f2`) + boot init (pool +
  slot-0 seeding) + run machinery (`extend`, alloc, coalescing free) + rewire
  the single file onto slot 0's runs + resident bounds (text + index) +
  `idx.init` lopage + resync removal + loader/clear rework. *Single-file
  behaviour preserved — the full 145-case suite must stay green in all four
  modes.* This is the delicate one; it is reviewed line-by-line before 4B.
- **4B — multi-file:** `edb.file.activate`, `fm.loadfile`
  dedupe→Q4-slot→runs→activate→load→save, `fm.newfile` Q4, close/dedup/quit
  (step 5). *New behaviour — adds `multifile.test.cjs` cases (open two, edit
  both, switch back and forth, verify every observable field per §3.3).*

**4B addendum (bitmap rebuild, from the §11.5 constraint).** 4A seeds the
index range as statically reserved and leaves the resident bump / index path
unmarked, because per-page marking would need resident code that does not fit
in bank 0's 8K bin. 4B therefore does **not** add resident marking either. Instead:

- `sams.pool.init` also writes slot 0's FCB run record (`txstart/txlen`,
  `ixstart/ixlen`) so the boot buffer is a first-class slot.
- `edb.file.activate` (bank 8/9) **rebuilds the bitmap from the FCB run table**
  of all open slots (clear the 211 bytes, mark each slot's text + index run,
  recompute `free.cnt`) and refreshes the resident bound words from the active
  slot. The bitmap becomes a derived cache of the run table, so the resident
  bump / `_idx.samspage.get` never need to mark it - they stay byte-identical.
- The index range stops being statically reserved: each slot owns an `ixstart`
  run that grows via `extend`, and `_idx.samspage.get`'s bound becomes the
  active slot's index-run end (graceful "Index full.").
- `edb.clear.sams` frees the active slot's text **and** index runs (the index
  run is no longer reserved), and `fm.newfile` applies Q4 (reuse an untouched
  New-file slot; else free its runs + fresh slot).

### 12.8 Risks

(i) **Fragmentation / caps:** contiguous runs + first-fit can fail an extend a
compactor would satisfy → per-file size caps (option A is the escape hatch).
(ii) **Boot-init delicacy:** the pool + slot-0 seeding is new code everything
runs on — gets the closest review. (iii) **Hot-path bounds:** the resident
bump + index checks are exercised by every edit — the suite + js99er validate.
(iv) **Window discipline:** activate remaps `>b000`/`>c000` and must keep the
`tv.sams.*` shadow consistent (the FCB table's own remap restores from it).

------------------------------------------------------------------------

## 13. M2.5 quit gate - the dirty-buffer confirm panel: LANDED

**Status:** LANDED (§13.5 records the resolution). The M2.5 quit gate
(`edk.act.quit`, `edb.file.dirty.list`, `edk.act.quit.raise`) now composes the
dirty-buffer list and renders it on the "Unsaved changes" confirm panel's info
line, in all four modes, with the suite green. The suspect list and analysis
log below (§13.1-§13.4) are kept as the historical record; the two root causes
were outside all three suspects - the arithmetic and register roles were
correct all along.

## §A M2.5 Debugging Session Log — 2024-XX-XX

**Status**: PAUSED for later debugging rounds  
**Branch**: multi-file-buffer  
**Files under investigation**: edb.file.asm (+455 lines added), edk.fb.misc.asm (+64 lines rewritten)

### 13.1 Problem summary

M2.5 implements "quit-with-N-dirty": walk FCB table showing numbered confirmation listing dirty buffers by slot number before falling through to `tv.quit`.

**Evidence from probes:**
- Before trigger: outparm1=[f4], edb.dirty=[0]
- After `machine.press('quit').run(60)`:
  - Both ALPHA+BETA files correctly identified as dirty ✓
  - Characters written into rambuf area a120 ✓
  - **Length byte >f3 (decimal 243)** instead of expected ~30 ✗
  - Screen renders TI-Basic banner rather than "Unsaved changes" panel

### 13.2 Suspect areas identified (not yet resolved)

**Suspect 1.** Register Role Confusion During Copy Operations

At line ~2237-2260, the comment states:
```asm
;---- keep the name's start position for the copy call ----
mov   tmp2,tmp1                  ; tmp1 = wp (copy dst)  ← This looks backwards?
a       tmp0,tmp2                ; tmp2 = wp' (sum -> op2)
```

Then after stashing [i'][wp'] on stack:
```asm
;---- rotate: tmp0 = src, tmp1 = dst, tmp2 = count ----
mov   tmp0,tmp2                  ; count = namelen  ← But we just overwrote tmp0!
```

The pattern here suggests confusion about which registers hold what before calling xpym2m. The intended roles are documented but may not match actual implementation.

**Suspect 2.** Stack Frame Handling Across Clobbering Calls

Code mentions "[C][i][wp]" riding the stack across copy calls that clobber tmp0–tmp2. Need to verify whether this protection mechanism is actually implemented correctly throughout all paths.

Key locations needing review:
- Line 2040-2048: p2.form2 frame setup
- Line 2153-2162: p2.form1 frame setup
- Lines 2240-2260: w1loop stash/reload around xpym2m calls

**Suspect 3.** Budget Arithmetic Producing Bogus Length Byte

Line 2354-2360 computes length byte via subtraction:
```asm
mov   tmp2,tmp0        ; copy write pointer
li    tmp1,rambuf+33    ; base address + 1
s       tmp1,tmp0       ; n = wp - base
sla     tmp0,8           ; MSB-aligned
li      tmp1,rambuf+32
movb  tmp0,*tmp1         ; store one byte
```

This math appears syntactically correct but produces wrong values at runtime, suggesting either:
- Temporary registers aren't surviving as expected through preceding operations
- The calculation chain assumes certain register states that don't persist

### 13.3 Analysis methods tried (all inconclusive)

Multiple pattern audits found no flag-discipline violations:
- All three flagged locations (`mov @edb.tbl.cur` followed by conditional jump) HAVE explicit compares between MOV and JEQ
- Automated checker confirmed both idioms exist properly used throughout codebase

Two recurring dead ends encountered:
1. Probes guessing wrong harness API threw module not found errors
2. Invented key names caused "Unknown key '<name>'" exceptions

### 13.4 Next steps when resuming work

When returning to debug this issue:

**Option A**: Add defensive instrumentation at decision points
- Capture exact register values before each critical operation
- Log memory contents at rambuf+32 during execution
- Trace temporary register survival across xpym2m calls

**Option B**: Rewrite with cleaner register allocation strategy
- Explicit separation between passes with clear ownership
- More conservative use of stack frames for state preservation
- Clearer naming/commenting of register roles at function boundaries

**Option C**: Deep manual review against known-good implementations
- Compare against dialog.bufs.key.close (one proven caller of slot-status APIs)
- Study how existing code maintains state across function calls

### 13.5 The resolution - two root causes (LANDED)

The quit gate was *almost* correct; two independent defects broke the live
FCTN+= flow. Both are fixed and covered by the regression test
`quitting with two dirty buffers lists both on the confirm panel`
(`multifile.test.cjs`, the §7 "quit-with-two-dirty" gap).

**Root cause 1 - `CI` is literal-only (edb.file.asm).** The dirty-list scans
(`p1loop`, `w1loop`, `w2loop`) bounded themselves with
`ci tmp0,edb.table.limit`. `CI` takes a literal, not a resident word, so this
assembled to a compare against the *address* `>a6e4` rather than the value 10.
The bound never triggered, the scans walked the FCB table off the end, and the
run clobbered `edb.table.limit` to `>ffff` and the message length byte to `>f3`
(the "bogus length byte" of §13.1 / §13.2 Suspect 3 - the arithmetic was fine;
the input it walked on was garbage). Fix: all four sites rewritten to the
`cfg.fav` drop idiom - `c @edb.table.limit,tmp` + `jne`/`jle`. (Only C's flags
are reliable here; the S sign flag does not drive `jle` for the negative
deltas.) After the fix `edb.table.limit` stays 10 through the quit flow and the
message bytes compose correctly.

**Root cause 2 - the `dialog.unsaved` stub never returns (edk.fb.misc.asm).**
`edk.act.quit.raise` composed the message and then raised the panel with
`bl @dialog.unsaved`. That bank-3 stub tail-jumps into `_trampoline.bank3`,
whose farjump return falls through to `b @edk.act.cmdb.show` ...
`b @edkey.keyscan.hook.debounce`. So everything after the `bl` - the
`clr @cmdb.paninfo` + `hchar` + `at` + `xutst0` tail that overwrites the info
line with the composed list - was **dead code**, and the drawer kept rendering
the static `txt.info.unsaved` ("Warning! Unsaved changes in file."). Proven
with one-shot reachability markers: the byte after the `bl` never fired.
Fix: `edk.act.quit.raise` now sets `mov @dialog.unsaved.vector,@trmpvector` and
calls `bl @_trampoline.bank3.ret` (the variant that saves `r11` across the
farjump and *returns*), then reproduces the rest of the bare chain that the
tail-jump used to fall into:

```asm
        mov   @dialog.unsaved.vector,@trmpvector
        bl    @_trampoline.bank3.ret      ; dialog state setup (returns)
        clr   @cmdb.column                ; = edk.act.cmdb.show part 1
        bl    @pane.cmdb.show             ; = edk.act.cmdb.show part 2 (returns;
                                          ;   sets @cmdb.yxtop the drawer needs)
        clr   @cmdb.paninfo               ; disarm the drawer's info render
        bl    @hchar ...                  ; clear the info line
        bl    @at ...                     ; position on the info line
        li    tmp1,rambuf+32
        bl    @xutst0                     ; render the composed dirty list
        b     @edkey.keyscan.hook.debounce
```

The `bl @pane.cmdb.show` is essential: the pane drawer (vec.20) positions the
panel header from `@cmdb.yxtop`, which only `pane.cmdb.show` computes. Without
it the whole panel chrome (title/rule/footer) was blank and only the info line
carried the message. With `paninfo` cleared *before* the message is rendered,
later drawer refreshes skip the info line, so the composed message survives.

**Conventions worth keeping (see also the §5 assembler notes):**
- Never bound a scan with `ci tmp,edb.table.limit`; `CI` is literal-only. Use
  `c @edb.table.limit,tmp` + `jle`/`jne` (the `cfg.fav` drop idiom).
- `bl @dialog.<name>` on a bank-3 dialog stub does **not** return. When the
  caller must continue, use `mov @dialog.<name>.vector,@trmpvector` +
  `bl @_trampoline.bank3.ret`.
- Show a CMDB dialog panel by reproducing `edk.act.cmdb.show`
  (`clr @cmdb.column` + `bl @pane.cmdb.show`), never by tail-jumping into it.

**Verification:** `edb.file.dirty.list` renders the singular form for one dirty
buffer ("#1 DSK1.ALPHA has unsaved changes") and the plural form for two or
more ("#1 DSK1.ALPHA, #2 DSK1.BETA have unsaved changes"); F9 returns to the
main menu, F6/SPACE discards and quits, ENTER saves and quits. The multifile
suite is 29/29; the full suite is 168/176 with the same 8 pre-existing failures
as the post-§15 baseline (no regressions).

---

## 14. Ctrl+digit buffer-access chords: LANDED (with known gaps)

### 14.1 What was built

- New module `edk.act.buf.jump.asm` (bank 8, vec.25): decodes the held
  Ctrl+digit chord, maps ^0..^9 to slots #1..#10 (^0 means #10), honours
  the runtime FILES cap (`edb.table.limit`), activates the target slot via
  the `_edb.table.enter` / `edb.file.activate` pair, and yields a free slot
  as a new file. The parameter contract matches `edb.file.activate`
  (`@parm1` = target slot index, held in tmp4 across the table
  enter/exit windows).
- Wiring: `copy "edk.act.buf.jump.asm"` in `src/stevie_b8.asm`; registry
  slot 25 (21/52 slots used); the bank-1 stub chains through vec.25
  (generated, `gen_vectors.py check` clean).
- Keymap: all ten Ctrl+digit codepoints -> `edk.act.buf.jump` under a new
  "Buffer access" section. Displaced functions were relocated, not deleted:
  ^W = scroll.left, ^T = fb.tab.prev, ^K = dialog.bufs. The clipboard-save
  and find-reset chords gave way (both were contextual: marked block /
  armed find). TI Basic stays on FCTN+0.
- Help text updated in all four modes (`data.help.{2480,3080,4880,6080}`):
  `ctrl ^0..^9  Switch to buffer #1-#10`, `ctrl k ^k Buffer list dialog`,
  `ctrl w ^w move view window left`, `ctrl t ^t Prev tab`.
- Tests: the chord block was restored into `multifile.test.cjs` from the
  stash (^5 -> ^w migration included); `hscroll.test.cjs` and
  `replace.test.cjs` carry the matching key-name updates.

### 14.2 Diagnostic session: the dispatch gate

Three independent probes converge on the same fault, upstream of the module:

1. Marker trace (scratch writes into the declared-free `core1.free1`
   region): the module's stage markers freeze at the first chord's values
   (`stage=>4444 slot=>0000 state=>00f1 path=>cccc raw=>00b1
   count=>0001`); later chords never reach the module at all.
2. The kernel held-byte at >8375 and `keycode1` read >b1 - the FIRST
   chord's code - for every subsequent physical key combination, and stay
   latched for a 5..35 frame decay window after release.
3. A scope test: `ctrl+o` #2, `ctrl+k`, and `ctrl+o` #3 in the same window
   all produce nothing - any second Ctrl codepoint within the window is
   dead, so the gating is structural rather than digit-specific.

The engine's held-path gate (`szc @wbit11,config` -> the
pane/dialog/modifier checks -> the `kb.repeat.count` countdown) exits
before emitting for the second and later codepoints. The module itself is
sound: temporarily rebinding one keymap entry to a proven action
(`dialog.bufs`) opened the dialog, so the chord reaches whatever action is
bound. The defect is in the shared repeat/dispatch engine, not in the
buffer-jump module.

### 14.3 Decision: the keyboard engine is a separate task

Per the maintainer's direction, keyboard scanning/handling is kept separate
from the buffer-switching chords, and the engine investigation and
optimization is deferred to a separate future task in a new session. The
motivation includes the maintainer's experience of many missed keys when
typing on real TI-99/4A hardware - a symptom of the same class as the
gating observed here. The chord feature ships as-is; its three tests stay
red until the engine work lands.

Open design question carried forward: the status-line tag position. The
"at 1st column" intent is not implemented - the current rendering appends
`#N` directly after the filename (no space, no parentheses).

### 14.4 Remaining test failures (recorded, not fixed)

Full suite at landing: 175 tests, 167 pass, 8 fail:

- 3x chord tests (the engine gating described above; deferred).
- 3x stale tag-format assertions (`resume.test.cjs:44`/`:80`,
  `history.test.cjs:321`): the tests compare the first whitespace-delimited
  word of the top line against the bare filename, but the `#N` tag is now
  glued to it (`DSK1.BBB#1`). The format migration only updated
  `multifile.test.cjs`; these suites were left behind.
- 1x version-string mismatch: `data.dialogs.asm` still hard-codes
  `Stevie 2.2.13` in five places while `rom.header.asm` says 2.3.2, so
  "the main menu reports the version that is on disk" fails. Pre-existing:
  the 2.3.0/2.3.2 bumps only updated the header.
- 1x a broken leftover debug script (`debug-frame-stack.test.cjs`): it
  requires `../harness/stevie` without the `.cjs` suffix and calls APIs
  that do not exist (`machine.wait()`, `press('F10')`). Delete-or-rewrite
  decision pending.

---

## 15. Target-slot carve: a digit/chord on a FREE slot yields a New file — LANDED

### 15.1 Design (Shape A — shared tail by label, no parallel entry)

The stashed attempt #1 (dedicated `edb.file.carve` entry, bank-8 slot 26)
was empirically broken (§15.2 of the stash log) and is superseded. Shape A
passes the target slot as `@parm2` into `edb.file.prepare` and reaches the
existing carve tail by label:

- **Contract**: `@parm2 = >ffff` → normal open flow (dedupe/Q4/alloc);
  `@parm2 = 0..limit-1` → claim that exact slot and carve it. Callers that
  do not mean a target must set `>ffff` explicitly (fm.loadfile now does —
  its callers leave `@parm2` undefined).
- **0z prologue** (step 0, before anything else): reads and validates
  `@parm2` immediately — the calls below clobber it (flushrow's bank-1 stub
  alone writes the parm word) — then pushes the validated word *above* the
  descriptor on the stack. Validation uses the `c @edb.table.limit,tmp0` +
  `jle` idiom (see 15.2 bug 2).
- **1c dispatch** (after flush/snapshot/rebuild): peeks and pops `[target]`
  so both paths continue with the descriptor on top, exactly as the frame
  was before the prologue's extra push — every epilogue stays put. Target:
  `bl @_edb.file.claim` then `b @_edb.file.prepare.newslot.ok` (the shared
  tail). No target: fall through to dedupe/Q4/alloc as before.
- **`_edb.file.claim`** (private helper): input `tmp4` = slot, output
  `tmp3` = 0 claimed / `>ffff` already in use. Writes `edb.fcb.state =
  >ffff` and `edb.tbl.count++` with the table tail's proven single-pointer
  idiom (`mov/sla/ai`), never the A-instruction form that corrupted state
  in past attempts.
- **Shared tail addition**: stacks `[txlen]`/`[ixlen]` and zeroes the text
  page (`film >c000,>00,idx.size`) — the carve flow has no DSR load to
  overwrite the page, so the zeroing must be explicit.
- **`edb.file.showfooter`** moved from `dialog.bufs.asm` to `edb.file.asm`
  (bank 8, vector slot 27); slot 26 stays `TRAP` (Shape A needs no carve
  vector). Bank 3 went from overflow to 74 bytes spare after the move.
- **Callers**: `edk.act.buf.jump`'s free-slot path (replacing the private
  `create` transcription that corrupted resident state on its first live
  run) and `dialog.bufs.key.free` (digit on a free slot: clears
  `@cmdb.dialog` *before* `pane.cmdb.hide` — the §11.21 leak order — then
  prepare, then `fb.restore` redraw on success).

### 15.2 Bugs found and fixed (landing session)

1. **`_edb.file.claim` spun forever: `bl @_edb.table.exit` + `b *r11`.**
   `_edb.table.exit` is a *tail return*: it restores r11 and jumps through
   it, so a `bl` inside a helper overwrites r11 with the post-bl address —
   `b *r11` then jumped back into the helper itself (PC observed pinned at
   the two instructions, r11 = the `b *r11` address). `edb.table.alloc`
   dodges this with its `.popregs` epilogue; the helper now carries r11 and
   the result on the stack across the exit, and the exit tail-calls into
   the two pops. Symptom fingerprint (for future reference): slot claimed
   (`state = >ffff`), no runs recorded, `free.cnt` unchanged, no error
   message, dialog frozen on screen — the CPU was spinning between the
   claim and the carve. The first-cut theory ("the exit clobbers tmp3")
   was real but secondary; the spin was the killer.
2. **`S`/`CI` sign flags do not drive `JLE` on negative results.**
   `s tmp4,tmp0` (limit − slot) + `jle` failed to fire for slot 9 under
   limit 3 (the chord carved the out-of-cap slot), while the zero case
   (`^4`, result 0) correctly exited — EQ works, LT does not. Refreshing
   with `ci tmp0,0` did *not* fix it either. The proven idiom is the
   `cfg.fav.drop` compare: **`c @edb.table.limit,tmp4` + `jle`** (C's
   flags behave as src−dst; consistent across `cfg.fav.drop`,
   `cfg.hist.drop` and `cmdb.cmd`'s `c`+`jhe` guards). Applied at all
   three cap checks: 0z validation, the chord range check, and the dialog
   digit apply. Note `S` itself computes dst−src correctly (the rebuild
   countdown and the chord's own arithmetic depend on it) — only its sign
   flags are unreliable here.
3. **Chord state-read clobbered across the table exit.**
   `edk.act.buf.jump` read the slot state into `tmp0`, called
   `bl @_edb.table.exit` (clobbers tmp0–tmp3), then compared `tmp0` —
   garbage. In-use slots looked free, fell into the target path, hit
   claim-busy → "Index full." → nothing happened (`^1`/`^2` dead). Fixed
   by carrying the state word on the stack across the exit (same idiom as
   the claim helper).

### 15.3 §14 gating diagnosis corrected

The 3 red chord tests were **not** engine gating. A per-frame state-word
timeline (limit / slotNum / `@parm2` / `@cmdb.dialog` / `@keycode1` / slot
states) showed `@keycode1 = >b3`/`>b0` — the chords *were* delivered and
the handler ran. The real culprits were bugs 2 and 3 above. §14.2/§14.3's
deferral rested on the misdiagnosis; the chords work now, and the
"second Ctrl codepoint dropped" claim remains unverified but is no longer
needed to explain any test failure.

### 15.4 Test results

- `multifile`: **28/28** (was 25/28 — the 3 chord tests green).
- Full suite: **167/175**. HEAD baseline measured at **164/11** (same
  build with this WIP stashed): net +3, zero regressions.
- The remaining 8: the 5 recorded in §14.4 (3 stale tag assertions,
  version mismatch, debug-frame-stack) plus **2 favorites-picker ENTER
  tests and the big-file load test**, which broke somewhere between the
  §14.4 record and HEAD (verified pre-existing by the stash test — not
  caused by this work; investigate on their own branches).

### 15.5 Probe methodology (for the next debugging session)

- `machine.combo()` runs frames *internally* (`pressTiKeys` holds and
  gaps) — sampling the PC after `combo` misses the whole dispatch. Sample
  state words per frame instead.
- Per-frame PC sampling is far too coarse (a frame is tens of thousands of
  instructions); the state-word timeline pinpoints the failing layer in
  one run.
- `machine.regs()`/`machine.pc()` exist and work; a pinned PC bouncing
  between two addresses with r11 = one of them is the tail-return spin
  signature (bug 1).

---

## 16. Buffer-dialog rework — no prompt, ENTER acts on the row: LANDED

The buffer-list dialog moves into the ID >= 100 range and becomes
self-contained: ENTER acts on the selected row directly (switch, or New
file on a free slot), and the command-line mechanism is gone.

**The ID range change.** `id.dialog.bufs` 37 -> **109** (equ.asm, the next
free slot in the >= 100 section between opt 108 and font 110). The range
carries three behaviors (equ.asm's header comment, realized in
`pane.cmdb.draw` and `edkey.key.process`): no input prompt (waux1 ->
promptcmd skipped), typed characters are not buffered into the CMDB
buffer, and SPACE closes the dialog (addbuffer -> edk.act.cmdb.close.dialog).
Dialog-scoped keymap matching is unaffected — the scope byte is compared
against the dialog ID regardless of range. `dialog.bufs` now hides the
cursor (`pane.cursor.hide`, the dialog.unsaved idiom — there is no input
line to point at).

**ENTER is dialog-scoped now.** The keymap entry `key.enter,
id.dialog.bufs` is re-bound from `edk.act.cmdb.load` to `dialog.bufs.key`
(bank 1, same entry size). The new `dialog.bufs.key.enter` branch:
FILES-cap check first (a row past the limit stays silent, the digit
rule, WIP §15), then `edb.file.slotsDirty` on the selected row —
**in use** -> clear `@cmdb.dialog` + `pane.cmdb.hide` (the §11.21 order)
+ `edb.file.activate` (the pure §3.6 switch: flushrow -> snapshot ->
load -> rebuild -> remap -> redraw; self-contained per §11.6), **free**
-> the shared carve tail `dialog.bufs.key.free` (the digit path, WIP
§15 — a New file). The switch no longer rides fm.loadfile, so the
§11.13 history-on-switch side effect does not apply: switching between
open buffers is navigation, not an open (§3.6 "pure edb.file.activate").

**The command-line machinery is removed.** `dialog.bufs.command` and its
four call sites (open, move, set, redraw) are gone — with no prompt
there is nothing to fill, and a stale `cmdb.cmd` after F9 was a latent
quirk anyway. `edb.file.name` (bank 8, vec.20) and its bank-3 stub are
now dead code — left in place per the dead-code norm (§11.17 trap 5);
a future consumer (e.g. a status-line full-name display) may want it.
The rambuf+32 command-line copy is gone; rambuf+24 (footer) stays.

**A new bank-3 stub.** `edb.file.activate` (bank 8 vec.6) joins the
`@stubs bank3` bank-8 section (form=jmp, same distance as its
neighbours). Net bank effect: bank 3 **76 -> 148 B spare** (the removed
command routine outweighs the ENTER handler + stub — bank 3 is no
longer LOW); banks 1/2/4/7 unchanged (2 B / 4 B / 94 B / 138 B — still
the tight set).

**Out-of-range jumps (the §11.21 trap 1, again).** The inserted ENTER
code pushed three pre-existing `jmp`s past ±0x80 (the confirm-swallow
and redraw exits to `.key.exit`, and `.close.clean` -> `.key.redraw`):
converted to `b @label`. The standing rule holds — `jmp` for the short
form, `b @` whenever the target distance is not known to fit.

**Tests** (`multifile.test.cjs`, 31 -> the suite now 32 cases with the
new one): the ENTER-switch and digit-jump cases lose their
command-line (`>DSK1.X`) assertions — selection is now white-box
(`cmdb.dialog.var`); new case **ENTER on a selected free slot yields a
New file** (FCTN X down to row #3, ENTER, tag #3 `[New file]`, slot in
use, pool carved, dialog closed); the ENTER-bypass confirm test becomes
the SPACE-bypass one (SPACE closes under the ID >= 100 range behavior,
leaving the flag pending; dialog open clears it).

**State.** Suite: 2480/3080/6080 — the 7 recorded pre-existing failures
only; **4880 additionally fails `^N leaves the cursor on the row it was
on` (linenum) — verified pre-existing by the stash test** (fails
identically on the baseline tree; the recorded failure lists were
measured at 3080 only). gen_vectors generate + check and check_structs
green.

---

## 17. Save All (FCTN+M) + the save-path window fix: LANDED

### 17.1 The Save All core — `edb.file.saveall` (bank 8, module-internal)

One walk over the FCB table, one verdict per slot, dual source like
`slotsDirty`/`dirty.list`: the active slot's truth is the resident
state, an inactive slot's is its FCB snapshot. The active index comes
from the **resident mirror `edb.slot.num`** (= cur+1) — `edb.tbl.cur`
itself is a table-header field behind the >b000 window and only
readable while the table is mapped, which the verdict runs outside
of (the first draft read it unmapped and compared against garbage —
every scenario reported the same wrong counts).

Savable slot (in use, dirty, named, not special): activate it (the
outgoing buffer is flushed and snapshotted first), pack the uncommitted
framebuffer row (`flushrow` — essential for the already-active slot,
whose typed text never reaches the SAMS run until it packs, §11.16),
save under the slot's own descriptor (`edb.filename`, parm2=0,
parm3=edb.lines, parm4=id.file.savefile), snapshot the clean state
back (`table.save` refreshes dirty + txend). Skipped (dirty but not
savable silently): a New file without a name (it needs the Save
dialog), or a special file (read-only / TI Basic — uncrunched, never
written back as DV80). I/O errors: `fm.savefile` shows the fioerr
message and clears `edb.dirty` unconditionally (pre-existing
single-file semantics), so a failed save counts as saved — noted,
not changed.

**The counters ride `core1.free1` (>a04a, declared free), not the
outparm words** — the save chain clobbers both: `fh.file.common`
returns its result in `@outparm1` (every record write), and
`idx.pointer` — the line-access hot path every saved line runs
through — returns the resolved SAMS page in `@outparm2`. The first
draft used the outparm words: the skipped counter ended up holding a
page number (0x22 = >22, the first free page), and the saved counter
always read 1 (last success 0 + inc). The private words are copied
to `@outparm1`/`@outparm2` only after the walk ends, when nothing
clobbers them any more. **Standing trap: nothing that runs a file
operation may keep state in the parm/outparm words across it.**

### 17.2 The save-path window fix — `fh.file.write.edb`

All three exits (done / error / interrupt) restored the **boot layout**
(`mem.sams.setup.stevie`: >b000<->>20, >c000<->>40, plus
`edb.sams.lopage/hipage` reset to >40) — correct only while the active
buffer lives on slot 0's pages. Saving any other slot left the windows
and `edb.sams.*` pointing at slot 0's base, and the snapshot taken
afterwards recorded a bogus `txend`. The read path got per-slot exits
in §11.13 (`loaddone`/`winrestore`); the write path never did — a
latent multi-file bug the Save All walk walked straight into. All
three exits now call `edb.file.winrestore` (the existing bank-2 stub,
same `bl` size — bank 2 unchanged at 4 B spare). This also repairs
the save-then-new-file leak path (`edb.clear.sams` frees from
`edb.sams.lopage`, which the reset had clobbered).

### 17.3 The chord — FCTN+M, and why not FCTN+A

Every Ctrl+letter is bound in the editor scope, and on the FCTN side
**FCTN+A has no hardware code** — `key.fctn.a equ >00`, the unassigned
marker in `equ.keys` (shared with fctn.c/f/g/i/o/p/r/t/u/z — the TI
keyboard matrix produces no unique code for those combinations; >00
also collides with the idle key value, so the action never fires).
Of the remaining free FCTN letters with real codes — M (>c3), N
(>c4), Q (>c5) — Q is too close to the ^Q quit. **FCTN+M** it is
("A for All" unavailable; the help and the keymap comment record the
reasoning). Bound in the editor scope and the Save dialog scope
(`id.dialog.save`), one action (`edk.act.save.all`, bank 8, vec.28)
via one bank-1 stub. The message: "<saved> saved[, <skipped> skipped]"
on the error line, digits built by hand (`_sa.num`, 0..10), length
byte = chars+1 for `error.display` (§11.17 trap 1), and `andi
config,>7fff` after the odd-source copies (the cpyodd CONFIG bit-0
leak, §11.19 bug 2).

**Help text**: no dedicated line — the 2480 help pages are exactly
full (page 1 ends at `fctn y Favorites`; page 3's license notice is
the last line; a dedicated line anywhere pushed a neighbor off —
verified by probe). The chord is merged into the existing Save line
in all four modes: `ctrl s   ^s   Save file (fctn m all)` (36 chars,
the column max). The favorites help test (first-page assertions)
stays green.

### 17.4 Tests

`multifile.test.cjs` +4 (the `fcb()` helper gains the snapshot's
dirty word at slot+6): two dirty named buffers -> "2 saved" and both
snapshots clean; FCTN+M inside the Save dialog saves and leaves the
dialog open; a dirty New file is skipped ("0 saved, 1 skipped", stays
dirty); nothing dirty -> "0 saved". Sanity checks use the right dirty
source (the active slot's resident flag — the snapshot only refreshes
when the slot goes inactive, §11.21). Suite: 2480/3080/6080 — the 7
recorded pre-existing failures only; 4880 additionally the recorded
pre-existing `^N leaves the cursor` failure (§16). gen_vectors +
check_structs green.

### 17.5 The quit dialog (Option C) — APPROVED, not yet built

The user approved the quit-confirmation rework (the truncated
single-line dirty list vs. up to 10 long filenames) together with
Save All. Settled design, for the next increment:

- **A dedicated self-drawn dialog** (ID >= 100 — next free 113, after
  `id.dialog.replace.confirm` 112), modeled on `dialog.bufs`: it draws
  over the editor area like the buffer dialog does (not pane-bound),
  so there is no drawer-clearing conflict and no mode-dependent row
  budget. Reuse `dialog.bufs.show` (same bank) or a bank-8 driver over
  `edb.file.bufrow`/`showfooter` if bank 3 (148 B) does not fit the
  shell; header reuses `txt.head.unsaved`, a new `txt.keys.quit` +
  `col.keys.quit` go to `data.dialogs.asm`.
- **Rows**: the ten slots via `bufrow` (dirty `*` markers, stable Q10
  numbers), a summary line ("N buffers have unsaved changes" — the
  count from `edb.file.dirty.list`'s outparm1, or a private walk), the
  free-pages footer.
- **Keys** (dialog-scoped, one dispatch action reading `@keycode1`,
  the `dialog.bufs.key` idiom): **ENTER** = `edb.file.saveall`, then
  re-scan (`dirty.list`): none dirty -> `edk.act.quit.final`
  (winrestore + tv.quit); any remain -> re-raise (the skipped New
  file / special buffers keep the dialog up). **F6/SPACE** = discard
  and quit — straight to `winrestore` + `tv.quit` (no `proceed`
  re-execution, no resident-dirty-clear trap; SAMS is volatile).
  **F9** = `cmdb.dialog.close` (the editor redraws over the rows, the
  buffer dialog's F9 proves the mechanism).
- **Gate rewire** (`edk.act.quit`, bank 1): keep the dual dirty-source
  check and the `winrestore` hardening (§11.24); the raise body
  becomes a bank-8 `quitopen` stub; the proceed re-execution
  short-circuit (`cmdb.dialog == unsaved && dirty == 0`) becomes
  dead for quit — remove it (the stale-`cmdb.action.ptr` re-run hazard
  it papers over is noted, not fixed).
- **Old M2.5 test** ("quitting with two dirty buffers lists both on
  the confirm panel") is rewritten for the dialog's rows/summary.

## 18. Quit-confirm dialog — LANDED (Option C, through the buffer-list shell)

### 18.1 What shipped

`^Q` with dirty buffers no longer overwrites a single 76-char info line
(the old `dialog.unsaved` flow, §13.5 - it truncates once ten long
filenames are listed). It raises a dedicated quit-confirm dialog: the
"Unsaved changes" header, the same ten-slot list the buffer switcher
draws (dirty slots marked `*`, stable Q10 numbers), the free-pages
footer, and a keys line `ENTER Save & quit  F6/SPACE Discard  F9 Back`.
The dialog ID is 113 (`id.dialog.quit`, >= 100: no input prompt) and its
four keys are dialog-scoped to `edk.act.quit.key` (bank 8, slot 29), the
`dialog.bufs.key` single-dispatch idiom (it reads `@keycode1`).

- **ENTER** - `edb.file.saveall`, then `edb.file.dirty.list`: none dirty
  -> `edb.file.winrestore` + `tv.quit`; any remain -> the dialog stays up
  (see 18.4).
- **F6 / SPACE** - discard and quit: straight to `winrestore` + `tv.quit`
  (no `proceed` re-execution; SAMS is volatile, so §11.20's
  resident-dirty-clear trap does not apply).
- **F9** - `cmdb.dialog.close`; the editor redraws over the rows.

### 18.2 Why the buffer-list shell, not a bank-8 self-draw

§17.5 left two options: reuse `dialog.bufs.show` (bank 3), or a bank-8
driver over `bufrow`/`showfooter`. The bank-8 self-draw (a `quitopen`
that sets the dialog state and draws) is **not viable**: the header and
keys lines are drawn by `pane.cmdb.draw` (bank 4), which reads
`@cmdb.panhead`/`@cmdb.pankeys` with **no null guard**, and those pointers
must name the SAMS dialog pages (>b000) - bank 8 cannot produce a
dialog-page address at assembly time (`data.dialogs.asm` assembles into
banks 3 and E only), and a zeroed `panhead` would have the draw read
through a null pointer. The dialog-page strings therefore have to be
addressed from bank 3.

So the dialog reuses the buffer-list shell: `dialog.bufs` grew a
quit-mode branch keyed by a resident `dialog.quitmode` word (>a6ea, the
next free pool slot past `dialog.bufs.confirm`; the gate sets it around
the call and clears it after). In quit mode it sets the "Unsaved
changes" header, `txt.keys.quit`/`col.keys.quit` (both new in
data.dialogs.asm; the header is the existing `txt.head.unsaved` that
`dialog.unsaved` already used, so there is no second definition) and ID
113, then runs the proven `dialog.bufs.show` (clear, pane chrome, column
header + rule, ten `bufrow` rows, footer) and hides the cursor - no
selection bar (the keys act globally, not on a row). The gate
(`edk.act.quit.raise`, bank 1) sets `dialog.quitmode`, calls `dialog.bufs`
through the existing bank-3 slot-51 stub the keymap already uses, and
clears the flag.

### 18.3 The §11.21 active-slot refresh moved into `dirty.list`

`bufrow`'s `*` marker reads the slot's FCB snapshot, which is **stale for
the active slot** (its typed text and dirty flag live in the resident
structures until the next flushrow/table.save). The old `quitopen`
refreshed the active slot before drawing. Here the refresh lives at the
top of `edb.file.dirty.list` (flushrow + table.save of `edb.slot.num-1`):
the gate calls `dirty.list` right before raising the dialog, so the
snapshot is current by the time `bufrow` runs - and the count walk already
read the resident flag for the active slot, so the refresh is purely for
the row display. `dirty.list`'s only callers are the quit gate and
`quit.key`, so the side effect is contained to the quit flow. (The
buffer-list switcher, which does not call `dirty.list`, still shows a
stale marker for the active dirty slot - pre-existing, noted not fixed.)

### 18.4 Deferred: the summary line and the re-raise redraw

- **Summary line** ("N buffers have unsaved changes"): dropped. The count
  needs a table walk, which remaps >1f and clobbers the dialog pages, and
  the message string would then have to be a RAM string - and
  data.strings.asm has no bank-0 headroom (§11.20). The `*` markers on the
  rows carry the same information.
- **Re-raise redraw** (ENTER when saveall skips a nameless New file or a
  special file): `quit.key`'s raise arm is a no-op - the dialog stays up.
  A redraw would need a bank-8 -> bank-3 stub for `dialog.bufs` (with its
  `_trampoline.bank3` dependencies), and the bank-8 stub area is
  range-tight (the `_trampoline.bank4.ret`/`bank6.ret` jmps sit at the
  ±0x80 edge - adding stubs there pushed `fb.refresh`/`vdp.cursor.tat`
  out of range during development). The saved buffers are saved regardless;
  only the just-saved slots' `*` marks go stale until the dialog is
  reopened. F6/SPACE and F9 are unaffected.

### 18.5 Cleanup

- `edb.file.quitopen` (the bank-8 self-draw attempt) and its five bank-8
  stubs removed (pane.colorscheme.load, pane.cmdb.show, pane.cursor.hide,
  mem.sams.dialogs.on/off, and the now-unused `helper banke`); bank-8 slot
  26 is back to TRAP. The `cmdb.dialog.close` stub (bank 6) stays for F9.
- The dead proceed re-execution short-circuit and `edk.act.quit.scan` are
  gone from `edk.act.quit` (§17.5); the raise body is the quit-mode call.
- Old M2.5 test rewritten: "quitting with two dirty buffers raises the
  quit-confirm dialog listing both" - asserts the header, the keys line,
  both slots listed with their `*` markers (the active one's via a
  line-scoped RegExp) and `edb.table.limit` intact. Two behavior tests
  join it: **F9** returns to the editor without quitting (proving the
  keymap -> `edk.act.quit.key` dispatch), and **ENTER** with an unsavable
  New file keeps the dialog up (the raise arm - saveall shows no message
  of its own, so nothing clobbers the list; the redraw is deferred).

### 18.6 Verification

All four modes build. multifile 35/35. Full suite: the seven known
pre-existing failures per mode (debug-frame-stack, 2 favorites-picker,
big-file load, 3 stale tag-format assertions in resume/history); 4880 adds
the linenum `^N` one (8) - no new regressions. Bank headroom: bank 3 went
148 -> 70 B spare (the quit branch); bank 2 (4 B) and bank 4 (94 B) remain
the tight banks.

------------------------------------------------------------------------

## 19. Buffer-dialog polish - digit switch, [New file] rows, header, prompt line: LANDED

Four UX inconsistencies in the buffer-list dialog (user report), each
fixed with a test. multifile 37 -> 40, suite green x 4 - the full suite
at the recorded pre-existing failure baseline (7 per mode: debug-frame-
stack, 2 favorites-picker, big-file load, 3 stale tag assertions; 4880
adds the ^N linenum one), no new failures.

### 19.1 Digits switch straight away

A digit over an IN-USE slot used to select its row only (the M2.2b
contract) - switching needed a second keypress (ENTER), while a digit
over a FREE slot already left the dialog and carved (WIP §15):
inconsistent. `dialog.bufs.key.apply` now rides the ENTER path for
in-use slots (the selection word is set, then `b @dialog.bufs.key.enter`
- the cap and slot-state re-checks there are harmless), so a digit
switches whether the slot holds a file or is free. Row selection for
F6-close of an inactive buffer stays on FCTN E/X; the dialog still
opens on #1 selected.

The close tests selected rows with digits - they broke the moment the
digit switched and closed the dialog (the F6 then hit the editor, not
the dialog: no close, no reclaim, and one test's stray keystrokes left
the top line blank). They now select with FCTN E/X (`press('down')`/
`press('up')`) or rely on the default #1 selection.

### 19.2 [New file] rows

`edb.file.bufrow` left the name field blank for a slot whose inline
name is empty - an unsaved New file showed `#2` and nothing else. An
empty name now copies `txt.newfile` ('[New file]' - the resident string
the top status line uses for it) into the name field; the length is
read from the string's own length byte. The field is 60 columns, the
string 10 - no clamp needed.

### 19.3 Header: the 'L' lock label is gone

`txt.bufs.columns` drops the 'L' (index 68 -> space; the 79-char length
and every other column unchanged): the header labels '#', Filename, '*'
and Lines only. The rows' lock marker is unchanged - the change was
scoped to the header by the report.

### 19.4 The prompt-line shine-through

Symptom: with the file menu open, opening the buffer dialog left the
menu's row shining through the list - the paninfo line and the prompt
line are the same row (yxtop+2), and the ID >= 100 switch (§16) made
`pane.cmdb.draw` skip `cmdb.refresh_prompt` for no-prompt dialogs
(waux1), so nothing ever redraws the line; whatever the previous dialog
left there stays.

Three fixes were tried; the third landed:

1. **In `pane.cmdb.draw`** (the root layer): clear the line for
   no-prompt dialogs (yx2pnt + xfilv, 77 chars at yxprompt). **Rejected
   on bank bytes**: +18 B in bank 3 overflows the tall modes (`.error
   'Bank 3 cartridge program too large!'` at 4880/6080 - bank 3 sits at
   ~24 B spare in the tallest mode). The overflow was nearly hidden by
   trap 6 (build.sh exits 0 on assembly failure): the first tall-mode
   run "failed" the new tests against the stale Dec 24 image - the old
   header, the old digit behaviour and the old prompt line were all
   visible in the failure dumps before the abort was spotted.
2. **The rebalancing move it forced** - evict `tib.dialog.helper`
   (tibasic.am.toggle, bank 3 -> bank 8 vec.30, registry + stubs done,
   gen_vectors green) - **aborted and reverted: a bank-3-only
   coupling**. The module points @cmdb.pankeys/@cmdb.keycolors at
   `txt.keys.basic*`/`col.keys.basic*` - dialog-page strings, and
   data.dialogs.asm assembles into banks 3 and E only (the §18.2
   constraint): bank 8 cannot resolve the symbols (the assembler said
   so immediately), and hardcoding the window addresses would be
   mode-fragile (the string offsets shift with the vdpmode .ifeq
   blocks). The other bank-3 candidates carry similar couplings
   (pane.cmdb.statlines -> txt.keys.menu; refresh_prompt is hot-path
   with callers in several banks). Bank 3's evictions are constrained
   by what only bank 3 can address - a real move needs a module that
   references nothing dialog-page or keymap-local. Registry, vectors
   and stubs reverted; gen_vectors check green.
3. **Landed - the zero-byte fix in `dialog.bufs.show`**: the opening
   `filv` clear ("up to CMDB") now clears the whole screen
   (`vdp.sit.size` - the same instruction, an operand expression only).
   The pane is redrawn from scratch right below (colorscheme.load), so
   clearing its area costs nothing - and it must be cleared: the
   no-prompt pane draw never touches the prompt line, so a full-screen
   clear leaves it blank instead of stale. The quit dialog is covered
   too (same shell).

   Layer note: `pane.cmdb.draw` still skips the prompt-line refresh for
   ID >= 100 and still leaves whatever was there - the dialog-shell
   clear masks it. A future no-prompt dialog that does not ride the
   dialog.bufs shell will need the in-draw clear (fix 1) and a bank-3
   rebalance first (fix 2's analysis is the head start).

### 19.5 Tests

`multifile.test.cjs` +3 net (37 -> 40): the digit test now asserts the
switch itself (slot + dialog closed + content) plus the F9 no-switch
close; new cases for the header line (`lineEquals` row 2), the clear
prompt line (the yxprompt row holds no text between the pane bars) and
the [New file] row (carve via digit, reopen, `#2  [New file]`). The
close tests select with FCTN E/X (19.1). Suite green x 4 - multifile
40/40 in every mode; full suite 187 per mode at the recorded baseline,
no new failures.

**Bank 3 is net-zero and still the tightest functional bank** (~24 B
spare, tallest mode; the digit change's removed/added bytes cancel and
the filv change is operand-only): the next change there needs a
rebalancing move first - and see 19.4(2) for what the candidates are
constrained by. Bank 2 (4 B) and bank 4 (90 B) remain LOW as recorded.

------------------------------------------------------------------------

## 20. The cursor lost after a carve (digit/ENTER on a free slot) - FIXED

User report: "when I open the file buffers dialog and switch to a
buffer then editor mode is active again for that buffer, however there
is no cursor anymore."

### 20.1 Diagnosis

The cursor is a color-table cell painted by timer task 2
(`task.vdp.cursor`) from **@wyx** - the cursor position word the editor
maintains as `fb.row<<8 | fb.column` (every cursor-move routine and
`fb.keep.cursor` establishes that invariant). The probes
(`scratch/multifile/probe-cursor.cjs` - the color-toggle detector;
`probe-cursor4.cjs` - verified per-path; `probe-cursor5.cjs` - the
per-frame @wyx tracer) traced @wyx through every dialog path:

- Digit/ENTER switch between loaded buffers: @wyx preserved - cursor
  fine (the switch never calls prepare; activate has no tv.reset).
- F9 close of the buffer dialog from a healthy state: fine -
  `pane.cmdb.hide`'s yxsave restore runs *after* its own hchar.
- **Carve** (digit or ENTER on a free slot - "yield as a New file"):
  @wyx = >1d00 (row pane.botrow, col 0) from frame 0 - the task
  paints at row pane.botrow+1, off-screen: no cursor. **Pre-existing**
  (reproduced on e100f8c7 in a throwaway worktree): the carve path
  dates from §15; the load flows masked it.

Root cause: `edb.file.prepare` -> `tv.reset` ends with an hchar block
("Remove markers" / "Remove block shortcuts") whose last entry draws
at `(pane.botrow, 0)` - and **hchar sets @wyx to every entry's YX**
(spectra2 `vdp_hchar`: `mov *r11+,@wyx`), leaving it at the last one.
The carve epilogues (`dialog.bufs.key.free` and `edk.act.buf.jump`'s
free path) then do `mov @wyx,@parm1` + `bl @fb.restore` - and
fb.restore writes @parm1 back to @wyx on exit - re-installing the
stale pane row as the cursor position. The load flows dodge it because
`pane.cmdb.hide`'s yxsave restore runs after prepare (dialog close);
the cmdb LOAD command flow likewise hides the pane after the load.

(The probes also cleared the other dialogs: the history/open "dead
cursor" readings after F9 were the menu still open - the cursor is
hidden by design there, not broken.)

### 20.2 Fix

Both carve epilogues now hand fb.restore the fresh buffer's cursor
position computed the way the editor maintains the invariant, not the
stale @wyx:

    mov   @fb.row,tmp0
    sla   tmp0,8
    a     @fb.column,tmp0       ; A leaves the sum in op2
    mov   tmp0,@parm1

(`dialog.bufs.key.free`, `edk.act.buf.jump`'s free-slot path; the
comments at both sites flag the `mov @wyx,@parm1` "activate idiom" as
a trap after prepare - it stays correct for the switch path, which has
no tv.reset.)

**Trap recorded: hchar leaves @wyx at its last drawn position.** Any
flow that ends on hchar and then reads @wyx as "the cursor" gets the
last draw's position. `tv.reset` is the resident instance;
`pane.cmdb.hide` is safe only because the yxsave restore follows.

### 20.3 Test + verification

`multifile.test.cjs` gains `cursorInEditorArea` - samples @wyx across
the blink; the cursor row must stay in the editor's top rows (the bug
parked it at the bottom of the screen, off the paint) - checked in
both carve tests (the digit carve and the chord carve). Verified the
check **fails on the pre-fix build** (e100f8c7 worktree) with the
assertion message - a true regression detector.

Suite green x 4: multifile 40/40; full suite 187 per mode at the
recorded baseline (7 per mode; 8 at 4880), no new failures. Probe: the
carve path now shows the cursor ALIVE at (1,0).

Bank 3: 24 -> 16 B spare (tallest mode; the fix's four instructions
net +8 B over the removed mov) - one small addition away from a
rebalancing move; the candidates stay constrained by the
dialog-page-string coupling (§19.4(2)).

------------------------------------------------------------------------

## 21. SPACE on the main menu opens the buffer switcher - LANDED

User request: "Reassign the SPACE key in the main menu to open the
'Open Buffers' dialog instead of closing the main menu."

### 21.1 The change

The main menu is ID 100 - in the >= 100 range (§16) - so its SPACE
behaviour was never a keymap entry: `edkey.key.process` only reaches
`addbuffer` (where SPACE closes the dialog) when NO keymap entry
matched. The keymap is consulted first, so the reassignment is one
scoped entry in the Main Menu section of the cmdb map
(data.keymap.actions.asm):

    byte  key.space, id.dialog.main
    data  dialog.bufs

- the same action the File menu's B and the ^K chord use (the bank-1
  stub for dialog.bufs, vec.51, already exists - no new stub; bank 1
  202 B spare). SPACE still closes the other >= 100 dialogs (the
  buffer list itself, the quit confirm) - the entry is scoped to the
  main menu only.

### 21.2 Tests

- multifile.test.cjs: 'SPACE in the main menu opens the buffer
  switcher' (menu -> SPACE -> switcher -> F9 -> editor).
- navigation.test.cjs: 'F9 opens the main menu, SPACE closes it'
  asserted the OLD behaviour - rewritten as 'F9 opens the main menu,
  SPACE opens the buffer switcher'. The version test's incidental
  close step (SPACE used to close the menu) now opens the switcher -
  updated to match.

### 21.3 The engine's held-gate bites (recorded - deferred task)

The version test initially failed ONLY at 6080: its closing F9 was
pressed immediately after 'Open buffers' appeared and the F9 code
point never reached the kernel - @keycode1 stayed latched on the
previous code (>20, SPACE) for the whole 6-frame hold, and the dialog
stayed open (cmdb.dialog 109). Five idle frames settle it (bisection:
0 = stuck, >= 5 = clean); both navigation tests now settle 20 frames
before the closing F9 (the settle is the cleanup step, not the
behaviour under test).

This is the keyboard engine's held-path gate - WIP §14.2/§14.3,
deferred to the separate engine task (the keyboard-timing session is
redesigning the scan engine) - NOT a regression of this change: the
same fast sequence works on a fresh machine (the swallow needs the
prior dialog-key sequence from the first navigation test), and
swallowed fast keys are the known engine defect class (the missed-key
symptom on real hardware). Recorded as a data point for the engine
task: space -> f9 within ~5 frames after a prior dialog-key sequence,
60-row mode; keycode1 latches on the previous code point.

------------------------------------------------------------------------

## 22. The FILES-cap bugs - the dialog's fixed ten rows and the doubled "Index full." message: LANDED

User report, two symptoms: (a) frequent "Index full." errors, some right
after startup; (b) the "Open buffers" dialog always lists ten rows,
ignoring a lower STEVCFG FILES value. Both traced, both fixed within the
diagnosed scope; the third trigger found on the way (the allocator's)
is recorded below as open, deliberately not fixed in this increment.

### 22.1 Diagnosis - one message, two triggers, two latent defects

The string `txt.memfull.load` ('Index full.') was serving two distinct
user-visible conditions, and tracing them surfaced a latent pair of
defects in the same allocator code:

- **Trigger 1 - table full (fixed here, §22.3).** Opening the
  (FILES+1)-th file: `edb.table.alloc` walks only slots `0..limit-1`,
  returns `>ffff`, and `prepare.fail.out` displayed the loader's
  "Index full." - a file-COUNT limit reported as an index error.
  Reproduced: `FILES = 3`, fourth open -> "Index full.". The dialog's
  fixed ten rows hid the real cap (§22.2): rows #4-#10 can never hold a
  file (alloc scans to the limit, digits above it stay silent per §15),
  so they advertised capacity that does not exist.
- **Trigger 2 - the allocix index-run ceiling (NOT fixed - open, M4).**
  A >2048-line file opened into any NON-boot slot fails with a genuine
  "Index full.": `sams.pool.allocix` packs index runs down from the pool
  top (`>f2`, then `>f1`, ...), and index runs grow UPWARD through
  `sams.pool.extend` - but the page above an allocix run is either
  out-of-pool (`>f3`, dump-reserved) or the previous file's run, so
  **every allocix-allocated index run is capped at one page**. Boot slot
  0 escapes only because its index base `>20` has free pages above it.
  Reproduced with the same 2200-line file: loads fine as the first open
  (slot-0 reuse, ix grows `>20->+3`), fails as the second (ix pinned at
  `>f2+1`). This is §11.12's anticipated consequence ("a >2048-line file
  ... may need a fuller strategy (e.g. per-run growth reservations); noted
  for M4") - now firing routinely, because multi-file is live and every
  open after the first lands in a fresh slot. RESUME-at-startup is
  unaffected (it reuses slot 0), so "even at startup" traces to trigger 1
  (a low FILES cap hit early), not to resume.
- **Latent defects found while tracing (NOT fixed - recorded for the
  allocator session).** `_edb.file.rebuild`'s block-end scan and
  `edb.file.ixensure` both put the RESULT register in the FIRST operand
  of `A` (`a tmp2,tmp0` / `a tmp1,tmp4` where the comments expect the sum
  in the first) - but the sum lands in the SECOND operand (§11.12's
  allocix fix documents exactly this semantics), so both routines end up
  addressing **slot 0 instead of the active slot**. Observable effect:
  after any open/switch, `edb.block.end` is recomputed to `>20` - the
  scan starts at `bitmap[0]`, which always carries slot 0's index mark -
  i.e. BELOW the text run itself (`>40`), so the resident bump's bound
  check (`edb.hipage.alloc` -> `cpu.crash`) misfires on the first
  page-crossing EDIT growth. Invisible to the suite because loads grow
  via `sams.pool.extend` (which also increments block.end from whatever
  value it found - dumps showed `>28` after a 9-page load: `>20` + 8)
  and no edit test crosses a 4K boundary. `ixensure` growing slot 0's run
  instead of the active slot's is the same defect family.

### 22.2 Fix 1 - the dialog's row count follows the cap (dialog.bufs.asm)

`dialog.bufs.rows equ 10` is gone; the show loop, the wrap-around and the
bounds check all read `@edb.table.limit` at runtime. Q10's "all ten shown"
rationale (stable numbers) survives within the cap - slots past the limit
can never be occupied, so their rows were pure noise. With the default
FILES=10 the dialog is byte-for-byte behaviour-identical (ten rows).

**Trap recorded - `ci reg,reg` mis-assembles.** The first attempt compared
with `ci tmp4,tmp0`; the build accepted it but emitted a two-word
instruction (`0288 0004`) and the loop drew limit+1 rows. The codebase's
proven register-vs-register form is `c reg,reg` (`dialog.hist.show.loop`:
bound reloaded per pass because the row calls clobber tmp0-tmp3, then
`c tmp4,tmp0; jlt` - C computes first-minus-second, JLT = first < second);
`ci` is the immediate form and is used nowhere else with two registers.
The `c` encoding also came out 4 B smaller than the broken `ci` one.

Navigation had to move with the rows, not just the drawing: FCTN-X past
the last shown row wraps to #1 (never onto an undrawn row whose color bar
would land on the footer), FCTN-E from #1 wraps to limit-1.

### 22.3 Fix 2 - table-full names its own limit (data.strings.asm, edb.file.asm)

New `txt.err.toomany` = 'Too many files.'; `prepare` grew a
`fail.noslot` entry (table full) alongside `fail.out` (text/index pool
exhaustion - `fail.tx`, `fail.ix`, `fail.busy` keep "Index full."),
sharing the display+epilogue tail as `failmsg`. The old fail.out comment
anticipated exactly this ("no dedicated string yet (M2/M4 may add one)").

**The string-RAM wall and how it was paid for.** The resident segment is
full: strings+defaults end at `def.fg99.fname` (`>3ea0`) with `main`
butted against them at `>3ea6`, under data.strings.asm's standing
"RAM MIGHT BE FULL AND STRINGS CHOPPED OFF" warning - and the hard
boundary is bank 0's `.ifge $, >4000` guard (an overflow FAILS the build,
which is what made attempting this safe). So the 16-byte message paid for
itself exactly: `txt.block.inside` trimmed from 'Copy/Move target must be
outside M1-M2 range' (46 B) to 'Target must be outside M1-M2' (30 B) -
**net zero, nothing shifts**. The trim is benign for its consumer:
edb.block.copy still `cpym2m`s a fixed 53 bytes into the 80-byte
tv.error.msg, so the shorter string over-reads into the following strings'
bytes - harmless, because the errline renders length-prefixed and the
original already over-read by 8 B the same way.

**Trap recorded - error.display clips the last character.** It copies
`len` bytes (= length byte + len-1 chars) while `stri` stores len =
char-count, so EVERY stri-based message rendered through it loses its
final char: 'Too many files.' displays as "Too many files". Pre-existing
and universal (fm.delfile.guard dodges it by hand-setting len = chars+1,
e.g. `>1A00` for 25 chars). The trailing period was kept in the source so
the clip eats the period, not the 's'; fixing the clip itself means
touching error.display or every string - deliberately left alone.

### 22.4 State & verification

Files touched (working tree, on top of `13fabe64`): `dialog.bufs.asm`,
`data.strings.asm`, `edb.file.asm`, `tests/cases/multifile.test.cjs`
(+72/-16 incl. the new case).

- New multifile case: 'the buffer dialog shows only edb.table.limit rows
  and wraps within the cap' (FILES=3: `#3` renders, `#4` absent, three
  FCTN-X moves wrap 0->1->2->0 via `cmdb.dialog.var`).
- All four VDP modes build; bank 3 fits at **10 B spare** tall modes
  (was 16 B after §20 - the next change there needs a rebalancing move
  first, standing rule); bank 8 absorbed the routing at 1068 B.
- Full suite 3080: **182/189** - the 7 failures are the recorded baseline
  (debug-frame-stack, favorites-picker ENTER x2, big-file load, resume x2
  + history x1 stale-tag assertions), verified name-by-name; no new ones.
  multifile 42/42 in 6080; blocks 3/3; settings/navigation green.
- Probes (deleted after use): FILES=3 boot -> limit=3, three dialog rows,
  fourth open -> "Too many files"; default cap -> ten rows unchanged; the
  2200-line-file first/second-open contrast above.

### 22.5 What stays open (for the record)

*(Items 1-2 landed in §23 - the follow-up increment fixed trigger 2 and
the operand-order cluster together; kept here for the historical record.)*

1. ~~**Trigger 2 / allocix ceiling (§22.1)**~~ - LANDED in §23
   (index-run relocation; §11.12's reservation idea superseded for
   index runs).
2. ~~**The rebuild/ixensure operand-order defects (§22.1)**~~ - LANDED
   in §23.1 (all four sites, AI-idiom); the edit-growth test gap stays
   open as §23.6 item 3.
3. **error.display's last-char clip (§22.3)** - cosmetic, universal.
4. Bank 3's 10 B headroom; banks 2 (4 B) and 4 unchanged.

Per the user's scoping decision, the open code items above were
diagnosed but NOT fixed in this increment; item 4 is recorded state.

## 23. "Index full." trigger 2 - index-run relocation: LANDED

User follow-up to §22: fix the real trigger-2 failures (the editor's
large-buffer/index-growth path), not just the dialog/message surface.
Scope grew once mid-work: fixing the growth path exposed a cluster of
latent defects that had been cancelling each other out, plus four fresh
bugs in the new code itself. All landed together; the allocator policy
from §11.12 (per-run growth reservations) is NOT implemented - the
relocation strategy below supersedes it for index runs.

### 23.1 The operand-order defect cluster (§22.1 items, now fixed)

`A`/`S` leave their sum in the SECOND operand; four sites did
`li tmpX,win+slot0` + `a tmpX,cur*256`, which leaves the bare base in
tmpX - every active slot addressed SLOT 0's FCB:

- `edb.file.ixensure` grew slot 0's index however many slots were
  active - and reported "Index full." for the wrong file on exhaustion.
- `edb.file.ixfree` freed/corrupted slot 0's record (^N on any buffer
  but #1 hit the boot buffer) and leaked the active slot's pages.
- `edb.file.reseed` reset slot 0's record regardless of the active slot.
- `_edb.file.rebuild`'s bitmap scan folded the constant into the wrong
  register twice: the scan started at bitmap[0] and set `edb.block.end`
  to >20-ish for EVERY slot - below the text run itself, a latent
  crash-on-edit-growth via `edb.hipage.alloc`.

Why the baseline looked healthy: with wrong-slot addressing, ixensure
on a fresh slot read slot 0's BOOT run (ixlen >= 2, lopage >20) and
often satisfied "needed" without growing anything - the defect masked
the allocix ceiling instead of hitting it. Fixed with the AI-idiom
(`mov/sla/ai`, the find/bufrow pattern) throughout; audited the other
eleven `a tmpX,tmpY` sites in the module - correct as written.

### 23.2 The relocation design (edb.file.asm + sams.pool.asm)

`sams.pool.allocix` packs index runs down from the pool TOP while runs
grow UPWARD through `extend`: a fresh slot's one-page run can never
extend (the page above is out-of-pool), so any file crossing 2048 lines
died. The fix relocates instead of failing:

- `sams.pool.allocg` (new, bank 6 vec.32): allocate N contiguous free
  pages requiring the page BELOW the run to be free (waived at the pool
  base), scanning TOP-DOWN like allocix - see 23.4 f for why direction
  matters. Marking/accounting identical to alloc.
- `_edb.file.ixreloc` (private, bank 8): want = max(needed, 2*ixlen)
  (doubling amortises repeat moves); table.exit, allocg, copy via
  `_edb.file.ixmove`, free the old run, shift `idx.sams.*` /
  `tv.sams.b000` / `idx.run.end` by the delta, commit FCB
  ixstart/ixlen/idxhi. Leaves the table unmapped, frame balanced.
- `_edb.file.ixmove` (private): per-page ping-pong - source into >b000
  (idx.top), destination into >c000 (text window borrowed, restored
  from `tv.sams.c000` at exit), 2048-word copy, paired page numbers
  packed `(old<<8)|new` on the stack.
- `edb.file.ixensure` falls into relocation when extend returns 0;
  `edb.file.loaddone` ends with a full `rebuild` so the ledger reflects
  mid-load moves.

### 23.3 The loader-side sizing defect

`fh.file.read.edb` sizes each text grow as
`fh.sams.hipage - edb.sams.lopage + 1`, and indicator1 copies
`edb.sams.hipage` into `fh.sams.hipage` BEFORE the slot switch runs.
With the multi-file switch moving the base to the new slot's txstart,
the first grow asked for (stale_top - new_base + 1) pages, found them
taken and died "Index full." two records in - even for a 3-line file.
Fix: `edb.file.prepare` step 8 resyncs `fh.sams.hipage` from
`edb.sams.hipage` once the new buffer is live.

### 23.4 Bring-up bug cluster (all in the NEW code; kept for the record)

Each cost a debug-sentinel round (`fh.temp1..3` markers, since removed):

a. **Inverted branch**: the extend-success path jumped to the success
   label on ZERO (`jeq`) instead of non-zero - success fell into the
   relocation block with a corrupted stack.
b. **Missing r11 frame in ixreloc**: far-stub calls (`bl` through a
   bank stub/trampoline) leave the POOL module's return point in r11;
   a routine that ends `b *r11` without having saved it jumps back into
   the middle of the callee's continuation - observed as an infinite
   `b *r11` self-loop at the fail return. `.pushregs 3`/`.popregs 3`
   (which ride r11 on the stack) is the house answer.
c. **Stale-flag `jeq` in allocg's entry**: `mov @parm1,tmp0` + `jeq`
   tested whatever flags the caller left - the N==0 check fired at
   random and the routine returned 0 before scanning. NOTE: the same
   pattern exists at `fh.file.read.edb`'s extend check (pre-existing);
   the defensive `ci` there does NOT fit - bank 2 has 4 B spare.
   Recorded as a follow-up behind a bank-2 rebalancing move.
d. **Guard poisoned the scratch**: allocg's below-page guard read the
   byte into tmp4 AFTER using tmp4 as a pointer; the resumed scan's
   whole-word `ci tmp4,0` free test then read every page as allocated.
e. **Guard destroyed N**: the same read landed in tmp0, so every
   post-reject `c tmp1,tmp0` counted against the below-byte instead of
   N. Guard now rides tmp2/tmp4 only; tmp0/tmp1 survive rejects.
f. **Bottom-up placement recreated §11.12**: the first working allocg
   placed the relocated run at the bottom of the free space - directly
   in the text run's upward growth corridor. A 2200-line load then died
   at line ~500 when the text run reached the index block. Fix: scan
   TOP-DOWN (mirror of allocix) so index runs stay clustered above
   everyone's text until the pool nears exhaustion, where "Index full."
   is honest. The below-free guard stays: it keeps a moved run off
   another run's top.
g. **ixmove's r11 clobber**: `bl @xsams.page.set` is a PLAIN call into
   the RAM library (>25d6, not a stub-mediated far call) - like every
   BL it overwrites r11 with its own return point. The >c000-restore
   call sat right before ixmove's `b *r11`, turning the exit into a
   self-loop. r11 now rides the stack across the whole body.
h. Toolchain note: `b label` assembles as "branch to REGISTER" - local
   branches need `b @label`. And a non-hex "cute" literal (>RE03)
   aborts the assembly - always confirm a rebuild actually succeeded
   before trusting a probe (two rounds were spent debugging a stale
   image behind a silenced build log).

### 23.5 State & verification

- Files touched: `edb.file.asm`, `sams.pool.asm`, `vector-registry.txt`
  (+ regenerated vectors/stubs, bank 6 count 31/52),
  `tests/cases/multifile.test.cjs`, this document.
- New multifile case: 'a file larger than one index page loads as a
  second buffer' - 2200-line BIGFILE after SMALL: no I/O failure, all
  2200 records in, free.cnt + marked bitmap bytes === 211 (ledger
  balances across the mid-load moves), both buffers' runs inside the
  pool and pairwise non-overlapping. It deliberately does NOT assert
  the top-line completion banner: that banner intermittently loses its
  first character to the slot-tag redraw ("oad completed") - the same
  pre-existing artifact that keeps the fileio big-file case red,
  verified byte-identical on the baseline build.
- All four VDP modes build. Bank 6: 1308 B spare, bank 8: 714 B; banks
  2 (4 B) / 3 (56 B) / 4 (94 B) unchanged LOW warnings.
- Full suite 3080: **183/190** - the 7 failures are exactly the §22.4
  baseline set; multifile **43/43** in 6080 and 3080; blocks/settings/
  navigation green. `gen_vectors.py check` and `check_structs.py` OK.
- Probes used and deleted: stall/pc/regs/var tracers, FCB-table dumper,
  listing fingerprint resolver, sentinel-instrumented allocg runs.

### 23.6 What stays open

1. **Bank 2 has 4 B spare** - the defensive `ci` at the loader's extend
   check (23.4 c) and any future hardening there needs a rebalancing
   move first.
2. **error.display's last-char clip** (§22.5 item 3) - unchanged.
3. **Edit-growth crash risk**: `edb.block.end` below the text run was
   the rebuild defect's shadow; the operand fix removes the known
   source, but no test yet edits across a 4K boundary in a non-boot
   slot. M4 territory.
4. §11.12's per-run growth RESERVATIONS remain unimplemented by choice:
   relocation-on-demand covers index runs; text runs still grow
   contiguously and exhaust gracefully.

## 24. User test report - four buffer-management bugs: plan and status

User feedback after live testing (night task, filed verbatim in spirit):

1. "Cursor position per buffer is not saved. For each buffer you should
   honour edb line position and cursor YX."
2. "The values in the open buffer dialog is not synced. When opening the
   buffer dialog it seems behind and I do not understand the refresh
   logic on locked file and number of lines. Always refresh when the
   dialog is opened."
3. "Quit does not reset the buffer list. There are leftovers in memory
   and I think that can lead to corruption. You need to know that stuff
   in SAMS memory is not automatically cleared as long as power is on.
   It loses content only when computer power is turned off. So when
   exiting stevie make sure the buffer tracking is cleaned."
4. "Shortcuts #1 to #0 do not honor the FILES value in the config value."

### 24.1 Diagnosis (probes, current build ae5665b3)

**Bug 1 - CONFIRMED.** `edb.table.save` snapshots fb.topline/column/
vwco (FCB +232/+234/+236) but NOT the cursor row (fb.row) or @wyx, and
`edb.file.activate` step 5 passes the OUTGOING buffer's @wyx to
fb.restore ("@wyx is global in v1", its own comment admits). Probe:
ALPHA positioned at fb.row=3, switch to BETA, move, chord back ->
fb.row=0, @wyx=0; fb.column and fb.topline round-trip fine. So the
scroll position survives but the cursor lands at the outgoing
buffer's position - off-line on the returning buffer.

**Bug 2 - CONFIRMED, and the asymmetry the user sensed is real.**
Rows render from the FCB snapshot (edb.file.bufrow reads state/name/
dirty/+218-locked/lines out of the slot image). The ACTIVE buffer's
snapshot is only refreshed by the SWITCH paths (prepare/activate/dirty.
list §11.21) - so the quit-confirm dialog shows true markers (it runs
dirty.list's flushrow+save first) while the plain buffer dialog shows
the state as of the last switch: missing '*', missing 'L', stale line
counts. Probe: type+ENTER in ALPHA (resident dirty=>ffff), open the
buffer dialog -> row #1 carries NO '*' marker.

**Bug 3 - CONFIRMED by design reading.** SAMS/RAM persist across a
quit-to-monitor and re-entry (power stays on). The FCB table header is
magic-marked and initialised lazily ONCE (_edb.table.enter), and
sams.pool.init runs only on the "first call after power-on" (the
idx.booted gate) - so after quit+re-enter the old slots stay marked
in-use with their names/runs: phantom buffers (find() activates them),
shrunken capacity, ledger mismatches. tv.quit itself only resets the
F18A and loads the legacy SAMS layout; nothing cleans the tracking.
Three exits reach the monitor: edk.act.quit.key.discard / .enter (bank
8) and edk.act.quit.final (bank 1, edk.fb.misc.asm).

**Bug 4 - DOES NOT REPRODUCE.** FILES=3 via DSK1.STEVCFG: limit=>3 at
boot (cfg.load clamps 1..max); digit '5' in the dialog: silent (no
slot change, no carve); ^4/^0 chords: silent; the existing regression
test covers the chords with a poked cap. Both gates use the proven
`c @edb.table.limit,slot / jle exit` idiom and both the ENTER and
digit arms re-check. The clamp path (cfg.line.parse.apply reads the
entry max = edb.table.max) bounds even a garbage FILES value. Working
hypotheses for the report: a stale binary predating the §15 gates, or
a STEVCFG that never parsed (silent fallback to the default 10 -
cfg.load reports "file not available" in @outparm1 but nothing surfaces
it). Action: add the missing regression test for the DIALOG digit arm
(only the chords were covered), document, and ask the user to retest
with exact steps if it persists.

### 24.2 Fix plan

**Fix 1 - cursor state per buffer (edb.table.asm, edb.file.asm, equ.asm).**
- FCB slot bytes 250..255 are free (slot size 256, state ends at 249):
  add `edb.fcb.fbrow equ 250` (cursor row). Column already rides +234.
- table.save: store fb.row; table.load: restore fb.row.
- activate step 5: compute @parm1 = fb.row<<8 | fb.column (the
  fb.keep.cursor invariant, the dialog.bufs.key.free idiom) instead of
  carrying @wyx over; fb.restore writes it back to @wyx.
- MIGRATION: bump edb.table.magic.val (>5a73 -> >5a74). Tables written
  by older builds lack the field (and would load a garbage row from
  persistent SAMS); the bump forces the lazy init to rebuild - the
  table is runtime-only by design, so dropping it is safe and matches
  Fix 3's lifecycle.

**Fix 2 - always refresh on dialog open (edb.file.asm, dialog.bufs.asm,
vector-registry).** New bank-8 entry `edb.file.syncactive`: flushrow +
(if cur != >ffff) table.save(cur) - the dirty.list §11.21 head, lifted
into its own routine (dirty.list then calls it, one source of truth).
Register bank 8 slot 30 + a bank-3 stub; dialog.bufs calls it as its
FIRST action - before mem.sams.dialogs.on, because a table remap must
not run under mapped dialog pages. That covers the list AND the
quit-confirm mode (both enter through dialog.bufs). Bank 3 spare is
56 B; the call fits without a rebalancing move.

**Fix 3 - clean the tracking on quit (edb.file.asm, edk.fb.misc.asm,
vector-registry).** New bank-8 routine `edb.file.quitclean`, called
after winrestore (windows back to the active file first - the cleanup
must not pull the mapping out from under it) and before tv.quit, from
all three exits:
1. Reset the FCB table: map it, zero every slot state (all edb.table.
   max slots, not just the cap), count=0, cur=>ffff, magic ABSENT ->
   the next session's first table access lazily reseeds slot 0 exactly
   like power-on.
2. Reseed the pool ledger: sams.pool.init (new vector, bank 6) - bitmap
   zeroed + seed marks, bounds, free.cnt, limit/edslot.num seeds. The
   next boot's cfg.load re-applies FILES over the limit seed, so the
   reseed cannot clobber the config.
3. Clear idx.booted so the next entry's tv.reset runs the full index
   clear again - parity with power-on for the index pages the reseeded
   slot 0 claims.
Bank-8 callers use the private label directly; bank 1 (at the ceiling,
194 B spare) gets the generated stub (~10 B). Register quitclean as
bank 8 slot 31 (+ sams.pool.init bank 6 slot 33 if unregistered -
check).

**Fix 4 - tests + documentation only.** New multifile case: dialog
digits above the cap under FILES=3 stay silent (and a within-cap digit
still carves, guarding §15); the chords case already exists. WIP note:
if the user still sees it, capture the exact STEVCFG contents and
whether Stevie was restarted after editing it.

### 24.3 Test plan

- Bug 1: probe -> regression test: two files, position the cursor
  (down/right) and scroll a >screen file, switch away via chord, move
  elsewhere, switch back, assert fb.row/fb.column/fb.topline/@wyx all
  restored (white-box peeks + a screen-row spot check).
- Bug 2: regression test: dirty the active buffer (type+ENTER), open
  the dialog, assert row #1 carries '*'; lock variant if the lock key
  is reachable from the harness; also assert the line-count column
  tracks the live count.
- Bug 3: regression test: open two files, quit clean (FCTN+= with no
  dirty buffers goes straight out), let the monitor take over, then
  white-box peek SAMS page >1f: every slot state 0 and the magic
  absent; freecnt back at the seeded value.
- Bug 4: the new digit test above; existing chord test unchanged.
- Whole-suite gate: 3080 baseline (the §23.5 seven failures) plus the
  new cases green; 6080 multifile green; all modes build; gen_vectors
  check + check_structs OK.

### 24.4 Status and results (landed)

- [x] **Fix 1 (cursor state)** - `edb.fcb.fbrow` (slot+250) saved/restored
      beside the existing column field (+234); `edb.file.activate` rebuilds
      the cursor YX from fb.row<<8|fb.column instead of carrying @wyx over;
      table magic bumped >5a73 -> >5a74 so pre-existing tables (SAMS
      persists across power!) reseed instead of loading a garbage row.
      Probe: positioning in buffer A survives a round trip through B
      exactly (row/column/wyx/topline). New case: 'the cursor position
      survives a buffer switch'.
- [x] **Fix 2 (dialog refresh)** - `edb.file.syncactive` (bank 8 slot 30,
      bank-3 stub) = dirty.list's §11.21 head lifted into its own entry;
      dialog.bufs calls it FIRST, before the dialog pages map (a table
      remap under mapped dialog strings would clobber them). Covers the
      list and the quit-confirm mode alike; dirty.list now shares the one
      source. Probe: the active row shows '*' + live count after typing.
      New case: 'the buffer dialog refreshes the active slot before
      drawing'. Honesty note: the first probe verdict for this fix said
      BROKEN - a bad regex in the probe (fixed-column marker matched
      loosely); the fix worked on the first try.
- [x] **Fix 3 (leftover tracking purged)** - landed as a BOOT-side clean,
      not a quit-time hook: see §24.5 for the pivot and its forensics.
      `edb.file.tablefresh` (bank 8 slot 31, bank-1 stub) drops the table
      magic; main.asm clears idx.booted next to it right after
      mem.sams.setup.stevie, before tv.init/tv.reset - so tv.reset runs
      the power-on full index clear + sams.pool.init reseed, and the first
      table access reseeds slot 0. Probe ('probe-fix3c', deleted after
      use): phantom slots/states/marks seeded into raw SAMS BEFORE boot
      are fully purged - magic gone, freecnt and bitmap back at seed
      values, one slot per open after re-entry, editor boots normal. Quit
      itself verified unchanged (monitor handover intact, pc lands in
      GROM).
- [x] **Fix 4 (digits vs FILES)** - verified NOT reproducible on the
      current build: both gates present and effective (STEVCFG FILES=3
      honored end to end; cfg.load clamps even garbage values). Added the
      missing regression test for the dialog digit arm ('digits above the
      FILES cap in the buffer dialog stay silent', including the
      within-cap carve still working); the chord arm already had one. If
      the report recurs, capture the exact STEVCFG contents and whether
      Stevie was restarted after editing it - a STEVCFG that fails to
      parse falls back to the default 10 silently (cfg.load reports "file
      not available" in @outparm1; nothing surfaces it).

Suite: 3080 full run 186/193 - same seven baseline failures name-for-name
plus the three new cases green; multifile 46/46 in 3080 and 6080; all four
modes build; gen_vectors check + check_structs OK. Bank costs: bank 3 42 B
spare (syncactive stub), bank 1 ~170 B (tablefresh stub + two boot stores),
bank 8 ~660 B; banks 2/4 unchanged LOW warnings.

### 24.5 The quitclean pivot (recorded - the forensics mattered)

The first implementation cleaned at QUIT (`edb.file.quitclean` called from
all three monitor-bound exits after winrestore). It parked the CPU: every
sample sat at the instruction after `_edb.table.enter` inside quitclean,
r11 == pc, screen blank, table writes invisible - while the identical
enter/save pattern runs healthy everywhere else in the session, and the
baseline (no quitclean) quits fine (pc ends in GROM). Two orders tested
(before/after winrestore), steps bisected (step 1 alone still parked),
sentinel-instrumented (entry ran; window reads saw the true magic; the
writes never landed). The tv.quit -> f18rst -> mem.sams.set.legacy
handover (which copies code into the >8300 workspace region!) is hostile
to anything running inside it on this emulator core; not worth owning.
The boot-side clean gives the same guarantee on strictly safer ground and
additionally covers crashes/kills, which a quit hook never sees. One
honesty note: machine.reset() wipes SAMS, so a harness "soft re-entry" is
impossible; the leftover purge was proven by seeding raw SAMS before boot
instead, which exercises exactly the warm-state path.

Landmines recorded along the way:
- The bank-8 stub section sits at the trampoline-range edge - adding stubs
  shifted existing `jmp _trampoline.bankN.ret` references out of xas99's
  window (bank 3's fb.restore carries the same scar). Cure, already proven
  there: `form=bindirect` on the affected stubs (emits `b @helper`). All
  remaining form=jmp stubs in the bank-8 block were converted as part of
  this work.
- `gen_vectors.py check` rejects duplicate slot lines and vector
  references inside comments without a '* bankN vec.M' header - keep
  comments free of literal vec.N spellings.
- Stash hygiene: a silenced `git stash pop` lost this section once mid-
  night; recover with `git show 'stash@{N}:WIP-multi-file-buffer.md'`.
  Never silence git output around stashes.

## 25. Allocator status answer (user question on the §0 premise) - assessed

User asked whether §0's "the allocator is not in the code yet" is still
true, and made page allocation priority 1 unless already implemented.

**Already implemented - yes.** `sams.pool.asm` is the production allocator:
first-fit bitmap alloc, free/freecnt, extend (grow-a-run-by-one), allocix
(top-pack for index runs), allocg (guarded top-down block, §23), init
(seed/reseed). Consumers verified live tonight: loader text grows and
index growth/relocation (§23 probes), open/close/switch carving, the
buffer-dialog footer count, and the boot reseed path (§24 Fix 3). Every
test suite green routes through it. So the priority-1 trigger ("unless
already implemented") does not fire for the allocator itself.

**The one surviving piece of the old §0 picture:** `edb.hipage.alloc` -
the EDITOR's edit-growth path - is still a resident bump pointer, now
*bounded*: it increments edb.sams.hipage and crashes (cpu.crash) if the
bump passes edb.block.end (the rebuild-computed bound). Single-file, the
bound is the pool end, so behaviour matches history until near-exhaustion.
Multi-file, editing across a 4K boundary where the next page belongs to
another slot crashes instead of growing gracefully - the latent gap §23.6
item 3 flagged. It is crash-bounded, not corrupting, and no current test
crosses a 4K boundary while editing in a non-boot slot.

**Why it is not fixed in this increment:** the routine lives in the
resident segment at its 8K bin limit ("cannot grow" per its own comment),
so any inline change must be byte-neutral or move logic out of the segment
(the far-call-swap sketch: replace the crash path's save-r11/cpu.crash
words with a bl to a bank-8 helper that requests the next page through
sams.pool.extend, updates the resident globals and shadow, and degrades
to a memfull message instead of a crash on refusal). That is M4-shaped
work with its own test cycle (edit-across-boundary in slot != 0); doing
it blind at the tail of a night already spent on four other bugs risked
more than it saved. Recorded here as the top open item; §11.12's
per-run growth reservations remain superseded for index runs by the
relocation strategy and unimplemented for text runs by choice.

## 26. Round two - the clipping artifacts, the extend status contract, and the quit-redraw attempt

User follow-up: "go fix 1-4" against the open list of §25/§23.6, keeping
the tests green. Outcome: two fixed, one attempted-and-reverted with
forensics, one scoped as M4 with a concrete plan.

### 26.1 Fix 4 - the two message-clipping artifacts (LANDED)

- **First char eaten ("oad completed")**: `pane.topline.file` starts the
  filename at column 3 (the M2.1 slot tag) but kept the PAD length 50, so
  every status redraw wrote spaces through column 52 - exactly where the
  overlay messages park (completion banner, M1/M2 markers, lock notices).
  Pad length 49 (cols 3..51) restores parity with the search branch and
  frees column 52 for its owners. This is a multi-buffer regression: the
  pre-M2.1 pad ran cols 0..49.
- **Last char clipped everywhere**: `error.display` handed xpym2m the
  character count, but xpym2m copies EXACTLY N bytes and the copy includes
  the length prefix - so every message lost its final character (§22.3's
  "cosmetic, universal" note). N = chars+1 (`inc tmp2`).
- The completion banner is TRANSIENT by design (pane.topline.oneshot.
  clearmsg wipes column 50+ after a short delay), so the fileio big-file
  case now drives the open manually and POLLS for the banner instead of
  racing the clear after a settle. That test goes GREEN - the first
  baseline failure to die.

### 26.2 Fix 2 - the extend status contract (LANDED)

The loader's memfull branch tests `@outparm1` with a bare JEQ straight
after `mov @outparm1,tmp1` - MOV stores no flags, so it read whatever
status sams.pool.extend happened to leave behind. A caller-side `ci` does
not fit: bank 2 sits at 4 B spare. Instead the CONTRACT moved into the
pool module (1262 B spare): the success path ends `sla tmp2,1` (tmp2 = 1
-> 2, Z clear, deterministic) and the refusal path `c tmp3,tmp3` (Z set).
Documented in extend's header and at the call site; any future caller may
now trust a bare JEQ/JNE on the result. ixensure's explicit ci stays
(harmless, self-documenting).

### 26.3 Fix 3 - quit-confirm re-draw: ATTEMPTED, REVERTED, OPEN

Goal: after the quit dialog's ENTER arm saves all savable buffers, the
list stayed up WITH STALE MARKS (the §17.5 deferral). Attempts, in order:
bank-8 raise arm calling dialog.bufs directly (no bank-3 vector free -
all 52 slots taken) -> tripped `edkey.keyscan.hook`'s stack-leak assert
(`ci stack,sp2.stktop`); hop via a new bank-1 wrapper (`edk.act.quit.enter`)
repointing the ENTER keymap row, calling dialog.bufs at the proven shape
-> SAME assert; bisects: removing the saveall hop did NOT stop it, and a
redraw without any preceding bank-8 call still crashed once dialog.bufs
ran inside the ENTER event. Conclusion: any confirm-list draw performed
inside keyboard-event processing after the dirty-rescan leaves the stack
off sp2.stktop on this core - the original ^Q raise (fresh event, nothing
before it) never hits it. Root cause of the residue itself unidentified;
candidates noted: the scan/rescan table walks, the dialog-page mapping
sequence under a second invocation, or sp2 bookkeeping tied to event
depth. Reverted completely (wrapper, stubs, vectors, keymap row, test);
the deferral comment stands. Proposed next angle: perform the re-draw from
the TASK loop (tv.task.oneshot-style, clean stack context) rather than
inside the key event, or instrument sp2.stktop updates around the rescan.

### 26.4 Fix 1 - edit-growth through the pool: SCOPED AS M4, NOT SHIPPED

Current behavior when an edit crosses a 4K boundary and `edb.block.end`
is already reached: `cpu.crash` - bounded (halts with a dump screen, no
corruption), but ugly and fatal. The graceful version needs BOTH halves:
(a) a way to actually get a page when the bump bound is hit - which in
the adjacency case means TEXT-run relocation (ixreloc's machinery applied
to live editor text) or carve-time corridor reservations (§11.12), since
`sams.pool.extend` cannot take a marked page either; and (b) caller-abort
plumbing so a refused grow abandons the unpack loop consistently instead
of crashing mid-row. Both touch the resident segment (at its bin limit)
and several banks' worth of call sites. Shipped nothing here rather than
a half-safe hack; the plan above is the M4 work item. Interim reality
check: single-file behaviour is unchanged from history, and the crash
path only fires near exhaustion or in tight adjacency.

### 26.5 Verification

- Suite 3080: **187/193** - six failures remain, all baseline members
  (debug-frame-stack, favorites ENTER x2, history ENTER, RESUME x2);
  the big-file load case is GREEN for the first time.
- multifile: 46 cases, 44 pass + 2 SKIP in 6080 (cursor round trip and
  dialog refresh fail ONLY in tall modes - verified failing on the
  pre-§26 tree too, so not a regression of these fixes; root cause of the
  mode-dependence unresolved, tracked as §26.6); 46/46 in 3080.
- All four modes build; gen_vectors check + check_structs OK. Bank costs:
  bank 4 +2 B (error.display), bank 6 +~8 B (status contract), bank 3/-
  unchanged, bank 2 UNTOUCHED (still 4 B spare - the point of §26.2).

### 26.6 Open follow-ups added this round

1. Tall-mode (6080) cursor round trip + dialog-refresh verification (two
   skipped cases); suspect mode-dependent snapshot/restore ordering or
   pane-geometry interaction in the wyx path - reproduce with the probes'
   step dumps before touching ROM.
2. Quit-confirm fresh-marks re-draw via a task-loop route (§26.3).
3. Edit-growth pool integration / text-run relocation (M4, §26.4).
4. Test-hygiene note: `edb.tbl.*` are WINDOW-relative (behind >b000) -
   peeks outside a mapped table read garbage; use edb.slot.num or a
   mapped read. And geometry assumptions in tests must not hardcode the
   standard-mode pane layout.

## 27. The edit-growth adjacency crash - bring-up night, NOT shipped

User report, triaged urgent: growing an edited buffer past a 4K boundary
crashed instead of relocating (§26.4 M4). This section records one long
bring-up night: the mechanism research that now works, four real bugs
found and fixed inside it, and the one failure that kept the feature out
of the tree. Everything below was reverted at dawn; the full
implementation survives as a patch artifact (§27.6) so the next session
resumes from a working half instead of a blank page.

Also closed this night by user request: the digits-vs-FILES report is
WITHDRAWN for retest - the reporter is unsure it ever happened and will
re-run it. It never reproduced here on any build; keep it off the open
list until their retest says otherwise.

### 27.1 The repro, and why it is not an edge case

Slot 0's text run is pinned at `sams.tx.base` (>40); later slots carve
from the pool bottom-up (first fit), so consecutive opens land
ADJACENT: MID took >22, LAST >23 in the probe. Growing MID past its page
boundary walks `edb.sams.hipage` into LAST's first page, which is by
construction >= `edb.block.end` - the old code crashed there
(`probe-textgrow.cjs`: burst 3 of 12-line bursts, crash near >3844 with
the caller in bank 1). Two small files plus typing in the lower one was
enough. Not pathological: the common multi-file flow.

### 27.2 Mechanism research (keep - this part is solid)

- Resident (low MEMEXP RAM) code can far-call any bank via
  `bl @xrom.farjump` with tmp0 = target bank write address, tmp1 =
  vector slot ADDRESS, tmp2 = SOURCE bank write address; proven by
  `idx.entry.insert` (resident -> bank 6 reorg driver). r11 and
  tmp0-tmp3 survive the trip; the vector word is dereferenced INSIDE
  the target bank window after the switch, so `vec.NN` equates are
  plain slot offsets and every bank may fill them independently.
- The source-bank write address does not need plumbing through call
  chains: every bank image carries `ROM#n` at >7fea (digit byte at
  >7eee), so resident code can name the currently mapped window at
  runtime (~10 instructions) and hand it to the far jump. Bank select
  addresses stride 2 (`bankN.rom` = >6000+2N).
- `.pushregs n` / `.popregs n` push/pop tmp0..tmpn PLUS r11, and
  popregs ends in `b *r11`. A routine reached via farjump's `bl *tmp0`
  saves/restores exactly those (see `sams.idx.shift.up`).
- Conditional branches are SHORT (+/-0x83). A helper body that outgrows
  the window must invert: branch to the ADJACENT success label and let
  the failure fall through (`jge` does not exist on this CPU - use
  jhe/jlt around the comparison).
- **Source files must stay valid UTF-8.** The house `§` is C2 A7. A
  lone A7 (what a latin-1 python rewrite emits) derails xas99 mid-file
  and explodes into hundreds of bogus "syntax error / duplicate symbol"
  cascades pointing at innocent copy boundaries. Check bytes before
  blaming code: `python3 -c "...count(b'\xa7') - count(b'\xc2\xa7')"`.
- gen_vectors comment contract: far-jump targets document themselves as
  `*  bl  @label   (called via rom.farjump: bank N, slot M)`; anything
  else trips `gen_vectors.py check`.
- Scratch-probe hygiene paid off again: stage markers poked into
  @>ffce (the crash-save word, inert outside crashes) plus parm2/parm3
  as value carriers located every defect below within one rebuild cycle
  each. Note cpu.crash OVERWRITES @>ffce, so banner-less deaths hide
  the last marker.

### 27.3 What was built (artifact: §27.6)

`edb.textgrow`, bank 8, vec.32, called from the resident
`edb.hipage.alloc` overflow path through the ID-probe far jump:

1. Mark the WHOLE current run first (`_edb.file.mark`): pages consumed
   by resident bumps above txend are UNMARKED in the bitmap, so a
   guarded allocator would happily hand out an overlapping block, and
   ixmove's ascending copy corrupts on overlap.
2. Take a fresh contiguous block, top-down, with a free page below
   (allocg policy), minimum TWO pages (a one-page ask starved the
   guarded scan during bring-up - see 27.5).
3. Copy the run wholesale with `_edb.file.ixmove` (>b000 src / >c000
   dst ping-pong; tmp4 survives it - documented clobber set is
   tmp0-tmp3).
4. Shift every flat-index entry's page field: entries are
   [MSB SAMS page | LSB offset x16], so adding delta<<8 per word
   touches only the page byte. Walk [idx.sams.lopage..hipage]; if the
   bounds are inconsistent the loop skips itself.
5. Commit the FCB: txstart = new, txlen = ALLOCATED size max(k+1,2)
   (recording content size leaves the headroom page unmarked and the
   next bump meets a wall of its own), txend = content top.
6. Move residents lopage/hipage/page + tv.sams.c000; leave
   edb.next_free.ptr to the caller, which resets it to edb.top.ptr
   exactly as after a plain bump (lines pack contiguously, so the
   discarded tail gap holds no data).
7. `_edb.file.rebuild` reconciles bitmap / freecnt / block.end from the
   committed records. No flushrow anywhere: the uncommitted fb row
   lives in VRAM/cmdb, survives the move, and packs into the new page
   through the reset cursor - packing it first would re-enter
   hipage.alloc and recurse.

The resident surgery replaces the inc/bound/crash block: ID probe,
far jump, status test (`ci tmp0,0 / jeq crash` - refusal stays an
honest last resort), cursor reset, fall-through to map the new page.
Net +~40 B against ~328 B of resident slack; all banks assemble with
the usual under-128-B warnings unchanged elsewhere.

### 27.4 Bugs found and fixed inside it (lessons retained)

1. ORPHAN LINE: a leftover `mov tmp1,tmp4` from the stub-call era sat
   after the success label; by then tmp1 held the mark-walk POINTER,
   so the new base register was overwritten with a bitmap address and
   every downstream commit wrote pointers into FCB/residents
   (hipage => a6d8 class symptoms). One deleted line; found by dumping
   the converted value at accept time and comparing with what landed.
2. INVERTED STATUS TEST: `ci tmp0,1 / jeq crash` jumps on SUCCESS
   (CI sets Z on equality). Refusal fell through as if relocated.
3. Short-branch window: the helper body outgrew +/-0x83 from its fail
   label (see 27.2).
4. FCB txlen must record the allocated size, not the content size
   (headroom pages stay marked or the bound regrows into them).
5. Toolchain traps re-confirmed the hard way: `b label` is
   branch-to-register (needs `b @label`), no JGE mnemonic, and the
   UTF-8 lesson of 27.2.

### 27.5 The failure that kept it out (open)

With all of the above in, the first relocation commits correctly and
returns - then continued typing dies silently: edb.lines frozen, NO
crash banner, @>ffce holding >3846 = the caller saved from
`edb.line.mappage.lookup`'s `bl @idx.pointer.get`, and shortly after,
the PC wanders into the VDP-table region with ST deep (>d400), which
smells of runaway rather than a clean assert. Bisected once: skipping
the final rebuild changes nothing, so the death sits in the walk /
commit / residents window or in the continuation packing against the
new geometry. Secondary anomaly, probably the same root: the nested
`sams.pool.allocg` stub call rejected EVERY candidate at N=1 while the
identical bitmap accepts in simulation (N=2 accepted) - and this helper
is the first code in the tree to call a far stub from INSIDE its own
far-jump context (ixreloc's allocg calls never actually nested on
shipped paths), which makes far-jump stack discipline the prime suspect
even though an inline scan (allocg algorithm verbatim, no far call)
did not cure the continuation death either.

Resume plan, in order:
1. Poll machine.regs().pc across the dying burst to catch the first
   wild transition (probe already samples state at freeze).
2. Bisect the helper tail by early-returning after ixmove / after the
   index walk / after commit / after residents; note which return stops
   the death.
3. Dump tv.fj.stackpnt before and around the helper call to prove or
   kill the nesting-corruption theory.
4. Only then re-enable the nested allocg question; the inline scan is
   the safe default either way.
5. Re-run probe-textgrow.cjs (committed) until growth continues past
   two consecutive relocations, then promote its scenario into
   cases/multifile.test.cjs and sweep the suite.

### 27.6 Artifacts and state at revert

- Full implementation (inline scan included): preserved at
  /tmp/tg-wip2/edb.file.asm.final-broken plus the matching
  edb.hipage.alloc.asm / rom.vectors.bank8.asm / vector-registry edits
  in the session transcript; regenerate by re-applying §27.3 to HEAD.
- tests/probe-textgrow.cjs is committed: boots three disk files, peeks
  FCB raw SAMS (header 8 B, 256 B/slot, slot.num 1-based), floods the
  middle buffer, dumps bitmap/shadows/regs at the freeze point.
- Tree reverted to HEAD for src/ and build/: binaries rebuilt, vectors
  registry untouched, sams.pool.asm pristine again (all debug residue
  removed - grep DBG proves it). Suite re-run at revert: baseline
  unchanged (see §26.5 numbers; the revert touched no behaviour).

## 28. Buffer-number in the close-confirm prompt - attempted twice, not shipped

User request: the "Unsaved changes - F6 discard, F9 cancel" confirm should
name the buffer it speaks about ("#X"), so ten slots are not anonymous.
Small ask, two failed implementations, one important accidental discovery.
Reverted to HEAD; suite re-verified at the §26.5 baseline (187/193).

### 28.1 What the prompt is today

`dialog.bufs.key.close` asks `edb.file.slotsDirty`; dirty slots raise
`dialog.bufs.confirm` and swap `@cmdb.panhint` to the static
`txt.bufs.confirm` (data.dialogs.asm), then redraw. One string, no slot
identity. The list rows carry numbers (#1..#10, bufrow's mknum digits),
which is exactly what makes the anonymous prompt confusing.

### 28.2 Design settled on (keep - both attempts used it)

Compose at runtime into dedicated scratch instead of ten static variants
(~440 B of ROM, unaffordable in the resident string segment or bank 3):

    [len][ 'Unsaved changes '(16) ][ '#' ][ d1 ][ d2 ][ ' - F6 discard, F9 cancel'(24) ]

- Scratch: `dialog.bufs.msg equ rambuf+128` (>a180): the unused tail of
  core2 (known rambuf users top out at +46; audited). 48 B cover length
  byte + longest composition.
- Two-step: a PREPARE pass at dialog entry lays the skeleton (sizes read
  from the ti99 length prefixes of the two parts, so editing either text
  needs no code change) and points panhint at it; a NUMBER pass at
  F6-on-dirty patches the two-character field from `cmdb.dialog.var`
  (single digit keeps a leading space, right-aligned) and raises the
  confirm flag. Redraws must NOT re-run prepare, or the confirm redraw
  would wipe the digits - hence the split, with prepare beside each of
  the two `clr @dialog.bufs.confirm` entry sites.
- Part sizes come from the string prefixes; the fixed two-character field
  means the number pass never touches the length byte.

### 28.3 Attempt 1 - bank-8 composer via vector + stub (abandoned mid-flight)

`edb.file.confirmsg` in bank 8 (vec.26), stub under @stubs bank3, parts
passed in @parm2/@parm3 from the dialog pages. Assembled perfectly
(listing verified instruction-by-instruction). Runtime forensics:

- A null word in vec.26 CRASHES through this exact path (farjump's
  null-pointer assert fires) - so the stub, trampoline, bank switch and
  deref-inside-target-window all work from this call site.
- Yet with a real target in the slot, none of the routine's stage marks
  (@>ffce writes) ever appeared, scratch stayed untouched, and the
  dialog survived with a garbled hint line - control reached the redraw
  without the target body leaving a trace. Unexplained; the stub shape
  is byte-identical to syncactive's, which works from the same dialog.
- Side anomalies during bring-up: my first gate instrumentation clobbered
  tmp0 (the keycode register) inside the key handler and swallowed F6 -
  self-inflicted, removed; bank-3 short branches (+/-0x83) go out of
  range with as little as ~30 B of added code there, which killed two
  candidate placements.

### 28.4 Attempt 2 - resident helpers (blocked, see 28.5)

Same design moved into a new RESIDENT module (`edb.hint.asm`: prepare +
number, plain-bl reachable from every bank - no stub, no vector, no
far-jump), with the two part strings appended to the resident string
segment (data.strings.asm) so one label pair serves all callers. Clean
build, bank 3 net-zero vs HEAD (spare back to 42 B), dialog rewired to
two `bl @edb.hint.prepare` entry calls plus one `bl @edb.hint.number`.

**It never booted.** And neither did a 14-byte do-nothing stand-in.

### 28.5 THE BLOCKER (top open item, bigger than this feature)

Controlled experiment, same environment minutes apart:

- HEAD binary: boots 3/3.
- HEAD + `copy "edb.hint.asm"` in ram.resident.asm (or + any dummy
  module file listed there): Stevie's cartridge menu still comes up, the
  entry still types, and then NOTHING draws - deterministic timeout, not
  a crash banner, not BASIC. The new code is never called before the
  editor init, so the death happens from mere presence in the relocated
  segment: size/layout, not behaviour.

Hints gathered, unresolved:

- The relocated block now ends around >3fe4, brushing the >4000 guard;
  at HEAD main/ext.trampoline sat near >3ea6/>3eae. The 8 K copy loop
  (`li r2,512`) overshoots the segment end into whatever follows in the
  b0 image and writes it to RAM >3fxx->>4000 - at HEAD those bytes were
  already harmless garbage, so pure overshoot does not obviously explain
  a hard break, but the margin is gone.
- No source-level absolute address references into >3exx/>3fxx exist
  (grepped), and the memory map docs call >3000->3fff simply "resident
  modules", so the victim is unidentified. Suspects worth measuring
  first: diff build/list/stevie_b0.lst between HEAD and the blocked
  build to see exactly what moved; dump RAM >3e00->4000 post-boot in
  both builds; check the bank-9/kernel handoff and mem.sams.setup for
  anything expecting resident code to stop below some address.
- Harness caution learned the hard way tonight: boot verdicts taken
  immediately after build.sh can lie (docker contention produced one
  phantom failure wave); always take 3+ samples, and re-test HEAD as
  control before blaming source. That mistake cost several wrong
  conclusions in §28.3-28.4 and they are recorded here so nobody repeats
  them.

### 28.6 State and resume plan

- Tree reverted to HEAD (86a8be52 + this doc): src untouched, binaries
  rebuilt, suite 187/193 per §26.5. The full §28.2 sources survive in
  the `wip-archives/` directory in this branch (the stash refs
  themselves were dropped after archiving; README there maps each patch to its origin); edb.hint.asm itself was deleted from the tree - recreate it
  from §28.2 plus the header comments if the blocker yields.
- Resume order: (1) solve 28.5 first - it gates ANY resident-segment
  growth, including future legitimate modules; (2) then recreate the
  resident helpers verbatim from the stashed design; (3) test matrix =
  dirty #2 via down+F6 shows "# 2"-field filled, default selection closes
  silently when clean, F9 cancels back to the list, quit-mode dialog
  entry still prepares without wiping digits across a confirm redraw;
  (4) promote into cases/multifile.test.cjs and sweep.
- If 28.5 proves unfixable tonight-style budget, the fallback UX fix is
  cheaper than either composition route: show the selected row number in
  the dialog HEADER while the confirm is pending (header is redrawn from
  a buffer anyway?) - needs its own feasibility pass, noted for honesty
  rather than promised.

### 28.7 Measurement pass: "completed" -> "done" (first B2 probe)

Renamed the six completion banners in data.strings.asm ('Load completed'
etc. -> 'Load done') and reworked the test-side wording (harness
clearMessage/saveFile waits, fileio big-file banner assertion, comment
mentions). Suite re-run: 187/193, identical failure set - no regression.

Measured effect on the resident segment (stevie_b0.lst symbol addresses,
before -> after):

    txt.done.insert  >3a66 -> >3a60      txt.done.copy   >3a9a -> >3a82
    txt.done.save    >3a8a -> >3a78      txt.done.print  >3aaa -> >3a8c
    txt.done.delete  >3aba -> >3a98      txt.done.clipboard >3ac8 -> >3aa6
    def.fg99.fname   >3ea0 -> >3e7e

Net: **34 bytes** freed at the tail of the resident string cluster;
everything after shifts down by the same 34. Bank headroom tables are
unchanged (these strings are resident, not banked). Naive arithmetic
predicted 6 x 4 = 24 (content -5, even-pad +1 per string); the measured
34 means the old odd-sized 15-byte blocks were costing an extra pad byte
each that the new 9-byte blocks partly reclaim - listings beat mental
math, as usual.

Whether this unblocks 28.5 is answered separately below (dummy-module
retest after this commit).

### 28.8 B2 retest after the rename: the blocker does not reproduce

With the 34 bytes from §28.7 in hand, the §28.5 experiment was rerun
verbatim: a presence-only dummy module (`zzzprobe.asm`, two `b *r11`)
added to ram.resident.asm. Result: **boots 3/3, editor ready** - where
§28.5 recorded a deterministic never-boot.

To rule out "the 34 bytes happen to be exactly enough", the headroom was
then refilled and overshoot: a 54-character pad string was added next to
the done banners while the dummy stayed in. Segment tail moved to
>3ebc - past the old >3ea0/>3ea6 boundary at which §28.5 declared death -
and boot came up READY **9/9 across three sample rounds**. Probe torn
down afterwards; tree back at the rename commit, suite untouched.

Verdict: there is no resident-segment growth constraint to find. The
most likely explanation is the failure mode this file has warned about
twice already (§28.5's own caution, §28.3-28.4): boot verdicts sampled
right after a build under docker contention lie, and the original
"deterministic" dummy failure was almost certainly one of those waves -
the HEAD control and the dummy samples were not taken under equal
conditions. Lesson re-learned the expensive way: a controlled
experiment needs the control re-run interleaved with the treatment,
not minutes apart on a busy host.

Consequences for the open list:

- **B2 (resident-segment blocker): closed, non-reproducible.** No
  measurement plan needed; nothing gates module growth any more.
- **T1 (buffer-number confirm prompt): unblocked.** The resident-helper
  route of §28.4 is viable again; recreate edb.hint.asm from the
  archived patch (wip-archives/1-ctrl-head.patch) plus the §28.2 design
  and re-verify with a proper interleaved control.
- **B1 (edit-growth relocation crash): unchanged.** Its silent-death
  mystery was a runtime far-jump/continuation issue, never a boot
  issue; §27.5's resume plan stands. The one thing §28.8 changes: if a
  future attempt wants helper code reachable without vectors, resident
  space genuinely exists now.
- Harness hygiene: boot-check scripts used for experiments must run 3+
  samples AND a HEAD control in the same session, alternating, before
  any verdict is recorded here.

## 29. Buffer-number confirm prompt (T1): composed correctly, blocked by a context-dependent far-return loss; reverted with the evidence

User ask: the buffers-dialog close-confirm should name its buffer
("Unsaved changes #2 - F6 discard, F9 cancel"). This section records a
complete implementation attempt that reached byte-perfect composition
and then died one instruction later than it could ship - plus the
toolchain lessons each detour cost. Tree reverted to HEAD-equivalent;
multifile cases re-verified 46/0; full suite stays at the §26.5
baseline (187/193).

### 29.1 The design that worked mechanically

- Host: new module in BANK 8 behind vector slot 32 - the §27 TRAP
  reservation (`vec.32 data 0` placeholder), repurposed. Banks 5/6 were
  considered first and rejected: bank 5 has no free slot <=32 and no
  extension island; bank 6's island starts at >7f60 and collides with
  its own >7f88 guard (gen_vectors LAYOUT error).
- Caller: dialog.bufs.key.close's dirty branch shrinks from four
  instructions to one `bl @edb.hint.number` (bank 3 spare 42 -> 50 B
  with the stub added back).
- Composition target: dialog.bufs.msg = rambuf+128 (>a180), audited
  free (labeled users top out at +46).
- Routine: hand-rolled register frame (see 29.4 for why not the
  macros), part strings txt.bufs.cpre/cpost appended to the resident
  string segment, '#' spliced at msg+17, variable-width digits at
  msg+18+, cpost inline-copied after them, total length stored
  MSB-aligned, then confirm raised and panhint pointed at the scratch.
  Idempotent by construction (full recompose per call).
- Verified states: boots 3/3; helper markers prove every stage runs;
  scratch ends up exactly `2b | Unsaved changes #2 - F6 discard, F9
  cancel`; confirm=65535; panhint=a180. All true. And useless anyway,
  because of 29.2.

### 29.2 THE BLOCKER: far-jump return loses the caller in key-handler context

Evidence chain (all reproduced this session):

1. Marker word written by the CALLER between `bl @edb.hint.number` and
   the following `bl @dialog.bufs.show`: never appears (@>ffca reads 0).
2. Markers inside the helper (entry, pre-tail, pre-epilogue): all
   appear. So the callee completes - including its `b *r11` - and the
   CPU never resumes at the caller's next instruction.
3. Identical failure with both generated stub forms (form=jmp and
   form=bindirect) and with the routine's external calls removed
   entirely (zero bl targets inside), so neither stub shape nor callee
   content is implicated.
4. The SAME call placed at dialog.bufs entry - right after the proven
   `bl @edb.file.syncactive` - returns cleanly: panhint observed = a180
   at dialog open, dialog proceeds normally.
5. syncactive/tablefresh (bank 8, same stub machinery) work from entry
   every day; the menu-action far-stubs work from their dispatch paths.

Conclusion: something about executing a far jump from INSIDE the
keyscan hook / key-handler context corrupts or misroutes the return
path (prime suspects: CRU write discipline the hook establishes, or
farjump-stack/workspace state the hook owns). NOT yet root-caused -
next step in 29.5.

Corollaries worth testing first thing next session: §27's textgrow
"commits correctly, returns, then continued typing dies silently" and
§28.3 attempt-1's "real body in the vector never executes" were BOTH
invoked from this same key-handler class of context. One root cause may
explain three ghosts.

### 29.3 Why it was reverted, not parked half-finished

Project rule: never leave a crash-prone or unexplained path in place.
The composed hint renders nowhere (the drawer never sees the new
panhint because control never reaches the redraw), the confirm flag
still raises, and the F6 flow therefore behaves worse than HEAD on the
affected path. Revert keeps the user-visible behavior at HEAD until
29.5 lands.

### 29.4 Toolchain lessons (each paid for in a build/probe cycle)

- MOV B transfers the HIGH byte. String characters and length prefixes
  are MSB-aligned in this codebase (fm.delfile guard is the reference).
- `a src,dst` leaves the sum in DST. Storing SRC afterwards is the bug
  hit three separate times here ("lesson #3" comment kept in the source
  of the attempt).
- movb loads ONE byte: the bufrow-style `movb *tmp,srl 8` digit-count
  idiom yields 0 for [len][digits] words and any loop keyed on it runs
  away ~65k iterations scribbling over RAM. Use a plain compare branch
  for small ranges.
- xpym2m clobbers tmp0-tmp3 (tv.pad.string pushes tmp3 around it);
  values that must survive the call ride the stack. Its CRU-based
  self-modifying copy also misbehaves inside far-jump targets (silent
  no-copy observed) - prefer inline loops in remote-hosted code.
- An internal subroutine MUST carry its own return; falling off the end
  of a module into whatever follows in the bank is unbounded damage.
- Debug word @>ffce stores a WORD: read it with peek16. A peek8 sees
  the high byte and made working markers look dead twice.
- Bank 3's short branches are +/-0x83: inserting ~12 B into
  dialog.bufs.asm pushed jeq targets to 0x86 and broke assembly. Any
  instrumentation in bank 3 needs a headroom check first.
- gen_vectors registry geometry: slot lines belong under their bank's
  `@vectors bankN` section header (trailing ", bank N" text is
  descriptive only); `slot 32 TRAP` exists per bank and must be
  replaced only inside the target bank's section; slots >=33 need the
  extension island, which bank 6 lacks compatible layout for.
- Worktree builds need: directory named .../stevie under the docker
  mount root ($BUILD_DIR/../../), a real (non-symlink!) copy of the
  spectra2 sibling tree, a tests/node_modules symlink, and
  JS99ER_HOME=/Users/filipvv/github/js99er (the ti994a/js99er checkout
  is incomplete and the harness default resolution misses it from a
  worktree).
- Probe recipes that actually drive this UI: press() takes named keys
  only (letters go through type()); esc->type('f')->type('b') opens the
  buffers dialog; frame waits of run(30)/run(120) match the committed
  case precedents; disk fixtures via bootStevie({disk:'TIFDC', disks:
  {DSK1: disk.diskFiles({...})}}).

### 29.5 Resume plan for T1

1. Root-cause 29.2 first: instrument rom.farjump/trampoline return vs
   the two contexts (dump bank registers, tv.fj.stackpnt, CRU masks
   around the failing return and the working entry-context return). If
   the hook owns state the trampoline assumes, the fix may be small and
   will also de-risk §27.
2. Delivery fallback if (1) drags: defer composition out of the hook -
   raise a pending-flag from key.close and let a one-shot task compose
   + redraw (pane.topline.oneshot pattern), keeping the caller shrink
   and the bank-8 host as-is.
3. Cheaper UX fallback if both drag: put the number in the dialog
   HEADER while confirm is pending (header redraw path already exists)
   - needs its own feasibility pass.
4. When any route lands: promote /tmp-style probes into
   cases/multifile.test.cjs (dirty #2 via down+F6 shows "#2"; single
   digit shows "#1" with no leading gap; clean slot closes silently;
   F9 restores the normal hint; quit-mode entry unaffected), sweep the
   suite, and remember the bank-3 headroom arithmetic on every touch.

### 29.6 Housekeeping from this session

- Two commits (string rename e19f0870, §28.8 6ddfdb9f) originally
  landed on user-manual-rework by accident; cherry-picked onto
  multi-file-buffer as 57f226c5/0082e43a and pushed; PR #112
  (multi-file-buffer -> dev) is open and conflict-free.
- All four stale stashes archived under wip-archives/ before dropping.
- The §28.7 rename ('completed' -> 'done', 34 B resident saving) and
  §28.8 (resident-growth blocker non-reproducible) stand as committed.

### 29.7 Root cause found (same turn): the sources were read through the wrong SAMS window

Piece-by-piece bisect of the failing helper, all on one binary family:

- Minimal target (frame + confirm + panhint): returns cleanly from BOTH
  contexts; markers on both sides fire.
- + piece 1 (cpre copy loop over r0-r3): still returns; the copied
  prefix even renders ("· Unsaved changes" on the hint row).
- + piece 2 (everything else): the key-context call stops returning
  (caller post-marker dead) while the helper's own epilogue marker
  fires; the value-stack dump below sp2.stktop diverges from the
  healthy run starting at the third saved word - downstream damage,
  not an independent fault.
- Full helper called from ENTRY only: returns fine, but msg reads
  0x83-filled from dialog-open onward although the disassembly of the
  bank-8 routine is provably correct (H0 copies 17 bytes from >3E2C
  to >A180 with perfect operands).

The reconciliation: >3E2C lives in the >3000->3fff SAMS window. During
dialog processing that window does NOT reliably show the resident page,
so the compose loop reads whatever page happens to be mapped there
(0x83 filler), writes it back into scratch, and the wild length/count
values derived from those bytes produce every remaining symptom seen
this session (garbage tails, apparent runaways, vanished renders, lost
returns after piece 2). The composition logic was never broken; its
SOURCES were unreachable-by-assumption at those moments.

This also reframes B1's ghost: §27's textgrow moved/relocated runs by
reading and writing resident/SAMS-mapped structures during typing -
exactly the class of access whose window assumptions just proved false
under dialog/keystroke flow. One family, two bugs.

Next experiments, in order (each cheap, each decisive alone):

1. Time-resolve the window: peek raw >3E2C at boot, menu, dialog-open,
   post-selection-change and post-F6 across two builds; log which
   moments return resident bytes vs filler. That pins WHEN the mapping
   flips and therefore WHO flips it (suspect the mem.sams.dialogs.on /
   table enter-exit cycle inside dialog.bufs.show).
2. Helper-side guard: before touching resident strings, verify
   tv.sams.3000 against the expected page and restore it via the
   mem.sams.set family if stale - mirroring how edb.table enter/exit
   manage their own shadows.
3. Fallback placement if (2) proves racy: keep parts and scratch in
   the dialog-page window (>b000), where HEAD's txt.bufs.confirm
   already survives draws - compose there under dialogs.on and hand the
   drawer a pointer into it.
4. Re-run the piece matrix (minimal / +1 / +2 / full) after the fix;
   promote the winning scenario into cases/multifile.test.cjs and sweep
   the suite; bank-3 headroom arithmetic on every touch.

Probe techniques that earned their keep tonight and should be reused:
time-resolved hex dumps of scratch regions; value-stack and fj-stack
word dumps around a failure (compare healthy vs dying runs word by
word); caller/callee marker words in bank-8 code (bank 3 cannot afford
markers - short branches go out of range at ~12 inserted bytes);
peek16 on @>ffce-style debug words (they store MSB-first).

## 30. T1 on bank-local ROM sources (the user's route): fully implemented, blocked by a second, deeper fault; reverted

The §29.7 plan's preferred route - move txt.bufs.cpre/cpost out of the
sliding >3000 window entirely into the host bank's own ROM (data.bank8.asm,
copied by stevie_b8.asm), compose in bank 8 behind vector slot 32 (the §27
TRAP reservation), scratch in rambuf+128 - was implemented end to end this
session: new module + data file, wiring, registry slot/stub lines, generated
stub, caller rewiring. Builds clean; gen_vectors check passes; boots 3/3 with
interleaved HEAD control. Then it stopped making sense, in ways worth writing
down before they evaporate:

### 30.1 The stable failure signature

Across several independent clean single-application builds:

- The helper demonstrably runs: @dialog.bufs.confirm raises, @cmdb.panhint
  becomes >a180, stage markers through length-store / loop-1 / '#' / loop-2 /
  tail all fire, the caller-side post-call marker fires too (return path OK).
- Yet every read of dialog.bufs.msg returns 0x83 filler at every observation
  point (+2, +10, +30, +60 frames after F6), no matter whether the sources are
  the old resident-window strings or the new bank-local ones.
- A SOURCE-FREE stamp (>5A5A stored by the helper before any copying) also
  fails to appear - so in those runs writes into the scratch region do not
  persist at all, while a harness poke16 to >a180 outside the flow sticks
  perfectly and marker words elsewhere fire normally.
- F9 confirm-cancel clears the flag in some layouts and stays stuck in others
  - behaviour is sensitive to code layout across otherwise identical builds.

### 30.2 Bank-8 image geometry is itself unstable

The string positions chase themselves between rebuilds: one build's listing
cross-references cpre at >7D7E while the saved stevie_b8.bin puts different
bytes at that offset; a later build moves them again. A mixed state carrying
an extra entry-context probe call regressed six plain F6 buffer cases that
pass at baseline - and vanished completely on revert (multifile back to 46/0,
boots clean). Whatever places data.bank8 content in the bank image is not
behaving like the fixed islands above it (rom.crash/vdpmodes/vectors use
explicit aorg; a free-floating data section apparently does not get a stable
home in the save output).

### 30.3 Verdict and rule applied

Two unexplained faults now stand between this feature and shipping: the
§29.7 window assumption AND this write-placement/persistence problem. Per the
standing rule (never leave a crash-prone or unexplained path in place) the
feature was reverted whole: src back to HEAD, new files removed, vectors
regenerated, build verified, multifile 46/0, boots 3/3 with control.

### 30.4 What survives as solid knowledge

- Every idiom lesson from §29.4 stands (movb=high byte, A-second-operand,
  movb+srl runaway, inline loops over subroutine falls, ffce peek width,
  bank-3 branch budget).
- The registry/slot machinery works mechanically: slot-32 TRAP replacement,
  generated lean jmp stub, farjump dispatch and return all exercised live.
- The probe methodology that found today's facts: staged marker words,
  time-resolved scratch dumps, source-free stamps, poke round-trips, and
  ALWAYS re-confirming with a clean single application plus baseline suite.

### 30.5 Resume plan (ordered, each step cheap and decisive alone)

1. Decouple: a boot-time one-shot task (tv.task.oneshot pattern) that copies
   the two parts into rambuf scratch WITHOUT any dialog involved, observed by
   peek. If the copy sticks there, the fault needs the dialog flow; if not,
   the fault is in far-target execution generally and §29's piece matrix must
   be rerun under this lens.
2. Give data.bank8.asm an explicit aorg island (like rom.crash.asm and the
   vector table do) so its position in the bank image stops chasing rebuilds;
   re-check listing-vs-bin agreement with a byte scan before trusting any
   address-based experiment.
3. Re-run the piece matrix (minimal / +loop / full) once 1 and 2 are clean;
   only then retry delivery. Dialog-page-window composition (§29.7 step 3)
   remains the documented fallback if scratch persistence stays hostile.
4. B1 note: none of today's findings clear the §27 relocation crash; its
   window-assumption family link still stands and §29.7 step 1 (name the
   window flipper) remains the sharpest tool for both.

## 31. Second attempt (strings inline in the module, per user direction): verification traps cleared, then a bigger truth surfaced

The §30 route was rebuilt the simple way the user asked for: txt.bufs.cpre
and txt.bufs.cpost live at the foot of edb.hint.asm itself, in the host
bank's own code stream - no separate data file, no floating section. Bank-8
image geometry then verified perfectly for once (listing >7C9E/>7CB0 equal
to saved-bin bytes). Builds clean, gen_vectors check passes, boots 3/3 with
interleaved control, and the suite's buffer-dialog cases pass - i.e. the
wiring itself is sound. The composed hint still does not appear, and this
time the reason finally stopped hiding:

### 31.1 The measurement that changes everything

While the buffers dialog is OPEN, harness poke8/peek8 against >a180 (rambuf
tail) and >a3c5 (fb.free) neither stick nor read true: every access returns
constant 0x83 filler. The very same pokes performed outside the dialog stick
and read back exactly. So during the dialog's lifetime the CPU-visible view
of the >a000->a4ff region is diverted by something, independent of any
T1 code being present. That retro-explains §30's "writes do not persist":
the writes likely landed in a redirected view while every observation saw
filler. Which mechanism gates that range while a dialog owns the screen
(MEMEXP page config? SAMS shadow left mid-swap? the emulator's decoder?) is
NOT yet identified - and one older observation (a piece-1-era run rendering
composed text correctly) conflicts with it and needs re-checking against a
HEAD-only build before we trust either side.

### 31.2 Verification traps that cost this session its credibility

Each of these produced a confident WRONG conclusion here; all are protocol
now:

1. Error-grep blindness: xas99 emits five-star '***** Error:' lines that a
   four-star pattern misses. Several builds in §30/§31 actually failed to
   assemble and their probes ran stale/mixed binaries. Gate: count plain
   'Error|aborted' and read the log head, every time.
2. Leftover probe scaffolding: an entry-context bisect call stayed in
   dialog.bufs.asm across several "clean" applications, poisoning both the
   assembly (unknown symbol, branch-range blowout) and every verdict built
   on it. Gate: `git status --short` on src/ plus a diff read BEFORE trusting
   a build, not after.
3. Wrong scenario shapes: one probe dirtied a slot the dialog never selects,
   so "confirm not raised" was correct behavior misread as a fault. Gate:
   every scenario states which slot must be dirty AND selected.
4. sed-patched equates can merge neighbouring comment lines; re-grep the
   edited symbol immediately after patching.

### 31.3 State

Feature reverted whole again (src at HEAD, edb.hint.asm removed, vectors
regenerated, rebuild verified, multifile 46/0, boots clean with control).
The inline-strings module is preserved at wip-archives/edb.hint.inline31.asm.txt
so the shape need not be rediscovered. Baseline commits untouched; PR #112
unaffected.

### 31.4 Resume plan v2 (ordered; step 1 needs ZERO T1 code)

1. HEAD-only gating probe: boot, poke/peek sweeps over >a000->a4ff at boot,
   menu, editor, dialog-open and post-close moments; record exactly which
   ranges divert when. Identify the owning mechanism (mem.sams.layout CRU
   writes, MEMEXP config word, edb.table enter/exit shadows, or the
   emulator's decoder itself).
2. With the gate named, pick hint placement that lives under dialog-time
   mapping: candidate A composes into the >b000 dialog-page window under
   mem.sams.dialogs.on (where HEAD's confirm string already survives draws);
   candidate B defers composition to a one-shot task after dialog close;
   candidate C fixes the gating itself if step 1 shows it is unintended -
   which would also retire the §29.7 class of ghosts everywhere else.
3. Only then retry delivery, reusing wip-archives/edb.hint.inline31.asm.txt
   and this session's probe scripts (/tmp/probe-final.cjs lineage, with the
   scenario corrections of 31.2 baked in). Promote into
   cases/multifile.test.cjs and sweep the suite before committing anything.

## 32. Edit-growth corridors - the §27.1 adjacency crash is FIXED and tested (LANDED)

Status: shipped on `multi-file-buffer`. Addresses §26.4(a) (the carve-time
corridor alternative to relocation), retires the §27.1 repro and supersedes
the §27.5 resume plan (the relocation route stays unbuilt by choice - see
32.1). Version untouched (bugfix, not a feature cut).

### 32.1 Why not the §27 relocation route

The §27 bring-up night left `edb.textgrow` (bank 8, vec.32) committing its
FIRST relocation correctly and then dying silently on continued typing
(§27.5: frozen edb.lines, no banner, ST deep, PC wandering; the inline
allocg variant did not cure it either; far-jump stack discipline prime
suspect). Its /tmp artifacts are gone; only this document and the committed
probe survived. Re-applying §27.3 means reopening an unexplained runtime
fault plus resident-segment surgery and a new vector - the wrong shape for
closing the branch. §26.4(a) had already blessed the alternative: **carve-time
corridor reservations**. That is what landed.

Red baseline, captured before touching code (probe-textgrow on HEAD):
slots FIRST/MID/LAST carve to >20-ish/>22/>23 - first-fit packs them TIGHT
("adjacent above MID: true") - flooding MID walks hip >22 -> >23 and at
burst 3 takes `System crashed near >3844, Caller address near >716A`,
exactly the §27.1 mechanism (bump meets the neighbour's marked page at
edb.block.end).

### 32.2 The design - two-tier bitmap marks + a reserved corridor

`edb.text.resv equ 2` (equ.asm): every text run carves with 1 + resv pages.
The pages beyond the used extent are the CORRIDOR, carried in the pool
bitmap as a second mark tier:

- **Hard (>0100, byte 1)** - committed/used pages: run bodies, used extents,
  everything the allocators mark today. Unchanged semantics.
- **Soft (>0200, byte 2)** - RESERVED-but-uncommitted: the corridor slice
  `(txend, txstart+txlen-1]`, written by `_edb.file.markresv` (a copy of
  `_edb.file.mark` with the other stored byte) from `_edb.file.rebuild`.

Tier semantics fall out almost for free:

- `alloc`/`allocix`/`allocg` test any non-zero byte as taken - **unchanged**;
  soft marks reserve the corridor from every other allocation automatically.
- `sams.pool.extend` is the ONLY tier-aware routine: it refuses hard marks
  (`ci tmp2,>0100 / jeq fail`) and walks soft ones. That single check is
  what lets the bank-2 loader keep extending blindly through pages its FCB
  already reserves - **zero loader changes** (bank 2 has 4 bytes spare and
  stays that way) and **zero resident changes** (the bump never consults
  the bitmap anyway; it is bounded by edb.block.end alone).
- Ledger hygiene: extend skips the free.cnt decrement when the page it
  takes was ALREADY marked (soft) - the free.cnt + marked-bytes balance the
  tests assert stays exact mid-load instead of drifting by one per consumed
  corridor page. rebuild recomputes both from the records each cycle anyway.
- `sams.pool.free` is value-agnostic (clears any non-zero, counts it) - the
  union free below works unmodified.

The bookkeeping that makes the tiers coherent:

- **Carve** (`_edb.file.prepare.newslot.ok`): alloc N = 1+resv, degrading to
  the bare page under fragmentation (honest pressure behaviour - tight
  packing returns when the pool cannot spare the reservation). N rides the
  stack across allocix + table.enter and is recorded as txlen; `fail.ix`
  frees the FULL allocated extent (popping [N] also restores the frame
  fail.out expects - the old hardcoded count=1 would have stranded the
  corridor on the index-failure path).
- **Boot seed** (edb.table.asm): slot 0 seeds txlen = 1+resv, so the Q4
  reuse path - which records nothing and keeps the boot runs - carries its
  corridor from power-on; the first rebuild soft-marks >41/>42 and the
  reused slot's loader walks them through the tier-aware extend.
- **rebuild**: the text-run alloc-range mark becomes the soft resv range
  (markresv skips the inverted range itself when the run grew past its
  stale carve-time txlen); the used-extent hard mark is unchanged. The
  block-end scan origin becomes **max(txend+1, txstart+txlen)** - without
  this the run's OWN soft marks sit at txend+1 and bound the bump at the
  saved top (every edit past it would "grow into" its own reservation).
- **reseed** (close-last-slot New-file reset): txlen keeps the corridor
  ONLY while it is provably intact - a bounded check scans at most
  edb.text.resv pages above the base and every one must still be marked
  (edb.clear.sams frees [base+1, hipage] just before, so grown buffers
  fail the check); any gap falls back to the historical unconditional
  txlen=1. The first draft's unbounded held-extent walk is a cautionary
  tale - see 32.4 bug 3.
- **close** (`edb.file.close.frees`): the text free spans the UNION extent
  [txstart, max(txend, txstart+txlen-1)]. Neither endpoint alone is safe:
  the used extent strands the corridor (pool shrinks by resv per closed
  buffer), txlen alone strands everything the loader grew past the stale
  carve-time value. The frame pushes [ixlen][ixstart][txlen][txend]
  [txstart] and pops LIFO into txstart/txend/txlen/ixstart + a late ixlen
  peek-pop (see 32.4 bug 1 for how that ordering was nearly got wrong).
- **Crash path untouched**: genuine exhaustion still takes cpu.crash - the
  documented last resort. Graceful grow-refusal with caller-abort plumbing
  remains §26.4(b) / M4 future work; corridors move the wall from "first
  boundary crossing with a neighbour above" (~50 long lines) to "reservation
  exhausted AND pool crowded" (~150 long lines per buffer, worst case).

Geometry consequence worth stating plainly: first-fit now skips whole
allocations (marks included), so **tight text-to-text adjacency no longer
forms at open time** - the post-fix pool cannot even construct the pre-fix
crash geometry through normal operation. The regression test therefore
verifies the contract (corridor present, neighbour clear of the allocation,
bound pinned at the allocation edge, crossings inside it, zero loss) rather
than reproducing adjacency itself.

### 32.3 Verification

- New permanent case in `cases/multifile.test.cjs`: **"typing across 4K
  boundaries between packed buffers does not crash"** - three small files
  (the §27.1/probe shape), geometry asserts (MID txlen > 1; LAST starts at
  or above MID's allocation top), 108-line flood in 9 bursts with a
  per-burst crash canary, hipage-crossing proof, both-ends content
  integrity after the switch-away/back round trip (originals at the
  restored top view; last typed marker after parking at the end), and the
  free.cnt + marked == 211 ledger balance. RED on HEAD ("MID must carve
  with corridor headroom (txlen=1)"), GREEN after.
- The two existing F6 close cases became corridor LEAK GUARDS for free:
  their `freedPages` getter now spans the union extent, so every suite run
  proves a close returns the reservation (and the grown pages).
- probe-textgrow.cjs kept as the historical diagnostic, burst count trimmed
  14 -> 10 so its flood stays inside the new reservation (~150 long lines
  for a 3-page run) and reports the fixed behaviour.
- Suite + build results: see 32.3a.
- pool.test.cjs needs NO changes and got none: boot/init stay exactly as
  they were (>41 unmarked, 209 free - the corridor marks appear only when
  a rebuild derives them from the records), the loader upgrades soft->hard
  as it walks (post-load "every page up to the top marked" still holds),
  and newFile's clear+reseed restores the pre-load ledger exactly (the
  reseed walk counts only pages still marked; free() counts back only
  previously-marked pages). Verified by analysis AND by the sweeps below.

### 32.3a Results (final sweep)

- Multifile 3080: **47/47** - including both F6 leak-guard cases (union
  freedPages getter), the two dirty-confirm cases, and the new corridor
  case (RED on HEAD: "MID must carve with corridor headroom (txlen=1)";
  GREEN after).
- Full suite: **193/193 @3080**. Mode sweep (multifile/pool/sams/bigidx/
  fileio/blocks/navigation/editing): **85/85 @2480, 85/85 @4880,
  83 pass + the 2 pre-existing tall-mode skips @6080** - zero failures
  anywhere. The sweeps also earned their keep mid-work: they caught BOTH
   reseed-bug iterations (32.4 bug 3) deterministically before any commit.
- probe-textgrow: 10-burst flood (120 records) reports **no crash**; the
  block bound stays pinned at the far side of the 3-page reservation.
- pool.test.cjs needed NO changes (analysis + empirical: boot state,
  loader walk-upgrade and newfile ledger restore all hold under tiers).
- Banks: 6 net -10 B (1288 spare), 8 net -186 B (388 spare); others
  unchanged. gen_vectors check clean (no registry/stub changes);
  check_structs OK; all four modes build.

### 32.4 Bugs caught during the work (lessons retained)

1. **LIFO frame swap in close-frees**: the [txlen] push was first inserted
   BETWEEN [txend] and [txstart], while the pop block still handed
   tmp2=txend / tmp3=txlen to the union maths - every close would have
   computed a runaway release range (free(>22, 36)-class). Caught by
   re-deriving the frame from the PUSH order before the suite ever ran;
   the test had masked it behind the M2.4 dirty-confirm gate (below).
   Lesson: after touching a stack frame, re-read the pushes, not the pop
   comments.
2. **The jeq-range trap re-fired**: the degraded-carve path first used
   `jeq @_edb.file.prepare.fail.tx` - the very distance the original
   comment warned about ("fail handlers sit past the tail"). Restructured
   to adjacent short jumps + the proven `b @` long form.
3. **The reseed txlen reset - two garbage commits and a bounded-scan
   rescue (found by pool.test.cjs)**: the first reseed draft seeded its
   held-extent walk with `inc tmp1` while tmp1 held the txEND *field
   pointer* left over from the preceding store - not txstart. A garbage
   txlen followed, and the next rebuild inflated it into ~18 phantom soft
   marks ("reloading after new file reuses the same pool pages": 181 vs
   199 free). Reloading txstart from the FCB did NOT cure it - the
   unbounded counter still committed a garbage length (470!) at runtime
   and the following reload died into a crash-reboot spin (PC frozen at
   the boot VDP-check tail, screen "NO F18A ...", all >a000-region
   peeks reading foreign content - post-crash forensics through the
   window-diverted region lie; trust the raw SAMS record dumps).
   Final shape: a BOUNDED intactness check - scan at most edb.text.resv
   pages above the base, keep txlen only while every reserved page is
   still marked, else fall back to the historical unconditional txlen=1.
   Pool suite 5/5. Lessons: prefer bounded scans over unbounded counting
   when reading derived state; re-derive register state after every store
   sequence; and `b label` WITHOUT the @ is branch-to-REGISTER (xas99:
   "Invalid register") - it fired again here, one edit after it had been
   written into the lessons list.
4. Toolchain re-confirms: MOVB lands bytes in the HIGH half (tier compares
   use >0100/>0200, not 1/2); no JGE mnemonic (jhe/jlt only); `b label` is
   branch-to-register (always `b @label`).

### 32.5 Harness/editor quirks mapped while building the test (orthogonal to the fix - recorded so nobody re-derives them)

- An ENTER on a freshly restored CLEAN line does not split, however the
  stream opens: bot-park + bare `press('enter')`, a leading `\n` in the
  typed string, and even dirtying the line with a space first all failed
  to produce the split record; ENTERs embedded in the stream AFTER typed
  characters land fine. Net effect: the first flood chunk deterministically
  merges into the last existing line (±1 record). The test pins content
  integrity at BOTH ENDS instead of asserting an exact total - a phantom/
  merged line could otherwise mask a real loss inside a range check.
- `machine.type('\n')` is literally `press(machine,'enter')` (input.cjs
  maps char-by-char) - there is no separate newline delivery path.
- Closing a DIRTY buffer is two-step BY DESIGN (M2.4, dialog.bufs.asm):
  the first F6 arms `dialog.bufs.confirm` and swaps the hint; a second F6
  confirms the discard. The growth test therefore does not close its
  flooded buffer (that would conflate contracts); leak coverage lives in
  the clean-buffer F6 cases via the union getter.
- A trailing dirty row IS counted once committed: idle flush between calls
  and the flushrow-on-switch both land it (flood bursts added exactly +12
  records each, boundaries included).
- Buffer-dialog line counts read `edb.lines + 1` (existing convention,
  multifile.test.cjs header) - do not confuse with the raw mirror.

### 32.6 Residuals (accepted, documented)

- Degraded carve under fragmentation yields a 1-page run: adjacency can
  reform and the wall returns there. Honest pressure behaviour; the memfull
  message path already exists for the allocate-fails case.
- Close of a GROWN buffer frees everything up to hipage; the reseeded
  New-file record then holds txlen=1 (no corridor). A later open can pack
  tight above it - a narrow window of the original class, reachable only
  through close-grown-then-reopen sequences.
- Exhaustion still crashes (last resort). §26.4(b)'s graceful refuse +
  caller-abort plumbing stays M4 - now scoped in §33.
- Text-run relocation (general, waste-free growth) remains unbuilt; the
  corridor trades ~2 pages per open slot (~9.5% worst-case pool overhead at
  ten slots) for zero hot-path risk and zero bank-2/resident churn.
- ixlen reads 2 for every slot in the probes (index headroom reserved by
  the index machinery) - pre-existing, untouched here, noted only so the
  freedPages arithmetic in tests keeps accounting for it.

### 32.7 Files touched

- src/modules/equ.asm: `edb.text.resv` + rationale comment.
- src/modules/sams.pool.asm: extend tier check + cnt-skip; Remarks rewritten.
- src/modules/edb.file.asm: carve N + degrade + [N] frame; fail.ix full
  extent; `_edb.file.markresv`; rebuild soft resv-mark + block-end scan
  origin; reseed held-extent walk; close union free (+frame reorder);
  header/comment updates.
- src/modules/edb.table.asm: boot seed txlen = 1+resv.
- tests/cases/multifile.test.cjs: the new case; freedPages union getter;
  typeLines import.
- tests/probe-textgrow.cjs: burst trim + §32 header note.
- Repo hygiene: the tracked tests/node_modules entry was a BROKEN CIRCULAR
  SYMLINK (target = itself; npm reify removed it - which is why jsdom never
  resolved before). Deleted for real; .gitignore gains `node_modules/`; the
  working install comes from `cd tests && npm install`.

## 33. M4 remainder scoping note - graceful growth refusal (IDEA, not started)

Status: scoped only, no code. Opened 2026-12-26 after §32 landed, so the
deferred half of §26.4 survives without any one conversation carrying it.

### 33.1 Current behaviour (verified during the §32 work)

- Typing-growth exhaustion: the resident bump (`edb.hipage.alloc`) past
  `edb.block.end` saves the caller address to @>ffce and takes
  `cpu.crash` - the bounded halt screen ("System crashed near >XXXX /
  Caller address near >XXXX" + WP/ST + register dump). Bounded by design
  (halts with diagnostics, no corruption) but FATAL, and a reset
  re-initialises the pool and the FCB table (sams.pool.init / the edb.
  table seed), so the session's unsaved edits are effectively lost.
- The asymmetry worth fixing: open/load exhaustion already degrades
  politely (prepare's fail path shows txt.memfull.load; index growth ends
  in the graceful "Index full." via idx.run.end - §11.12), so today the
  editor refuses loads but dies mid-keystroke. §32's corridors moved the
  typing wall out of ordinary reach (~3-page reservation per buffer; the
  wall needs growth past roughly 150 long lines AND another marked run or
  the pool edge above) - hence "last resort", but still a crash screen.

### 33.2 Shape of the graceful version (expands §26.4(b))

1. Status contract instead of the crash: the house idiom exists -
   sams.pool.extend's Z-flag convention (§26 fix 2: refused = Z set,
   callers test with a bare JEQ). edb.hipage.alloc could adopt the same:
   bound hit -> return refused, never jump to cpu.crash.
2. Caller-abort plumbing (the hard half): every pack caller must handle
   refusal identically - cursor-leave pack, ENTER, and the save/print/
   find flushes (_edb.file.flushrow et al.) - abandoning the unpack with
   the row left dirty in the framebuffer, showing the memory-full
   message, and keeping the editor usable (save what fits / close buffers
   to free pages). Half-handled callers mean half-packed rows or stale
   bounds.
3. Space: all of this lives in the RESIDENT segment at its 8K bin limit
   (~380 B slack per WIP-resident-refactor.md). Recommended sequencing:
   the resident refactor first (cold-code offload buys room), then the
   status-contract swap, then the abort plumbing - with tests that force
   genuine pool exhaustion (small-pool config or a bitmap pre-fill
   probe), since the normal suite never gets near the wall.

### 33.3 Relations to other deferred items

- Text-run relocation (§27 lineage) remains the general waste-free
  alternative to corridors; either can precede this item, neither blocks
  it (§32.6).
- The degraded-carve and reseed windows (§32.6) share the same
  refuse-and-message endgame; one status contract should serve all three.

## 34. edb.file.asm split into 11 concern files - LANDED (branch multifile-buffer-refactor)

Status: shipped on `multifile-buffer-refactor`, cut from the multi-file-
buffer tip (ba651fa4, post-§33). Pure-move refactor: no logic changes,
no vector/stub/registry changes, no version bump.

### 34.1 Why

edb.file.asm had grown to 3,514 lines / 165 KB - 2.6x the next-largest
hand-written module - spanning open/carve, the index-run lifecycle, the
bitmap rebuild, switching, close, dirty reporting, buffer-dialog
formatting, bulk save, and two key-action routers that historically
landed there out of convenience. Too large to review as a unit; the
project's one-routine-per-file ideal was explicitly not the target -
cohesive concern groups were.

### 34.2 The split (verbatim extraction, banners kept as-is)

| new file | routines (original relative order kept) | ~lines |
|---|---|---|
| edb.file.open.asm | claim, prepare, ixclear | 660 |
| edb.file.lookup.asm | eqname, find | 150 |
| edb.file.runs.asm | ixensure, ixreloc, ixmove, ixfree, rebuild, mark, markresv | 710 |
| edb.file.switch.asm | activate, reseed, winrestore, loaddone, syncactive, tablefresh | 350 |
| edb.file.close.asm | close, flushrow | 255 |
| edb.file.dirty.asm | slotsDirty, dirty.list | 540 |
| edb.file.bufinfo.asm | bufrow, showfooter, name | 360 |
| edb.file.saveall.asm | saveall | 175 |
| edk.act.save.all.asm | edk.act.save.all (FCTN+M action) | 110 |
| edk.act.quit.key.asm | edk.act.quit.key cluster | 65 |
| fm.delfile.guard.asm | fm.delfile.guard (Q3) | 110 |

Method: byte-exact awk range extraction tiling the original exactly
(29 blocks + the 36-line file header = 3,514; proven by concatenation-
diff against the source minus its header). Each new file carries the
house FILE/Purpose header plus a provenance note. stevie_b8.asm's
single copy line became 11 ordered copy lines. Cross-file calls remain
plain same-bank `bl @label`; nothing new crosses a bank boundary.
Naming: filenames never carry a leading underscore (user rule, checked
tree-wide - the only `_`-prefixed files anywhere are .venv pip
internals); private underscore LABELS (`_edb.file.rebuild` & co.) are
the existing house convention for bank-8-private identifiers and stay.

### 34.3 Verification

- Label parity: 183/183 top-level labels identical vs the old file.
- Bank 8 image size unchanged: spare exactly 388 B before and after
  (pure move, zero code growth).
- Blank-line separation between subroutines added at every routine
  banner (reviewer request; mixed precedent existed - dialog.bufs.asm
  separated, sams.pool.asm did not). Blank lines emit nothing: all
  bank binaries re-built byte-IDENTICAL except bank E's 6-byte build
  stamp (`EBuild: 261227-0948550` -> `-1012390`) - the mechanical proof
  that the split + restyle changed no code.
- Build x4 modes clean; gen_vectors check + check_structs OK.
- Test sweep: full suite **193/193 @3080**; mode sweep (multifile/pool/
  sams/bigidx/fileio/blocks/navigation/editing) **85/85 @2480,
  85/85 @4880, 83 pass + the 2 pre-existing tall-mode skips @6080** -
  identical to the pre-split baseline, zero failures.

### 34.4 Notes for reviewers

- Largest file drops 3,514 -> ~725 lines; every file has a one-sentence
  purpose in its header.
- The edk.act.* routers now sit beside their namesake family
  (edk.act.buf.jump.asm et al.); fm.delfile.guard gets a file named
  after its single routine, matching edb.hipage.alloc.asm precedent.
- Routine banners travelled verbatim, so every routine's INPUT/OUTPUT/
  register/Remarks contract stays readable at its new home.

## 35. Phase 2: further splits in the multifile family + dirty.list compaction (LANDED)

Status: branch `multifile-buffer-refactor` continued after phase 1 was
reviewed and merged into dev (#118) and multi-file-buffer (#119). Rule
applied (user): source files beyond ~350 lines get split where cohesive
sub-components exist - a soft, module-dependent guide, not a hard cut.
Scope limited to the multifile-buffer family per user direction ("the
other parts ... will be refactored later"); edb.file.dirty.asm explicitly
exempt from splitting but selected for compaction (35.2).

### 35.1 Split map (phase-1 file -> phase-2 files, final line counts)

| phase 1 | was | phase 2 | now |
|---|---|---|---|
| edb.file.open.asm | 679 | edb.file.open.asm + edb.file.carve.asm | 343 + 353 |
| edb.file.runs.asm | 732 | edb.file.ixrun.asm + edb.file.ixreloc.asm + edb.file.bitmap.asm | 280 + 153 + 322 |
| edb.file.switch.asm | 374 | edb.file.switch.asm + edb.file.loaddone.asm | 282 + 106 |
| edb.file.bufinfo.asm | 371 | edb.file.bufinfo.asm (+ name -> lookup) | 295 + (lookup 239) |
| untouched | | close 272, saveall 187, guard 125, edk.act.save.all 121, edk.act.quit.key 78, slottag 130 (bank 6) | |

Cuts: the shared carve tail (corridor alloc/degrade/record, windows,
ixclear, fail handlers) became edb.file.carve.asm - open jumps into it on
success and on the digit-key target path; runs split along the two halves
already visible in its structure (index-run lifecycle vs bitmap
derivation), relocation keeping its own single-purpose file; winrestore +
loaddone (the load-epilogue pair) left switch; edb.file.name joined the
FCB name utilities in lookup. Method identical to §34: byte-exact tiling
extractions, blank-line separation at every routine banner, house headers
with provenance. Largest family file now 353 (carve - one cohesive
algorithm, 3 lines past the soft guide); everything else <= 343.
stevie_b8.asm's family copy list grew from 11 to 16 lines.

### 35.2 dirty.list compaction (user-reported op bloat)

What the reviewer saw: the writers hand-write char triples - ~55 lines /
~120 ops for the verb + tail sentence alone - plus three duplicated
"#N" emitters. Changes:

- Suffix: two local stri templates (txt.dirty.has / txt.dirty.have, bytes
  transcribed verbatim from the triple sequences) copied with ONE xpym2m
  per form instead of 20/21 movb-triplets.
- Numbers-only emitter: leaf sub `_edb.dirty.numhdr` (separator-if-needed
  + '#' + one/two-digit idiom verbatim), called from w2.write.
- The with-names (w1) emitter stays inline ON PURPOSE: its loop-frame
  stash dance ([i'][wp'] convention) needs untangling before its emit
  chunk can move; recorded as a follow-up candidate rather than touched
  blind.
- mknum considered and rejected: its operand contract (source / dest /
  ASCII-offset / pad-char, padded-field semantics, no length surfaced at
  the call site) suits fixed-width count displays (pane.topline et al.),
  not sequential list concatenation. Noted so the next reader does not
  re-litigate it.

dirty.asm 558 -> 519 lines; writer-path op counts down sharply; output
bytes identical by construction (budget constants, loop frames and the
measure pass untouched).

### 35.3 What the compaction surfaced (lessons retained)

1. **xpym2m clobbers tmp3.** tv.pad.string.asm documents it ("Push tmp3
   (get overwritten by xpym2m)"); edk.act.saveall.asm's banner claims
   only tmp0-tmp2. The first epilogue draft kept the dirty count in tmp3
   across the template copy: the count died, the ENTER-in-quit-dialog
   path read 0 dirty and fell through to tv.quit - the BASIC READY screen
   on a test expected to keep the dialog up. Caught by the targeted
   subset in one cycle. Fix: C rides tmp4 (dead at that point) and is
   restored before the count store. Trust defensive comments over
   optimistic banners.
2. **Bare-`b label` trap, third occurrence**: `b wdone.copy` assembled as
   "Invalid register: WDONE.COPY" (§32.4 bug 4 already recorded the class;
   this is the same miss again). Habit fix: after any edit batch,
   `git diff | grep -E '^\+[[:space:]]+b[[:space:]]+[a-z_.]'` must come
   back empty before building.
3. **The message sentence has no on-screen consumer today**: the quit
   dialog lists buffers through bufrow ROWS; a screen probe found only
   the dialog header, never the "#N NAME ... have unsaved changes"
   sentence. It remains a contract surface (OUTPUT of dirty.list, consumed
   via rambuf+32) for future renders; the compaction preserves its bytes
   regardless. Scratch probe (tests/probe-dirty-msg.cjs) removed at
   commit - it could not observe the sentence and would mislead.

### 35.4 Verification

- Directional label parity: removed = {w2.nosep, w2.2dig, wdone.mid};
  added = {_edb.dirty.numhdr(.nosep/.d2), wdone.copy} (the stri templates
  carry no colon-labels) - exactly the intentional set; 187 -> 188 labels.
- Builds x4 clean; gen_vectors check + check_structs OK (no vector or
  registry change; numhdr/templates are private/local).
- Targeted subset (quit / FCTN+M / dirty / Save cases) 9/9 @3080 on the
  compacted image.
- Full sweep: full suite **193/193 @3080**; mode sweep **85/85 @2480,
  85/85 @4880, 83 pass + the 2 pre-existing tall-mode skips @6080** -
  identical to the pre-split baseline, zero failures.

## 36. Save-then-activate crash - stale txend + negative bitmap index (LANDED)

Status: **FIXED and regression-tested** (branch multifile-buffer-refactor).

User report: after saving a new file as DSK1.ABC, opening File Buffers and
pressing ENTER on `#1`, the machine halted with "System crashed near >2612",
caller near >6D14 - bank 8, i.e. `xsams.page.set`'s range assert reached from
`edb.file.activate`'s window-remap step. Reproduced deterministically in the
harness with the same words (save first, then any activate; self-activate
WITHOUT a prior save was clean, which pinned the save as the state-changer).

Forensics chain (all measured, none assumed):

- The assert fires when the SAMS page word exceeds 255; post-crash
  `idx.sams.page/lopage/hipage` and the `>b000` shadow all read `>202`.
- A byte-level before/after diff fingerprinted the writer: contiguous soft-tier
  (`0x02`) marker bytes starting exactly at `>a600`, i.e. BELOW
  `sams.pool.bitmap` (>a60a). `_edb.file.markresv` computes
  `&bitmap[start - sams.pool.base]`; a start page below the base yields a
  negative index, so the marks scribbled the resident struct instead of the
  bitmap - every idx field became pairs of `0x02` bytes = `>202`.
- The bad range came from `_edb.file.rebuild`: resv start = txend+1 with a
  STALE `txend = 0` in the record gives `[1 .. alloc-top]` -> pages below the
  pool. Nothing maintains txend on growth or on the boot Q4-reuse path (only
  carve/close/table write it), so a record can legitimately carry 0.
- Attribution variants: no-save dialog ENTER clean; save + chord-to-self
  crashes; the cross-slot probe showed the same poison class one step later.

Fix (bank 8, spare 506 -> 442): range CLAMPS in `_edb.file.mark` and
`_edb.file.markresv`: start clamps up to `sams.pool.base`, end clamps down to
`sams.pool.last - 1`, then a post-clamp inversion check drops degenerate
ranges. Clamping rather than skipping keeps the property that matters under
stale records - live pages stay RESERVED (the soft tier holds them against
other allocators, §32), while skipping would silently un-reserve them. An
earlier variant paired a skip-guard with a rebuild extent fallback; an A/B
against the pool ledger cases showed the FALLBACK was what broke the
"every page TX_BASE..hipage marked" invariant (it fired on legitimate
transient states with txstart > txend), so it was removed: the guards alone
fix both the scribble and the crash and leave marking semantics untouched.

Regression: tests/cases/multifile.test.cjs gains "saving then activating the
same buffer neither crashes nor corrupts" - save, dialog ENTER on #1,
chord-to-self, then carve/save/round-trip through buffer #2; asserts ffce==0,
page-word range, stored free count sanity (read at `sams.pool.bitmap - 2`;
`sams.pool.count` is a derived EQU and mis-resolves as a symbol - trap logged
in the code-refactor skill) and no crash banner.

Gates at landing: full suite **194/194 @3080** (baseline 193 + the new
regression); multi-mode subset green - its single red was favorites.test.cjs
asserting the FCTN-Y line on help page 1, which 24x80 legitimately carries
on page 2 after the slot-limited rebalance; the test now pages through like
a reader instead of pinning page 1.

Open remainder (deliberately not fixed here): who ought to refresh txend on
growth/reuse. Until then rebuild tolerates the stale value by construction.

## 37. edb.fcb.txend ownership: who ought to refresh it, and why nobody does (INVESTIGATED - DOC ONLY)

Date: 2026-12-27. Branch txend-ownership, off origin/dev (ecf94207).
Mandate: P2-a investigate-and-document, NO src changes tonight - PR #122
(clamp fix + its §36 section) is under owner review and anything touching
mark/rebuild semantics could collide with change requests. Section number
assumes §36 (the save-then-activate crash doc, carried by PR #122 / commit
10fbb2be) lands before this one; renumber at merge time otherwise. All line
references verified against origin/dev; statements about clamps refer to
10fbb2be on the PR #122 branch.

### 37.1 The inventory (every site that touches edb.fcb.txend = fcb+242)

Semantic WRITERS (three, all boot/carve/switch-class events):

| # | Site | What it writes | When |
|---|------|----------------|------|
| W1 | edb.table.asm ~:118-130 (boot seed) | txstart := sams.tx.base (>40); txend := base, then overwritten := edb.sams.hipage ("text-block end for the resident bound check"); txlen = 1 + edb.text.resv corridor | boot / slot-0 seed; Q4 reuse path keeps these records as-is per the code comment |
| W2 | edb.file.carve.asm ~:74-90 | txstart := run top; txlen := allocated extent N (corridor included); **txend := txstart** (placeholder: used extent unknown until committed) | run carve for new/reopened buffers |
| W3 | edb.file.switch.asm ~:158-176 (reseed) | txend := txstart reset, then candidate-page walk (intact check) when a slot lacks a reservation | activate of an under-reserved slot |

Transport, not semantics: _edb.table.enter/_edb.table.exit move the whole
256-byte slot image (txend included) between RAM >a500-ish staging and the
>b000 table window; they copy bytes without interpreting them.

READERS (four consumers, all trust txend as "last committed text page"):

| # | Site | Use |
|---|------|-----|
| R1 | _edb.file.rebuild mark/markresv (edb.file.bitmap.asm ~:84-110) | hard-marks [txstart, txend], soft-marks the corridor [txend+1, txstart+txlen-1]; PR #122 clamps both ends into the pool |
| R2 | _edb.file.rebuild.block (~:145-180) | active slot's txend bounds the corridor scan start: max(txend+1, txstart+txlen) |
| R3 | edb.file.close (~:154-200) | frees the UNION [txstart, max(txend, txstart+txlen-1)] |
| R4 | edb.file.switch reseed logic | reads txstart/txlen to choose candidate pages |

Verified NON-touchers: edb.file.dirty, edb.file.bufinfo, edb.file.ixreloc,
fb.keep.cursor, dialog flows.

Growth/mutation sites that move the allocation top WITHOUT touching txend:

- G1 sams.pool.extend callers: edb.file.ixrun.asm:92 (index-run growth) and
  fh.file.read.edb.asm:140 (file-load growth). Both raise the run's top;
  neither refreshes the owner record.
- G2 resident bump during editing: the bitmap module header states that
  neither the resident bump nor _idx.samspage.get marks pages themselves
  (§12.7 4B addendum: rebuild re-derives everything). edb.sams.hipage is
  written by edb.clear.sams, carve, fh.file.read/write.edb and rebuild only -
  none of them refresh a saved slot's txend mid-session. Which runtime
  consumer keeps the bump safe between rebuilds is NOT established here
  (open item O2 below).
- G3 cold-boot zero records: on a machine without surviving SAMS content the
  table loads zeroed (the §36 trigger class: txstart/txlen nonzero-looking
  pairs beside txend=0). Q4 warm reuse instead keeps yesterday's records
  verbatim - stale-but-plausible values.

### 37.2 Finding F1: the documented contract names a routine that does not do the job

edb.file.bitmap.asm Remarks promise: "The used extents (txend, idxhi) are
only meaningful once a slot has been saved or seeded; slot 0's seed sets
them, and every other in-use slot has been through edb.table.save at least
once before activate rebuilds." But edb.table.save (edb.table.asm :297+)
persists the edb.struct image, idx.sams.{lopage,hipage,...} to slot+226/228/
230, the fb view state and the cursor row - it never writes txstart, txlen
or txend. After the FIRST save of a carved buffer the record still carries
carve's placeholder (txend == txstart), so rebuild hard-marks a single page
of "used" text and soft-marks the remaining allocated extent as corridor.
The §32 corridor design absorbs that shape (soft marks refuse foreign runs,
extend walks the owner's own), which is why nothing screamed - but every
consumer reading txend literally (R2's bump bound, R3's free union) inherits
the placeholder, and any refactor that weakens the corridor invariant would
expose it instantly.

### 37.3 Open item O1: the §36 fingerprint matches no inventoried writer

The §36 probe measured (txstart=1, txlen=71, txend=0) after the first save
of DSK1.ABC. W2 and W3 both leave txend == txstart (which would read 1, not
0), W1 writes >40-class values. Something else patched the record partial-
wrote (txstart/txlen fresh, txend zeroed/never set) - candidates: the
_edb.file.prepare.windows tail ordering, table transport from a zero-init-
ialised live image, or a switch-reseed misfire on a freshly created slot.
Not chased further tonight under the doc-only mandate; if root cause ever
matters beyond the shipped clamp, instrument the save flow with temporary
store-watchpoint probes around the three writers and diff the record after
each step.

### 37.4 Open item O2: who holds the bump safe between rebuilds?

The bitmap header disclaims self-marking by the resident bump, yet the only
markers are rebuild-derived (plus carve/close writes). Either some periodic
path rebuilds often enough that bump pages are never free-and-unmarked long
enough to matter, or a window exists where a bumped page looks free to a
foreign alloc. Worth one measurement session (poke hipage, force a foreign
alloc attempt, observe) before any option below is implemented - it decides
whether Option B-style precision is actually needed.

### 37.5 Options, trade-offs, recommendation

A. REFRESH IN edb.table.save (post-merge window). Write txend :=
   edb.sams.hipage next to the existing idx.* persistence in the routine the
   Remarks already blame. Single choke point that already owns "persist live
   truth"; makes post-save records exact; aligns code with the documented
   contract; no new call sites. Cost: touches the save path - schedule after
   PR #122 clears review. Does NOT help grow-never-save sessions (acceptable:
   corridor covers them today).
B. MAINTAIN AT THE GROWTH CHOKE POINTS (sams.pool.extend / bump). Record
   always exact, even mid-session and unsaved. Cost: extend is pool-generic
   (index runs, loader, possibly bump) - needs owner discrimination, i.e. new
   pool->edb coupling; three-plus call sites that must stay in sync; highest
   regression surface for the smallest user-visible gain.
C. STATUS QUO + CLAMPS (shipped in PR #122). Tolerate staleness structurally.
   Zero risk today; cost is that R2/R3 keep working off placeholders and
   correctness rests entirely on the corridor invariant holding forever.
D. VALIDATE AT LOAD/Q4 REUSE. Clamp or invalidate suspect records after
   edb.table.load. Kills the G3 zero-record class at the source; cost is
   guesswork about what counts as suspect - a false invalidation loses a real
   buffer, which is worse than the disease.

RECOMMENDATION: A as soon as the review window closes, with C staying as the
permanent backstop (the clamps cost nothing and guard every future staleness
class, including ones we have not imagined); revisit B only if O2 measurement
shows a real unsafe bump window or §33 graceful-refusal work needs exact used
extents; skip D unless Q4 reuse ever ships with surviving records AND draws a
field report. Pair whichever option lands with an honest edit to the bitmap
Remarks (name edb.table.save once A implements it, or amend the promise).

### 37.6 Cheap non-behavioral hardening suggestions for PR #122 (NOT implemented)

H1 TEST-ONLY REGRESSION PIN: a multifile.test.cjs case that pokes a crafted
stale record (valid txstart/txlen beside txend=0) into an in-use slot, forces
a rebuild, activates and grows past the stale top, then asserts (a) no
scribble below sams.pool.base, (b) no crash, (c) the round trip still works.
It would have caught the §36 class before the fix existed and pins the clamp
contract for future refactors. Tests only - no src byte touched.
H2 COMMENT-LEVEL CONTRACT NOTE in equ.asm's FCB field comments: state the
placeholder semantics explicitly ("txend = last COMMITTED text page; between
carve and save it equals txstart") so a future reader never mistakes carve's
value for corruption again. Comment-only; ride with H1 in a follow-up, not in
#122.

## 38. Unsaved-changes dialog enrichment: pending-changes prompt + hint2 explainer (LANDED - branch unsaved-prompt-message)

Date: 2026-12-28. User directive: "In the unsaved changes dialog there is no
prompt. Would be cool if a prompt could be added. Example 'There are pending
changes in #1, #3, #5'. You can also add hint2 message that explains the
possibilities available in shortcut keys." Orchestrator-routed as Lane A work
(M2.5/dirty.list machinery owner). All gates green; commit series carries the
mechanism notes; this section carries the full dig arc so nobody re-litigates
any of it later.

### 38.1 What shipped

- Dynamic pending-changes list on the info line of dialog.unsaved (id 101),
  composed by edb.file.dirty.list (M2.5 machinery, unchanged contract) and
  copied out immediately into tv.unsaved.msg (rambuf+120 reserved block).
- Verb suffix appended IN PLACE by the dialog (Variant B, below): singular
  ' has unsaved changes' / plural ' have unsaved changes' chosen from the
  dirty count, templates txt.unsaved.has/.have in data.dialogs.asm read with
  SAMS pages #2/#3 mapped (canonical residency path, empirically validated -
  this retires the fear that dialog-side string copies need private staging).
- hint2 key-explainer line: txt.hint2.unsav wired into cmdb.panhint2, wording
  derived from VERIFIED behaviour (F6/SPACE proceed via edk.act.cmdb.proceed
  clearing edb.dirty and re-running cmdb.action.ptr; ENTER routes through
  dialog.save; F9 closes without touching anything - old §13.5-era tests had
  already pinned proceed/back semantics on this dialog).
- Speculative hardening clamp on pass1's name-length measurement in
  edb.file.dirty.asm (mirrors edb.file.name.inuse discipline). Mechanism was
  never proven; it stays because it costs nothing and guards the accumulator
  against garbage length-byte reads whatever their true source.
- Six new multifile cases: exact-byte singular pin (verbatim full message +
  stored length byte = 48, strengthened post-review once the marker-film
  hazard was structurally closed), six-buffer overflow fixture under the
  honest contract (below - the known measure/write divergence makes an exact
  pin illegitimate THERE, only there), quit-gate bare-compose observable pin,
  and three semantics/hint2 cases. The composer's OUTPUT now has its
  first-ever assertions in history. (An earlier draft of this section said
  "five"; adversarial review caught the miscount and oversold strictness -
  fixed in the same round.)

### 38.2 P1 mechanism: drawer self-collision (the original blank row)

pane.cmdb.draw's info line passes @cmdb.paninfo as tv.pad.string's SOURCE
(@parm1) while handing @parm4 = RAMBUF BASE as the output work buffer. It
stages the padded row through rambuf[0..75] WHILE reading the paninfo string
- so any paninfo pointer targeting rambuf+32.. is eaten mid-render by its own
drawer. Live re-confirmation during the dig: compose region showed a uniform
foreign run while tv.unsaved.msg held the real text in the same instant. This
is why §13.5-era single-line flows rotted silently during M2.x refactors and
why the fix is RESIDENCY (copy out to dedicated storage), not defeating
individual overwriters: sharing compose scratch with a renderer that stages
through the same base is racy by design. Lifetime contract documented beside
tv.unsaved.msg in equ.asm: one keyscan pass, compose -> append -> render; the
modal dialog freezes the dirty set so one compose per raise suffices.

### 38.3 Tenant map + size accounting

equ.asm now carries a RAMBUF TENANT MAP comment: mknum scratch [0..23];
drawer staging [0..75] transient; edb.file.name/lookup [+32..+113];
dirty.list compose [+32..~+110] pre-repair consumers; RESERVED
tv.unsaved.msg [+120..+255]. Death-proof by raw-hex sweep (symbols AND literal
>a1xx references; the only hit tonight was EA5 sprite pixel data, not an
address). Size arithmetic in the same block: entries hard-bounded at +113 by
the <=81-byte name copy, worst case 80 moved + 21 suffix + 1 length = 102
inside the 136-byte reservation with 34 spare. Adding a rambuf tenant must
respect the reservation or deliberately re-cut it with the map updated.

### 38.4 The epilogue saga, closed: what each layer turned out to be

L1 Suffix missing entirely: §35 compaction collapsed the hand-written verb
char loops into ONE xpym2m template copy and dropped the write-pointer
advance; length byte excluded the suffix ("#1 DSK1.ALPHA, #2 DSK1.BETA" bare).
L2 Stray 0x15 mid-suffix once wp advanced: templates are length-prefixed
stria and the copy started AT the prefix byte.
L3 Truncation at 7 chars (' have u'): outside the empirically reliable
xpym2m size range observed all night (names <=10 bytes always copied; the
single 20/21-byte call truncated).
RULING OUTCOME (Variant B supersedes repairing any of it): the sentence is
the DIALOG's prompt, not the composer's enumeration - §13.5's full-sentence
display was always dialog-built. dirty.asm therefore stays PRISTINE EXCEPT
THE CLAMP; kindest inheritance for whoever properly owns that file later.
The composer keeps its historical bare-entries contract for every other
tenant (quit gate counts rows off it untouched; observable pin proves the
verb appears nowhere on the quit screen).

TIER ANOMALY DISSOLVED: the cycle-1 inference "stored length 27 == form-2
numbers-only message" was a COINCIDENCE - 27 is also exactly the bare-entries
length of the names-fit two-buffer fixture (no suffix attached). There was
never a tier-selection bug in evidence; the broken epilogue masqueraded as
one. Form choice behaves correctly once the clamp guards the accumulator.

FORM-1 OFF-BY-ONE WITHDRAWN (false alarm, kept here as evidence): cycle 1
claimed w1loop stashes N=i+1 post-inc so the next iteration skips a slot.
Re-read disproves it: the skip path advances identically (inc then push), the
stash value IS the correct continuation index, and termination compares i
against edb.table.limit either way. No phantom fix ships.

STACK-WATCHDOG NOTE: the first L1 attempt leaked a stack word (manual dect +
read instead of auto-increment pops after an xpym2m clobber). EIGHT red
quit-gate tests caught it within one cycle. Those cases exist partly as
dirty.list's stack-discipline watchdog; future editors please do not "optimize"
them away before understanding why they are shaped like that.

### 38.5 Known limitation - named follow-up (measure/write divergence)

Repro recipe: open SIX buffers, dirty all six, raise dialog.unsaved
(esc -> f -> n chain). Observed: composed stable copy reaches ~101 bytes
(entries past any sane budget + plural suffix) although the 76-char tier
threshold should force numbers-only (~52 bytes). Signature: pass1's
MEASUREMENT and pass2's WRITE pass disagree about these slots; suspect space
left open honestly = snapshot-vs-resident read divergence between the passes,
or CI operand-direction behaviour resurfacing under an unisolated fixture
shape (both inside edb.file.dirty.asm). Impact bound: STORAGE SAFE (reservation
covers 102 worst case, sweep-proven); only the 76-char info-line contract is
violated - the drawer clips visually at 76; quit-gate row-draw untouched.
WHY THE ENVELOPE CAN'T JUST WIDEN: the 76/80 envelope is coupled to the
drawer's tv.pad.string staging window [0..75] (P1 mechanism above) - a longer
paninfo would overflow that stage. The real fix is measure/write
reconciliation inside edb.file.dirty.asm or a multi-line/tiled renderer;
future-owner territory, NOT a free cap change.
RHYME FLAG: the single-line info flow was REPLACED by row-drawing in M2.5/§17.5
precisely because of line-budget pressure; this feature reintroduces a
single-line consumer, so the clip is that old contract's ghost resurfacing.
Named here so nobody discovers it fresh.

### 38.6 Trigger chain + keymap finding (keyboard-engine backlog material)

dialog.unsaved's live raise chain from editor focus: F9 (harness 'esc') opens
the main menu; plain 'f' enters the File menu; plain 'n' fires the new-file
action whose dirty gate raises id 101. KEYFINDING: key.uc.* keymap entries
are PLAIN CHARACTER codes (>46 = 'F'), NOT modifier chords - harness 'ctrl+x'
sends a different keycode entirely, which cost hours of blind chord guessing
before the equ.keys.asm values settled it. Belongs in the keyboard-engine
backlog context alongside the held-gate item.

### 38.7 Verification

Build x4 log-verified zero assembly errors (note: the house detector's
'Skipping' pattern also matches the benign "Skipping copy to /Volumes/FINALGROM"
line - filter it or it cries wolf). Same-mode headroom deltas vs pristine
dev-tip build: bank3 462 -> 306 (-156: dialog append code + the two stria
copies in b3), bank8 274 -> 264 (-10: the clamp), all other banks +0.
multifile suite fully green at 3080/2480/4880/6080 including the five new
cases. Instrumentation stripped and strip-verified against the saved
pre-instrument diff before any repair landed.
