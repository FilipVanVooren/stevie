# WIP: SAMS scaling & editor buffer/index limits

Status: **planning only — nothing implemented.** Branch `sams-index-scaling`
(off `file-preview-catalog` @ `ac488518`). This file captures the audit
findings and the phased plan so the work can be resumed later.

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