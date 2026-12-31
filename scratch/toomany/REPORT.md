# Table-exhaustion orphan reclaim — lane report (owner item 3)

Branch: `fix-toomany-reclaim` (base: origin/dev @ 96bae818, post-#167).
Scope: reclaim IN_USE-but-bufferless FCB slots ("orphans"/ghosts) when the
open-file table is exhausted, BEFORE the fail.noslot routing decision; retry
the allocation once; honest routing preserved when nothing is reclaimable.

## 1. The orphan signature (chosen + why it cannot match a live slot)

A slot i below `edb.table.limit` is a GHOST only when ALL of these hold
(`_edb.file.reclaim`, src/modules/edb.file.open.asm:448):

| # | Condition | Why a live slot can never satisfy it |
|---|-----------|--------------------------------------|
| 1 | `state == >ffff` (in use) | Free slots carry state 0; the scan skips them (nothing to reclaim, nothing to free). |
| 2 | `i != 0` | Slot 0 is the boot/Q4 seed: it owns the pool's seed runs (>40/>20 seeded by sams.pool.init / `_edb.table.enter`) and the Q4 reuse path keys on it (`edb.file.prepare` step 3). Reclaim never touches it — unconditional exclusion, belt above the braces. |
| 3 | inline name length byte == 0 (`slot + edb.fcb.edb + (edb.filename - edb.struct)`) | This is the codebase's OWN "unsaved New file" equivalence: the buffer-list panel renders an empty inline name as txt.newfile (dialog.loadbuf.panel.asm:200), and edb.init / `_fh.file.read.edb.abort.name` / edb.file.reseed each clear exactly this byte so dedupe never matches. Every SUCCESSFULLY opened buffer carries its staged real name here once snapshotted (fm.loadfile stages "Change filename" before the read; edb.file.loaddone snapshots the resident), so any loaded/named/live buffer fails this test. |
| 4 | snapshot `edb.dirty == 0` | Separates a failed-load ghost from a buffer carrying UNSAVED edits (a parked edited New file also shows the empty name). Prepare clears edb.dirty before its snapshot and an interrupted load never sets it, so genuine ghosts pass; anything the user typed is protected. Pinned by test (4) (typed-into phantom stays ambiguous → not freed → worst case = today). |
| 5 | `txstart != 0 && ixstart != 0` | Every in-use non-seed slot below the cap was carved by prepare (records written at carve time) before anything around it could fail; a zero run record means an unexplained image. Ambiguous by definition → left untouched (also protects close() from ever being handed garbage extents: sams.pool.free indexes the bitmap by start-page, so a bogus start would be a wild free). |

Release primitive: `edb.file.close` (@parm1 = slot) — the SAME machinery
#162's loader rollback uses (aa002d7b), same safety pedigree:
- case A (inactive ghost): frees the FCB union extents + releases the slot;
- case B (ACTIVE ghost — the shape an interrupted load leaves: prepare
  activated it, nothing since deactivated it): activates a successor FIRST,
  then frees/releases — exactly what #162's gated rollback does with the
  abandoned slot today;
- case C (last slot → reseed): unreachable at the door except the degenerate
  FILES=1 walk, where slot 0's exclusion already stops the scan (documented
  in the helper banner; even if reached, it keeps the slot and the retry
  honestly fails).
Pages an earlier partial free already returned are re-freed safely:
`sams.pool.free` counts only marked bytes (idempotent) — the pedigree #162
ships with (freecnt ledger proven exact by the new suite + samsgc anchors).

Worst-case analysis: zero ghosts → no retry → routing byte-identical to
today. Ambiguous candidate → skipped → same. Wrong-free class → excluded by
conditions 2–5 above plus close's own state re-check (`edb.file.close`
verifies state==>ffff before acting).

## 2. Where reclaim sits in the flow

- Caller door: `_edb.file.prepare.newslot` — src/modules/edb.file.open.asm:341.
  After `edb.table.alloc` returns >ffff (table exhausted): call
  `_edb.file.reclaim` (:363), test the freed count (:364-366), ONE retry of
  `edb.table.alloc` (:367-370), success continues into the shared carve tail
  (`_edb.file.prepare.newslot.ok`); otherwise `_edb.file.prepare.noghost`
  (:371) falls into the UNCHANGED `b @_edb.file.prepare.fail.noslot`.
- Helper: `_edb.file.reclaim` — edb.file.open.asm:448-518 (banner :377+,
  scan loop :455, release via close, done/report :508). Private, bank-8,
  called `bl` within prepare's `.pushregs 4` frame; stack balanced;
  descriptor frame untouched.
- The #153 seam (`_edb.file.prepare.fail.noslot`, edb.file.carve.asm:273) is
  BYTE-IDENTICAL — reclaim runs strictly before it, and the error-stay /
  fresh-raise / same-slot-takeover semantics are untouched (takeover never
  reaches edb.table.alloc at all).

