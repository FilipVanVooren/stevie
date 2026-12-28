# WIP — dirty-row VDP redraw: dump only what changed

Last updated: 2026-12-27 (branch `dirtyrow-redraw`, rebased on `origin/dev`
@ `ecf94207`; **implemented, harness-green** — editing 8/8, linenum 11/11,
full suite 0 fail on 3080+6080). Implements §6.4 of
`WIP-keyboard-timing.md` (dirty-row-only `fb.vdpdump`), independent of the
keyboard-engine work. Lane owner: session `01a2b8f3`; coordinated with the
multifile lane (`01a2b3ac`) and coordinator (`01a2b940`) via intercom.

Goal: typing must not stall the machine in 48/60-row modes. Every printable
character used to trigger a **full-screen** SIT dump (~2–5 KB byte-wise to
VRAM); after this change a keystroke dumps only the rows whose characters
actually changed (~80 B per flagged row, typically one row).

## 1. Findings (how the screen reaches the VDP)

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

### 1.2 What one keystroke cost before this change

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
  hot paths (list in §2.4).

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

### 1.4 Resources (post-rebase facts)

* `fb.struct` (@>a300): the tail after `fb.cursor.state` (+196, a WORD spanning
  `>a3c4->a3c5`!) was free. The flag block starts at **+198 (`>a3c6`)** — never
  +197: a word store to `fb.cursor.state` at +197 would eat the first flag byte
  on every cursor move (measured; see §7 L2).
* Bank placement (dev @ ecf94207): `edk.fb.del` already lives in **bank 8**
  (the multifile refactor landed), `fb.insert.char`/`fb.replace.char`/
  `fb.vdpdump` in bank 4, `pane.vdpdump` in bank 1. Bank 4 spare is chronically
  ~10–50 B; bank 6 had ~900 B → **all new routines went to bank 6** behind a
  vector-extension island (`bankx.exttab` @ `>7f60`, slots 33/34; bank-6
  ceiling guard lowered `>7f88` → `>7f60` in `stevie_b6.asm`).
* Build layout requirement: `<parent>/stevie` + `<parent>/spectra2` siblings,
  Docker image `easyxdt99:3.6.5-cpython3.14-slim`. This lane works in
  `/Users/filipvv/github/ti994a/wip-dirtyrow/{stevie,spectra2}`. Tests:
  `JS99ER_HOME=/Users/filipvv/github/js99er` (the in-repo `ti994a/js99er`
  checkout is post-rename and does not boot).

## 2. Design as implemented

The plan below is what shipped; deviations from the original sketch are marked
**(rev)**. The original sketch lived in commits before the rebase and in §7's
story — the measurable platform constraints (§7) drove most revs.

### 2.1 Per-row flag block (byte granularity, word access)

`fb.rowdirty`: 58 bytes at `fb.struct+198..+255` = `>a3c6..>a3ff`, one byte per
frame-buffer row (29 words; the 60-row mode needs all 58). Bit-per-row packing
was rejected early: the house idiom has no register-register OR/AND, so masks
would need read-modify-write gymnastics at every mark site; whole-word RMW with
parity-selected halves is cheaper and matches the "word stores only" discipline
that fell out of §7. Row *r* sits at `fb.rowdirty+r`; the base is even, so
**even rows live in the HIGH half** of their word and **odd rows in the LOW
half** (big-endian memory).

`fb.free` moves to +256 ("none — the fb tail is fully used").

**(rev)** An O(1) "any flagged?" summary byte (the old `>adff` plan) was
designed, approved by the coordinator with conditions, then **dropped**: with
the final architecture nothing scans the block outside `fb.dumpdirty` itself,
so a summary would be a pure liability. **`>ada4..>adff` (edb.rpl.free) and
`>adff` specifically remain unclaimed by this lane.**

### 2.2 Flag semantics and the trigger

* `@fb.dirty` keeps its meaning "**a redraw is required**" for all structural
  operations (scroll, goto, block, find, dialog, file ops, …) — untouched.
