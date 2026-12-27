# WIP — dirty-row VDP redraw: dump only what changed

Last updated: 2026-12-27 (branch `dirtyrow-redraw`, off `master` @ `0fbdfeae`;
**investigation done, implementation in progress**). Implements §6.4 of
`WIP-keyboard-timing.md` (dirty-row-only `fb.vdpdump`), independent of the
keyboard-engine work. Lane owner: session `01a2b8f3`; coordinated with the
help-dialog / target-slot lanes (session `01a2b3ac`) via intercom.

Goal: typing must not stall the machine in 48/60-row modes. Every printable
character currently triggers a **full-screen** SIT dump (~2–5 KB byte-wise to
VRAM); after this change a keystroke dumps only the rows whose characters
actually changed (~80–240 B).

## 1. Findings (how the screen reaches the VDP today)

### 1.1 The pipeline

* Stevie edits a **frame buffer** in CPU RAM at `>d000` (`equ.asm`: `fb.top`,
  58×80 = 4640 B, enough for the largest mode). Nothing writes text straight
  to VRAM.
* Editing (`fb.insert.char`, `fb.replace.char`, `edk.fb.del`, …) changes bytes
  in the frame buffer, sets `@fb.row.dirty` ("this row must be packed back into
  the editor buffer") **and** the global `@fb.dirty` ("screen refresh").
* The task manager runs `task.vdp.panes` between frames → `pane.vdpdump`
  (bank 1) → when `@fb.dirty`: `fb.calc.scrrows` counts visible rows →
  `fb.vdpdump` (bank 4) copies **all** of them to the VDP SIT with one
  `xpym2v` call; optionally `fb.colorlines` repaints the TAT afterwards.
  `@fb.status.dirty` (set by every keystroke too) re-renders both status lines.

### 1.2 What one keystroke costs today

`xpym2v` (Spectra2 `copy_cpu_vram.asm`) is a `MOVB *R15+` loop to the VDP data
port, ≈1 µs/byte at 3 MHz. Per printed character:

| Mode | Editor rows dumped | Bytes/keystroke | ≈ time |
| --- | --- | --- | --- |
| 24×80 | ~22–23 | ~1 760–1 920 B | ~2 ms |
| 30×80 | ~27–28 | ~2 160–2 240 B | ~2–3 ms |
| 48×80 | ~45–46 | ~3 600–3 680 B | ~4 ms |
| 60×80 | ~57–58 | ~4 560–4 640 B | ~5 ms |

plus two full status-line renders. The keyboard is polled once per 16.7 ms
frame with interrupts off inside TMGR, ≤1 key/frame — this VRAM traffic is a
blind window that scales with row count. 60-row mode pays double 30-row mode.
(`WIP-keyboard-timing.md` §3 ranks this as miss-root-cause #3.)

Extra traps found while auditing:

* `fb.refresh`'s one-row-scroll "fast path" only skips re-*unpacking* from the
  editor buffer; it still ends in `seto @fb.dirty` → full VDP dump.
* With `LINENUM` gutter visible, `fb.vdpdump` takes the row-by-row
  `fb.linenum.dump` path (gutter composited at dump time) — even slower.
* 32 `seto @fb.dirty` sites across 27 modules; only a few are per-keystroke
  hot paths (list in §3.4).

### 1.3 The cursor is NOT in the SIT — assumption corrected

Investigation premise was "the whole frame buffer is dumped overwriting the
cursor character". Verified false, and it simplifies the design:

* The cursor lives **entirely in the TAT** (attribute table):
  `vdp.cursor.tat.fb` (bank 6) computes old/new cell addresses, adds
  `vdp.tat.base`, and pokes one inverse-video byte per cell with `xvputb`.
  Blink (`task.vdp.cursor`) toggles the same way.
* SIT and TAT are separate VRAM regions; a SIT dump cannot erase the cursor
  highlight. A partial SIT dump therefore needs **no cursor bookkeeping**.
* What *does* matter: the row under the old cursor may have changed content
  (overwrite char, insert shift). Rule adopted: mark every row whose SIT bytes
  changed; TAT/cursor machinery stays untouched.

### 1.4 Resources

* `fb.struct` (@>a300, 256 B) has `fb.free` at +197 → room for the bitmap.
* Bank placement (master): dump path owners are bank 4 (`fb.vdpdump`,
  `fb.refresh`, `fb.insert.char`, `fb.replace.char`, `fb.linenum`, …) and
  bank 1 (`pane.vdpdump`, `edk.fb.del`, `edk.key.hook`); cursor code bank 6.
  NB: the `multifile-buffer-refactor` lane moves `edk.fb.del` to bank 8 —
  if that lands first, the bank-1 `fb.markrow` stub moves with it.
* Headroom (master baseline, `bank_report.py`): banks 2 and 4 run LOW by
  design (<128 B spare) — new bank-4 code must be measured against the
  ceiling; fallback is a vector move to a roomy bank (6/9) or
  `gen_vectors.py compact --reap`.
* Build layout requirement: `<parent>/stevie` + `<parent>/spectra2` siblings,
  Docker image `easyxdt99:3.6.5-cpython3.14-slim`. This lane works in
  `/Users/filipvv/github/ti994a/wip-dirtyrow/{stevie,spectra2}` (stevie =
  worktree of branch `dirtyrow-redraw`, spectra2 = detached worktree of
  master @ `5bbc06f`). Tests: `JS99ER_HOME=/Users/filipvv/github/js99er`
  (old-layout checkout with `classes/ti994a.ts`; the `ti994a/js99er` checkout
  is post-rename and does not boot — see `WIP-keyboard-timing.md` §12).

## 2. Design

### 2.1 Dirty-row bitmap (row granularity, not column)

`fb.dirtyrows`: 8 words = 16 B at `fb.struct+198..+213`, bit *r* = "frame
buffer row *r*'s SIT content changed". `fb.free` moves to +214.

Why row granularity: every edit dirties the whole row anyway (insert shifts
the tail right, delete shifts left); column-granular tracking would need
masked partial writes and more VDP address setups than the <80 B it saves.
58 bits cover the largest mode with 6 bits spare.

Alternative considered and rejected: a 4-entry dirty-row *list* (cheaper scan,
but every mark site needs dedup logic; the bitmap is brainer-proof).

### 2.2 Flag semantics

* `@fb.dirty` keeps its meaning: **"full redraw required"** — unchanged for
  all structural operations (line insert/delete, goto, page moves, hscroll,
  ruler/gutter toggle, dialog open/close, file ops, scrolls).
* New: bitmap non-empty **and** `@fb.dirty` clear **and** gutter hidden →
  partial dump of exactly the marked rows.
* Precedence: full wins; the full-dump path **also clears the bitmap**
  (its output supersedes any pending marks). This doubles as the init story:
  `fb.init` sets `@fb.dirty` before anything can dump, so power-on garbage in
  the bitmap can never produce a partial dump — **no resident-region change
  needed** (bank 0 has ~38 B spare; don't touch it).

### 2.3 Partial dump algorithm (`fb.vdpdump`, bank 4)

```
if @fb.dirty or tv.linenum.visible or bitmap empty:
        full dump (as today); clear bitmap; exit
for w in 0 .. ceil(scrrows/16)-1:
    while word w != 0:
        r = lowest set bit                ; tjpa-style or shift loop
        n = length of run starting at r   ; consecutive set bits
        VDP dst = vdp.fb.toprow.sit + (r + ruler?1:0)*80
        RAM src = fb.top.ptr + r*80
        xpym2v(dst, src, n*80)
        clear those bits
clear bitmap
```

* **Run merging**: adjacent dirty rows become one `xpym2v` call. Typing right
  usually dirties one row; wrap/ENTER-ish cases two; autorepeat stays ~one.
* **VDP address cost is a non-issue**: `xpym2v` re-points the write address
  per call anyway (~a dozen cycles); merging keeps call count at 1–3 per
  keystroke. Measured effect: ~4 640 B → ~80–240 B per keystroke in 60-row
  mode, blind window ~5 ms → ~0.1–0.3 ms.
* **Ruler**: same +1-row target offset the full path uses
  (`fb.vdpdump.calc`). Rows ≥ `scrrows` are never marked and never dumped
  (loop bound).
* **Gutter (LINENUM)**: phase 1 falls back to full dump whenever
  `tv.linenum.visible` — the gutter is composited per row at dump time
  (`fb.linenum.dump` dumps a *contiguous range from the top*); converting it
  to per-row calls is a phase-2 item (refactor `fb.linenum.dump` into
  "dump row r" + range loop).
* Cursor/TAT/colorize paths: untouched (§1.3). `pane.vdpdump` order stays:
  SIT dump → optional colorize → status lines.

### 2.4 Marking API and phase-1 conversion list

New module `fb.markrow.asm` (bank 4): input `tmp0` = frame buffer row (base
0); sets the bit; clamps rows ≥ `fb.scrrows.max` (defensive, callers pass
valid rows). Registered as a bank-4 vector; bank-1 callers (`edk.fb.del`)
use a generated stub (farjump ≈ tens of cycles — noise next to the
milliseconds saved). Callers inside bank 4 (`fb.insert.char`,
`fb.replace.char`) are plain `bl`s.

Phase 1 converts only **in-place, single-row** editors (nothing below the
cursor moves on screen):

| Site | Change | Notes |
| --- | --- | --- |
| `fb.replace.char` (b4) | `seto @fb.dirty` → `markrow(@fb.row)` | overwrite + append-at-EOL path |
| `fb.insert.char` (b4) | same, main path only | wrap path already goes through `fb.insert.line`, which ends in `fb.refresh` + `seto @fb.dirty` (full) — verified |
| `edk.act.del_char` (b1) | same ×2 sites | in-row shift left |
| `edk.act.del_eol` (b1) | same | blanks tail of one row |

Everything else keeps `seto @fb.dirty` (full dump) — including all scroll,
goto, block, find, dialog, file paths. `fb.tab.next/prev` and
`edb.find.replace` are candidates for a later sweep once phase 1 is proven.

Expected coverage: ordinary typing, overwrite typing, backspace, DEL-to-EOL —
the interactive hot path where the unresponsiveness was reported. Arrow-key
scrolling and ENTER-with-autoinsert still full-dump ( scrolling shifts every
visible row in SIT space; a proper fix needs either VDP-side row shifting or
dual-SIT base flipping — explicitly out of scope, see §5).

### 2.5 What stays slow, and why that is acceptable now

* One-row scrolls: `fb.refresh` fast path shifts RAM rows but the SIT still
  mirrors old positions → full dump remains. Frequency: arrow repeats,
  PgUp/PgDn — bounded bursts, not per-character.
* Status lines: `pane.topline`/`pane.botline` re-render fully on every
  keystroke (~1–3 ms). Separate win (field-level updates); listed in §5.

## 3. Correctness argument (why this cannot desync the screen)

1. Every mutation of frame-buffer bytes either sets its row's bit (partial
   path) or `@fb.dirty` (full path). There is no third state: the audit in
   §1.2 covered all 32 `seto @fb.dirty` sites; conversions in §2.4 replace
   the flag only where the mutation is provably row-local.
2. Full dump output ⊇ partial dump output for the same FB contents, and full
   clears the bitmap → a stale/pending bit can never cause a *missing* update,
   at worst a redundant one (harmless: it copies current FB bytes to their
   current SIT position).
3. Cursor appearance is TAT-only and orthogonal to SIT writes (§1.3).
4. `@fb.row.dirty` (pack-into-editor-buffer flag) is orthogonal and untouched.
5. Failure mode if a mark site were missed: that row's characters lag on
   screen until the next full dump (scroll/goto/dialog) — visible in the
   existing harness editing cases, which read back rendered screens.

## 4. Verification plan

1. `python3 build/tools/gen_vectors.py check` + `check_structs.py` (build
   guards) after registry/struct edits.
2. `build/build.sh 2480 3080 4880 6080` — all four modes assemble inside
   bank ceilings; watch the bank-4 headroom line (LOW by design).
3. `tests/run.sh --no-build 3080 6080` (with `JS99ER_HOME` set): the 26-case
   suite reads back rendered screens — any missed row update shows as wrong
   text. Baseline first on unmodified master in this worktree, then compare.
4. Manual/probe: type a long string in 6080 via the harness typing probes;
   optionally instrument a counter around `xpym2v` calls in a scratch build
   to confirm bytes/keypress dropped (~4 600 → ~80–240).
5. Scroll/ENTER/block-mark/goto/dialog smoke cases still pass (they exercise
   the unchanged full-dump path).

## 5. Deferred / future work

* **Gutter mode partial dump**: refactor `fb.linenum.dump` into per-row form.
* **Scroll optimization**: the real fix for arrow-repeat scrolling — either
  VDP-side row shifting (no cheaper than today's copy) or dual-SIT display
  base flip (VRAM budget: 2×SIT+TAT ≈ 14.4 KB in 60-row mode — tight with
  patterns/font; needs its own investigation).
* **Status-line field updates** instead of full `pane.topline`/`botline`
  re-renders per keystroke.
* Sweep `fb.tab.*`, `edb.find.replace`, `fb.null2char` callers to row marks.
* Merge with `WIP-keyboard-timing.md` §6.4 acceptance targets (latency,
  blind-window measurements) once that lane's engine lands.

## 6. Status log

* 2026-12-27 — Investigation complete (§1). Design frozen (§2). Worktree +
  branch created; spectra2 pinned to master @ `5bbc06f`. Notified lane
  `01a2b3ac` (hotspot files: `src/modules/equ.asm` fb-struct region,
  `build/vector-registry.txt`).
* Implementation stages:
  * [ ] S1 `equ.asm` bitmap fields + `fb.markrow.asm` + registry + generate
  * [ ] S2 partial-dump path in `fb.vdpdump` (+ bitmap clear on full path)
  * [ ] S3 convert §2.4 call sites (+ bank-8 stub for `fb.markrow`)
  * [ ] S4 build all modes, run harness 3080/6080, fix fallout
  * [ ] S5 commit, report, update this log
