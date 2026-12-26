# WIP: SAMS scaling & editor buffer/index limits

Status: **Phase 1 (multi-pass reorg) implemented** — see §15. Phases 2/3
(4 MB/8 MB cards, chunked index) remain planning. Branch `sams-index-scaling`
(off `file-preview-catalog`). This file captures the audit findings, the
phased plan, and the Phase 1 implementation record so the work can be
resumed later.

Goal: lift the ~10201-line editor buffer limit, speed up index handling
above 10000 lines, and eventually support 4 MB / 8 MB SAMS cards.

------------------------------------------------------------------------

## 1. Findings (the audit)

### 1.1 The 1 MB cap has three layers

1. **Hardware register (root cause).** spectra2 `sams.page.set`
   (`spectra2/src/modules/cpu_sams.asm`) writes the SAMS mapping register
   with `movb` (one byte) and asserts `page <= 255`, crashing above. The
   standard SAMS register block (>4000, 2-byte spacing) is 8-bit:
   256 pages x 4 KB = **1 MB**. `tv.sams.maxpage equ 256` mirrors it.
2. **Index slot format.** Each line's index slot is **1 word =
   [MSB: 8-bit SAMS page | LSB: 8-bit offset x16]**. Lines are 16-byte
   aligned in a 4 KB page -> 256 start positions (LSB), leaving 8 bits for
   the page. With 4 KB pages + 16-byte line alignment + a 1-word slot,
   **8-bit page is structurally maximal**; it cannot be widened without
   shrinking something else.
3. **The ~10201-line limit is the reorg cap, not memory.**
   `idx.entry.insert` / `idx.entry.delete` shift the index tail **one word
   at a time** in a loop, and `_idx.entry.insert.reorg` **asserts
   <= 2048 x 5 = 10240 entries**. The 5 is a hardware fact: the reorg maps
   index pages contiguously across **>b000->ffff = exactly 5 SAMS pages**
   (four remappable windows + the fixed >b000; >a000 is working RAM,
   >2000/>3000 are locked). `fb.insert.line` passes `parm2 = edb.lines`
   (the last line), so **every mid-buffer insert shifts the whole tail and
   crashes once the buffer exceeds 10240 lines.** That is the ~10201.

A second, softer ceiling: the editor buffer itself (pages reserved above
the index) caps at ~768 KB on a 1 MB card ~ 8-24 K lines depending on line
length.

### 1.2 Index data structure

Flat array: line N -> slot N -> (page, offset).

- **O(1) random access** — goto line, cursor moves, redraw all rely on it.
- **O(n) insert/delete** — the tail shift (word-by-word loop, not a block
  copy, so also slower than necessary).
- Insert shifts **backwards** (entries move up to open a gap at the insert
  point); delete shifts **forwards** (entries move down to close the gap).
- Deleting the **last** line is already O(1) (just clears the slot).
- "Simple" path (last line < 2048): single index page, no SAMS remap.
  "Complex" path: `mapcolumn.on` maps 5 pages, shift, `mapcolumn.off`.

### 1.3 The coupling that makes "just word-address it" a trap

Widening the slot to 2 words ([16-bit page | 16-bit offset]) **without**
fixing the reorg drops entries per index page 2048 -> 1024, so the 5-page
window becomes **5120 entries — a worse cap than today's 10240** — and each
shifted entry moves 4 bytes instead of 2. **Word-addressing alone regresses
the line limit.** The reorg mechanism must be fixed in the same effort.
(This is why Phase 1 comes first even though Phase 2 is the capacity play.)

### 1.4 Bank-0 constraint (matters for every option)

All `idx.*` modules are RAM-resident (copied by `ram.resident.asm`), and
that code physically sits in **bank 0's window — which has 2 bytes free**.
Any index code growth overflows bank 0. Escape hatch: put new reorg logic in
a roomy bank (**bank 6 has ~2850 B free**) behind thin resident stubs — one
far-jump per insert is negligible next to the shift.

### 1.5 Useful primitives already present

- `cpym2m` (spectra2 `copy_cpu_cpu.asm`): RAM->RAM block copy,
  `bl @cpym2m; data src,dst,count`. **Assembled in bank 6** — directly
  callable from a bank-6 driver, no stub needed.
- `_idx.sams.mapcolumn.on/off` (idx.asm): maps 5 index pages to
  >b000->ffff and restores. Multi-pass needs a variant that maps an
  arbitrary 5-page span [P..P+4].
- `xsams.page.set` (spectra2): the per-page map call, already cross-bank
  callable from resident code.

### 1.6 SAMS layout reference (1 MB / 256 pages, editor mode)

See `docs/devs/sams.md` for the full table. Key ranges: 0x00-0x01 locked
(core), 0x02-0x03 TI-Basic/dialogs, 0x04 working RAM (>a000), 0x05-0x07
catalog/favorites/preview, 0x10-0x13 external-program VDP copies,
0x20-0x3f index (32 pages), 0x40-0xff editor buffer, 0xec-0xff TI-Basic
dumps (hardcoded at the **top of 1 MB**, descending).

------------------------------------------------------------------------

## 2. Phase 1 — multi-pass reorg (removes the 10240 cap)

**Goal:** remove the 10240 crash cap on the existing 1 MB card, so the
buffer can grow to editor capacity (~12 K lines at 80 cols, ~24 K at short
lines). **This is a correctness/limit fix, NOT a speed fix** — see 2.1.

### 2.1 Speed reality check (corrects an early assumption)

An earlier draft claimed a "5-10x faster block copy". **That is wrong.**
Measured against the actual loops:

| Loop | Direction | Instructions/word |
|---|---|---|
| current `idx.insert` reorg | descending | 5 (`mov`+`dect`+`dect`+`dec`+`jgt`) |
| current `idx.delete` reorg | ascending | 3 (`mov *tmp1+,*tmp0+`+`dec`+`jne`) |
| `cpym2m` 16-bit path | ascending | 3 (`mov *tmp0+,*tmp1+`+`dect`+`jne`) |

- **Delete** already runs at 3 instr/word — identical to `cpym2m`. **No
gain.**
- **Insert** shifts *up* (dst = src+2), which on the TMS9900 requires a
  **descending** copy. The 9900 has **no auto-decrement** addressing and
  **no RAM block-move instruction**, so a descending word copy is inherently
  ~5 instr/word (current) or ~4 if unrolled 2x. `cpym2m` is ascending-only
  and cannot be used. **At best ~20%.**

So the copy is already at the 9900's floor; the ~70 ms mid-buffer insert at
10 K lines is **inherent O(n)**, not a slow-copy problem. The only real cure
for O(n) is avoiding the shift entirely = the chunked index (Phase 3).
**Phase 1 buys headroom (no crash past 10240), not speed.**

### 2.2 Design

Replace the single-pass shift with a **chunked, multi-pass shift**:

- Shift in chunks that fit the 5-page window (<= 10240 entries, aligned to
  page boundaries so source+destination stay inside the mapped span).
- For each chunk: remap the window to cover the chunk's pages, copy, advance.
- Insert processes **from the top down** (backward shift); delete
  **from the gap toward the end** (forward shift). Both keep the property
  that a destination slot is written only after its source is consumed.
- Per-chunk remap overhead (5 `xsams.page.set` far-jumps) is negligible
  against a multi-thousand-word copy.

### 2.3 Work items

1. **New window mapper** `_idx.sams.mapwindow(page)` — maps pages
   [page..page+4] to >b000->ffff (generalize `mapcolumn.on`). ~30 lines.
2. **Multi-pass insert driver** (bank 6): loop over chunks with a descending
   word-copy loop (unrolled 2x for the ~20%); replaces the asserted
   single-pass `_idx.entry.insert.reorg`. Removes the 2048x5 crash assert.
3. **Multi-pass delete driver** (bank 6): forward direction; may use
   `cpym2m` (ascending) or keep the existing 3-instr loop — same speed;
   keep the O(1) delete-last-line special case.
4. **Thin resident stubs**: `idx.insert.asm` / `idx.delete.asm` keep the
   parameter setup and far-jump to the bank-6 driver (bank 0 has 2 B free —
   the driver must NOT live in resident code).
5. **count=0 fast path**: appending (shift count 0) currently still runs the
   complex 5-page remap; add an early-out (no remap, no shift). *Verify the
   append path during implementation — `fh.file.read.edb` and
   `fb.insert.line` both call `idx.entry.insert`.*
6. **Keep the simple path** (last line < 2048, single page, no remap) —
   already fast, no chunking needed.

### 2.4 Edge cases to handle (and test)

- Insert/delete exactly at a page boundary (slot 2047/2048 crossing).
- The existing "slot 2047 crosses into a second page" comment in
  `idx.entry.insert` — preserve that behaviour.
- Chunk boundaries: source and destination ranges must both lie inside the
  mapped 5-page window for every pass.
- Delete-last-line (parm2 = 0) stays O(1).
- Insert at end of buffer (count 0) — fast path.
- Buffer larger than 5 index pages but smaller than the new cap.

### 2.5 Bank impact

- Driver code: **bank 6** (~2850 B free) — fits comfortably.
- Resident `idx.*`: stub calls only — near-zero growth in bank 0.
- New vector slots for the two drivers (bank 6) + stubs in the banks that
  call them (bank 0/resident, and whichever banks host the callers).

