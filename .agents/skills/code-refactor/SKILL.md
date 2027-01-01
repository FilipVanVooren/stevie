---
name: code-refactor
description: Split oversized Stevie source modules into cohesive files and compact op-heavy TMS9900 assembly, with behavior-neutral verification. Also owns the collaboration norms for visual and behavioural craft on Stevie UI surfaces (help dialogs, menus, buffer lists): audit-first, pixel-verified, mechanism-over-trade-off (see Process Conventions). Use when a module under src/modules passes ~350 lines and hurts reviewability, when a component should be replaceable without touching a big file, when hand-written char-triple/digit-emitter loops smell like op bloat, or whenever refactoring Stevie assembly generally. Covers the byte-exact extraction method, house file/banner/blank-line conventions, the xas99 trap checklist (bare `b label`, MOVB high half, branch ranges, CI literal-only, clobber contracts), the build/test verification gates, and emulator-harness forensics traps. Companion to bank-refactor (that one moves clusters BETWEEN ROM banks; this one restructures WITHIN them) - read docs/devs/function-bank-overview.md and the WIP-multi-file-buffer.md sections named below for context. This skill is meant to grow: append dated lessons at the bottom, do not rewrite earlier ones.
---

# Code refactor: module splits and assembly compaction (Stevie)

Two jobs live here, always verified the same way: **split** an oversized
module into cohesive files, and **compact** hot assembly without changing
a single output byte. Both are pure-move work: if the tests blink, you
changed behavior and lost.

## 0. Project structure in 60 seconds

- `src/modules/*.asm` - one routine (or one concern) per file is the
  house ideal; `src/stevie_b<N>.asm` `copy` lines decide what lands in
  which 8 KB ROM bank and in what order. File names mirror their label
  domain (`edb.file.close.asm` holds `edb.file.close`). **Filenames never
  start with `_`**; private *labels* keep the leading underscore
  (`_edb.file.rebuild`) as the house marker for bank-private identifiers.