* `fb.markrow` (the converted edit sites call it instead of nothing-at-all)
  **(rev)**: raises `@fb.dirty` *first* (before the parity branch — see §7 L2)
  and then sets the row's flag byte. The pane gate therefore stays **exactly
  HEAD behaviour** (fires on `@fb.dirty` only; `pane.vdpdump` is unmodified)
  and no second trigger channel is needed.
* `fb.dumpdirty` decision: **flags override `@fb.dirty`** — the flagged rows
  fully describe the pixel change, so a partial dump services *and consumes*
  the trigger (`clr @fb.dirty` on the partial path). Gutter visible → caller
  skips the partial attempt entirely (native check, §2.3). No flags → full
  dump as before (legacy callers of `fb.vdpdump` that only set `@fb.dirty`
  are unaffected: no flags → verdict 0 → their dump runs).
* Boot garbage: power-on RAM in the flag block would trigger phantom partials
  → **`tv.reset` clears all 29 words right after `bl @fb.init`** (single copy,
  bank 7, 138 B spare — roomiest sane host; `fb.init` itself is copied into
  several banks and bank 2 has 4 B spare, so the loop did not fit there).

### 2.3 Partial dump algorithm (`fb.dumpdirty`, bank 6)

```
fb.dumpdirty:                       ; called via bank-4 stub, vec slot 33
    if no flags at all:  clear block; verdict 0; return   (caller full-dumps)
    for r in 0 .. fb.scrrows-1:
        if row r flagged:
            clear row r's flag byte     ; PRE-CLEAR, see race note below
            xpym2v(vdp.fb.toprow.sit + r*80, fb.top.ptr + r*80, 80)
    clr @fb.dirty                    ; consume the trigger
    verdict >ffff; return            ; caller skips its full dump
```

* **Pre-clear race (rev)**: clearing the whole block *after* the copy loses
  updates — a keystroke landing mid-copy re-marks its row and the trailing
  clear swallows the mark, freezing that row's pixels until the next edit.
  Clearing each row's flag *before* copying it makes a mid-copy mark survive
  into the next pass (worst case: one redundant extra copy). Measured: this
  was the difference between deterministic dropped characters and green tests.
* **Full 80-byte rows (rev)**: per-row lengths for non-current rows are not
  kept anywhere cheap; copying the zero padding still beats a full-screen dump
  ~20–50×. Run-merging of adjacent dirty rows was dropped for simplicity —
  typical typing dirties exactly one row anyway.
* **No ruler adjustment**: `vdp.fb.toprow.sit` is exactly where `fb.vdpdump`
  puts editor row 0 in every mode (the ruler owns its own SIT row and is drawn
  elsewhere); matching the full path keeps partial and full output identical.
  (An early version added a ruler shift — wrong, produced text at `>00a0`
  instead of `>0050`; caught by SIT-byte comparison against baseline.)
* **Gutter (LINENUM)**: the hook checks `tv.linenum.visible` **natively in
  bank 4 before calling** and skips the partial attempt when visible (`.nopt`
  path → full dump → `fb.linenum.dump` composites numbers+text per row).
  linenum.test.cjs 11/11 proves the guard. Reading that word *inside* the
  farjumped routine was avoided after suspicious transient readings (§7 L7).
* Cursor/TAT/colorize paths: untouched (§1.3). Colorize still runs after the
  dump section regardless of partial/full.

### 2.4 The cross-bank hook (`fb.vdpdump`, bank 4) and mark sites

```
fb.vdpdump:
    pushregs 2
    dect stack / mov @parm1,*stack      ; SHIELD: @parm1 does not survive
                                         ; the farjump boundary (§7 L1)
    mov @tv.linenum.visible,tmp0        ; gutter -> skip partial attempt
    c tmp0,0 / jne .nopt
    bl @fb.dumpdirty                    ; stub -> bank 6 vec 33
    mov *stack+,tmp1 / mov tmp1,@parm1  ; unshield (two-step, proven forms)
    mov @outparm1,tmp0 / c / jeq .full  ; verdict: 0 -> legacy full dump
    jmp .exit                           ; ffff -> screen already correct
.nopt: unshield; jmp .full
.full: ...legacy dump, byte-identical to HEAD...
```

