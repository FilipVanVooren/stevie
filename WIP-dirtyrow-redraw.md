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
---

## 9. Revision — gutter-aware partial dump (branch `gutter-aware-dump`, 2026-12-28)

**Directive:** the visible line-number gutter must not force full-screen
redraws. Before this revision `fb.vdpdump` skipped the partial attempt
whenever `tv.linenum.visible != 0` (the `.nopt` path) and repainted the
FULL frame per keystroke (~4.6–4.8 KB byte-wise at 60x80, several ms —
user-confirmed symptom: with the gutter ON, fast typing loses many keys;
gutter OFF types fluently on the ~80 B/row partial path). Full-frame
fallback remains for genuinely structural changes and the no-flags case.

### 9.1 Mechanism

* **Decision stays native in bank 4** (`fb.vdpdump.asm`): the hook stages
  TWO VERBATIM WORDS across the farjump boundary instead of reading tv.*
  in bank 6 (§7 L7 discipline kept):
  * `@parm2 = @tv.linenum.visible` verbatim (zero test = raw/composite),
  * `@parm3 = @tv.ruler.visible` verbatim, staged only when the gutter is
    shown (the composite base shifts one row down with the ruler, exactly
    like `fb.linenum.dump`'s base and the `.full` path).
  Sanitisation (as fixed in the review round, §9.7): `fb.dumpdirty`
  clears ONLY the router word (@parm2) at entry; @parm3 is consumed at its
  single reader (the composite base) instead — an early entry-time clear
  wiped the ruler word before that read and made every composite land one
  SIT row HIGH under ruler-on. Bank 4 restages both words fresh every call
  whenever the gutter is shown, so the reader always sees the current
  call's values.
* **No second vector slot.** A new lean-bindirect stub measures 12 bytes
  (read off `rom.stubs.bank4.lst`: 7E2C..7E37 for `fb.markrow`) and bank 4
  runs at 8–12 B spare — a second stub provably does not fit (and the
  call-site delta could not go negative enough to absorb it either). The
  guardrail's sanctioned fallback therefore stages the mode through the
  existing `fb.dumpdirty` entry (vec.33); `build/vector-registry.txt` and
  all generated files are UNCHANGED (`gen_vectors.py check` trivially
  green; had a slot been needed, the next free under gen_vectors numbering
  would have been bank6 slot 36 — slots 33/34/35 are taken). Boundary
  integrity was proven, not assumed: a temporary magic `>5c5c` relay
  staged in bank 4 and verified in bank 6 measured **zero misses across
  every dumpdirty invocation** of a full typing session.
* **`fb.dumpdirty.gut`** (bank 6, `fb.dumpdirty.asm`): entered via the mode
  dispatch after the shared 29-word scan. Same contract as the raw entry —
  flag scan, pre-clear-before-copy race handling (word RMW through `*tmp0`,
  parity halves), `clr @fb.dirty` on service, `@outparm1` verdicts — but
  each FLAGGED row is composited mirroring `fb.linenum.dump` step for step:
  text at `+linenum.width` width `colrow-linenum.width`; below-buffer rule
  incl. the typed-but-unpacked exception (`movb` first-byte check, HIGH-half
  trap noted in-line); number = `@fb.topline + 1 + absolute row index` via
  mknum (digits at rambuf+0..+4, the family digit-scratch convention) +
  separating blank; ruler-shifted VDP base. Unflagged rows are skipped
  WITHOUT touching their SIT bytes. The raw loop is byte-identical to §2.3
  (its proven form stayed untouched apart from the scan note below).
* **Loop state** lives at `rambuf+48..+56` (row/left/dst/src/number) — its
  own slice, re-initialised on every entry, documented in the file header.
  Safety rests on INTRA-CALL EXCLUSIVITY, not an owner map (the original
  header's "no module reaches past rambuf+40, grep-verified" claim was
  FALSE — corrected in the review round, §9.7/W3: `pane.cmdb.draw.asm`
  uses rambuf+64/+80 during its own calls; memory-map.md documents rambuf
  as having no standing owner): nothing else runs inside a fb.dumpdirty
  call chain (xpym2v/mknum touch only their documented operands; cooperative
  execution means no task/interrupt interleaves mid-call), and every gut
  entry re-initialises the slice before first use. Gutter separator constants are DUPLICATED
  bank-locally as `gut.sep` / `gut.blanks` because `linenum.blank(s)`
  assemble into bank 4 and their ROM addresses are unreachable while bank 4
  is switched out (distinct names keep the symbol tables unambiguous).
* **colrow/pitch reconciliation (requested finding):** `colrow` is an
  assembly-time equate = 80 in every `equ.vdp.<mode>.asm`; `fb.colsline`
  is the runtime word "columns per line in frame buffer" (fb.struct+14).
  They are equal (80) in every supported mode. `fb.linenum.dump` already
  mixes both symbolically (dst += colrow constant, src += @fb.colsline
  word); the gut loop mirrors that exact mix so the two routines can never
  drift if a future mode ever separated them. The raw loop keeps its
  literal-80 advance (byte-identical preservation mandate).

### 9.2 Platform findings (additions to §7 — measured in THIS lane's image)

* **L10 — `c reg,0` (C-with-immediate zero test) is NOT trustworthy in
  every context.** Three distinct misfires were traced with RAM counters
  and SIT inspection in this lane's builds: (a) at the mode dispatch,
  `c tmp3,0` left the zero flag read as unequal for BOTH JEQ and JNE with
  tmp3 = >0000, routing every partial into the composite loop; (b) the
  bank-4 staging checks mis-staged modes against visible words reading 0;
  (c) worst: the 29-word SCAN's `c tmp1,0` saw PHANTOM flags at rest (one
  trace pointed at the last word >a3fe while harness peeks read 0 there),
  so every dump returned verdict >ffff and STRUCTURAL full dumps were
  swallowed — stale views survived ruler/gutter toggles and scroll-to-bottom
  (the linenum suite's scroll/ruler cases failed exactly this way). Fix:
  every zero test in NEW code uses the documented `ci reg,0` idiom
  (equ.asm struct-layout note; cfg.apply/cfg.fav use it throughout).
  IMPORTANT asymmetry: converting the RAW loop's per-row tests to CI as
  well REGRESSED the dirtyrow scrolled-view case (measured 3 consecutive
  runs), so those sites keep the original `c reg,0` form. Rule adopted:
  each site keeps whichever form its suite history validates; the choice
  and its evidence are commented at every converted site. Baseline dev
  code elsewhere still uses `c reg,0` freely and stays green — treat this
  as layout/context-sensitive, not a blanket CPU bug.
* **L11 — `xvputb` takes tmp0 = VDP address, tmp1 = byte, plain `bl` with
  NO data operands.** Passing `data` operands (as putstr-style helpers do)
  makes its trailing `b *r11` jump INTO the operand words — control-flow
  corruption that masquerades as unrelated ghosts elsewhere.
* **L12 — rambuf refill zones.** During edit bursts, rambuf ≈ +40..+78 gets
  periodically refilled with >1717-pattern values by some writer outside
  the literal `rambuf+N` grep map (traces parked there are unreliable —
  they read back as the pattern even seconds later). The +96..+176 region
  held poked sentinels/counters stable across idle+typing cycles and was
  used for the forensic counters (all removed before commit).
* **Pre-existing dev-tip quirks observed (NOT this lane's; reproduced
  byte-for-byte on pristine `origin/dev` @ 8edbebc5 in this harness
  environment):** (a) typing multi-line buffers / EOL insertion under
  RULER+LINENUM can leave the view window one row down (status cursor and
  numbering stay internally consistent); the gutterdump equivalence test
  normalises with ctrl+v before comparing. (b) `linenum.test.cjs`
  '^N leaves the cursor on the row it was on' failed once at 6080 on this
  branch AND failed identically on pristine baseline in an earlier run —
  the same stateful-environment flake family as the historic ^N-cursor
  anomaly; it was green on the final rerun (11/11) on both configs. No
  action; noted for the PR body. (c) The kbd-timing DROP pins fail on
  baseline too in this environment (stale references; landed strings are
  phase-sensitive across image changes) — identical failing-test sets on
  branch and baseline; no pin was touched.

### 9.3 Measurements (2026-12-28, this branch, js99er harness @ JS99ER_HOME checkout)

Bank headroom, final builds per mode (spare bytes; baseline in brackets;
only b4/b6 moved — every other bank identical to baseline):

| Mode | bank 1 | bank 4 | bank 6 |
| --- | --- | --- | --- |
| 2480 | 26 [26] | **12 [14]** | 328 [638] |
| 3080 | 20 [20] | **12 [14]** | 328 [638] |
| 4880 | 34 [34] | **8 [10]** | 328 [638] |
| 6080 | 28 [28] | **8 [10]** | 328 [638] |

Direction clarity (corrected in the review round, §9.7/N4): the bank 4
IMAGE GREW by 2 B in every mode — spare SHRANK by 2 B (14→12 at
2480/3080, 10→8 at 4880/6080). The verdict fall-through (−2 B) and the
merged dirty-clear (−4 B) do NOT fully pay for the staging block the hook
adds; an earlier phrasing called this "NET NEGATIVE", confusing the spare
delta with the image delta. Bank 6 absorbs the composite loop (+310 B at
merge time; 328 B spare remained then, 334 B after the review-round fixes
which removed 6 B of dead code). No bank overflows; the `.ifge` guards
pass in all four modes.

Functional gates (per mode 3080 + 6080 unless noted): dirtyrow 3/3,
editing 8/8, navigation 6/6, hscroll 5/5, linenum 11/11 on both modes
(final reruns; see §9.2b for the one historical 6080 flake), NEW
`tests/cases/gutterdump.test.cjs` 5/5 at merge time — strengthened to 6
cases in the review round (§9.7), where the ruler-equality case lost its
vacuity and gained a dedicated white-box slot-landing catcher. kbd-timing 6/8 per
mode with the two failing pins failing identically on pristine baseline
(§9.2c). Multifile: 47/48 — the one failure is the ~230 s 4K-boundary
flood case; full forensics and the disposition decision in §9.6.

Stress probe (report-only, gutter ON explicitly set; counts of LANDED
CHARACTERS after stripping the 6-column gutter prefix; 21-char string,
harness bounce injection; reproducible via
`node --test tests/cases/gutterdump.test.cjs` which logs the rows):

| Mode | hold=1 gap=4 | hold=3 gap=1 |
| --- | --- | --- |
| 3080 | 13/21 (`TEQICBRWFOJUS`) | 14/21 (`THQUCKRONFXJMP`) |
| 6080 | 11/21 (`TEUCBONOJMS`) | 9/21 (`TEIKONXUS`) |

Context for the orchestrator: single-burst samples in the same
phase-sensitive regime as the (now stale) kbd-timing pins — treat as
indicative, not calibrated. The mission symptom (fast typing losing MANY
keys with gutter ON) involved sustained load beyond this probe; the
structural fix (full-frame → per-flagged-row VRAM traffic, ~74–80 B +
gutter bytes per row instead of ~4.6 KB/frame at 60x80) is what removes
the blind window.

### 9.4 Deviations from the design guardrails (and why)

1. **No literal second vector entry** (`fb.dumpdirty.gut` exists as an
   internal label/dispatch target, not a registry slot): the 12-byte stub
   does not fit bank 4's 8–12 B spare (measured off the listing). The
   guardrail's own fallback — stage the flag as parm word(s) for the
   EXISTING entry — is what shipped, extended to two verbatim words so
   bank 6 reads NO tv.* (stricter than §7 requires). Registry/generated
   files untouched.
2. **Scan-loop zero test converted to CI** (baseline code!): forced by
   finding L10(c) — with `c tmp1,0` the scan saw phantom flags and
   swallowed structural relayouts (two linenum cases red). The per-row
   tests deliberately KEEP the C form (CI there regressed dirtyrow —
   L10). Both choices carry inline evidence comments.
3. Everything else per spec: decision native in bank 4, no tv.* in bank 6,
   shield pattern preserved (two-step via tmp1), pre-clear race handling,
   fb.dirty consumption, outparm1 contract, legacy full-dump behaviour,
   ruler conventions matched to fb.linenum.dump, keyboard engine untouched,
   no pin re-pinned.

### 9.5 File inventory (this revision)

Modified: `src/modules/fb.vdpdump.asm` (hook: verbatim two-word staging,
CI zero tests, verdict fall-through, merged dirty clear — image +2 B net /
spare −2 B; direction per §9.3 correction),
`src/modules/fb.dumpdirty.asm` (parm consumption, mode dispatch, scan CI,
`fb.dumpdirty.gut` composite loop + bank-local gutter constants),
`WIP-dirtyrow-redraw.md` (this section), `WIP-keyboard-timing.md` (one-line
cross-reference), regenerated `build/bin/*`, `build/list/*`,
`build/.buildinfo/*` (tracked artifacts).
Added: `tests/cases/gutterdump.test.cjs`.
Unchanged deliberately: `build/vector-registry.txt` + all generated
rom.stubs/rom.vectors files (no new cross-bank entry), `fb.rowdirty.asm`,
`fb.linenum.asm`, every kbd-timing pin.

### 9.6 KNOWN DEVIATION — multifile 4K-boundary flood case (disposition: SHIP, coordinator decision 2026-12-28)

`tests/cases/multifile.test.cjs` › 'typing across 4K boundaries between
packed buffers does not crash' (~230 s): PASSES on pristine origin/dev,
FAILS deterministically on this branch — 4 prior runs plus a same-session
interleaved A/B under load (load avg ~4.2): pair1 base PASS / mine FAIL,
pair2 base PASS / mine FAIL. Verbatim tail of a failing run:

```
✖ typing across 4K boundaries between packed buffers does not crash (231747.693708ms)
  AssertionError: the flooded buffer must show its latest lines
```

Forensics (all measured, counters/SIT/FB inspection):

* Internal state is 100% intact: status shows 108 lines, `edb.lines`=>6c,
  the `811` tag IS present in FRAME BUFFER row 27; only the SIT/display is
  stale (SIT row 27 blank). 60 extra settle frames do NOT repair it; the
  stranding self-heals on the next edit trigger.
* One residual row flag (word offset 26 = row 13) with `fb.dirty`=0 leaves
  the pane gate closed — the mechanism class is the PRE-EXISTING
  "pending row flags + structural event ⇒ flags-override-dirty verdict
  swallows the relayout" hole documented since §2.3 rev2. Baseline shares
  the identical rule; its probe end-state actually shows MORE pending
  flags (14 words >ffff) yet a correct screen — luck of the race timing,
  not soundness.
* The scenario runs with GUTTER OFF throughout: the new feature is not
  active in the failure (no composite loop entry; raw path semantics
  preserved).
* Bisection table (each cell = one built image, same harness, same case):

| Configuration | Result |
| --- | --- |
| pristine origin/dev (both modules) | PASS |
| baseline bank4 hook + MY bank6 (scan-CI, dispatch, gut loop, entry consume) | PASS |
| my full hook + my bank6 (final shape) | FAIL (4+/4+) |
| my hook MINUS the parm staging stores + dispatch forced raw | FAIL |
| my hook with verdict test reverted to the C/jeq/jmp form | FAIL |
| baseline hook + ONLY the clrdirty merge | PASS |
| baseline hook + 4 B inert `data` pad at the fb.vdpdump tail (layout-only shift) | PASS |

* Reading: no single semantic instruction isolates as the cause; the
  outcome tracks the bank4 hook RESTRUCTURE as a whole (size/layout of the
  image included — the inert-pad cell shows even pure-shape perturbations
  sit in the same sensitivity neighbourhood, though ±4 B alone did not
  flip it). Coordinator disposition: ship clean semantics only (NO layout
  voodoo pursued as a fix — the pad experiment stays as evidence), report
  the deviation prominently in the PR body, and carry the contract hole as
  a named follow-up.
* **NAMED FOLLOW-UP (future lane, out of this lane's scope):**
  "pending-flags + structural-scroll relayout swallow" — the
  flags-override-dirty contract (§2.3 rev2) has no epoch/version guard, so
  any structural event racing an undumped row mark can skip its full
  relayout. Repro = this test (flood with periodic scrolls). Scope =
  contract redesign (e.g., a layout-epoch word bumped by structural sites
  and compared by the partial path). Same bounded-follow-up treatment the
  composer-divergence item received in its lane.

### 9.7 Review round (2026-12-28) — adversarial-reviewer BLOCK fixes on tip b91c0ba2

Reviewer returned BLOCK on one CRITICAL functional defect plus two warnings
and one nit; orchestrator independently confirmed the CRITICAL in source
before forwarding. All fixed in this round; mechanisms and evidence:

**CRITICAL — staged ruler word zeroed before its consumer.** The entry
block cleared BOTH mode words (`clr @parm2 / clr @parm3`), but @parm3's
only reader is the composite base computation deeper in the routine: the
clear wiped the ruler word bank4 had staged verbatim, so
`mov @parm3,tmp1 / ci tmp1,0 / jeq` always took the no-shift branch and
`a @fb.colsline,tmp0` NEVER executed. Consequence: ruler-ON + gutter-ON
composited every flagged row one SIT row HIGH vs the fb.linenum.dump /
full-dump reference (text landing on the ruler row, desyncing from any
later full repaint). Reproduced BEFORE fixing, two probes:
*P1 (suite vacuity):* replicating the old ruler-equality case's flow, the
flag block read NONE at snapshot time — with no flags pending the verdict
was >0000, so BOTH "partialRender" and "fullRender" were full-dump renders
and the comparison proved nothing (the ctrl+v normalization step that made
this vacuous is itself a structural event clearing all flags).
*P2 (slot bug):* config-boot RULER+LINENUM, type one line, normalize,
then poke witness bytes `WITNESS!` into FB row 1, flag row 1 (odd → LOW
half), wake the gate. Pre-fix image: witness landed at **>00a0** (row 0's
slot — one row high); correct slot **>00f0** stayed stale. Post-fix:
witness at >00f0 with the full `    2 WITNESS!` composite layout, row 0
slot untouched, ruler row byte-identical, flag consumed.
*Fix (reviewer-preferred option):* DELETE the entry-time `clr @parm3`;
rely on the existing consume at the reader (fb.dumpdirty.gut.base, after
the shift decision). Safety analysis found NO holes: @parm2 (the router)
stays cleared at entry; raw mode never reads @parm3; the gut path is only
reachable when parm2≠0, which bank4 stages ONLY in the same branch that
stages parm3 — so a nonzero router word always implies a freshly staged
ruler word from the current call; fb.dumpdirty is reachable only through
that hook (the legacy bank1 stub record has no caller); all four
external fb.vdpdump callers (pane.vdpdump, edb.find.replace,
fm.callbacks.edb, edb.find.search) stage @parm1 only - pane.vdpdump
verified at tip 717f81f8 (`mov @fb.scrrows,@parm1` immediately before
its call), and the safety conclusion does not even depend on the
count: the hook restages @parm2 UNCONDITIONALLY on every call, so no
caller residue can affect routing - and nothing runs between the hook's
stores and the callee's load. Entry + header comments rewritten to state
the real sanitisation model. *Detector proof:* re-injecting the bug (temporary `clr @parm3`)
made exactly the two ruler cases fail (pass 4 / fail 2) on the rebuilt
image — the strengthened suite catches the class, not just the instance.

**Suite strengthening (anti-vacuity).** Case 'ruler ON + gutter ON …' now
pokes a row-3 flag + wakes the gate IMMEDIATELY BEFORE grabbing
partialRender, so the composite path genuinely runs under ruler-on (flags
consumption asserted again afterwards); the reference grab follows under
identical (flags-empty) state via a second dirty poke (verdict >0000 →
full linenum repaint). The grab window widened to start at >0050 (ruler
row included; ends at the SIT limit for the mode). NEW dedicated case
'composite under ruler-on lands at the ruler-shifted slot (white-box FB
poke)': deterministic witness-poke version of P2 with direct slot-content
assertions (no comparison subtleties) + ruler-row byte-integrity assert.
Both cases fail against the pre-fix image (demonstrated) and pass after.

**WARNING 2 — gut loop serviced scrrows−1 rows.** The gut loop inherited
the raw loop's pre-decrement countdown (`dec tmp0 / jeq done / store
back`), processing rows 0..scrrows−2 — the bottom visible row was never
copied and a flag stranded there would retry forever while verdict >ffff
suppresses full dumps. Geometry conclusion from sources: intended coverage
is EXACTLY scrrows rows (0..scrrows−1 inclusive) — §2.3 pseudocode says
"for r in 0 .. fb.scrrows-1"; fb.linenum.dump (the mirror reference) uses
test-then-post-decrement covering exactly parm1=scrrows rows including the
last; equ.asm's fb.row comment ("offset 0 .. @fb.scrrows") is consistent
with offsets reaching the last visible row. FIX: the GUT countdown is
converted to the fb.linenum.dump form (loop-head test, `dec @rambuf+50`
at advance) — services scrrows rows including the bottom. The RAW
countdown stays byte-identical (dev-equivalence preservation mandate;
pre-existing since 0f97aa25). Test coverage: the new white-box case gained
a PHASE 2 that pokes a witness into the BOTTOM visible row (index read
live from @fb.scrrows, parity-correct flag half) and asserts it lands at
its ruler-shifted slot — this phase fails against the pre-conversion loop
(bottom row unserviced → witness never lands, flag strands).

**NAMED FOLLOW-UP (future lane; orchestrator ledger F9):** "raw partial
path bottom-row gap" — fb.dumpdirty's RAW loop still uses the
pre-decrement countdown and never services the bottom visible row
(scrrows−1 coverage; a flag stranded there suppresses full dumps until a
structural relayout). Pre-existing since 0f97aa25, deliberately preserved
byte-identical here; fix = convert the raw countdown to the
linenum.dump form now validated by the gut conversion + Phase-2 test
pattern. Repro: flag the bottom row with gutter OFF, observe the stale
SIT row and the perpetually-set flag.

**WARNING 3 — false rambuf-safety justification.** The file header claimed
"no other module reaches past rambuf+40 (map verified by grep)" — FALSE:
pane.cmdb.draw.asm copies its banner to rambuf+64 and fills a marker
buffer at rambuf+80 during its own calls (the original grep missed them:
`rambuf + 64` with spaces). The +48..+56 slice choice STILL holds, on the
REAL invariant: intra-call exclusivity — nothing else runs inside a
fb.dumpdirty call chain (xpym2v/mknum touch only their documented
operands; mknum's digit buffer is its p2 argument = rambuf+0..+4 here,
matching the fb.linenum.dump precedent; cooperative execution means no
task/interrupt interleaves mid-call), and every gut entry re-initialises
the slice before first use. Header rewritten accordingly (memory-map.md's
"no standing owner" stance cited).

**NIT 4 — headroom prose sign-confused.** Earlier text called bank 4
"NET NEGATIVE (−2 B)". Direction corrected everywhere (§9.3 table prose,
§9.5 inventory, fb.vdpdump.asm inline comment): the bank 4 IMAGE GREW by
2 B per mode — spare SHRANK by 2 B (14→12 at 2480/3080, 10→8 at
4880/6080). The fall-through (−2 B) + merged dirty-clear (−4 B) savings
do not fully pay for the staging block. Bank 6: +310 B at merge, then
−6 B in this round (entry clear removed −4, countdown conversion net −2)
→ 334 B spare uniformly across modes (measured per-mode builds).

**Round gate numbers (final artifacts, this tip):** build.sh 2480 3080
4880 6080 clean (zero Error/DRIFT/Skipping matches); gen_vectors check +
check_structs green (NO registry movement — expected, no new slots);
gutterdump 6/6 on 3080 AND 6080; linenum 11/11 both modes (the historic
6080 cursor flake did not recur); dirtyrow 3/3, editing 8/8, navigation
6/6, hscroll 5/5 both modes; kbd-timing failing sets IDENTICAL to the
recorded pristine-baseline sets (3080: tap+fast; 6080: held-lifecycle+
fast) with the pin file untouched (git-clean). Stress probe this round
(gutter ON, chars after prefix strip): 3080 hold1gap4 **12/21**,
hold3gap1 **14/21**; 6080 **11/21** and **9/21** (6080 identical to the
merge round; 3080 varies ±1 char run-to-run — phase sensitivity already
documented in §9.3, indicative not calibrated). Multifile disputed case:
NOT rerun here per coordinator instruction (orchestrator owns the A/B on
the new tip). Headroom post-fix: b1 unchanged (26/20/34/28), b4 unchanged
vs merge (12/12/8/8), b6 334 all modes, everything else = baseline.