Producer note (verified, not lore): the reachable orphan producer on current
dev is the FCTN-4-interrupt legacy abort path — `fh.file.read.edb`'s
per-record keyboard check sets workmode=id.file.interrupt (>ffff), and #162's
rollback gate deliberately excludes it ("keeps today's exact behavior by
scope ruling"), leaving the prepared slot IN USE with its cleared identity.
Measured directly: fh.workmode => ffff after the takeover+hold sequence
(scratch probe), slot state/name/runs exactly the Phase-0 §3.6 shape.

## 3. Vector / registry delta

Zero NEW cross-bank calls and zero new vector slots:
- reclaim is a bank-8 private label; `edb.file.close` is called intra-bank
  (its vec.21 registration predates this lane, used by #162 from bank 2);
- bank 8 had 188 B spare vs a ~234 B net addition → overflow by exactly 20 B
  (measured: end >7F9C vs guard >7F88). Per house rules ("RELOCATE a small
  neighbor rather than overflow") and the 38adb121 precedent (pane.cursor.blink
 /hide bank 6→9 for a 2-byte overflow), `fb.get.nonblank` moved bank 8 → bank 9:
  self-contained (only calls the RAM-resident fb.calc.pointer /
  edb.line.getlength2), no bank-8 module calls it locally, single consumer
  (bank-1 keymap action edk.fb.mod) through its generated stub.
- Registry: bank8 slot 23 → TRAP (kept for ladder stability), bank9 slot 17
  (first TRAP-padding slot) → fb.get.nonblank, consumer stub record retargeted
  (lean form=bindirect kept — the B-range-safe form). Registry header-count comments
  left UNTOUCHED per the lane boundary (deferred tidy-up owns them).
  `gen_vectors.py generate` + `check`: PASS (src matches registry).
- idx.insert.asm's `li tmp1,vec.23` is RESIDENT code farjumping to BANK 6's
  slot 23 (sams.idx.shift.up) — unrelated to bank 8's vec.23; verified.

## 4. Headroom deltas (touched banks; listing-end based, same method as build.sh)

| Bank | HEAD end | now end | spare HEAD → now | Note |
|------|----------|---------|------------------|------|
| 8    | >7ECC (188 B spare) | >7F42 | 188 → **70** | reclaim ≈ +234 B gross, fb.get.nonblank ≈ −116 B out |
| 9    | >717C (3596 B spare) | >71D6 | 3596 → **3506** | received the mover (+90 B) |
| 1    | >7F5E | >7F5E | unchanged | stub retarget is size-neutral (verified byte-equal end) |

Guards untouched (never lifted). Banks 1/2/3/6/7 keep their pre-existing LOW
flags — this lane did not touch their code. Mid-work measurement detail: the
overflow was first measured at exactly 20 B by temporarily raising the b8
guard for one diagnostic assemble (reverted immediately; the layout checker
refuses guard moves — `LAYOUT: bank guard is >7fff but the main vector table
starts at >7f88`).

## 5. Red-green evidence

RED (pre-reclaim tree, `scratch/toomany/probe-orphan.cjs`, 4 consecutive
runs incl. the committed-suite era): FILES=3 fixture; fill ALPHA/BETA/GAMMA;
FCTN/B → digit 3 → confirm ENTER (same-slot takeover of GAMMA) with FCTN-4
held across BIGLOAD (400 records):
- slot 2 left IN USE, name '', dirty 0, carve held (txstart=>25, ixstart=>ee),
  freecnt drained-relative (196 with the hostage carve still marked);
- fh.workmode => ffff (id.file.interrupt) proves the legacy abort path;
- next plain open (EPSILON) REFUSED into the "Load into buffer" prompt
  ("prompt up: true / epsilon loaded: false") despite 2 real files < cap 3 —
  the ghost-full contradiction, reproduced through public behaviour only.

GREEN (same sequence, post-reclaim): the door scans, releases the ghost via
close (case B: successor ALPHA activated first), retries once; EPSILON loads
into the reclaimed slot 2 (top line + white-box name DSK1.EPSILON), count
stable at cap, freecnt restores EXACTLY to the pre-attempt value, ALPHA/BETA
untouched, no prompt/error-stay surface, buffer editable, no crash.

Committed green contract: tests/cases/toomanyreclaim.test.cjs (4 tests;
white-box reads only — every state produced through keystrokes + disk
fixture; the ghost-presence preconditions fail loudly if the producer stops
producing, structurally pinning the red shape).

## 6. Test matrix (×3 VDP modes, final binaries)

Suites: toomanyreclaim (new, 4) + anchors multifile (57) + loadbuf (15) +
samsgc (5) + srchpersist (5) + errpane (8 declared; anchor says 7/7 — see
surprises) + quitdialog (9) = 103 declarations.

| Mode | Result | Notes |
|------|--------|-------|
| 3080 | 103/103 pass, 0 fail, 0 skip | re-run sanity on final binaries: 19/19 (new + loadbuf) |
| 2480 | 103/103 pass, 0 fail, 0 skip | |
| 6080 | 101 pass + 2 skip, 0 fail | the 2 skips are the DOCUMENTED multifile mode-skips (cursor-position + buffer-dialog-refresh, WIP §26.6) — L499-area tests present and passing in 2480/3080 |
| kbd-timing @3080 | 6 pass, 2 fail — PRE-EXISTING | the two documented drop-pins (short taps 18/21, fast typing 16/21) fail IDENTICALLY on unmodified HEAD (stash → rebuild → rerun: same 2, same landed-text diffs). Isolated re-runs before AND after the baseline check; a sibling lane was running emulator probes concurrently during the session. Not caused by this lane (no keyboard-path code touched; bank-1 stub retarget is size-neutral). |

Builds: `bash build/build.sh 2480 3080 6080` ×3 sessions — exit 0; zero
error-pattern hits ('.error|aborted|unsupported|file not found', case-
insensitive); zero 'Skipping to next mode'; fresh 131072-B composites ×3;
`gen_vectors.py check` PASS each time.

## 7. Interactions considered and rejected

- **#153 routing (fail.noslot / loadbuf hand-off / error-stay / same-slot
  takeover):** rejected touching it — the seam is byte-identical; reclaim is
  strictly upstream of it. Takeover paths never reach edb.table.alloc, so
  their deliberate same-slot semantics cannot regress. The routed picker's
  auto-retry DOES benefit when ghosts exist (honest completion instead of
  error-stay) — that is the intended improvement, pinned compatible by the
  healthy-exhaustion control (test 2) + the full loadbuf anchor suite (15/15 ×3).
- **C3/GC gating (sams.gc.compact):** NOT wired into the exhaustion path per
  the task (compaction addresses CONTIGUITY, not leakage; #167 owns that
  trigger). samsgc dormancy/trigger-discipline pins all green ×3 — reclaim
  perturbs none of them.
- **#162 rollback gates:** deliberately NOT widened (the FCTN-4 scope ruling
  lives there; the orchestrator/owner owns it). Reclaim handles the leftover
  at the door instead — complementary, not duplicating: rollback prevents
  most orphans at the source; reclaim mops up what the gates preserve.