Converted mark sites (phase-1 scope = in-place single-row editors):

| Site | Bank | Shield `@parm1` across `bl @fb.markrow`? |
| --- | --- | --- |
| `fb.insert.char` (main path) | 4 | **yes** — re-reads `@parm1` after (cursor-freeze test) |
| `fb.replace.char` | 4 | no — character stored *before* the call |
| `edk.act.del_char` ×2, `edk.act.del_eol` | 8 | yes (kept defensively) |

Everything else keeps `seto @fb.dirty` (full dump): scroll, goto, block, find,
dialog, file paths, ENTER-newline. Arrow-key scrolling and ENTER still
full-dump — converting them needs VDP-side row shifting or dual-SIT base
flipping (§5).

### 2.5 What stays slow, and why that is acceptable now

* One-row scrolls: `fb.refresh` fast path shifts RAM rows but the SIT still
  mirrors old positions → full dump remains. Frequency: arrow repeats,
  PgUp/PgDn — bounded bursts, not per-character.
* Status lines: `pane.topline`/`pane.botline` re-render fully on every
  keystroke (~1–3 ms). Separate win (field-level updates); listed in §5.

## 3. Correctness argument (why this cannot desync the screen)

1. Every mutation of frame-buffer bytes either sets its row's flag (partial
   path) or `@fb.dirty` (full path). The audit covered all 32
   `seto @fb.dirty` sites; conversions replace the flag only where the
   mutation is provably row-local — and `fb.markrow` raises `@fb.dirty` too,
   so even a "missed" conversion degrades to baseline behaviour, never to a
   stuck screen.
2. Full dump output ⊇ partial dump output for the same FB contents, and the
   full path clears the flag block → a stale flag can never cause a *missing*
   update, at worst a redundant one (harmless: it copies current FB bytes to
   their current SIT position).
3. Pre-clear-before-copy (§2.3) closes the lost-update window for edits
   landing during a copy.
4. Cursor appearance is TAT-only and orthogonal to SIT writes (§1.3).
5. `@fb.row.dirty` (pack-into-editor-buffer flag) is orthogonal and untouched.
6. Failure mode if a mark site were missed: that row's characters lag on
   screen until the next full dump (scroll/goto/dialog) — visible in the
   harness suites, which read back rendered screens.

## 4. Verification (executed 2026-12-27)

1. `gen_vectors.py check` ✓ (registry ↔ generated stubs/vectors consistent;
   bank-1/4/8 stubs for `fb.dumpdirty`/`fb.markrow`, bank-6 island slots
   33/34). `check_structs.py` ✓ (9 structures, 209 fields).
2. `build/build.sh 2480 3080 4880 6080` ✓ zero errors. Headroom after:
   bank 1: 154 ok · bank 2: 4 LOW (chronic) · bank 4: 10 LOW (hook + shields;
   watch it) · bank 6: 890 ok (island + both routines) · rest unchanged.
3. `tests/run.sh --no-build 3080 6080` (JS99ER_HOME set): **3080: 193/193
   pass · 6080: 190 pass + 3 skipped, 0 fail** — identical to the pristine-dev
   baseline (383 checks). Targeted: `editing.test.cjs` 8/8 ✓,
   `linenum.test.cjs` 11/11 ✓.
4. Byte-level spot checks: typed text lands at SIT `>0050` (3080) exactly like
   baseline; forced-gutter poke renders `"    1 HELLO"` (numbers composited);
   flag block reads 0 at rest after each settled edit.
5. Baseline A/B protocol used throughout: clean worktree at HEAD built
   side-by-side (`/tmp/cleanwt/stevie` + spectra2 symlink) for identical
   probes — every "fix" claim was verified against it.

## 5. Deferred / future work