### 2.6 Test plan

- New regression case: load/insert past 10240 lines (currently crashes on
  the assert) — e.g. a 12-15 K-line file, mid-file insert + delete.
- Existing suite (137 cases) must stay green in all four VDP modes.
- **No timing win expected** (see 2.1) — do not add a perf assertion;
  verify correctness only.

### 2.7 Risks

- **Low-moderate.** Contained to `idx.insert.asm` / `idx.delete.asm` + a new
  bank-6 driver. The flat-array semantics (and thus all callers) are
  unchanged. Main risk: chunk-boundary bugs at page edges — mitigated by the
  edge-case tests above.

------------------------------------------------------------------------

## 3. Phase 2 — word-addressed SAMS + 4 MB / 8 MB cards (later)

**Confirmed feasible direction:** 4 MB and 8 MB SAMS cards exist (user
confirmed). Exact mapper interface still to be pinned down (16-bit page
register vs. extension/bank-select) — **gate for starting Phase 2.**

Scope (for reference, not yet planned in detail):

- spectra2 `cpu_sams.asm`: drop the <=255 assert, write the register as a
  word (or per the card's interface).
- Index slot -> 2 words ([16-bit page | 16-bit offset]); index density
  halves (60 K lines ~ 60 index pages > today's 32-page range) -> **layout
  replan** (index range grows, editor range shifts, TI-Basic dump pages
  become top-of-card relative).
- `tv.sams.maxpage`, "SAMS: N free" math, all layout tables
  (`data.sams.layout.sams`, external-program + TI-Basic layouts).
- **Requires Phase 1's multi-pass mechanism** (2-word slots make the
  single-pass cap worse: 5120 vs 10240).
- Result: 4 MB -> ~940 editor pages -> ~40-60 K+ lines; 8 MB -> more.
- Risk: **high** — SAMS layout touches boot, dialogs, TI Basic, external
  programs, file I/O, preview. Multi-day effort.

------------------------------------------------------------------------

## 4. Phase 3 — chunked index (the real speed fix)

Because the copy is already at the 9900's floor (2.1), the **only** cure for
the O(n) mid-buffer insert/delete (~70 ms at 10 K lines, worse beyond) is to
**avoid the shift**: a **chunked/blocked index** (blocks of a few hundred
lines; insert shifts within a block and splits/merges blocks; random access
stays ~O(1)). Given the user's complaint is specifically "index handling
becomes slow with >10000 lines", **Phase 3 — not Phase 1 — is what actually
addresses the slowness.** Phase 1 removes the crash cap; Phase 3 removes the
slowdown. Sequencing is a user decision (see section 5).

**Doubly linked lists alone are a dead end**: they make insert/delete O(1)
but destroy random access by line number — and the editor lives on random
access (goto line, cursor, redraw, the index itself). A pure linked list
trades a bounded O(n) shift for an unbounded O(n) lookup on every operation.

------------------------------------------------------------------------

## 5. Sequencing & status

Corrected understanding after the deep dive:

- **Phase 1 (multi-pass reorg)** = removes the 10240 *crash cap*. Worth it as
  a correctness/limit fix; **no meaningful speed gain** (copy already optimal).
- **Phase 3 (chunked index)** = the actual fix for *slowness* (O(n) shift).
  Bigger change (new data structure); interacts with the slot format.
- **Phase 2 (word addressing)** = capacity for 4/8 MB cards; hardware-gated;
  requires Phase 1's multi-pass first (2-word slots worsen the single-pass cap).

Open sequencing question for the user: fix the cap first (Phase 1), go
straight for the speed fix (Phase 3), or combine. Nothing is implemented;
awaiting approval and a sequencing decision.

> **Update (Phase 1 landed):** the multi-pass reorg is implemented and
green (§15). The buffer limit is gone (65534 lines on current cards);
the allocator/undo/multi-file work of §6 remains the next phase.

> **Update (decision):** the user chose **the dynamic allocator first**
> (section 6), designed with **undo** and **multiple in-memory files** in
> mind. Overall goals: more speed on large files, larger sizes, undo, and
> multi-file support. The allocator design below is the artifact to review
> and approve before any code is written.

------------------------------------------------------------------------

## 6. SAMS page allocator — detailed design (FOR APPROVAL)

The keystone refactor. Replaces the static index/editor partition with a
shared dynamic pool, and is structured so undo and multiple in-memory files
can be built on top without rework.

### 6.1 Goals & constraints

1. Replace the static index/editor partition with one shared free pool.
2. Serve **undo** (near-term goal): history storage, generations, compaction.
3. Serve **multiple in-memory files**: per-file page ranges, reclaim on close.
4. Scale to **4/8 MB cards** (Phase 2): 16-bit page numbers from day one.
5. **Fast** allocation — page alloc happens during editing (buffer growth).
6. **Contiguous runs** — index reorg needs 5 pages; TI-Basic dumps 3-4.
7. **Compaction/GC** — reclaim orphaned copy-on-write versions.

Constraint: the TMS9900 has no bit-count, no leading-zero count, and **no
auto-decrement or RAM block-move**. Prefer word-oriented structures.

### 6.2 Status quo (the "mess")

- Static partition (`data.sams.layout.asm`): index `>20->3f` (32 pages),
  editor `>40->ff` (192 pages); system pages locked (`>00->07`).
- **No free-page tracking** — pages "allocated" by a monotonic `hipage`
  counter; **never freed** (only `edb.clear.sams` resets). **No compaction.**
- TI-Basic dumps hardcoded at the **top** (`>ec->ff`), eating the editor range.
- edb (`>a500`) / idx (`>a600`) are **singletons**, but already use pointer
  indirection (`edb.top.ptr`, `edb.index.ptr`) — useful for multi-file.
- `edb.init` pins `edb.top.ptr = >c000`; `idx.size = edb.size = 4096`.

### 6.3 Core decision: run-based free list (not a bitmap)

**Chosen: a sorted run list** — an array of free runs `(start_page, length)`,
plus `run_count` and a maintained `freecount`.

Why not a bitmap: the 9900 is poor at bit work (finding the first free bit,
scanning for N consecutive zeros, counting free bits all need bit-serial
loops). The run list is word-oriented and makes **contiguous-run allocation**
(a first-class need: reorg=5, dumps=3-4, index runs) a direct scan.

Why the run list is acceptable despite fragmentation: pool allocations are in
**large contiguous chunks** (a file's buffer grows contiguously, its index is
one run), not scattered single pages, so free space stays coalesced. Coalescing
on free merges adjacent runs; compaction (6.6.4) recreates large free runs.

**16-bit page numbers in run entries from day one** — Phase 2 then only raises
`maxpages` and drops the `<=255` asserts; no structural change.

### 6.4 Data structures & API

```
sams.pool.base    ; first pool page (= >20 on a 1 MB card)
sams.pool.max     ; total pages in the pool (card-size dependent)
sams.pool.runs    ; array of (start:word, length:word), sorted by start
sams.pool.runcnt  ; active runs
sams.pool.freecnt ; total free pages (maintained; O(1) for the display)
```

Fixed system region stays **outside** the pool: pages `>00->1f` (locked core,
dialogs, working RAM, catalog/favorites/preview, external-program VDP copies).
Pool = `>20 -> max-1` (224 pages on 1 MB). TI-Basic dumps move **into** the
pool (allocated top-down) instead of hardcoded `>ec->ff`.

```
sams.alloc   ; i tmp0 = page count (run length)
             ; o outparm1 = start page, or 0 if the pool cannot satisfy it
             ; find first run >= tmp0; split off the remainder; freecnt -= tmp0
sams.free    ; i tmp0 = start page, tmp1 = page count
             ; insert the run; coalesce with adjacent free runs; freecnt += tmp1
sams.freecnt ; -> word (for the "SAMS: N free" line)
```

The allocator is **ownership-agnostic** (a pure page provider). Clients record
their own page ranges (each file's buffer/index/undo runs) so they can return
them on close — ownership lives with the client that knows the layout.

### 6.5 Algorithms

- **alloc(N):** scan `runs` for the first with `length >= N`. If `length > N`,
  split: keep a `(start+N, length-N)` run, return `start`. Else consume it.
  `freecnt -= N`. On no fit, return 0 (caller triggers compaction or reports
  "SAMS full").
- **free(start, N):** insert `(start, N)` keeping `runs` sorted; coalesce with
  the predecessor (`pred.start + pred.len == start`) and successor
  (`start + N == succ.start`), merging lengths. `freecnt += N`.
- Both are O(run_count); run_count stays small (tens) in practice.

### 6.6 How it serves the four goals

#### 6.6.1 Dynamic index + editor (no static partition)
Index and editor draw from the same pool. A big file gets as many index pages
as it needs (today's 32-page cap is already too small once slots widen to 2
words); a small file wastes nothing. The index run is allocated **contiguously**
so the reorg window (5 pages) maps it directly. `mapcolumn.on` generalizes to
`mapwindow(run_start)` over the run.

#### 6.6.2 Multiple in-memory files
- Each open file = its own **edb struct + idx struct + page ranges + undo
generation + dirty flag**.
- The singleton edb (`>a500`) becomes a **table of structs** with a
  **current-file pointer**; every `edb.*`/`idx.*` access goes through the
current base. *This is the largest single refactor in the effort* — every
edb/idx reference needs base indirection.
- Each file records its allocated runs (buffer + index + undo). **File close
=> `sams.free` all of them.** Switching files saves/restores the current
pointer and remaps windows to the new file's pages.
- The allocator stays simple (no ownership); files manage their own ranges.

#### 6.6.3 Undo (near-term) — COW log + index versioning + generations
- **Copy-on-write already preserves old line versions** (a grown line is
  appended; the index pointer moves; the old copy is orphaned). Extend this to
  **COW-before-edit**: every edit first appends the old line version, then
  writes the new one. The **undo record = the old (page,offset) pointer** —
  pointers, not bytes, so the log stays tiny.
- **Undo log** = a stack of `{line, old_slot, op, generation}`, in RAM
  (shallow) or a pool-allocated run (deep).
- **Generation counter** per buffer, bumped on every compaction. An undo
  record is honored only if `record.generation == current.generation` — so
  **compaction automatically invalidates stale history** (no explicit truncate).
- **Undo op:** pop a record; if the generation matches, restore the old slot
  into the index. O(1) for edits. **For insert/delete on today's flat-array
  index it is O(n)** (replay the inverse shift) — it becomes O(1) only with
  stable line IDs from Phase 3. *Decision point: accept O(n) insert/delete
  undo until Phase 3, or do Phase 3 first.*

#### 6.6.4 Compaction / GC
- **Trigger:** `freecnt` below a threshold (e.g. < 16) **and** the buffer has
  orphaned pages (allocated but unreferenced by the index).
- **Collector (per file, copying):** mark live `(page,offset)` by walking the
  index's current slots; copy live line data to freshly `sams.alloc`'d pages;
  rewrite index slots; `sams.free` the old pages; **bump the generation**
  (invalidating undo history, per 6.6.3).
- Cost O(live data); runs rarely (only near full). It also **de-fragments** the
  pool, recreating large contiguous free runs.
- Correctness subtleties: the line under edit, the cursor line, and
  multi-file (compact per file, shared pool).

### 6.7 Phase 2 scaling
Run entries are 16-bit pages already, so a 4/8 MB card only raises
`sams.pool.max` and removes the `<=255` asserts in spectra2 `sams.page.set`
(per that card's mapper interface — still to be pinned down). The freecnt
display and bitmap-free design scale unchanged.

### 6.8 Risks & open questions

1. **Refactor size** — the allocator touches every SAMS page access (edb,
   idx, layout, dumps). Mitigate by staging: pool for index+editor first,
   dumps pool-relative second.
2. **Multi-file edb table** — the biggest single change (all edb/idx refs).
   Own phase, after the allocator is proven.
3. **Compaction correctness** — subtle; needs dedicated tests (mid-edit,
   cursor line, multi-file).
4. **Undo x insert/delete** — O(n) until Phase 3 stable IDs.
5. **Phase 2 hardware** — card mapper interface TBD (cards confirmed to exist).
6. **Persistence** — TI-Basic dump pages are semi-persistent (sessions resume);
   making them pool-relative must not break resume. The SAMS layout itself is
   runtime-only, and STEVCFG/history/RESUME are files (unaffected).

### 6.9 Proposed sequencing (for discussion)

1. **Allocator core** — run list + alloc/free/coalesce + freecnt + 16-bit
   pages; replace the static index/editor partition. Stage: index+editor pool
   first, then TI-Basic dumps pool-relative.
2. **Multi-file edb table** — per-file structs, current-file pointer,
   per-file page ranges, reclaim-on-close.
3. **Undo** — COW-before-edit + pointer undo log + generation counter.
4. **Compaction/GC** — make undo sustainable; de-fragment.
5. **Phase 3 chunked index / stable IDs** — the O(n) speed fix and O(1)
   insert/delete undo.
6. **Phase 2 word addressing** — when the card interface is known; the
   allocator is already 16-bit.

Phase 1 (multi-pass reorg, section 2) remains a cheap, correct stopgap that
can land first or fold into step 1 (the allocator's contiguous index run +
`mapwindow` subsumes the reorg-window fix).

------------------------------------------------------------------------

## 7. spectra2 SAMS handling — current state & enhancement options

spectra2 is the **kernel/library layer** (sibling repo
`FilipVanVooren/spectra2`, included into Stevie's build via
`build/build.sh` include paths `../../spectra2/src/{equates,modules}`).
Stevie = policy; spectra2 = mechanism. The SAMS hardware interface already
lives in spectra2:

| spectra2 module | provides | state |
|---|---|---|
| `cpu_sams.asm` | `sams.page.get/set`, `sams.mapping.on/off`, `sams.layout(.copy)` | active |
| `cpu_sams_layout.asm` | `sams.layout.standard` table | active |
| `cpu_sams_size.asm` | **`sams.size` — card-size detection** | **dormant** |

### 7.1 The key discovery: spectra2 is already ahead of Stevie

`sams.size` (Lee Steward) **detects the card size with 16-bit page arithmetic,
testing up to 32 MiB** (it even names Classic99's 32 MiB). Yet:

- Stevie **excludes it** — `equ.rom.build.asm: skip_sams_size equ 1` guards the
  `copy "cpu_sams_size.asm"` in `runlib.asm`.
- **Nothing calls `sams.size` anywhere** (neither repo) — it is dead code today.
- Stevie **hardcodes `tv.sams.maxpage equ 256`** (a constant, not runtime).

So the detection capability for >1 MB cards **already exists and is proven** —
Stevie simply throws it away. This is the cheapest, highest-value spectra2 win.

### 7.2 Register-width inconsistency (the Phase 2 gate)

- `sams.page.set` writes the mapping register with a **byte** operation and
  **asserts page <= 255** (crashes above) — the 1 MB gate.
- `sams.size` writes a register with a **word** `MOV` and uses **16-bit** bank
  numbers — i.e. the detection path already assumes wider than 8-bit pages.

These two disagree about the register width. Phase 2 (4/8 MB) must reconcile
them **against the actual card's mapper interface** — the still-open hardware
question (which 4/8 MB card, and does it take 16-bit page writes or an
extension/bank-select register?). `sams.size` working up to 32 MiB is strong
evidence the *detection* side is ready; the *mapping* side (`sams.page.set`)
is the part to widen and verify.

### 7.3 Proposed spectra2 enhancements

**A. Enable and use `sams.size` (low risk, immediate, prerequisite for all).**
- Drop `skip_sams_size` in Stevie so `runlib` includes `cpu_sams_size.asm`.
- Make `tv.sams.maxpage` a **runtime value** seeded from `sams.size` (waux1 =
  highest page) instead of the constant 256.
- Stevie then boots knowing the real card size. On 1 MB it behaves as today;
  on 4/8 MB it detects the headroom (the layout still uses 1 MB until the
  allocator + Phase 2 land, but detection is the foundation and costs little).
- Verify `sams.size` on the user's actual card (proven to 32 MiB in Classic99).

**B. Put the run-list allocator in spectra2 (the right layer).**
- New spectra2 module (e.g. `cpu_sams_alloc.asm`): generic, reusable
  `sams.pool.init / sams.alloc / sams.free / sams.freecnt` — a kernel SAMS
  memory manager, paired with `sams.size` (detect -> init pool -> alloc/free).
- **spectra2 keeps mechanism** (hardware + generic allocation); **Stevie keeps
  policy** (pool bounds, system reservation, per-file ownership, compaction
  triggers). This matches the existing split.
- Cross-repo cost: spectra2 changes are separate commits/PRs (user owns both
  repos). Integration: a new module behind a `skip_*` guard in `runlib.asm`,
  or copied by Stevie's bank files.

**C. Widen `sams.page.set/get` for Phase 2 (hardware-gated).**
- Drop the `<=255` assert; use word/extension register writes per the card's
  mapper interface (reconcile with 7.2). spectra2's job (hardware layer).

**D. Unify the register-write width** across `sams.page.set` and `sams.size`
into one documented interface, so the 8-bit vs 16-bit question is answered once.

### 7.4 Where should the allocator live? (decision for the user)

- **Option 1 — develop in spectra2 directly.** Cleanest layering; reusable by
  any spectra2 program; but spans two repos from the start (commit/PR churn,
  two test surfaces).
- **Option 2 — prototype in Stevie, promote to spectra2 once proven.** Faster
  iteration in one repo; the allocator is self-contained (run list + alloc/free)
  so promoting later is cheap; but it briefly lives in the "wrong" layer.

Recommendation: **Option 2** — build and test the allocator in Stevie first
(it is self-contained and Stevie is the only current consumer), then lift it
into spectra2 as `cpu_sams_alloc.asm` once it is stable and the Phase 2 card
interface is known. Meanwhile **do enhancement A now** (enable `sams.size`) —
it is low-risk, independent of the allocator, and removes the hardcoded 256.

### 7.5 Status

Design only — **no approval to implement yet.** Awaiting the user's call on
7.4 (allocator location) and the Phase 2 card interface, plus approval of the
overall sequencing in 6.9.

------------------------------------------------------------------------

## 8. js99er SAMS core — the Phase 2 answer + the test path

The user pointed at **js99er** (and **ti99er-lab**) for testing and asked me to
read the emulator core's SAMS support. Findings:

### 8.1 js99er emulates 1 MB, 4 MB and 16 MB SAMS

`src/app/emulator/devices/memory.ts` picks the card from a setting:

```ts
case 'SAMS1M':  this.sams = new SAMS(1024,  settings);  // 256 pages
case 'SAMS4M':  this.sams = new SAMS(4096,  settings);  // 1024 pages
case 'SAMS16M': this.sams = new SAMS(16384, settings);  // 4096 pages
```

`pages = size_KB >> 2` (4 KB pages). So **4 MB = 1024 pages, 16 MB = 4096
pages** — both far beyond the 256-page / 1 MB ceiling Stevie is hardcoded to.

### 8.2 The page register is WORD-addressed, masked to the page count

`src/app/emulator/devices/sams.ts`:

```ts
writeRegister(regNo, page) {
    if (this.registerAccess)
        this.registerMap[regNo & 0xF] = page & ((this.size >> 2) - 1);  // <-- mask
}
readRegister(regNo) {
    const v = this.registerMap[regNo & 0xF];
    return this.registerAccess
        ? (this.size > 1024 ? v : ((v << 8) | v))   // <=1MB: byte-replicate; >1MB: full word
        : 0;
}
```

**This answers the Phase 2 hardware question:**

- The mapping register takes a **word** write, **masked to `(pages-1)`**.
  - 1 MB → mask `>00FF` (8 bits) · 4 MB → `>03FF` (10 bits) · 16 MB → `>0FFF` (12 bits).
- It is **not** an 8-bit-register-plus-extension scheme — one (wider) value per
  register. **This validates the 16-bit page-number design in section 6.**
- **Read format is size-dependent:** ≤1 MB returns the page byte replicated in
  both halves (classic SAMS); >1 MB returns the full word. `sams.page.get` must
  cope with both — a real compatibility landmine.

### 8.3 The 1 MB gate is spectra2's byte ops, not the hardware

spectra2 `sams.page.set` (cpu_sams.asm) writes the register with a **byte**
(`movb r0,@>4000(tmp1)`) after `swpb`, and **asserts page ≤ 255** (crashes
above). js99er accepts a **word**. So for 4/16 MB the concrete change is in
**spectra2** (enhancement C): widen `sams.page.set/get` to word ops, drop the
≤255 assert, mask to `(pages-1)`, and honour the size-dependent read format.

Register interface (spectra2 and js99er agree):
- **access enable** = CRU `>1E00` bit 0 (SBZ/SBO)
- **mode** = CRU `>1E00` bit 1 (mapping vs transparent; js99er boots transparent)
- **page registers** = memory-mapped at `>4000 + regNo*2`, regNo = window>>12
  (window >2000→reg 2, >3000→3, >A000→10 … >F000→15) — matches Stevie's 8 windows.

### 8.4 The test path is already wired

Stevie's test harness runs the **js99er core headless** (`tests/harness/
machine.cjs`) and already does `settings.setRAM(options.ram || 'SAMS1M')`.
js99er handles `'SAMS4M'`/`'SAMS16M'`, so **passing `ram:'SAMS4M'` tests Stevie
on a big card with zero harness changes.** ti99er-lab is a second js99er-based
harness for bigger/browser runs.

- **4 MB** (a real card the user has): test directly as js99er `SAMS4M`. ✓
- **8 MB** (a real card): js99er has no `SAMS8M`, but `SAMS16M` exercises the
  identical word-masked protocol (12-bit vs 11-bit mask) — proving the approach;
  8 MB on real hardware is the final check. (Adding `SAMS8M` to js99er is a
  one-line case if desired.)

### 8.5 Net effect on the plan

- The Phase 2 hardware unknown is **substantially resolved**: the mapper is
  word-addressed and masked to the page count; 16-bit page numbers are right.
- Phase 2 is **testable now** against js99er `SAMS4M`/`SAMS16M` via the existing
  harness; real-card verification remains the last step.
- Enhancement **A** (`sams.size`) and **C** (widen `sams.page.set/get`) are the
  two spectra2 changes Phase 2 needs; both are now concrete.

**Status: still design-only — no code written. Awaiting the go-ahead.**

------------------------------------------------------------------------

## 9. IMPLEMENTATION PLAN (v2 — revised after the §11 critical review)

This section is the single source of truth for the work. **v2** folds in the
§11 self-review: the index format is now an explicit prerequisite (not assumed),
A1 is re-scoped around `sams.size`'s destructive behaviour, A2 is split, the
allocator is simplified, the undo gap is flagged, and a design-spike phase gates
everything. Earlier sections are the audit + design rationale.

### 9.0 Goals & decisions

**Goals:** lift the ~10201-line buffer limit · speed up index handling on large
files · support 4 MB / 8 MB SAMS · add undo · support multiple in-memory files.

**Confirmed decisions (unchanged):**

| # | Decision | Choice |
|---|----------|--------|
| D2 | Index insert/delete cost | **O(n) shift accepted** until the index redesign (I1) lands |
| D3 | Allocator placement | **Option 2** — build + test in Stevie first; promote to spectra2 once proven (E1, now optional) |
| D4 | Phase 2 page addressing | **16-bit page numbers**; js99er's word-masked mapper is the target model (§8) |
| D5 | Testing | js99er core via the existing harness (`ram:'SAMS4M'/'SAMS16M'`); real 4/8 MB card is the final check |

**Revised by the review:**

| # | Decision | v1 | v2 |
|---|----------|----|----|
| D1 | Free-pool structure | Run list | **Free-page list first**; add run-coalescing only when a concrete consumer demands contiguity (§11.5) |

**New decision points — resolved in Phase 0 (§9.1), not assumed:**

| # | Question | Options | Why it gates |
|---|----------|---------|--------------|
| Q1 | Index slot format for pages > 255 | (a) 2-word slot · (b) shrink offset (caps 2–4 MB, wasteful) · (c) page-table indirection | §11.1: the 8-bit page slot cannot address >256; "larger sizes" is impossible without this |
| Q2 | Index redesign: chunking + stable line IDs | chunk size; ID scheme (persistent vs chunk-local) | §11.7: unspecified; decides whether I1 truly removes the O(n) shift |
| Q3 | Undo mechanism | force-COW-every-edit vs byte-log for in-place edits | §11.6: a pointer log alone cannot undo shrink/same-size edits |
| Q4 | Card-size detection | call `sams.size` in a safe boot window vs Stevie's own detection | §11.2: `sams.size` corrupts `>e000` under Stevie's layout |

**Hard-won facts (do not re-litigate):**
- Index copy loops are at the TMS9900 floor (delete = 3 instr/word, insert =
  5/word). **Reorg buys headroom, not speed** — the speed cure is the index
  redesign (I1).
- Doubly-linked lists are **rejected** (they kill O(1) random access by line
  number).
- The ~10201-line cap = the reorg assert (`ci tmp2,2048*5`) = **5 contiguous
  SAMS windows** (§11.4) — a window-management fact.
- No page free / compaction / GC exists today; pages only grow (`edb.hipage.alloc`
  is a bump pointer).
- COW orphans (a grown line is appended, old version orphaned) enable cheap undo
  + a copying GC — **but only for growth edits** (§11.6).

### 9.1 Phase 0 — design spike (no code; gates everything)

Resolve Q1–Q4 (§9.0) with estimates before any implementation. Deliverable: a
short design note per question + a recommended choice. **Nothing downstream is
safe to build until Q1 (index format) and Q4 (size detection) are settled** —
they reshape I1, D1 and A1.

- *Accept:* Q1–Q4 decided + costed; the sequencing choice (§9.8) made.

### 9.2 Phase A — foundations

**A1. Runtime `maxpage`** *(re-scoped per §11.2)*
- Take the Q4 approach: either call `sams.size` in a safe window (early boot,
  `>e000`→`>0e`, before Stevie's layout, then re-apply the layout) or write
  Stevie's own side-effect-free detection.
- Replace `tv.sams.maxpage equ 256` with a RAM variable; update readers
  (`pane.cmdb.statlines`, dialogs).
- *Accept:* detects the real card size on js99er `SAMS1M` + `SAMS4M`; **no page
  corruption** (test `>e000`/`>06` integrity); no regression.

**A2a. Allocator core** *(new Stevie module, e.g. `sams.alloc.asm`)*
- **Free-page list** (revised D1): `pool.init / alloc() / free(page) / freecnt`,
  16-bit page numbers, system reservation (locked pages). No run-coalescing yet.
- Standalone + unit-tested before any integration.
- *Accept:* alloc/free round-trips; no leaks; js99er tests pass.

**A2b. Layout rewire**
- Replace the static `data.sams.layout.asm` index/editor partition with the
  pool; re-point `edb.hipage.alloc`, `edb.clear.sams`, `mapwindow`,
  `_idx.sams.mapcolumn` at the pool.
- *Accept:* editor + index run off the pool; full suite passes.

**A2c. Reorg generalisation** *(the multi-pass reorg, §2)*
- Generalise `mapwindow` + the reorg so the index is not confined to 5 contiguous
  windows; lifts the ~10201 cap. Kept separate from the allocator (§11.4).
- *Accept:* a >10240-line insert no longer trips the assert; full suite passes.

### 9.3 Phase I — index redesign (pulled forward; was "Phase C")

**I1. Chunked index + new slot format** *(the real speed fix; merges old C1 +
the Q1 format decision)*
- Implement the chunked index with the Q2 line-ID scheme and the Q1 slot format
  (format-aware even if >256 pages are not used until D1).
- Removes the whole-tail O(n) shift; makes undo cheap.
- **Pulled forward from after B to before B** so B1/B2 are built on the new index
  and are not rebuilt (§11.7, §11.13 #2). See the sequencing decision (§9.8).
- *Accept:* 50k+ lines; mid-file insert/delete no longer O(n); full suite passes.

### 9.4 Phase B — editor features (built on the new index)

**B1. Multiple in-memory files** *(the largest single refactor)*
- Table of `edb` structs + a current-file pointer; re-point all `edb.*`/`idx.*`
  accesses. **Cost note (§11):** every absolute-address site (`>a500`, `>b000`,
  `>c000`) is in scope — estimate before committing.
- *Accept:* two+ files open; switching preserves edits; tests.

**B2. Undo** *(mechanism per Q3)*
- Implement the Q3 decision (forced-COW vs byte-log). Replay the log; a
  generation counter groups a batch. With I1 landed, undo is cheap (no O(n)
  shift).
- *Accept:* undo/redo round-trips for grow, shrink and structural edits; memory
  bounded; tests.

**B3. Compaction / GC** *(copying collector)*
- Reclaim COW orphans; rewrite the index. **Interaction note:** must invalidate
  or translate B2's logged pointers (compaction moves lines).
- *Accept:* fragmentation resolved; orphan space reclaimed; undo still correct
  after compaction; tests.

### 9.5 Phase D — large cards

**D1. Word addressing + index format** *(spectra2 enhancement C + Q1)*
- spectra2: widen `sams.page.set/get` to word ops, drop the `≤255` assert, mask
  to `(pages-1)`, honour the size-dependent read-back (§8.2).
- Implement the Q1 index slot format so the index addresses pages > 256.
- *Accept:* js99er `SAMS4M`/`SAMS16M` allocate + map beyond 1 MB; **both read
  formats tested (1 MB byte-replicated + >1 MB word)**; all four VDP modes.

**D2. Real-hardware verification** — the user's 4 MB / 8 MB cards (note §11.9:
real cards may differ from js99er; rework possible here).

### 9.6 Phase E — optional (de-scoped per §11.10)

**E1. (Optional) promote the allocator to spectra2** as `cpu_sams_alloc.asm`.
Cross-repo, generic API, spectra2's release cycle — a later, separate effort, not
a committed phase.

### 9.7 Standing considerations (every code-adding step)

- **Bank headroom (§11.8):** banks 0/1/4 have 2/10/28 bytes free. Check
  `bank_report.py` before/after every step; rebalance **before** overflow. (A
  bank move once caused 69 regressions.)
- **Testing (§11.11):** re-run the full 137-test suite (all four VDP modes) after
  **every** step. New SAMS4M/16M cases are needed for D1 (none exist today).

### 9.8 Sequencing decision — ORDER X CHOSEN (user)

The review flagged a rework risk: B1/B2 built on the **old** shifting index must
be rebuilt when I1 lands. Two orders:

- **Order X (recommended): I1 before B.** Phase 0 → A → **I1** → B → D.
  No rework; B is built on the new index. *Cost:* the riskiest work (I1) comes
  early; longer stretch before user-visible features.
- **Order Y: B before I1.** Phase 0 → A → B → **I1** → D. Earlier features, but
  B1/B2 likely get rebuilt at I1 unless deliberately kept redesign-compatible.

**Decision (user): Order X.** I1 (index redesign) lands before the Phase B
features; the review's rework concern is thereby avoided. Build order:
**Phase 0 → A → I1 → B → D.**

> **Update (multi-file-buffer branch — Q1 decision, revises Order X for B1):**
> planning multiple in-memory files (WIP-multi-file-buffer.md) re-examined the
> rework exposure per phase: B1's surface (FCB table, activate-slot swap,
> per-file page runs, UI) is index-format-agnostic as long as the FCB keeps
> per-file index state opaque, while B2 (undo) is the phase that would truly
> be rebuilt on the old shifting index. The user adopted the revised order
> **Phase 0 → A → B1 → I1 → B2 → B3 → D**: multi-file lands straight after the
> allocator, the index redesign follows it, and undo/GC still land on the new
> index. Rationale: WIP-multi-file-buffer.md §9 (Q1).

### 9.9 Suggested first step

**Phase 0 design spike** — resolve Q1–Q4 (especially Q1 index format and Q4 size
detection) with estimates. No code until then.

**Status: plan revised per §11; awaiting approval of v2 + the Phase 0 decisions.**

------------------------------------------------------------------------

## 10. External reference: the Nouspikel "TI-99/4A Tech Pages"

The user pointed at `unige.ch/medecine/nouspikel/ti99/titechpages.htm` as a
TI-99/4A architecture reference "including SAMS."

**Access:** the live site sits behind an F5 "TSPD" JavaScript anti-bot challenge
curl cannot pass (403), and no headless browser is available here. The **Wayback
Machine** has the site archived and individual pages fetch fine
(`web.archive.org/web/<ts>/https://www.unige.ch/...`).

**What's there:** "The TI-99/4A Tech Pages" — a broad technical reference
(TMS9900, TMS9901, CRU, VDP, GROM, keyboard, disk controller, and many memory
expansion cards). **There is no dedicated SAMS page.** The only page with
substantive SAMS content is the **Hyper-AMS card** (`hams.htm`) — a DIY memory
expansion.

**Hyper-AMS findings (the only concrete >1 MB mapper reference on the site):**
- A DIY card built around a **74LS612** mapper + layered SRAM/EEPROM (up to
  4 layers; the board is documented for up to 16 MB).
- **SAMS-compatible mode** (CRU bit 3 = 1): ignores the most significant page
  digit, restricts to layer 1 (SRAM) and the lower 64K of each chip → **1 MB**,
  matching a standard SAMS. Mapper registers are reachable at `>4000-401F`
  (CRU bit 4) for SAMS-program compatibility; otherwise they live at
  `>5FE0-5FFF`.
- **Native (HAMS) mode:** wider page numbers — documented up to **pages >000
  through >7FF (≈8 MB)** — with layer selection (MO2/MO3); with 3 layers fitted,
  pages >800->BFF map nowhere.
- **Key constraint:** the most significant page bits are **write-only — they
  cannot be read back.** Software must keep a **RAM copy of the mapper's 16
  registers.** This pattern may apply to other >1 MB cards as well.
- CRU bit 1 = mapping/transparent mode (as on SAMS); bit 0 = DSR-area access.

**Resolution (user decision): target the js99er model.** The Phase 2 design and
all testing target what js99er emulates — the **word-masked page register**
(§8): `page = word & (pages-1)`, with the size-dependent read-back (byte-
replicated ≤1 MB, full word >1 MB). Hyper-AMS and other real-card quirks
(write-only upper bits, layer selection, >5FE0 registers) are **out of scope**
for now — the js99er model is the contract. The Hyper-AMS findings above stay as
informative reference only. Real 4/8 MB hardware verification (D2) comes later,
against this same word-masked protocol.

------------------------------------------------------------------------

## 11. CRITICAL REVIEW (self-review before implementation)

Per the user's request, the plan (§9) was challenged against the actual code
before any implementation. Findings are grounded in the files cited. Verdict:
**the plan's direction is sound, but three load-bearing assumptions are wrong or
underspecified, and the sequencing creates avoidable rework.**

### 11.1 CRITICAL — the index slot cannot address pages > 255

**Plan assumes** (§9.0 D4): "16-bit page numbers from day one so Phase 2 needs
no rework" — implying >1 MB line storage falls out of the allocator.

**Code shows** (`idx.pointer.asm`): each index slot is **one word =
[MSB: 8-bit SAMS page | LSB: 8-bit offset ×16]**. The page field is 8 bits —
`idx.pointer.get` does `srl tmp2,8` for the page and `andi tmp1,>00ff; sla
tmp1,4` for the offset. **The index physically cannot store a page number > 255.**

**Implication:** the allocator using 16-bit pages does **not** by itself deliver
the headline "larger files via 4/8 MB" goal. A page > 255 handed out by the
allocator is **unaddressable by the index**. An **index format change** is a
prerequisite, and the plan never specifies it. Options (each has a cost):
- (a) widen the slot to 2 words → doubles index RAM (fewer lines per page);
- (b) shrink the offset (32-byte line alignment → 7-bit offset, 9-bit page =
  2 MB cap; 64-byte → 10-bit page = 4 MB) → coarser line placement;
- (c) page-table indirection → an extra memory hop per line access.

**This must be designed, not assumed.** It also decides whether C1 (chunked
index) or a dedicated step carries the format change.

### 11.2 CRITICAL — `sams.size` is not safe to call casually

**Plan assumes** (§9.1 A1): enabling `sams.size` + runtime `maxpage` is
"independent, low-risk."

**Code shows** (`cpu_sams_size.asm`):
- It **writes a check value `>994a` into the page currently mapped at `>e000`**
  (corrupting it), then restores the *contents* — but after it has remapped
  `>e000`, so the restore lands on the **wrong page**.
- It **assumes `>e000` is mapped to the default page `>0e`** and at the end
  **remaps `>e000` to `>0e`** unconditionally.
- Stevie's boot layout (`data.sams.layout.asm`) maps **`>e000` → page `>06`**,
  not `>0e`. **Calling `sams.size` under Stevie's layout corrupts pages.**
- `runlib.asm` only `copy`s the module (`.ifndef skip_sams_size`); **it never
  calls `sams.size`.** Stevie must add the call itself.

**Implication:** A1 is not a one-liner. It must call `sams.size` at a safe
point (early boot, `>e000`→`>0e`, before Stevie's layout is applied) and then
re-apply the layout — or Stevie should implement its own side-effect-free size
detection. Either way A1 carries real risk and needs its own test.

### 11.3 HIGH — the layout hardcodes the 1 MB range; A2's surface is larger

**Code shows** (`data.sams.layout.asm`): the boot table hardcodes pages
`>00,>01,>04,>20,>40,>05,>06,>07`; index grows `>20->3f`, editor `>40->ff` —
**all ≤ 255**. `edb.hipage.alloc.asm` confirms the editor "allocator" is a
**bump pointer** (`inc @edb.sams.hipage`), no free/reuse.

**Implication:** making `maxpage` runtime (A1) changes nothing here. A2 must
rewrite the layout **and** every site that assumes these fixed ranges
(`edb.hipage.alloc`, `edb.clear.sams`, `mapwindow`, `_idx.sams.mapcolumn`).
A2 = allocator + layout rewire + (per §9.1) the multi-pass reorg — **three
substantial pieces bundled**. It should be split and staged, not done as one
step.

### 11.4 HIGH — the ~10201-line cap is a 5-window hardware fact

**Code shows** (`idx.insert.asm`): `_idx.entry.insert.reorg` asserts
`ci tmp2,2048*5` (10240 slots). 2048 slots/page × **5 pages** = the cap. The 5
is the contiguous reorg window `>b000->f000` (5 of the 8 SAMS windows; the rest
are locked). Folding the multi-pass reorg into A2 (§9.1) is therefore a
**window-management** problem, somewhat orthogonal to the page allocator — the
plan bundles index logic into the allocator step, which may be a category error.

### 11.5 MEDIUM — the run-list may be over-engineered

The contiguous-run justification (reorg window = 5, TI-Basic dumps = 3–4, index
= one run) **depends on features later phases change**: if C1 (chunked index)
lands, "index = one run" evaporates, and the reorg window may change too. A
**free-page list** (simpler on the 9900) might suffice until C1's design is
stable. Recommend: build the allocator core with the simplest structure that
meets *today's* needs; add run-coalescing only when a concrete consumer demands
contiguity.

### 11.6 MEDIUM — the undo design has a gap

**Plan assumes** (§9.2 B2): a pointer log of COW edits gives undo.

**Reality:** COW only orphans the old version when a line **grows**. An in-place
edit that **shrinks** or keeps the same size overwrites the line — there is no
orphaned old version for a pointer log to restore. **Undo of shrink/same-size
edits is impossible with a pointer log alone.** Either every edit must be forced
to COW, or a byte log is needed for in-place edits. Underspecified.

### 11.7 MEDIUM — C1's core mechanism is unspecified

"Stable line IDs" (§9.3 C1) is the crux of the chunked index but is hand-waved.
Positional IDs break on a top insert; persistent unique IDs need storage +
allocation. Until this is designed, C1's cost (and whether it really removes the
O(n) shift) is unknown — yet B1/B2 are sequenced **before** it and will be built
on the old shifting index, risking rework when C1 lands.

### 11.8 MEDIUM — bank headroom is a recurring hidden constraint

Banks 0 (2 B free), 1 (10 B), 4 (28 B) are nearly full. A1 (size call + maxpage
variable), A2 (allocator), and the index-format change all add code. The plan
has **no rebalancing step**, but will likely need one repeatedly. (Lesson from
the preview feature: a bank move caused 69 regressions.)

### 11.9 LOW — js99er may not match the user's real cards

Accepted (user: "focus on what js99er models"), but flagged: if the real 4/8 MB
cards use a different protocol (e.g. Hyper-AMS write-only upper bits, §10), the
js99er-targeted D1 needs rework at D2. The js99er model is the contract **for
now**, not a guarantee for hardware.

### 11.10 LOW — E1 (promote allocator to spectra2) is underspecified

Cross-repo, generic API design, spectra2's own release cycle. Treat as
optional/deferred, not a committed phase.

### 11.11 Testing gaps

- The 137 existing tests run on **SAMS1M**; every step risks regressing them.
  Re-run the full suite (all four VDP modes) after **every** step.
- **No SAMS4M/16M test cases exist** — D1 needs new ones.
- D1's size-dependent read-back (byte-replicated ≤1 MB vs word >1 MB) means the
  same `sams.page.get` code paths differ per card; fixing >1 MB must not break
  1 MB. Test both.

### 11.12 What holds up

- The audit findings (§1) are grounded in real code (re-verified above).
- "Index copy loops are at the 9900 floor" correctly redirects effort to C1.
- js99er-as-target makes the work testable now.
- The phased structure with acceptance criteria is sound.
- Run-list-vs-bitmap is a reasonable instinct for the 9900 (weak bit ops) —
  though see 11.5 on whether runs are needed yet.

### 11.13 Recommended plan changes

1. **Design the index-format change first (11.1).** It is the true prerequisite
   for "larger sizes," and it decides C1's shape. Pick an option (a/b/c above)
   and cost it before committing to D1/D4.
2. **Re-sequence to avoid rework.** Consider pulling the index-format change +
   C1 earlier (they are foundational for size, speed, *and* cheap undo), or at
   least design C1's line-ID mechanism before B1/B2 so they aren't rebuilt.
3. **Split A2** into: (i) allocator core (standalone, tested), (ii) layout
   rewire, (iii) reorg generalization. Don't bundle.
4. **Re-scope A1** (11.2): either call `sams.size` at a safe early-boot point +
   re-apply layout, or write Stevie's own detection. Add a dedicated test.
5. **Simplify the allocator initially** (11.5): free-page list first; add
   run-coalescing only when a consumer demands contiguity.
6. **Close the undo gap** (11.6): decide forced-COW-everywhere vs byte-log.
7. **Add bank rebalancing** as an explicit consideration in each code-adding step.
8. **De-scope E1** (11.10) to optional.

**Bottom line:** do not start with A1/A2 as written. Resolve 11.1 (index format)
and 11.2 (sams.size safety) first; they change the shape of everything after
them.

------------------------------------------------------------------------

## 12. Phase 0 design spike — Q1–Q4 analysis

Per §9.1, the four gating questions resolved with options, costs, and a
recommended choice. **Analysis only — no code.** Grounded in the §11 code
findings; assumptions to verify during implementation are flagged.

### 12.0 Recommendations at a glance

| Q | Question | Recommendation | Main cost |
|---|----------|----------------|-----------|
| Q1 | Index slot format (>256 pages) | **(a) 2-word slot** | index RAM ×2 (4 B/line) |
| Q2 | Chunking + line IDs | **Chunked-array index, ~128–256 lines/chunk, top-level line→chunk map; defer "stable IDs"** | the most complex piece; needs deep design |
| Q3 | Undo mechanism | **(a) force COW on every edit** + pointer log + GC | wasteful for same-size edits |
| Q4 | Size detection | **Stevie's own register-probe detection** (non-destructive) | new code to write + test |

### 12.1 Q1 — index slot format for pages > 255

**Constraint (verified, §11.1):** the slot is 1 word = [8-bit page | 8-bit
offset×16]. A 4 KB page with 16-byte alignment needs 8 offset bits; 8 MB needs
11 page bits → **19 bits, which do not fit in 16.** A 1-word slot cannot cleanly
address an 8 MB card.

**Options:**
- **(a) 2-word slot** — e.g. [16-bit page | 16-bit offset] (19 of 32 bits used).
  Clean, any card size, no alignment constraint. *Cost:* index RAM doubles
  (2→4 B/line; ~200 KB for a 50k-line file) and slots/page halve (2048→1024), so
  the index spans more pages — **absorbed by I1's chunking** (chunks need not be
  contiguous).
- **(b) shrink the offset (keep 1 word)** — 32-byte alignment → 9-bit page =
  **2 MB cap**; 64-byte → 10-bit = **4 MB cap** with ~56% alignment waste;
  128-byte → 11-bit = 8 MB but ~50–70% waste (a 40-char line burns 128 B).
  **Below the 8 MB goal or impractically wasteful — effectively out.**
- **(c) page-table indirection** — keep the 1-word slot, map logical→physical
  via a table. *Cost:* an extra memory hop per line access (the editor is
  access-heavy) + page-table management; and an 8-bit logical-page field still
  caps at 256 without virtual-memory-style swapping. Complex and slower.

**Recommendation: (a).** It is the only option that cleanly reaches 8 MB without
per-access indirection. The RAM cost is acceptable on 4/8 MB SAMS, and the
halved slots/page is exactly what I1's chunking neutralises. *Verify during
implementation:* index-page count vs the reorg window after I1.

### 12.2 Q2 — chunked index + "stable line IDs"

**Goal:** insert/delete O(chunk) instead of O(N); keep line-number access fast.

**Sketch:** split the index into **chunks of ~128–256 lines**, each a contiguous
array of slots. A **top-level map** (line-number → chunk) gives access in
O(log chunks) (binary search) or O(1) (direct map, more RAM). Insert/delete
shifts only within its chunk; an overflowing/underflowing chunk **splits/merges**
(amortised O(1), B-tree/skiplist-style).

**On "stable line IDs" (§11.7):** this may be **unnecessary**. The editor
addresses lines by *number* (cursor, search), which the top-level map resolves
fresh after each operation. Persistent per-line IDs would only be needed if the
editor held **persistent line references** that must survive inserts/deletes.
*Verify during implementation:* that no code holds a line pointer/reference
across an edit; if it does, revisit.

**Recommendation:** chunked-array index + top-level map; **defer stable-ID
complexity** unless the reference check fails. *This is the most complex piece of
the whole plan — budget deep design + careful testing here (I1).*

### 12.3 Q3 — undo mechanism

**Gap (verified, §11.6):** a pointer log restores only *growth*-COW edits; an
in-place shrink/same-size edit overwrites the line with no orphan to restore.

**Options:**
- **(a) force COW on every edit** — even same-size/shrink appends a new line
  version; the pointer log records (line, old pointer); undo = restore the
  pointer; the GC (B3) reclaims orphans. Uniform + simple. *Cost:* same-size
  edits allocate (more GC pressure) — acceptable on SAMS with headroom.
- **(b) byte-log for in-place edits** — log the old bytes before overwriting.
  *Cost:* variable log size + a second mechanism; more complex.

**Recommendation: (a)** — uniform undo via the pointer log, with B3's GC
absorbing the extra allocation. *Trade-off to confirm:* allocation pressure
during heavy same-size editing (e.g. a macro replacing characters).

### 12.4 Q4 — card-size detection

**Constraint (verified, §11.2):** spectra2's `sams.size` writes `>994a` into the
page mapped at `>e000`, assumes `>e000`→`>0e`, and remaps `>e000`→`>0e` — it
corrupts Stevie's layout (`>e000`→`>06`) and depends on boot-order state.

**Options:**
- **(a) reuse `sams.size` in a safe window** — call it early (before Stevie's
  layout) when `>e000` happens to be `>0e`, then apply the layout. *Cost:*
  fragile (depends on the mapping state at call time); reuses proven code.
- **(b) Stevie's own register-probe detection** — a self-contained routine:
  enable register access, **save the 16 mapping registers**, probe the page width
  (write a high page, read it back — js99er masks writes to `pages-1` and reads
  back byte-replicated ≤1 MB / full word >1 MB, §8.2), **restore the registers**,
  return the page count. Non-destructive to memory; no boot-order assumptions.

**Recommendation: (b)** — self-contained and side-effect-free, avoiding
`sams.size`'s corruption + fragility. It exploits js99er's documented
write-mask/read-format behaviour. *Verify during implementation:* the probe
against js99er `SAMS1M`/`SAMS4M`/`SAMS16M`; note real hardware may differ (D2).

### 12.5 What this means for the build order

With Order X (§9.8) and these recommendations:

**Phase 0 (this) → A1 (Q4-b detection) → A2a/b/c (free-page-list allocator) →
I1 (Q2 chunked index + Q1 2-word slot) → B1 / B2 (Q3 forced-COW undo) / B3 →
D1 (Q1 format live on >1 MB cards) → D2.**

Q1 and Q4 are settled enough to start A1 and A2a; **Q2 (I1) still needs deep
design** before implementation — it is the riskiest piece.

**Status: Phase 0 analysis complete; awaiting the user's Q1–Q4 decisions +
approval to implement.**

------------------------------------------------------------------------

## 13. Implementation investigation — memory model, hard constraints, revised allocator design

Findings from reading the actual code before writing the allocator. These
**materially refine the plan** — most importantly, the RAM budget rules out the
spike's "free-page list" idea (Q/D1 revision). No production code changed yet;
the tree is green (137/137, 3080).

### 13.1 The reverse-engineered memory model

**Index slot** (`idx.asm`, `idx.pointer.asm`): one word =
`[MSB: 8-bit SAMS page >40->ff | LSB: 8-bit offset, x16]`. Line pointer =
`edb.top + (LSB*16)`; lines must start on 16-byte boundaries.

**Index structure:** starts at SAMS page `>20`, can grow to `>3f` = **32 pages =
65536 lines**. So the *structure* already supports 65536 lines — the ~10201 cap
is purely the **reorg routine's 5-window limit** (`mapcolumn.on` maps 5 contiguous
pages `>b000->f000`; the reorg asserts `<= 2048*5` slots).

**Editor buffer:** SAMS pages `>40->ff` = **192 pages**, mapped through the
`>c000` window. Lines append via `edb.next_free.ptr`; `edb.hipage.alloc` bumps
`edb.sams.hipage` at each 4K boundary. **The cap is a crash, not graceful:**
past page `>ff`, `xsams.page.set` hits its `<=255` assert and crashes.

**Contiguity assumptions (critical):** `edb.clear.sams` iterates
`lopage..hipage` as a *contiguous* range; `_idx.sams.mapcolumn.on` maps 5
*contiguous* pages. **A non-contiguous allocator would break both.**

**Window budget:** all 8 SAMS windows are committed (>2000,>3000 locked; >a000
locked; >b000 index; >c000 editor; >d000,>e000,>f000 locked+). **There is no
spare scratch window** — relevant to any SAMS-resident free list.

**File load** (`fh.file.read.edb`): records read into `edb.next_free.ptr`; the
index is built with `idx.entry.insert` per line.

### 13.2 Hard constraints that change the plan

1. **RAM budget rules out a per-page free list.** Free RAM is ~92 B
   (`>ada0-adff`) plus possibly the unused tail of `idx.struct` (`>a606->a6ff`,
   ~250 B — *placement must be verified*). A per-page free table needs 192 B
   (8-bit pages, editor only) to 448 B (16-bit, editor+index) — **it does not
   fit comfortably, and 16-bit contradicts D4.** → **Revert to the run list
   (original D1): RAM-cheap (a few words per run; 1–2 runs initially), supports
   16-bit pages, and handles contiguity natively.** The spike's "free-page list
   first" was wrong on RAM.
2. **No scratch window for a SAMS-resident list.** A zero-RAM linked list in the
   free pages themselves would need to map each free page to read/write its link
   word — but every window is committed. Stealing a window (as `mapcolumn.on`
   does) is disruptive. → prefer the **RAM run list**.
3. **`sams.page.set/get` byte-order is subtle.** The current write is
   `swpb r0` + `movb` (byte), and js99er byte-swaps memory-mapped words and uses
   a **size-dependent read format**. Word addressing (D1) is therefore *not* a
   simple `movb`->`mov` change — it needs careful byte-order work + js99er
   testing on `SAMS1M`/`SAMS4M`/`SAMS16M`.
4. **The editor cap is a crash.** Lifting it needs word addressing + the wider
   index slot (Q1) + the allocator together — not the allocator alone.

### 13.3 Revised allocator design (RAM-feasible)

- **Data structure: run list** (reverts D1 to the original decision). Free runs
  as (base page, length); RAM-cheap; initially one run per pool.
- **Per-range pools** mirroring the existing layout: an **editor pool**
  (`>40->ff`) and an **index pool** (`>20->3f`), so they never steal each other's
  pages; locked pages (`>00,>01,>04->07`) excluded.
- **Sequential (contiguous) behaviour first:** the allocator hands out pages in
  order, so `edb.clear.sams` / `mapcolumn` contiguity assumptions hold. Free +
  coalescing are **deferred to B3 (GC)** — nothing frees pages today.
- **16-bit page numbers** internally (D4), though currently `<=255`.
- This is **behaviour-preserving** (the suite must stay green), RAM-feasible, and
  sets up free/compaction/>256-pages later.

### 13.4 Resumption plan (concrete next steps)

1. **Verify RAM placement** for the run-list metadata (idx tail `>a606` or
   `>ada0`); confirm the byte budget.
2. **Write the run-list core** (`sams.pool.asm`, bank 6 — 4422 B free):
   `pool.init(range)`, `pool.alloc()`, `pool.free(run)`, `pool.freecnt`.
3. **Register** it (vector-registry slot + bank 6 + stub); build; confirm the
   suite stays green.
4. **Wire the editor allocation** (`edb.hipage.alloc`) to the editor pool
   (sequential behaviour); suite green.
5. **Wire the index allocation** (`_idx.samspage.get`) to the index pool; suite
   green.
6. Then continue Order X: **A2c** (reorg generalisation) -> **I1** (chunked
   index + Q1 slot) -> **B1/B2/B3** -> **D1** (word addressing, where A1/Q4
   detection lands) -> **D2**.

### 13.5 Status

Investigation complete; allocator design revised for RAM feasibility; tree green;
**no production code changed yet.** Implementation resumes at §13.4 step 1.

> **Update (multi-file-buffer branch — M0 landed):** the allocator core is
> implemented and green (145 cases × 4 modes): `sams.pool.asm` (bank 6,
> slots 26-28) with resync-based consistency, the editor range `>41->ff` as
> the first pool instance, the file loader allocating through it and
> `edb.clear.sams` freeing through it. The resident bump path is untouched
> (bank 1 has no room for a stub) and absorbed by the resync. The index
> range stays statically reserved in M0; per-file index/text runs on a
> shared `>20->ff` pool are M1. Full record: WIP-multi-file-buffer.md §11.

------------------------------------------------------------------------

## 14. First implementation increment — large-card boot tests

### 14.1 What was added

`tests/cases/sams.test.cjs`: boots Stevie on js99er `SAMS4M` and `SAMS16M` and
verifies the editor comes up (screen UI + one-line buffer). **Passes in all four
VDP modes; full suite 139/139.**

### 14.2 Key finding: Stevie already runs on >1 MB cards

Stevie boots and runs unchanged on js99er's 4 MB and 16 MB SAMS. Implications:

- The >1 MB **environment works today** — Stevie uses pages 0-255, which exist
  on the larger cards.
- The size-dependent register read-back format (§8.2) does **not** break boot:
  Stevie programs the mapping registers at boot (writes); it does not depend on
  reading them back in a way the >1 MB word format would break.
- **The user's real 4/8 MB cards are already basic-level compatible.** The
  remaining SAMS work (allocator A2, index format Q1, word addressing D1) is
  about *using* >1 MB for larger files — not about making Stevie boot.

### 14.3 Why it matters

- De-risks D1: the >1 MB target environment is proven working.
- Establishes the SAMS4M/16M test pattern the word-addressing work will extend.
- Gives concrete reassurance for the user's actual hardware.

### 14.4 Status

139/139 green (all four modes). Test + this doc committed; generated build
artifacts reverted. **No production code changed.** Implementation of the
allocator resumes at §13.4.

------------------------------------------------------------------------

## 15. Phase 1 implemented — multi-pass reorg (the 10240 cap is gone)

Branch `sams-index-scaling`, on top of `64b640c8`. The editor buffer no
longer dies at ~10201 lines: the index may span its full 32-page SAMS
range (65534 lines is the new load cap), and mid-buffer inserts/deletes
past the old cap shift the tail correctly.

The standing dev docs now carry the current state: [sams.md](sams.md)
*Index reorganisation* (chunking, window anchoring, clear split),
[function-bank-overview.md](function-bank-overview.md) (bank 6 bullet,
farjump contract consequence 4), [function-table.md](function-table.md)
(the `sams.idx.*` rows), [memory-map.md](memory-map.md) (idx.struct
fields, index window) and [code-map.md](code-map.md) (module prefix).
This section remains the implementation record: design rationale, the
bugs found on the way, and what is deliberately not done.

### 15.1 What was built

**`src/modules/sams.idx.reorg.asm` (new, bank 6)** — the multi-pass
driver pair plus the index clear:

- `sams.idx.shift.up` (insert) / `sams.idx.shift.down` (delete): shift
  the slot tail in chunks of at most 8192 slots. Each chunk maps its own
  five-page SAMS window (`_sams.idx.mapwindow.on/off`, a generalisation
  of the old `_idx.sams.mapcolumn.on/off` to an arbitrary window offset
  `Wp`, restoring pages from the `tv.sams` shadow table), copies inside
  the window, and unmaps. Insert copies top-down (descending, `dst =
  src+1`); delete copies bottom-up (ascending). Chunk fit: with
  `lo = max(parm1, cur_hi-8191)` and `base = lo & >F800`,
  `cur_hi - base <= 10238`, so `[lo..cur_hi+1]` always lies inside the
  window anchored at `base` — the same five-page hardware fact the old
  single-pass reorg relied on, now applied per chunk.
- `sams.idx.clear` (slot 25): index page clearing. Full 32-page clear
  once after power-on (magic `@idx.booted = >1234`); afterwards a lazy
  clear of `lopage..hipage+2` clamped to `idx.pages`. `@idx.sams.hipage`
  tracks every page `_idx.samspage.get` ever activated; the `+2` margin
  covers the reorg drivers, which can touch the next page without going
  through `samspage.get`.

**Bank 0 could not host the driver** — the resident `idx.*` code is
RAM-relocated from the bank 0 image and that region was nearly full at
branch point (the `.ifge $, >4000` guard left only a few hundred bytes
once the resident data tables are counted). The dead
`_idx.sams.mapcolumn.on/off` blocks were removed from `idx.asm` (they
only ever served the single-pass reorg) and the slimmer `idx.init`
freed 78 bytes there (code-end spare to the >4000 guard: 690 → 768),
but the ~0.6 KB driver still needed its own home: **bank 6** (~2.85 KB
free at branch point), behind far jumps. Resident code stayed
size-neutral or smaller; per-bank deltas: bank 2 −22 B, bank 4 −8 B,
bank 5 −28 B (caller-side `@parm3` setup and the load capacity check).

**Vector slots** (`build/vector-registry.txt`, regenerated
`rom.vectors.bank6.asm`): slot 23 = `sams.idx.shift.up`, slot 24 =
`sams.idx.shift.down`, slot 25 = `sams.idx.clear`.

**Caller-bank return protocol.** `idx.entry.insert/delete` are resident
(RAM, bank 0 image) but their callers live in banks 2/4/5, and resident
far jumps return to bank 1. The callers now pass their bank write address
in `@parm3`; the complex path far jumps with `tmp2 = @parm3` so
`rom.farjump` returns into the caller's bank. `@parm3` is set **per loop
iteration** at the `edb.block.copy.asm` call sites (`edb.line.copy`
clobbers it). Call sites updated: `edb.block.copy.asm`,
`fb.insert.line.asm`, `edb.line.del.asm`, `edb.block.del.asm`,
`fh.file.read.edb.asm`. `idx.init` far jumps to bank 7 (`tv.reset`, its
only caller, is bank 7).

**`fh.file.read.edb.asm`** — load cap raised `10200 → >fffe`, with a
graceful capacity check (`fh.sams.hipage >= >ff` → the "Index full."
path) instead of the old `xsams` crash.

**`equ.asm`** — `idx.pages equ 32`, `idx.booted` at `idx.struct+6`,
`idx.free` moved to `+8`.

### 15.2 Bugs found on the way (recorded so they are not rediscovered)

- **The window-base bug (the big one).** The up driver originally
  computed the chunk's window base from `cur_hi & >F800` instead of
  `lo & >F800`. For a 12000-line buffer's first chunk that is base 10240
  instead of 2048, so `src` landed at >BD40 and the *descending* copy
  walked downwards through the whole RAM working set — shifting the edb
  and idx structs word-by-word (>a500→a610) before running off into
  >7d00. Symptom: `edb.lines` reads >B000 one frame after F8. The fix is
  two lines (derive `tmp2 = lo & >F800` before `tmp1` is reused for
  `cur_hi`). The down driver was always correct — it anchors on `cur_lo`,
  which *is* its window base.
- **Reversed subtraction** in the down driver's count (`s A,B` is
  `B -= A`): `s tmp1,tmp0` gave a negative count → ~53k-iteration
  runaway loop. Fixed to `s tmp3,tmp0`.
- **`idx.init` must restore >c000 from the `tv.sams` shadow table** — a
  dialog (e.g. the history picker) maps SAMS pages >02/>03 into
  >b000/>c000 while it is up, and the old `mapcolumn.off` did that as a
  side effect. Clearing all 32 pages inside `idx.init` (which `tv.reset`
  runs on *every* file load) also regressed load time (~64 frames/load)
  and broke `history.test.cjs`; hence the boot-full/lazy-clear split.
- **`xas99` gotchas:** no `jge` (invert to `jlt`); bare `b label` must be
  `b @label`; `c tmp0,>1234` immediate rejected → `li` then `c`.
- **`gen_vectors.py` parses `vec.N` inside comments** — module comments
  were reworded to "slot 23/24" or the explicit far-jump triple form.

### 15.3 Tests

`tests/cases/bigidx.test.cjs` (new): a 12000-line file (short records fit
a 180 KB disk image; load needs a raised IO timeout, `BIG_IO_TIMEOUT =
30000` frames). Case 1: the file loads past the old cap. Case 2: insert
at the top, verify chunk-boundary lines (3810 = second chunk, 2049 =
index-page boundary, tail), then delete and full save round-trip.

Full suite: **141/141 pass** (mode 3080), up from the 139 baseline.
Bank spares after the change (build warns under 128 B): bank 1 = 4 B
(pre-existing LOW, untouched by this work), bank 2 = 220 B, bank 4 =
18 B (LOW, was 26 B), bank 5 = 414 B, bank 6 = 2232 B, bank 7 = 138 B.
Banks 1 and 4 are the next things to watch.

### 15.4 What is deliberately NOT done

- **Phase 2 (4 MB / 8 MB cards):** 2-word slots and the >1 MB register
  limit are untouched — §1.3's coupling still applies; the multi-pass
  reorg is the prerequisite that Phase 2 now has.
- **Phase 3 (chunked index, the real speed fix):** inserts/deletes are
  still O(n) shifts, just correct and chunked past the cap.
- The allocator / undo / multi-file work of §6.