- Soft size guide (user's rule): beyond **~350 lines** a file usually
  should not exist as one piece - split where cohesive sub-components
  exist. Not a hard cut; judge by cohesion, not arithmetic.
- Generated files - never hand-edit: `rom.vectors.bank*.asm`,
  `rom.stubs.bank*.asm`, `equ.rom.build.asm`, `build/list/*`,
  `build/bin/*`. Source of truth: `build/vector-registry.txt` +
  `python3 build/tools/gen_vectors.py generate|check`.
- Guards: `python3 build/tools/gen_vectors.py check`,
  `build/tools/check_structs.py`, bank headroom table printed by every
  build (banks 2 and 4 run LOW by design - watch them).
- Living history: `WIP-multi-file-buffer.md` (append-only numbered §
  sections; §32 corridors, §34 split phase 1, §35 split phase 2 +
  compaction are this skill's case studies). `WIP-resident-refactor.md`
  explains the resident-segment byte budget.
- Sibling skills: `bank-refactor` (cross-bank moves), `user-manual`.

## 1. Split procedure (byte-exact or nothing)

1. **Inventory first.** Map every routine banner and top-level label to
   line numbers (`grep -nE '^\*{20,}$'`, label greps). Banners tile the
   file: block = `[title .. next-title-1]`, and each block's LAST line is
   the opening star of the NEXT banner - that quirk makes concatenated
   seams self-healing and forces a dangling-star trim at each file end.
2. **Plan cohesive groups**, target <= ~350 lines/file, names after the
   dominant label domain. Never rename labels during a split - vectors,
   stubs and the registry reference them. Cross-file calls stay plain
   same-bank `bl @label`; jumping mid-algorithm across files is legal
   (same bank, assembler resolves) but say so in the new file's header.
3. **Extract with awk line ranges**, never retyping:
   `awk -v a=S -v b=E 'NR>=a&&NR<=b' old.asm > blk.NN.name`. Prove it:
   concatenate the blocks back in original order and
   `diff - <(sed '1,Hd' old.asm)` must be byte-identical (H = old file
   header length).
4. **New file shape** (house style, see any module): star box,
   `* FILE......:` / `* Purpose...:` line, star, prose paragraph(s)
   saying what the cluster does and why grouped, provenance note
   ("Extracted verbatim from ... on branch ... (WIP §NN): pure move, no
   logic changes"), star, then the blocks. Update the bank's `copy` list
   in the same change; delete the superseded file.
5. **Blank line between subroutines** (user rule): every routine banner
   star gets an empty line above it. Mixed precedent exists in-tree
   (`dialog.bufs.asm` separates, `sams.pool.asm` doesn't) - yours wins.
   Blank lines emit nothing, so they cannot change the image.
6. **Gates** (section 3). Only commit green.

## 2. Compacting assembly (what actually paid off)

- **Char triples die young.** ~3 ops per character written by hand
  (`li/movb/inc`) is what the dirty.list quit-sentence did (~120 ops).
  Replace with local `stri` templates + one `bl @xpym2m` per variant
  (precedent: `txt.saveall.*` in `edk.act.save.all.asm`). Transcribe
  template bytes from the original sequences and count them - equality
  by construction, then let the suite confirm.
- **Duplicated emitters collapse into one leaf sub** (`b *r11` return,
  documented clobber set in its banner). Only move chunks whose loop
  bookkeeping you fully understand - if frames stash values derived
  inside the chunk, leave it and record a follow-up (phase 2 left
  w1.hdr inline for exactly this reason).
- **mknum is for counts, not lists.** Contract: `bl @mknum` with
  `data src-word / data dst / byte ascii-offset / byte pad-char`;
  padded-field semantics, no length surfaced at call sites. Fine for
  right-aligned counters (pane.topline et al.); wrong tool for sequential
  concatenation into a message buffer.
- **Budget constants and measure passes stay untouched** while you
  compact writers - degradation ladders (fit/no-fit thresholds) are
  behavior; only the emitting guts are free.

## 3. Verification gates (run all, in order)

1. `./build/build.sh 2480 3080 4880 6080` and **count** errors:
   `errs=$(... | grep -cE '\*\*\*\* Error|Out of range|Aborted')`.
   An echoed "BUILD CLEAN" next to real errors has happened - trust the
   count. A failed build leaves STALE images: tests then pass against
   the old ROM and lie to you.
2. `python3 build/tools/gen_vectors.py check` + `check_structs.py`.
3. Directional label parity: union of labels in the new file set vs
   `git show HEAD:<old>`; the delta must equal exactly your intentional
   removals/additions (`comm -23` / `-13`).
4. Binary compare (`cmp` of `build/bin/stevie*.bin` vs a saved copy) is
   a PURE-MOVE proof only when module order/layout is preserved -
   reordering across files shifts addresses and operand bytes. Either
   way bank E carries the build-date stamp (`EBuild: YYMMDD-...`): a
   6-byte diff confined there is legitimate churn.
5. Tests: iterate with targeted subsets
   (`node --test --test-name-pattern="..." cases/X.test.cjs`), then the
   full shape before committing: full suite @3080 plus mode subset
   (`./run.sh --no-build 2480 4880 6080 multifile pool sams bigidx
   fileio blocks navigation editing`). Known-good baseline (Dec 2026):
   193/193 @3080; 85/85 @2480; 85/85 @4880; 83 pass + 2 pre-existing
   tall-mode skips @6080. Anything else is a regression you own.
6. Behavior-affecting compaction: capture a BEFORE artifact first
   (screen/message/RAM dump via a scratch probe), rebuild, recapture,
   diff. Scratch probes live in `tests/probe-*.cjs` and get deleted
   before commit unless they earn a permanent home in `cases/`.

## 4. xas99 / TMS9900 trap checklist (every one hit for real)

- `b label` is BRANCH-TO-REGISTER. Unconditional jumps need `b @label`.
  Hit THREE times in one workstream (§32.4, §35.3). After any edit
  batch: `git diff | grep -E '^\+[[:space:]]+b[[:space:]]+[a-z_.]'`
  must come back empty before building.
- MOVB loads/stores land in the register's HIGH half: byte compares use
  `>0100`/`>0200`-style immediates, never bare 1/2.
- No `JGE` mnemonic - use `jhe`/`jlt`. Conditional branches are SHORT
  (~±0x83): handlers "past the tail" need `b @` or a relay; the original
  comment warning about this is load-bearing, read it before jump-editing.
- `CI` is literal-only: comparing a loop counter against an equate
  ADDRESS compares the address. Use `C reg,@word` or reload patterns the
  house uses (`c @edb.table.limit,tmp1`).
- `A src,dst` lands the sum in the SECOND-listed operand (op2). Copy
  working fold idioms verbatim (`li tmp,c-base / a idx,tmp`).
- **Re-derive register state after every store sequence.** Field-pointer
  leftovers bit the reseed walker: after `mov *tmp1,...` writes a field,
  tmp1 is an ADDRESS, not the value you think (§35 lineage). Same class:
  after touching a stack frame, re-read the PUSHES, not the pop comments
  (LIFO swap bug, §34 era).
- Prefer BOUNDED scans over unbounded counting when reading derived
  state; an unbounded walk that meets foreign memory commits garbage
  (the 470-txlen incident). Fallback-to-known-good beats cleverness.
- Trust defensive comments over optimistic banners: xpym2m clobbers
  tmp0-**tmp3** (tv.pad.string.asm says so explicitly; another banner
  claimed tmp0-2 and lied - it zeroed a count mid-flow). Verify at
  definition/call sites before relying on a clobber claim anywhere.
- UTF-8 discipline: `§` is C2 A7. A lone A7 (latin-1 rewrites) derails
  xas99 with bogus syntax cascades. Check bytes before blaming code.
- Leaf-sub return is `b *r11`; `.pushregs n` frames cover tmp0..tmpn -
  know which tmps a helper may eat before passing live values in them.

## 5. Clobber contract cheat-sheet (verify before trusting, again)

| helper | eats | notes |
|---|---|---|
| `xpym2m` | tmp0-tmp3 | copy rotate: tmp0=src tmp1=dst tmp2=count |
| `_edb.file.mark/resv` | tmp0-tmp4 | leaf, `b *r11`, inverted ranges skipped |
| `_edb.table.enter/exit` | tmp0-tmp3 | window + shadow discipline |
| bank-6 pool stubs | preserve tmp0-4 | `.pushregs 4` inside callee |
| bank-8 private helpers | tmp4 survives by convention | re-derive anyway |

## 6. Orientation facts that speed up any session here

- FCB table lives on SAMS page >1f, visible through the >b000 window
  only while mapped; resident mirrors (`edb.slot.num` etc.) exist so
  redraws never touch the table. Tests peek raw SAMS via
  `machine.memory().getCardById('SAMS').ram` when windows lie.
- Pool bitmap tiers (WIP §32): hard >0100 committed, soft >0200
  corridor reservation; `alloc/allocix/allocg` treat any non-zero as
  taken; only `extend` distinguishes tiers; `rebuild` re-derives
  bitmap + `free.cnt` + `edb.block.end` from FCB records every cycle;
  `edb.block.end` = first marked page above max(txend+1, txstart+txlen).
- Quit/save flow map (post-§35): `edb.file.dirty.asm` (slotsDirty +
  dirty.list message builder), `edb.file.saveall.asm` (bulk core),
  `edk.act.save.all.asm` (FCTN+M action), `edk.act.quit.key.asm`
  (quit-dialog routing). The rambuf+32 sentence dirty.list composes has
  NO on-screen consumer today (dialog lists bufrow ROWS) - it is a
  contract surface, keep its bytes stable.
- Bank headroom as of Dec 2026: b2=4, b4=88 are the pressure points;
  b9/a-d hold overflow pool space.

## 7. Harness & forensics traps

- `JS99ER_HOME` default resolves to `~/github/js99er` (the checkout with
  `src/app/emulator/classes/` layout). Do NOT point it at other js99er
  copies on disk (newer ones moved everything to `emulator/devices/`).
- `tests/node_modules` can vanish between sessions (it did, overnight);
  fix = `cd tests && npm install`. It is gitignored now; the tracked
  broken circular symlink that used to live there is gone for good.
- Emulator forensics: `cpu.crash` saves the caller word at `@>ffce`;
  after a crash/reset, peeks through the >a000 region LIE (window
  diversion / reboot state) - trust raw SAMS dumps and listings instead.
- Input quirks (verified, orthogonal to ROM): `machine.type('\n')` ==
  `press('enter')`; a lone ENTER on a freshly restored CLEAN line does
  not split (parked-cursor merges bite exact-count assertions - pin
  integrity at both ends instead); closing a DIRTY buffer is two-step
  by design (first F6 arms `dialog.bufs.confirm`); dialog line counts
  read `edb.lines + 1`.
- Sweep runs take ~5 min (multifile) to ~25 min (full × modes): launch
  with nohup to `/tmp/sweepN.log`, poll with `ps -p`, remember TAP
  output is block-buffered (empty log != hung run).

## 8. Process conventions

- WIP doc: append-only dated `## NN.` sections with a Status line;
  record plans, maps, verification numbers and LESSONS (bugs caught are
  the most valuable paragraphs - future sessions grep them).
- Commits: source + regenerated `build/` artifacts ride together;
  docs/skill changes may ride or split, keep them logical; commit
  messages carry the verification story. **Never push unless asked.**
- Branch naming for this workstream: `multifile-buffer-refactor`
  (phase branches merged by the user via PR - offer, don't assume).
- No version bump for pure moves/refactors/bugfixes; bumps are for
  feature cuts.

### Collaboration norms - visual & behavioural craft

Read this before touching ANY UI surface, before the split procedure and
before the traps. The owner of this repo reviews rendered screens mode by
mode and sees what compilers cannot: a lost leading character, a header one
row low, a blank-line count off by one, a stray fragment hovering above a
panel border. Technical correctness is table stakes; the art lives in
spacing rhythm, column balance, grouping cues and how an app feels in the
hand. Norms distilled from the help-dialog review rounds (2026-12-27):

- **Pixels are the deliverable.** Verify every claim with UNFILTERED raw
  screen dumps for every affected mode. Filtered views have hid whole halves
  of a screen before (dump row numbers are right-aligned: rows >= 10 carry
  no leading space, so anchor greps with `^\s*\d+`). Never conclude "looks
  good" from source-level reasoning alone.
- **Audit before edit.** For any multi-variant surface (four help modes,
  menus, dialogs) build the inventory/diff tool FIRST - normalized entry
  sets compared across variants - and treat its output as the acceptance
  gate: presence parity everywhere plus layout quality, not one mode pretty.
- **Whitespace is design language.** Blank lines carry grouping and rhythm;
  a section header must sit adjacent to its group; separators are exactly
  the specified number of blanks. When capacity or geometry blocks the spec,
  propose a mechanism that preserves it (mode-scoped conditionals, row
  budget arithmetic) instead of silently dropping content or accepting a
  trade-off the owner never sanctioned.
- **Micro-details are defects.** One char lost (`ctrl y` rendering as
  ` trl y`), a banner a row off its sibling, stale pixels beside a panel:
  these fail review even when "everything else renders", because the eye is
  trained on exact rows. Run the checklist below on every UI-affecting change.
- **Behaviour has craft too.** Lists refresh after mutation, hint and key
  lines stay truthful, confirmations match state (dirty-close is two-step
  by design), a dialog redraw clears completely - feel is part of the spec.
- **One variable per build cycle; measure, don't theorise.** Assembler and
  renderer internals were mis-modelled repeatedly while the truth sat in a
  listing hexdump or in one more dump. After structural surgery, diff against
  git HEAD; suspect your own tooling (count helpers, grep anchors, index
  math) before blaming the environment or the emulator.
- **Disclose self-inflicted damage early and plainly.** Candour kept this
  iteration fast; concealment would have burned three more rounds.
- **Close each turn with evidence** tied to the artifact the owner will
  eyeball next, and accept terse closures gracefully ("X looks perfect.
  Now on to Y") - the next instruction is already queued.

Pre-handoff visual checklist (every UI-affecting change, EVERY variant):

  [ ] first character of every line intact (no `ctrl` -> `trl` losses)
  [ ] group headers adjacent to their groups; separator blanks exactly N
  [ ] every active column draws through the last content row; no stale
      fragment anywhere (masks must cover full width where needed)
  [ ] panels/frames never touched: content stops one row above the border
  [ ] no wrap artifacts (long string leaking into another column or row)
  [ ] page indicators agree with the real page count; paging cadence sane
  [ ] dumps raw and unfiltered for every mode, not only the changed one

## 9. Overnight incident collection (2026-12-27/28) - house rules

Gate language; every rule traces to a verified incident from one merge night.
These join the §3 gates and override any older assumption they touch.

1. **@parm* registers do NOT survive farjump/trampoline boundaries.** Shield
   or reload them at the boundary, or design the tail jump-independent.
   Extended past @parm1 to every parm word including @parm2 paths: parm
   conventions are NOT uniform across same-family routines - verify each
   callee's input registers against its source, never assume.
   (Provenance: Lane B dirtyrow §7 L1; Lane C stage-2b slotsDirty recon,
   which produced the convention-table discipline.)
2. **Exit codes lie; grep the build log.** build.sh skips failed modes and
   still exits 0, and stale ROMs then invalidate probes silently. Detector:
   grep 'Skipping'/'Error' lines in the log, never trust status alone -
   including the arbitrarily-named-worktree variant, where assemble.sh's
   mount contract (BUILD_DIR/../.. mapped to /workspace, hardcoded
   stevie + spectra2 names) breaks on unexpected parent names, every
   container lookup fails, and ALL modes skip with EXIT=0.
   (Lane B documented the mask; orchestrator hit the newest variant twice.)
3. **Build worktrees MUST sit at <parent>/stevie with sibling
   <parent>/spectra2.** Docker maps BUILD_DIR/../.. and hardcodes both
   names; any other layout assembles against missing sources.
   (Proven by failed repair attempts on the night.)
4. **Stub geometry: relocated/new lean-jmp stub blocks go IMMEDIATELY AFTER
   their matching helper record**, never interleaved into a group tail - the
   bare-jmp ±0x8a/±0x80 range trap. Generated-stub placement follows registry
   block order, so 'helper bankN' adjacency matters IN THE REGISTRY too.
   (Cost two build rounds on Lane C's rebalance.)
5. **Cross-worktree output leakage is real.** After ANY docker/toolchain
   build anywhere, `git -C <main-checkout> status --short -- build/` MUST
   come back empty, and it joins every gate report. Pin explicit mount
   roots; never trust cwd defaults near multi-worktree repos. (One defaulted
   mount/cwd wrote 32 stray artifacts into main; forensics closed via the
   preserved build log.)
6. **Docker dangles relative symlinks and refuses /tmp bind sources.**
   Sibling repos (spectra2 et al.) need REAL rsync copies inside worktrees,
   never links; prefer ~/github-anchored paths for anything docker-built.
   (Two failed builds proved it before the copy convention landed.)
7. **Resolver-first ordering for merge repairs.** Hand-resolve the
   source-of-truth files (registries, hosts) BEFORE any blanket
   --theirs/--ours sweep or regeneration, and ASSERT resolver outputs exist
   (grep for the new records) before building. (The #127 repair clobbered
   its own resolved registry with a premature sweep; the Unknown-symbol
   canary caught it before anything shipped.)
8. **Falsification-verified regression standard:** prove a test FAILS for
   the documented reason (force the defect path) before proving it passes;
   extends to merge-repair smoke expectations where applicable.
   (Named standard from Lane B's P1-a repro set.)

## 10. Growth log (append dated entries; never rewrite above)

- 2026-12-27 (session: §34/§35): created after phase-1 split (11 files)
  and phase-2 (16 family files) + dirty.list compaction. Case studies:
  WIP §32 (corridor fix incl. reseed bounded-scan rescue), §34 (split
  method v1), §35 (splits v2 + compaction + xpym2m/tmp3 catch).
- 2026-12-27 (session: help-dialog propagation): `data.help.<mode>.asm`
  format cracked and two renderer landmines mapped. Page index row =
  (pointer, display-count, padding, cutover word); `putlst` walks a
  length-prefixed stream where each `stri` is one entry AND each box-header
  block (`byte NN` length introducer + pad rows + `text`) is one entry, so
  the count field must equal stri-count + text-count: overcount spills the
  next page's bytes onto screen (the `rites` garbage), undercount truncates.
  Landmine 2: adding/moving entries inside a 24-row or 48-row page can make
  the draw path emit one mangled or doubled string (deterministic per ROM
  bytes, survives reopen, independent of counts) - streams verified
  byte-perfect via listing hex-walk while the screen still lied. Policy that
  shipped: full mirror only in modes verifying clean (3080, 6080); elsewhere
  in-place rewords only, baseline entry order kept. Verify every mode/page
  with an emulator dump probe (ctrl-h, SPACE xN, machine.dump()), never by
  eyeballing source alone. Cutover-row bottom fragment ('rite files') on
  2480 predates all of this and is accepted as-is.
- 2026-12-27 (follow-up, 24x80 layout): `dialog.help.content.clear` does not
  reach the bottom content row in 24-row mode, so a page whose list stops one
  row short keeps stale pixels from the previous page there (the `rite files`
  ghost). Data-side rule: every page's display-count must end its list exactly
  on the last content row so fresh text overwrites the stale band; also never
  ship a zero-length `stri ''` tail - putlst treats it as early-exit, which
  silently drops everything after it (that was hiding the license banner on
  24x80 page 3). Verified by dumping all pages of all four modes.
- 2026-12-27 (follow-up 2, 24x80 rebalance): final landing rules for help
  data on 24-row screens - every column must draw through the last content
  row (row 15) or the uncleared bottom band shows stale pixels from the
  previous page; spacer `stri ' '` entries double as masks so any column can
  be padded to exact row coverage; display-count = stri + text-block entries,
  set exactly. A literal two-column split of page 3 kept corrupting its
  second drawn entry (truncated or displaced strings) across five layouts -
  still unexplained, renderer-level, single column stayed stable over ~6
  builds; if ever revisited, root-cause putlst/xutst0 first. Verification
  trap that cost an hour: machine.dump() right-aligns row numbers, so rows
  >= 10 have NO leading space - anchor screen greps with ^\s*\d+ or you
  silently lose the bottom half and misread "truncation" that never happened.
- 2026-12-27 (follow-up 3, row-shift trick): when a 24x80 help page needs one
  more row than its columns offer, shift the whole content block up one row
  instead of dropping entries: dialog.help.content's cursor origin becomes
  `.ifeq vdpmode, 2480` byte 1,0 else byte 2,0 (size-neutral, tall modes keep
  their verified layout). Columns then hold 15 entries (rows 1-15); every
  group tail gets an 80-space `stri` mask so the last row clears full-width
  (narrow spacers only clear cols 0-36 and leave stale pixels right of them).
  Page display-counts must be recomputed per page after such reshuffles
  (entries = stri + text blocks; cutover word stays at the switch row).
- 2026-12-27 (follow-up 4, the phantom desync): hours were lost believing a
  renderer flaw when the real fault was self-inflicted: an index-based line
  surgery had overwritten the File-picker header block (`byte` pads + `text`)
  with two blanks, orphaning its length introducer and misparsing every later
  entry into chained garbage on screen. Rules born from it: after any
  structural edit, diff the file against git HEAD and confirm every
  text-block introducer/pad pairing survived; never reuse indices computed
  before a deletion; and pick corruption-detector tokens that cannot match
  intact strings ('trl e' matched healthy 'ctrl e' for an hour).
- 2026-12-27 (follow-up 5, suspect your own tooling first): the 48x80 "phantom
  renderer desync" of this session was a bug in the helper script that syncs
  display-counts: it counted entries from the page-1 label through END OF FILE
  on multi-page files and wrote the inflated total into the index table, which
  putlst then spilled as garbage. Per-page gates MUST reset at every
  `dialog.help.data.pageN:` label. Before blaming putlst/xutst0/emulator for
  one-character losses or chained strings after a data edit, re-verify the
  assembled index words (pointer/count/pad/cutover) in build/list hexdump.
- 2026-12-27 (session: save-then-activate crash, WIP §36): two traps worth
  carrying. (1) A stale FCB field can turn a bitmap marker loop into a
  negative-index scribble over the resident struct - range-guard every
  index-from-field helper (mark/markresv now skip out-of-pool ranges), and in
  rebuild prefer fallback-to-known-good extents over trusting one word.
  (2) `sams.pool.count` is a derived EQU expression: symbolAddress() resolves
  it to garbage, so "corrupted pool count" readings were phantom; read stored
  words directly (`sams.pool.bitmap - 2` for free.cnt). Byte-level
  before/after memory diffs fingerprint writers far better than word peeks:
  the contiguous 0x02 run starting at >a600 named markresv instantly.
- 2026-12-27 (session: §36 fix, assembler take-3): three self-inflicted build
  errors worth memorising because each has a house rule behind it: (1) clamp
  conditions after `c a,b` must be re-derived per condition - the end-clamp
  wanted `jlt` against `c last-1,end` and shipped as `jgt` twice, which
  clamped EVERY normal range and starved the pool (53/53 passed only because
  the failed build left a stale image - ALWAYS recount build errors before
  trusting test results); (2) bare local labels (`_ma:`) uppercase into one
  shared symbol across helpers (Duplicate symbol) - bank-private labels get
  fully-qualified unique names; (3) the classic bare `b label` register
  branch again. Fix sequence ended green: guards clamp into the pool +
  post-clamp inversion check, fallback removed after A/B isolation.
- 2026-12-28 (session: overnight trap consolidation): §9 added from the
  2026-12-27/28 merge-night incident collection - eight house rules with
  per-rule provenance. Growth log renumbered §9 -> §10 so it stays the
  bottom-most section, per this file's structure rule. Branch
  docs-skill-traps, docs-only.
- 2026-12-28/29 (session: four-lane marathon - picker size cap, gutter-aware
  dump, catalog-dialog removal, unsaved-dialog enrichment + two planning docs):
  trap-pack additions, all measured tonight.
  (1) MOVB high-half struck THREE lanes in one night: `li tmp,>XX` then `movb`
  stores the HIGH half (garbage); it voided five of six debug markers in one
  lane and cost hours of misreading others' code. Rule: `sla 8` first for small
  constants, or MSB-aligned constant forms (>XX00). Related: negative immediates
  are INVALID (`sla tmp,-8` fails assembly).
  (2) Build-detector correction (extends §9.2): grep RAW signatures
  'Unknown symbol|*****|Errors? found|Skipping to next mode|DRIFT' - "Skipping
  to next mode" is ALWAYS fatal while "Skipping copy to /Volumes/FINALGROM" is
  ALWAYS benign; harvest RAW log sections around build completions, not filtered
  summaries (one round's 'Errors found.' lines were visible in the log while the
  report pipeline displayed only rc-lines). Echo git/tool command outputs inline:
  an aborted checkout ("Aborting", easy to miss behind echoes) let verification
  run against the WRONG tip until a rev-parse guard caught it.
  (3) Attestation discipline - TWO ghosts in one night: a string-template hunk
  lost between belief and commit (source could no longer assemble while suites
  stayed green because they ran against stale committed artifacts), and a comment
  rewrite claimed in a commit message but absent from the diff. Rules: before
  push, verify claims against COMMITTED BLOBS (`git show HEAD:file | grep -c`),
  never working-tree belief; recovery pattern for lost source hunks: COMMITTED
  LISTINGS PRESERVE PRE-COMMIT SOURCE BYTES (a stria block was restored
  byte-exact from build/list/stevie_b3.lst lines ~0209-0215).
  (4) Artifact determinism criterion: mode images embed a small build stamp
  (~4-6 bytes at fixed offsets; the concat image carries an ASCII timestamp in
  bank-e ~1830-1834 plus one correlated word) => cross-build reproducibility
  checks are cmp-diff-count-small AND equal-size ("stamp-class"), NEVER md5
  equality; regenerated listings carry BUILD: header churn.
  (5) Zero-test idiom: `c reg,0` measurably misreported the zero flag at three
  sites in one image (js99er instability - JEQ and JNE both behaved as unequal);
  use the documented `ci reg,0` where suites validate it; per-row sites KEPT the
  C form because CI there regressed the dirtyrow scrolled-view case - mixed
  forms intentional, evidence-commented per site.
  (6) `xvputb` takes tmp0/tmp1 with a plain `bl` (data operands corrupt control
  flow).
  (7) rambuf tenant greps must try WHITESPACE VARIANTS (`data rambuf + 64` forms
  defeat naive patterns - pane.cmdb.draw counterexamples beat the original
  tenant-map grep); rambuf refill zones (>1717-pattern around +40..+78) blind
  RAM traces during bursts - trace artifacts mimic data corruption.
  (8) node --test launcher parents show 0% CPU while worker children burn >100%
  and stdout buffers until close => empty redirect logs mid-run are NORMAL;
  inspect WORKER children before declaring anything stuck. Timing-pin suites
  (kbd-timing) destabilize under multi-lane CPU contention; known-failing sets
  exist on pristine dev - reproduce-on-baseline before blaming your diff.
  (9) key.uc.* keymap entries are PLAIN CHARACTER codes (>46='F'), not modifiers;
  harness ctrl-letter != key.uc.letter; working menu-raise precedent: esc -> f
  -> n through the live dispatcher.
- 2026-12-29 (session: review & verification protocol collection - the
  adversarial layer caught three real defects that fully-green suites had
  blessed): (A) Review-checklist additions: parm-word lifecycle across bank
  boundaries (who stages/consumes/restages/zeroes what, when - a dead
  ruler-shift was an entry-time `clr @parm3` wiping a bank-4-staged word);
  test SNAPSHOT TIMING (a capture taken after the structural event that clears
  the compared state = vacuous equality; pin state immediately before capture -
  the gutterdump ruler case shipped green-but-vacuous until de-vacuumised);
  enumeration counts in prose (a FOURTH fb.vdpdump caller existed:
  pane.vdpdump.asm:117 - 'three callers' claims need exhaustive greps).
  (B) Bug RE-INJECTION PROOF: after strengthening a suite, temporarily re-inject
  the fixed defect - the suite must fail EXACTLY the targeted cases (measured:
  pass 4/fail 2 -> restore -> 6/6). Cheapest available proof of class-catching,
  not instance-catching.
  (C) INERT-PAD BISECTION for suspected regressions: when a +4B layout pad on
  the baseline hook flips a verdict with zero semantic change, the failure rides
  a NON-SEMANTIC channel (emulator phase/layout luck) exposing a latent race -
  document as known-deviation with interleaved same-machine A/B pairs under
  stated load; pads stay EVIDENCE, never fixes (no layout voodoo).
  (D) WITNESS-POKE protocol for display-path forensics: deterministic FB pokes
  + parity-correct flag halves + slot-content asserts + settle frames beat
  screen-scraping for composite/dump debugging.
  (E) NEGATIVE-CLAIM FALSIFICATION DUTY (origin: a user's one-line challenge
  overturned a 235-line investigation's architectural verdict): before writing
  "X does not exist," search for the mechanism under OTHER NAMES/LAYERS and list
  the searches attempted in the doc. Case in point: stevie's editor buffer
  APPENDS-AND-REPOINTS on every packed edit (edb.line.pack.fb.asm: hipage.alloc
  fresh-frontier copy -> idx.entry.update repoint; in-file comment "the crunch
  only appends data and repoints the index") = de-facto line-granularity
  copy-on-write ALREADY EXISTS, invisible to a facility-name search. Anchor
  spot-checks validate citations; they never validate ABSENCES.
  (F) TEST HONESTY: assert observable reality, not aspirational contracts -
  honest-contract pins (bounds + structure + named follow-up with repro recipe)
  beat false precision on fixtures with known divergence; strengthen to exact
  bytes only when fixture determinism AND hazard closure are both proven,
  probe-measuring every constant before hardcoding.
  (G) Delegation hygiene: subagent workflow runs need the EXPLICIT {agent:'...'}
  field (name-as-key races the resolver -> spawn failures); project agent configs
  (implementer, reviewer) reference an unknown local/Qwen4-35B-A3B -> every
  dispatch carries an explicit model override until the configs are fixed;
  planning-doc base routing: check origin/dev merge status FIRST; docs-only
  branches skip builds entirely. Branch skill-growth-log-1229, docs-only.
- 2026-12-31 (session: night-batch peer-C docs lane - harness frame-timeout
  lesson + pin taxonomy, two items): (1) HARNESS WAITS COUNT FRAMES, NOT
  SECONDS. machine.waitFor/waitForText advance emulated VDP/GPU frames until
  the predicate holds - "No wall-clock time is involved" (machine.cjs header) -
  and the failure is literally `Timed out after ${timeout} frames waiting for`
  with a DEFAULT timeout of 600 (tests/harness/machine.cjs:160-166). Large
  frame budgets are FINE from a cold boot (the picker's {timeout:180000} idiom,
  tests/cases/picker.test.cjs:160) but TOXIC post-flow: measured incident - a
  60000-frame browser wait burned ~245 s at 3080 until NODE ITSELF cancelled
  the test file through an event-loop-drain abort (the runner's close: "Promise
  resolution is still pending but the event loop has already resolved", TAP
  cancelled 1; quoted from the incident record - MORNING-DIGEST FINDINGS
  ROUTED item 3 - not re-measured here). tests/run.sh carries NO timeout
  machinery (grepped), so nothing catches an oversized wait earlier. Rule of
  thumb: keep waits <= ~600 frames (the harness default embodies it) OR use
  real-time-bounded settles in transplant contexts. (Provenance: night batch
  2026-12-31, pin-lane outcome-coverage incident.) (2) PIN TAXONOMY (same
  audit's housekeeping note): STRUCTURAL pins that READ documented workspace
  addresses - check_structs-guarded field offsets, symbolAddress() preconditions
  like #179's FILES-cap read (loadbuf-targeting.test.cjs), the favorites /
  history selection-word peeks (favorites.test.cjs, committed) - are NOT
  memory-poke violations; the user-producible-states law (shipping skill §9)
  binds WRITES fabricating conditions the UI cannot reach, not reads of the
  layout the product itself documents. Branch docs-skill-night-lessons,
  docs-only.