* **Gutter mode partial dump**: refactor `fb.linenum.dump` into per-row form.
* **Scroll optimization**: VDP-side row shifting or dual-SIT display base flip
  (VRAM budget: 2×SIT+TAT ≈ 14.4 KB in 60-row mode — tight; own investigation).
* **Status-line field updates** instead of full `pane.topline`/`botline`
  re-renders per keystroke.
* Sweep `fb.tab.*`, `edb.find.replace`, `fb.null2char` callers to row marks.
* **Bank-4 pressure**: 10 B spare left after the hook; the next feature touching
  bank 4 must reclaim bytes first (`gen_vectors.py compact --reap` candidates).
* Merge acceptance targets with `WIP-keyboard-timing.md` §6.4 once that
  lane's engine lands.

## 6. Status log

* 2026-12-27 — Investigation complete; design frozen; worktree + branch
  created; spectra2 pinned @ `5bbc06f`; lanes notified.
* 2026-12-27 — Rebased onto `origin/dev` @ `ecf94207` (multifile PR #120
  landed underneath: `edk.fb.del` now bank 8, as §1.4 predicted).
* 2026-12-27 — Implementation complete through several architecture revs
  driven by measured platform constraints (§7): bitmap→byte-block,
  pane-gate-scan→markrow-raises-dirty, post-copy-clear→pre-clear,
  bank-4 home→bank-6 island. Debug journey and retractions in §7.
* 2026-12-27 — **Harness-green**: all four modes build; 3080+6080 suite 0
  fail (= baseline 383); editing 8/8; linenum 11/11. Committed + pushed on
  `dirtyrow-redraw` per coordinator authorization (PR to be opened centrally
  by the coordinator; rebase duty at merge time after `01a2b3ac` lands).

## 7. Lessons — measured platform/toolchain rules from this lane

Everything below was measured in this worktree with the js99er harness; each
cost real debugging time and several produced false leads that later builds
"confirmed" for the wrong reasons. Future lanes working near VDP dumps,
cross-bank calls or workspace RAM should treat these as ground truth.

* **L1 — The farjump/trampoline boundary clobbers `@parm1`.** A marker written
  natively to `@parm1` (`>a016`) immediately before `bl @<cross-bank stub>`
  reads back destroyed after the return (measured: `>cafe` → `>0000`). The
  parm block is effectively scratch across any stub/farjump call. House code
  survives because consumers reload or never depend on parm across such calls.
  **Rule:** shield `@parm1` with a stack slot around cross-bank calls when the
  code after the call re-reads it (done at all five mark sites + the hook).
  `@outparm1` as a *return* channel verified stable across the boundary
  (marker relay test), but L1 makes any parm-block dependence across boundaries
  suspect by default.
* **L2 — Placement/order traps that bite per-parity or per-cursor-move.**
  (a) The flag block must start at `fb.struct+198`: `fb.cursor.state` (+196)
  is a WORD whose high byte is `>a3c5`; starting at the old `fb.free` marker
  (+197) let every cursor move wipe row 0's flag. (b) `fb.markrow` originally
  raised `@fb.dirty` *after* the odd/even branch — the odd-row path jumped to
  the exit without raising it, so edits on odd rows never triggered a dump
  (screen froze while the frame buffer was correct). Global side effects belong
  **before** branching. Symptom signature: behaviour depends on row parity.
* **L3 — "Free" RAM zones are not free.** `>ada4..>adff` is documented
  `edb.rpl.free` yet carries live runtime counters (observed incrementing while
  idle!). The frame-buffer tail beyond the displayed rows (`>e2xx` region,
  incl. row 57 slots) is inside the 58-row ring/unCRUNCH territory and gets
  touched by scroll/pack machinery. Diagnostic scratch placed there produced
  hours of impossible readings. **Rule:** verify a zone by watching it across
  idle frames before trusting instrumentation stored there — or use
  VDP-side sentinels (next bullet).