- **'Index full.' door (fail.out, SAMS-pool exhaustion):** out of scope by
  design (different failure class, #153 comment says so explicitly). Ghosts
  DO drain the pool too, so a future lane could hang the same scan off
  fail.out — noted, not done (scope discipline).
- **txt.err.toomany:** still zero references (dead string, resident string
  RAM full — kept per #153). Untouched; no data.dialogs.asm changes anywhere
  in this lane.
- **Insert/append flows:** no slot allocation (they read into the host
  buffer) → unaffected by construction.
- **Reclaim of the ACTIVE ghost:** allowed via close case B, following #162's
  own rollback (which closes the active abandoned slot). Considered excluding
  active slots entirely (more conservative) — rejected because the primary
  producer leaves the ghost ACTIVE at door time (prepare activated it; nothing
  deactivates), so an active exclusion would make the headline scenario
  unfixable while #162's precedent blesses the close-of-active shape.
- **Typed-into phantom (dirty ghost):** product decision embedded in the
  signature — NOT reclaimed (ambiguity → worst case = today). Rationale: the
  user's keystrokes after an interrupt are unsaved content in that buffer's
  runs; freeing them is the forbidden wrong-free class. Pinned by test 4.
- **New cross-bank vector for the helper (bank 9 home):** rejected — bank 8
  is the natural home (all FCB-table machinery + #153's seam comments anchor
  table logic there); the house-rule relocation of a dead-weight neighbor was
  cheaper in risk than minting a new cross-bank call path.

## 8. Surprises

1. The requested worktree path already existed as a CLEAN worktree of the
   fully-merged `fix-toomany-slot-route` lane (HEAD ancestor of origin/dev).
   Reused it by checking out `fix-toomany-reclaim` in place — nothing removed.
2. Bank headroom numbers in the task brief were stale for bank 6 (~44 B is
   correct per build.sh; bank_report.py disagrees — build.sh listings are
   authoritative). Bank 8's real spare was 188 B, not enough — hence the
   relocation the brief anticipated.
3. During the session origin/dev advanced by 2 commits (PR #168, docs/captures
   regen — the other worker's lane). No overlap with this lane's files; the
   branch was NOT rebased/pulled (upstream ops belong to the orchestrator).
4. js99er's console log showed "400 records read." for the interrupted
   BIGLOAD — initially confusing; the workmode=>ffff measurement plus the
   cleared-identity end state prove the early legacy abort regardless (the
   log line is the emulator's operation summary, not Stevie's read loop).
5. errpane declares 8 top-level tests (anchor text says 7/7); all 8 ran and
   passed in every mode — counted as green, flagged here for the record.
6. The kbd-timing drop-pin reds pre-date this lane (proven on stashed HEAD);
   worth the orchestrator knowing they are environment/machine-sensitive on
   this host right now, not a regression signal.

## 9. Artifacts choice

Rebuild-and-commit alignment (like the recent PRs): source+tests land in
their logical commits; a final `chore(artifacts)` commit aligns the committed
composites/listings/binaries with the sources (build-info timestamp strings
included, as prior alignment commits did). Stated for the orchestrator: if
the house prefers artifacts unstaged, the last commit drops cleanly
(`git reset HEAD~1` keeping the tree).