* **L4 — Counter/address collisions silently invalidate measurements.** Guesses
  like "tv.struct+224ish is unused" landed on live fields (`tv.linenum.visible`
  = `>a2e4`!): incrementing a "counter" there corrupted the very state being
  studied. **Rule:** resolve every address through
  `tests/harness/symbols.cjs` (`symbolAddress('label')`) before instrumenting;
  never hand-compute struct offsets.
* **L5 — `build.sh` skips failed modes; probes then run the STALE rom.** A
  build error (often just a bank overflow from added debug code) leaves the
  previous binary in place, and every subsequent "result" describes the old
  build. At least four separate wild-goose chases in this session came from
  unread build output. **Rule:** grep the build log for errors *before*
  believing any probe result; bank 4 has ~10–50 B spare — debug scaffolding
  does not fit there for free.
* **L6 — RETRACTED: "MOVB stores drop on SAMS page #04".** The original
  byte-vs-word store finding came from experiments contaminated by L3/L4/L5.
  Clean re-tests show plain word stores *and* loads to/from `>a000->afff`
  work fine from farjump-entered context (flag RMW, verdict relay, marker
  round-trips all verified). The word-only RMW discipline in the flag block is
  kept anyway (hygiene + the parity layout needs it), but future lanes should
  not inherit the "page #04 is write-poisonous" myth. The real boundary rule
  is L1.
* **L7 — Watch item: `tv.linenum.visible` (`>a2e4`) transient readings.** In
  several (instrumentation-polluted, per L3–L5) builds, reads of `>a2e4` from
  dump-path code returned nonzero while harness reads said 0. It never
  reproduced in clean builds — including 300 idle frames and full typing
  sequences polled per-frame (stable 0; stable `>ffff` after a real toggle).
  Suspicious adjacency: `>a2e4` is the LAST word of `tv.struct`, directly
  after `tv.devpath` (+148, 80 bytes → ends `>a2e3`); an off-by-one/NUL
  overflow in any devpath writer would hit exactly this word. Whoever owns
  device-path handling should grep its writers for length bounds. This lane's
  mitigation: the gutter guard reads the word only from native bank-4 code and
  the failure mode is conservative (full dump).
* **L8 — Reliable debug channels, ranked.** (1) VDP sentinels: `bl @xvputb`
  writing magic bytes to dead VRAM (`>0a00->12bf` is unallocated in text
  modes) — lands reliably, readable via `peekVdp8`, immune to all RAM/SAMS
  confusion; (2) harness `poke16/peek16` (verified working everywhere tested,
  including `>a3c6`); (3) `symbols.cjs` address resolution; (4) clean-tree A/B
  worktrees for identical probes. RAM counters: last resort, only after L3/L4
  checks.
* **L9 — Emulator/harness notes.** `machine.run(1)` in a loop samples frame
  boundaries only (mid-frame transients invisible); `bootStevie` returns after
  ~294 frames of internal settling; `type()` holds each key 6 frames with a
  10-frame gap, so synthetic typing is faster than any human — races that
  never show manually will show here.

## 8. File inventory (what this lane changes)

New: `src/modules/fb.rowdirty.asm` (`fb.markrow`, `fb.rowdirty.clear`),
`src/modules/fb.dumpdirty.asm` (`fb.dumpdirty`).
Modified: `src/modules/equ.asm` (flag block defines), `src/stevie_b6.asm`
(island copies + ceiling `>7f60`), `build/vector-registry.txt` (slots 33/34 +
bank-1/4/8 stubs), generated `rom.stubs.bank{1,4,8}.asm` /
`rom.vectors.bank6.asm` (via `gen_vectors.py generate` — never hand-edited),
`src/modules/fb.vdpdump.asm` (hook), `src/modules/fb.insert.char.asm`,
`src/modules/fb.replace.char.asm`, `src/modules/edk.fb.del.asm` (mark sites),
`src/modules/tv.reset.asm` (boot clear of the flag block).
Untouched deliberately: `pane.vdpdump.asm` (gate stays HEAD), `fb.init`/bank-2
(no room, not needed — tv.reset covers init).