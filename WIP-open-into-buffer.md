# WIP — open a file into a specific buffer (target-slot load)

Status: **STAGE 1 LANDED — R+D+S PUSHED (tip 7520515b); STARTING STAGE 2
FROM THE §6 SKETCH.** Rebalance executed & measured (b2 spare 4→476 post-R,
→392 post-S with the 84 B wrapper; b3 906→416; b1 byte-identical);
wrapper commit S gates green on baseline-equal suite ×4. Stage
0 complete (probes resolved, baseline green modulo the recorded pre-existing
4880 failure, rulings logged). All four design decisions are settled (user, planning
session): entry point = **Option B post-pick prompt with a skip rule**
(skip-rule reading **ruled APPROVED** by the orchestrator, §6), occupied
slot = **confirm-replace via the close flow** (corrected to the shipped
two-answer confirm, §5/D2), duplicates = **honor the target**, scope =
**Open only**. Stage-0 baseline: 3080 green 193/193; the four-mode sweep
was running at commit time (§7). Next: stage 1 (core pass-through). Companion
docs: `WIP-multi-file-buffer.md` (the multi-file machine, §12.5 open flow,
§15 target-slot carve), `WIP-harmonize-file-handling.md` (the fh.file tiers).

## 1. Goal

Let the user open a disk file into a **chosen editor buffer (slot)** instead
of the slot the open flow picks automatically. Today every open path lands
in "whatever slot the allocator chose"; the buffer-list dialog, the Ctrl+digit
chords and the status-line tag made slot numbers stable user-visible
references (WIP §11.22/§14/§15, decision Q10) — but no flow lets a file be
*loaded into* a numbered buffer.

Out of scope (v1): Insert/Append (they create no buffer — §6 scope note),
favorites/resume prompts (stay auto), moving/closing/replacing beyond the
confirm-replace, changing the default (untargeted) allocation policy.

## 2. Current state — how the buffer is picked (verified against source)

All open paths converge on `fm.loadfile` (bank 2): command-line "Open"
(`edk.act.cmdb.load`), file browser (`edk.act.fb.load.file`), boot resume
(`fm.resume`), favorites (`dialog.fav`). Every one of them leaves `@parm2`
undefined, and `fm.loadfile` **forces `@parm2 = >ffff` ("no target")** before
calling `edb.file.prepare` (bank 8, vec.7).

`edb.file.prepare` (`edb.file.open.asm`) then runs:

```
0z  read + validate the target request from @parm2 (>ffff or >= limit ->
    none); stash it on the stack (later calls clobber the parm word)
0   flush the uncommitted framebuffer row into the text run
1   snapshot the outgoing buffer into its FCB slot (edits preserved)
1b  rebuild the SAMS pool bitmap
1c  target given (0..limit-1)? --yes--> claim THAT slot (_edb.file.claim)
    |                                 -> shared carve tail. BUT today this
    |                                 path only ever creates an EMPTY NEW
    |                                 FILE - the descriptor is ignored.
    |                                 (WIP §15 Shape A: Ctrl+digit chords
    |                                 edk.act.buf.jump, buffer-dialog
    |                                 digit/ENTER on a free slot)
    no
2   DEDUPE (_edb.file.find, edb.file.lookup.asm): case-insensitive scan of
    in-use slots; already open -> edb.file.activate switches to it, return
    >ffff, fm.loadfile skips the load (+ history add). Exception 1: no new
    buffer is created.
3   Q4 REUSE: active slot 0 holds an untouched "[New file]" and is the only
    slot -> reuse slot 0's boot runs. Exception 2.
4   otherwise edb.table.alloc (edb.table.asm): walk slots 0..limit-1, take
    the FIRST state==0 slot  <- the "next free buffer"
then the shared carve tail (edb.file.carve.asm): text run (1 page + the
edb.text.resv growth corridor, degrading under pressure) + 1-page index run
from the pool top, FCB record, >b000/>c000 window map, zero both runs,
tv.reset, snapshot + activate, bitmap rebuild, fh.sams.hipage resync;
return the slot index in @outparm1.
```

Back in `fm.loadfile`: `@outparm1 <= >fffd` -> stage the filename, reload the
colorscheme, `fh.file.read.edb` loads into the resident editor state (= the
carved slot), growing the text run per record. `>ffff` -> switched, skip.
`>fffe` -> prepare already showed "Too many files." / "Index full.".

Failure rolls back honestly: `_fh.file.read.edb.abort` frees the pages grown
above the base, clears the staged name back to `[New file]` (so dedupe never
latches onto an aborted slot) and restores the windows.

**Summary:** default open = lowest free slot, except dedupe (switch) and Q4
(reuse pristine slot 0). The assumption "loads into the next free buffer" is
correct for the default flow.

## 3. The key finding — the target machinery already exists

WIP §15 (Shape A) built exactly the missing pipe: `@parm2` carries a target
slot, the 0z prologue validates it, step 1c claims that exact slot
(`_edb.file.claim`) and jumps **by label** into the identical carve tail the
normal flow uses. The tail ends by activating the carved slot and returning
its index — which is precisely the state `fh.file.read.edb` needs to load
into it. Slot numbering is stable and user-visible (status-line tag, buffer
dialog, chords).

**The gap is narrow:**

1. `fm.loadfile` hard-codes `@parm2 => ffff` — no caller can send a target.
2. The 1c target path assumes "no descriptor / New file": nothing loads after
   it on that path (the chord/dialog callers stop after prepare). The carve
   tail itself is descriptor-agnostic, though — a targeted *load* is
   claim + carve + (caller) load, and the caller half already exists in
   `fm.loadfile`.
3. Claim-busy currently reports `txt.memfull.load` ("Index full.") — the
   wrong message for "slot occupied" (today unreachable: the callers gate on
   slot state first; a new UI path must keep that discipline or fix the
   message — see D2).

## 4. Core change (design — small on purpose)

- **`fm.loadfile` gains an optional target input — DECIDED SHAPE: a second
  entry, `fm.loadfile.slot`** (Shape A discipline: shared body by branch,
  no second copy of the algorithm; the §15 lesson). `fm.loadfile` stays
  byte-identical in behaviour (still forces `@parm2 => ffff`); the new
  entry repeats the two frame instructions (`.pushregs 2` / `.pushparms 8`),
  reads `@parm7` (the parm words all exist: `parm7 equ core1.top + 10`,
  equ.asm:180, and `pushparms 8` already saves/restores p1-p8),
  **canonicalises** it, stores `@parm2`, and branches into the fm.loadfile
  body at a label placed just after the old force line. Canonicalisation is
  NOT optional: existing callers leave `@parm7` holding stale garbage, and
  prepare's 0z validation accepts ANY word `< edb.table.limit` as a real
  slot (it only screens `>ffff` and `>= limit`) — the wrapper must map
  everything outside `0..limit-1` (plus explicit `>ffff`) to `>ffff` using
  the proven `c @edb.table.limit,tmp` + `jle` idiom (§15.2 bug 2), so a
  stale word can never hijack an untargeted open. Stage-2 callers reach the
  wrapper via a bank stub if they sit outside bank 2.
- **`edb.file.prepare`: no algorithmic change.** The target path already
  claims, carves, maps, resets, activates and returns the slot index;
  `fm.loadfile` then loads into it. Work here is contract/banner hygiene:
  the "no file loads into it - the slot keeps its [New file] identity"
  statement becomes conditional on the caller actually loading.
- **Claim-busy handling:** with D2 settled, the UI gates on slot state
  BEFORE calling (read the state word through the table window, carrying it
  on the stack across `_edb.table.exit` — the §15.2 bug-3 idiom), so
  fail.busy stays "cannot happen"; its message is still corrected to an
  honest "buffer in use" string as a backstop.
- **Cap checks** use the proven idiom `c @edb.table.limit,tmp` + `jle`
  (§15.2 bug 2: `S`/`CI` sign flags do not drive `JLE` reliably here).

Estimated size: tens of bytes in bank 2 (`fm.loadfile`) + string(s); the
heavy lifting is reused verbatim. Bank headroom is the usual constraint
(banks 1/2/4/7 tight — WIP §16/§19 records); prefer bank-8 placement + stub
for any new action code (the `edk.act.buf.jump` precedent).

## 5. Semantics decisions — ALL SETTLED

### D1 — dedupe policy: **HONOR THE TARGET, ALLOW DUPLICATES** (decided)

"Load into #3" means #3 even when the file already sits in #1 (the target
path skips dedupe today — that behaviour becomes the feature). Consequences,
documented not engineered-around:

- The buffer dialog lists two rows with the same name — visible, honest.
- The delete guard (`fm.delfile.guard`, Q3) names the FIRST matching slot;
  with duplicates it may name a different one than the user has in mind —
  acceptable for v1, noted here so nobody "fixes" it blind.
- Save All saves each slot under its own name (same file written twice) —
  harmless. History records per open.
- Normal (untargeted) opens keep today's dedupe untouched.

### D2 — occupied target slot: **CONFIRM-REPLACE VIA THE CLOSE FLOW** (decided)

The multi-file promise is "edits are preserved, not destroyed" (WIP §3.5) —
a targeted load never silently destroys a dirty buffer. One consistent rule
for clean and occupied:

| Target slot state | Behaviour                                                    |
|-------------------|--------------------------------------------------------------|
| free              | claim + carve + load (the enhancement proper)                |
| occupied          | confirm naming "#N FILENAME" (+ dirty marker) — **discard / cancel** (the two answers the close flow actually ships; see the correction below), then the targeted load proceeds on the freed slot; **cancel aborts the whole open** (nothing claimed, file never loaded, target dropped) |

Sequencing: confirm-replace = `edb.file.close(slot N)` (frees runs, releases
the slot, activates a remaining slot or reseeds a New file — cases B/C
already handled) -> slot N is genuinely free -> `_edb.file.claim` succeeds ->
normal prepare steps 0/1 flush+snapshot whatever is now active -> load. No
new confirmation machinery invented; the close core is bank-8 and live since
§11.21.

**Probe (a) — RESOLVED (stage 0, source walk of dialog.bufs.asm +
edb.file.close.asm).** Two findings, one a correction to this section's
first draft:

1. `edb.file.close` is a **prompt-free core** — @parm1 = slot, cases A/B/C
   (inactive / active-with-others / last-into-New-file), frees the union
   text extent + index run, bank-8 farjump slot 21, callable from anywhere
   through the established stubs. It lifts cleanly; no dialog coupling.
2. The confirm is **not a raisable routine** — it is inline key-state
   machinery in `dialog.bufs.key`: a `dialog.bufs.confirm` flag word set by
   F6 on a dirty slot (state read via `edb.file.slotsDirty`: >fffe free /
   0 clean / >ffff dirty), hint swapped to `txt.bufs.confirm`, list redrawn;
   while the flag is set F6 discards (`edb.file.close`), F9 cancels, every
   other key is swallowed; the flag clears on both outcomes and on dialog
   open. **And the shipped v1 confirm offers DISCARD/CANCEL only —
   "Save-and-close is deferred"** (verbatim comment at
   `dialog.bufs.key.close`). The earlier draft of D2 promised
   save/discard/cancel; that does not match what M2.4b shipped. Corrected
   decision: the new prompt dialog **replicates the micro-state-machine**
   (flag + hint swap + swallow rule + redraw — ~20 lines, the budgeted
   fallback is now the plan) with the same two answers, strings extended to
   name the slot and file; save-and-replace stays deferred exactly where
   save-and-close is deferred, so the promise is uniform across entry
   points. Users who want their edits keep them by cancelling, saving
   manually, and retrying — the same contract the buffer dialog gives today.

   Note the gate is deliberately STRICTER than bare F6-close: `key.close`
   closes a CLEAN slot without asking (`key.close.clean` -> straight to
   `edb.file.close`); the targeted-load gate confirms on ANY occupied slot
   (decision (a): one consistent rule), because a replace destroys the
   buffer's identity even when nothing was edited.

Bonus find for the gating code: `edb.file.slotsDirty` (bank-8 stub) already
answers free/clean/dirty per slot — the gate calls it instead of hand-
rolling table-window state reads (the idiom `dialog.bufs.key.apply`/
`.enter` use).

### D3 — entry point: **OPTION B — POST-PICK PROMPT** (decided, §6)

### Scope: **OPEN ONLY** (decided)

Insert/Append read a file at a line of the ACTIVE buffer and create no
buffer (WIP §3.6) — a "slot" has no meaning there; they stay untouched.
Favorites and boot-resume keep the auto flow (no prompt) in v1; they reach
`fm.loadfile` directly, bypassing the dialog, so the exclusion is structural,
not a gate to remember.

## 6. UI — OPTION B CHOSEN (record of the discussion)

Constraint stated by the user: **"All shortcut keys are already taken."**
Keymap audit (data.keymap.actions.asm) confirmed it for the dialogs
involved: `id.dialog.open` binds ENTER/FCTN E/X/SPACE/^K/^R (even F1 is
spoken for inside the filename field — the keymap comment explicitly avoids
a dialog-scope binding that would shadow it); `id.dialog.bufs` binds
digits/ENTER/F6/F9/FCTN E/X/SPACE. Option B needs **no global keymap
changes**: a fresh dialog ID owns the digits exclusively (the `dialog.goto`
precedent — digits-in-a-fresh-prompt are proven).

### The chosen flow

```
Open dialog (as today)          ENTER on a file (typed or browser-picked):
+-- Open file ------------+
| >DSK1.MYFILE           |      +-- Load into buffer --+
|  DSK1.PROG             |      | >A_                  |
|  DSK1.DATA *           |  --> |  0-9 = exact slot    |
+-- ENT E/X SPC ^K ^R ---+      |  A   = auto (today)  |
                                | ENT load  F9 cancel  |
                                +---------------------+
```

- **Choke point:** `edk.act.cmdb.load` (bound to `key.enter,
  id.dialog.open`) — the single place where the typed/browser-picked name is
  final. The trailing-`.` catalog trigger stays ahead of it, untouched.
  Browser navigation mirroring into the command line makes B robust against
  resync by construction (the prompt fires AFTER the pick) — the reason B
  beat the typed-token option A.
- **Input:** digit `1..9` -> buffer #1..#9 (slot 0..8); digit `0` -> buffer
  #10 (slot 9), mirroring the Ctrl+digit chord convention (Q10,
  `edk.act.buf.jump`); `A` or empty -> auto (today's behaviour). ENTER
  confirms, F9/ESC **aborts the open entirely** (nothing loaded).
- **Invalid digit past the FILES cap:** error message naming the cap, prompt
  stays up (no silent fallback to auto — a typed #7 with FILES=3 must not
  quietly become #1). Cap check via the `c @edb.table.limit,tmp` + `jle`
  idiom.
- **Numbering shown to the user is BUFFER numbers (#1..#10 = slots 0..9)**,
  consistent with the status-line tag and the buffer dialog — never raw
  slot indices.

### The skip rule (user refinement, recorded)

User: *"if all buffers are empty anyway (e.g. after a cold start without
RESUME) then it should just load into #1 and skip the load-into-buffer
dialog."*

**Mechanical rule (proposed implementation of that intent):** skip the
prompt exactly when the table is in the **boot-pristine state** — the Q4
precondition verbatim: `edb.tbl.count == 1` AND active slot is 0 AND
`!edb.dirty` AND `edb.filename.ptr == txt.newfile`. In that state the auto
flow deterministically reuses slot 0 = buffer #1, which is also the
prompt's default answer — the prompt would offer nothing. Gate reads only
resident words (no table window needed); place it in the new action ahead of
the prompt raise.

**Why strict and not the broader "every in-use slot is an untouched New
file":** consider a user who carves a New file into #3 (Ctrl+digit, §15 —
landed, tested) and THEN opens a file. Under the broad rule the prompt is
skipped and `edb.table.alloc` drops the file into the first FREE slot —
#2, neither #1 nor the carved #3 — silently ignoring the user's setup.
Under the strict rule (count==2 -> gate fails) the prompt appears and #3 is
pickable. The strict rule also degrades correctly everywhere else: after
RESUME (slot 0 holds a file -> prompt), after any carve or close-reseed
(count > 1 -> prompt), after closing everything back to pristine (-> skip,
auto #1, matching "all buffers are empty anyway").

**RULING (orchestrator 01a2b940, 2026-12-27): the strict reading is
APPROVED as written** — if every buffer is empty (the boot-pristine state
above), the open skips the prompt and loads into #1. Rationale on record:
nothing is loaded, so there is no unsaved-work or slot-clobber risk to
guard, and keeping the rule strict keeps the stage-2 UI minimal. The broad
"every in-use slot is untouched" variant (and its carved-#3 pitfall, above)
stay rejected. If the user objects later, the gate is a few instructions —
a small revert, recorded here so the decision survives review.

### Implementation sketch (stage-2 prep — read-only source walk, 2026-12-27; NO code until the §9 capacity ruling lands AND stage 1 is green — staging discipline)

Findings this sketch rests on, all verified in source:

- **Dialog ID must be < 100 and > 30.** equ.asm range comments: >= 100 hides
  the prompt and stops character buffering (§16 behavior); "> 30 means file
  catalog is unsupported" (no device chords). The prompt wants buffered
  digits and NO catalog chords. In use below 100: 10-15, 20, 25, 30, 35,
  36, 40, 50, 60, 70, 71, 72, 80. **Proposal: `id.dialog.loadbuf equ 61`**
  — adjacent to goto=60 (same "type a small value" family); do NOT reuse 37
  (vacated by bufs' §16 move — leave vacated IDs alone). Dispatch is
  per-ID keymap-driven; the existing gaps prove gaps safe.
- **FOUR binders share `edk.act.cmdb.load`** (data.keymap.actions.asm
  :393/475/492/508): id.dialog.open, id.dialog.cat (+ its directory-device
  variant), id.dialog.hist. Rebind **only id.dialog.open's** ENTER; cat/hist
  keep the old auto path — consistent with the Open-only / favorites-resume-
  auto scope decisions. The old routine stays fully alive (it still has
  three binders — no dead-code question at all).
- **Parse idiom** (`edk.act.cmdb.goto`, bank 1, 75 lines — the template):
  cmdb.cmd.getlength -> empty exit -> parse -> invalid -> error exit ->
  push result -> @cmdb.dialog.close -> act -> exit via
  @edkey.keyscan.hook.debounce. For the prompt a single-char rule beats
  tv.uint16.pack: byte-compare cmdb.cmd[0] ('1'-'9' -> slot 0-8; '0' ->
  slot 9 (#10); 'A' or length==0 -> auto/>ffff; anything else -> the
  error-stay path of §6). Preset cmd='A' at raise time so a habitual ENTER
  = auto (the one-press friction floor of §6).
- **Chained-dialog precedent:** Ctrl+R inside the Open dialog raises
  dialog.run mid-flow (bank 3) — @cmdb.dialog overwritten + full setup
  (mem.sams.dialogs.on re-called first, per run's idempotent pattern).
  Prompt raise = the dialog.goto template verbatim (dialogs.on -> ID ->
  panhead/panhint/pankeys/keycolors -> cmd set/preset -> cursor blink).
- **Action placement:** the load/goto actions live in bank 1
  (stevie_b1.asm:111/126) but bank 1 sits at 158 B spare — new module
  **edk.cmdb.load.buf.asm in bank 8** (506 B spare; file-machinery home;
  edk.act.buf.jump precedent, "the rebalancing playbook") holding: the
  wrapped loader action ('.' trigger + copy-to-heap.top preserved verbatim
  from edk.act.cmdb.load, then skip-gate, then straight fm.loadfile OR
  prompt-raise), the prompt-setup routine, and the prompt ENTER/F9 action
  (parse + occupied-gate + confirm replica + proceed/cancel). Registry:
  new bank-8 slot + `stub edk.act.cmdb.load.buf bank8 vec.N lean
  form=jmp` (build/vector-registry.txt — the dirtyrow hotspot, disjoint
  sections, rebase per coordinator). Bank 3 (952 B) is the fallback if
  bank 8 tightens at write time.
- **Keymap delta (bank 1, ~10-12 B of 158):** rebind key.enter,id.dialog.open
  -> stub (0 delta, same entry size); ADD key.enter,id.loadbuf +
  key.fctn.9,id.loadbuf -> the one action (~2 entries x 5-6 B). There is
  NO global F9-close for input dialogs — each ID binds its own
  (replace.confirm -> cmdb.dialog.close, main -> edk.act.cmdb.close.dialog)
  — hence the explicit F9 entry; cancel rides inside the action.
- **Pending-state lifecycle — init-on-entry kills the dangling-word trap**
  (the option-C lesson, applied pre-emptively): the descriptor pointer
  (heap.top copy) + target word live in named RAM words; the wrapped
  action's PROLOGUE RESETS THEM UNCONDITIONALLY on every entry, so a word
  stranded by an abandoned prompt can never hijack a later flow — every
  intentional flow writes fresh values before any read. Within a session,
  every labeled exit clears (proceed/consume, cancel); parse-error-stays
  leaves them (session continues). Single-owner discipline noted in the
  module header.
- **Skip-gate** (in the wrapped action, before raising): boot-pristine =
  ONE `_edb.table.enter/exit` pair reading edb.tbl.cur + edb.tbl.count
  (probe (b): they live behind the table window) + resident compares
  cur==0 && count==1 && edb.dirty==0 && edb.filename.ptr==txt.newfile (the
  Q4 precondition verbatim; the approved strict reading, §6). Pristine ->
  today's path untouched (hide pane + fm.loadfile). Else -> raise prompt.
- **Occupied-target gate** (prompt ENTER with a digit): bl
  @edb.file.slotsDirty(slot) (probe (a) bonus find; >fffe free / 0 clean /
  >ffff dirty) -> free: proceed; occupied (decision (a): clean AND dirty
  both confirm): hint-swap confirm replica per probe (a) — flag word +
  swallow rule adapted to the prompt pane (flag set: ENTER = discard-and-
  proceed, F9 = cancel-all, everything else inert including typed chars),
  naming the slot via **edb.file.name** (bank-8 vec.20 — §16 left it dead
  "for a future consumer"; this is that consumer: rambuf+32 [len][filename]
  feeds the confirm composer). DISCARD -> bl @edb.file.close(slot) (cases
  A/B/C handle placement; the slot is genuinely free before the claim) ->
  proceed. CANCEL -> abort everything (clear pending, close prompt, stay
  in editor; the "reopen Open with text intact" alternative is recorded as
  polish, rejected for v1: dialog.open's preset would clobber the typed
  name anyway).
- **Strings -> data.dialogs.asm ONLY** (copied labels-only into
  stevie_b3/b9 + as dialog data relocated >b000 in stevie_be — a separate
  budget from the FULL resident segment; bank-e spare ~4 KB; head-byte
  pattern per txt.head.open: `byte <len>,<color>,<ctrl>` + text).
  Inventory: txt.head.loadbuf (' Load into buffer '), txt.hint.loadbuf
  (digit/A legend), txt.hint.loadbuf.confirm (names #N FILENAME + unsaved
  marker; the discard/cancel voice mirrors txt.bufs.confirm 'Unsaved
  changes - F6 discard, F9 cancel'), txt.keys.loadbuf + col.keys.loadbuf.
  Exact wording at write time against the 80-column width.
- **THE ONE capacity-dependent line:** proceed calls
  fm.loadfile.slot(@parm1 = pending descriptor ptr, @parm7 = target|>ffff)
  — wrapper location per the §9 ruling (bank-2 rebalance / bank-8 vector
  host / defer). Everything above that line is ruling-independent; stage 2
  can be built up to (but not through) the call under any ruling.
- **Test hooks** (WIP §8 items become harness cases): keyboard-only e2e
  (openFile-style typing + prompt digits; machine.openFile precedent types
  paths in the dialog); white-box slot assertions allowed via symbols.cjs /
  listing addresses (README-sanctioned). Cases: cold-start skip (no prompt,
  straight #1), targeted-digit load, busy-confirm branches (discard loads /
  cancel aborts with nothing claimed), cap-edge error-stay, duplicate
  visibility (D1), Insert/Append regression guard. multifile.test.cjs grows
  ~6-8 cases; §15.5 harness lessons apply (per-frame state sampling).
- **Bank accounting (post-ruling, measured):** bank-8 module budget ~150-250 B
  of 506 spare (re-verify at write time post-any-rebase); bank 1 keymap delta
  +10-12 B of 158; bank-e strings ~60-100 B of ~4 KB; the stage-1 wrapper
  LANDED in bank 2 at 84 B (S = 7520515b: b2 >7E00/392 ok) — the
  capacity-dependent line resolved itself in-band.

#### Stage-2 execution log — slot decisions & cross-lane reservation map (2026-12-27, orchestrator directive)

Reservation map (orchestrator-authoritative; my dev-based gen_vectors view is
blind to these): bank-6 slots **33/34 = dirtyrow-redraw (#125, merges ahead)**,
bank-6 slot **35 = RESERVED for Lane B's P1-a prefix helper** (edk.line.prefix).
Policy applied: force-skip {33,34,35}; never reuse numbers vacated by an
unmerged move (bank-2 slots 7-10 stay TRAP rather than being rehired for the
new vector — other lanes' branches still see them as the quartet); the five
legacy DEAD slots (bank6 v28, bank8 v2-5) treated as NOT free (hygiene pass
deferred — dead ≠ free).
Choices (first TRAP immediately above each bank's highest USED slot;
gen_vectors check enforces uniqueness at write time; recorded here + pinged
to the orchestrator before wiring):

- **bank 2 slot 20 ← fm.loadfile.slot** — the bank-8 action reaches it through
  a new `stub fm.loadfile.slot bank2 vec.20` line under the existing
  `helper bank2` in @stubs bank8, placed per the R trampoline-adjacency rule
  (highest used today = 19 fm.resume).
- **bank 8 slot 32 ← edk.act.cmdb.load.buf** — highest used = 31
  edb.file.tablefresh; slot 26 is a free GAP inside the used range — left
  alone to keep the monotonic-append convention and avoid tripping any
  in-flight branch numbering.

Neither number touches {33,34,35} in any bank namespace.

#### Stage-2 integration-shape ruling (orchestrator seq 33, 2026-12-27) — AMENDMENT to sketch above

**Shape (ii) APPROVED over sketch-original.** The sketched "new rebound action in bank 8 duplicating edk.act.cmdb.load glue" is superseded by: KEEP the single load action in bank 1, extend it in place with (a) final call swapped fm.loadfile → fm.loadfile.slot with @parm7=>ffff (behaviour-IDENTICAL BY CONSTRUCTION — wrapper canonicalises >ffff to the exact auto branch via ci/jeq; plain fm.loadfile never consults parm7; verified independently by orchestrator in S-push review), and (b) an @cmdb.dialog==id.dialog.open-gated insertion point AFTER copy-to-heap.top/hide-pane where skip-gate runs: pristine → straight load; else → tail-branch to bank-8 stub raising prompt. Prompt machinery (raise/parse/occupied-gate/confirm/proceed) lives in bank 8 behind slot 32; its proceed is the only targeted caller. Net: ~25–35 B bank-1 addition, ZERO glue duplication, Shape-A intact, one home for the load action.

Rationale (recorded per binding condition iii):

- **Callee-resolution unpredictability:** sketched bank-8 module would call film/cpym2m/pane.cmdb.hide/cmdb.cmd.getlength/edk.act.top, three of which are NOT registry vectors and resolve differently across bank assembly contexts → duplicated glue genuinely UNSAFE, not merely smelly.
- **Shape-A / §15.2 precedent:** private transcription of shared algorithms has corrupted resident state before (buf.jump header note); keeping one actionable body eliminates divergence risk entirely.
- **Parm7-canonicalisation proof:** >ffff sentinel routes through identical code path as today's plain fm.loadfile, making cat/hist/fav binders provably unaffected (not hoped, proved). Orchestrator confirmed canonicalisation path personally during S review.
- **Tail-branch discipline:** bank-1→bank-8 stub hop obeys R trampoline-adjacency rule AND L1 parm-scratch-across-farjump ledger; proceed-chain shields/reloads as designed.

Commit split honored per condition (v): **2a** = pure plumbing proof (call-swap + bank-1 inline stub vec.20 + regenerated artifacts; HARD gate byte-equal suite ×4 baseline — ANY delta stops and pings before proceeding). **2b** = gate + prompt + parse + confirm + targeted proceed + test cases incl. bare-ENTER-on-empty → auto pinning (condition iv). Independent orchestrator suite rerun deferred to FINAL stage-2 green checkpoint (post-2b normally).

Measured 2a deltas (build ×4 clean, skipped-modes=0):

| bank | before | after | delta |
|------|--------|-------|-------|
| 1 | >7EE2 / 166 | **>7F02 / 134** | −32 B (inline-regs stub + seto/comment expansion; ≥130 floor met per condition ii) |
| 2 | >7E00 / 392 | >7E00 / 392 | unchanged (slot 20 TRAP→vector; zero code-byte cost) |
| 3 | >7DC0 / 416 | >7DC0 / 416 | unchanged |

Diff surface: edk.cmdb.file.load.asm +11/−4 (comments+swap only), rom.stubs.bank1.asm +19 (generated inline stub), rom.vectors.bank2.asm ±1 (trap→vector); no hand-written module logic beyond documented swap.

Recon corrections + complete callee convention table for 2b implementation 
(verified against source before wiring; binding requirement i, seq 35):

#### Per-call-site contract verification (every routine on the 2b path)

| Routine | Input Reg(s) | Output Contract | Farjump? | Source Verified |
|---------|--------------|-----------------|----------|----------------|
| **edb.file.slotsDirty** | @parm2 = slot idx | @outparm1: >ffff=in-use dirty, 0=in-use clean, >fffe=free | No (intra-bank-8) | dirty.asm:L3 `mov @parm2,tmp4` ✓ |
| **edb.file.name** | @parm2 = slot idx | rambuf+32=[len][filename], @outparm1=0 success / >ffff free-slot exit | No (intra-bank-8) | lookup.asm:L186 label found + body extracted ✓ |
| **edb.file.close** | @parm1 = slot idx | Side-effect only (free runs, release, activate next/reseed); cases A/B/C documented | No (intra-bank-8) | close.asm banner docs ✓ DIVERGES from above two |
| **film** | Data operand: target_addr,fill_byte,count | Clears buffer inline | Resident macro/inline | dialog.goto precedent confirms any-bank callable ✓ |
| **cpym2m/xpym2m** | Data operand: src_desc,dst_dest,count | Byte copy; advances tmp0/tmp1 ptrs by count | Resident macro/inline | Proven in edk.act.cmdb.load glue ✓ |
| **pane.cmdb.hide** | None (internal state) | Hides CMDB pane, restores editor view | Yes → bank4 vec.36 | Existing stub @stubs bank1 ✓ |
| **cmdb.cmd.getlength** | None (reads cmdlen) | @outparm1 = command length bytes | Yes → bank3 vec.N | Standard goto/find pattern ✓ |
| **edk.act.top** | None | Cursor to line 1, exit action frame | Resident/internal | Definition edk.fb.mov.topbot.asm:L7 ✓ terminal after load |
| **mem.sams.dialogs.on/off** | None | Activate/deactivate SAMS pages #2/#3 for dialog rendering | Yes → banke vec.2/3 | dialog.goto lines 26+63 precedent ✓ |
| **pane.cursor.blink** | None | Show blinking cursor in active field | Yes → bank6 vec.17 | dialog.goto line 59 precedent ✓ |
| **fm.loadfile.slot** | @parm1=descriptor ptr, @parm7=target (>ffff=auto) | Internal completion handling; effectively terminal | Yes → bank2 vec.20 (new inline stub) | Wrapper canonicalises parm7→parm2 internally; stale-safe ✓ |

#### Critical call-contract divergence (§15.2 generalization)

**slotsDirty/name use @parm2 NOT @parm1**, despite family similarity to close(@parm1). This divergence generalizes the §15.2 lesson from code copies to CALL CONTRACTS: private transcription assuming uniformity would silently corrupt state. All caller setups MUST target correct register per table above. Root cause verified: both routines read slot index from @parm2 immediately upon entry (`mov @parm2,tmp4`), whereas close reads from @parm1 per its banner documentation.

#### Extended L1 shielding ledger (binding requirement ii, seq 35)

Parm block scratch crosses trampoline/farjump boundaries REGARDLESS of which register carries the value. Even though slotsDirty/name are intra-bank-8 today (no farjump), future relocation or refactoring could introduce cross-bank calls. Defensive discipline:

- Treat ALL parm reads post-call as suspect until proven stable through measurement
- Current plan avoids dependence (proceed call doesn't re-read parms after fm.loadfile.slot)
- Shield/reload pattern required whenever code AFTER a farjump needs pre-call parm values
- @outparm channels verified stable across boundaries (marker relay test, dirtyrow L1 finding)
- Documentation ensures future maintainers don't assume safety based on current intra-bank placement

#### Pending-RAM allocation status

Targets identified: free pool words >a6ec(pending.desc.ptr) / >a6ee(pending.target.slot) / >a6f0(loadbuf.confirm). Established chain >a6e4(limit) → >a6e6(clear.skip) → >a6e8(bufs.confirm) → >a6ea(quitmode) → [candidates] → >a700(cmdb.struct boundary) provides 11-word headroom. Zero competing equate claims via comprehensive grep. sams.pool.bitmap resolved as relative offset within SAMS structure (equ.asm:L509), not absolute >a6xx placement.

**Orchestrator conditional-goe issued (seq 37)**: house-pattern preferred OVER scrpad redirects when Lane A's runtime-extent verification clears condition. A answering whether pool-edb bitmap extent can physically reach >a6ec-f0 during carve/rebuild under stale records (dynamic write ranges invisible to static analysis). A's answer + reasoning will append as address-map confirmation to PR #126 docs.

Meanwhile (don't idle): integrating convention table here, finishing skeleton validation, drafting equates locally uncommitted. THE MOMENT A's note lands: if go → commit per house pattern with pointer-comment citing #126 confirmation; if no-go → redirect to cpu.scrpad1 >8300 tail with deviation-justification note.

cmd='A' preset DROP approved conditionally (condition iv): length==0 ≡ 'A' in parse rule removes preset machinery for zero behavior change; HINT TEXT must explicitly document ENTER=#1(auto); dedicated 2b test case pins bare-ENTER-on-empty-command → auto-load-into-#1 behavior. Without both, deviation invalid.

#### Stage-2b completion amendments (orchestrator, 2026-12-28; branch oib-completion @ d245ec83)

Recorded at completion time; supersedes/annotates the sketch above where noted.

1. **Parse via `tv.uint16.pack`** (goto precedent), not hand-rolled byte
   compares. Measurement: `movb *src,tmp0` places the source byte in the
   HIGH half of tmp0 (read back `0x3200` for typed '2'), so ci/sub against
   ASCII constants mis-fires silently. The packer owns the encoding
   contract and validates the conversion (`@outparm2 >ffff` -> error-stay).
2. **No digit keymap rows.** Firmware echoes typed characters into the
   dialog field under the active dialog id; the parse reads the echoed
   buffer. (Earlier concern about unbound-digit fall-through turned out to
   be a symptom of amendment 3's sentinel bug, not a routing gap.) Bank 1
   stays untouched by stage-2b keymap-wise (28B spare stands).
3. **Sentinel rule for slot-index markers**: never use 0 as "none" - 0 is
   the slot index of buffer #1. `loadbuf.outgoing` uses `>ffff` as none.
   The violation here silently closed buffer #1 on every non-replace
   proceed (root cause of the coexistence/chord/[New-file] cluster).
4. **V-LTC replace ordering (deviation from D2's same-slot wording)**:
   close-before-loadfile is dead in every nested shape (four variants
   measured: direct, scan-bypassed, minimal, reseed-aware - prepare
   activates-without-loading over the post-close table state). Shipped:
   confirm ENTER loads beside the outgoing buffer (auto target) and closes
   the old slot afterwards (case B). Consequence: the freed slot keeps its
   index (hole may remain); identity-level replace preserved. Strict
   same-slot replace would require replay-through-gate; rejected for v1 on
   stack-shape risk (classic terminates via edk.act.top tail-jump into
   debounce - calling it nested exposes the stub's farjump plumbing).
5. **Nested-call presentation contract**: fm.loadfile.slot invoked from
   dialog-key context does NOT ride the classic post-action redraw.
   Required inline after the call: `bl @fb.cursor.top` + `seto
   @fb.status.dirty` (bank4 vec.15 stub added to @stubs bank9). Measured
   hazard: `edb.file.activate` from nested context frees the outgoing slot
   ~10 frames later - banned at this call site (comment in tree).
6. **View of the descriptor**: heap.top (>f700) carries [len][ASCII name]
   written by edk.act.cmdb.load's cpym2m at module top BEFORE the gate;
   verified stable across the entire prompt lifetime; consumed by the
   loader via parm1 indirection. Film-clearing cmdb.cmd at raise is both
   safe (goto precedent) and required (length==0 ≡ auto, condition iv).
7. **Test migration rule**: raw ctrl+o sequences for any second-and-later
   open must go through `machine.openFile` (stage-2b auto-answer), else
   the prompt stays parked by design. Applied in multifile ('cursor
   position survives a buffer switch'). New pinned suite:
   tests/cases/loadbuf.test.cjs (6 cases).
8. Header-string format reminder (cost a long hunt): manual pane headers
   are `[len][attr][?]` + text with **len = payload length + 2**
   (' File '->8, ' Favorites '->13). A wrong len truncates the rendered
   header and starves text-matching harness waits.

### Rejected options (analysis kept for the record)

- **A — typed token** (`#3 DSK1.F` prefix / `DSK1.F/3` suffix) in the
  filename field: zero keys, zero extra steps, hint-line discoverable; but
  parse/strip rules (token must not leak into PAB, `edb.filename` staging,
  history, buffer rows), the trailing-`.` catalog trigger interaction,
  token-char collisions in legal filenames, and — decisive against B-only —
  browser navigation rebuilds the name via `fm.browse.fname.set`
  (`edk.cmdb.filebrowser.*`), so catalog movement may clobber a typed
  token (unverified; would need the stage-0 probe). Could return later as a
  power-user accelerator that suppresses the prompt when present; not now.
- **C — buffer-dialog handoff** (pending-target word + new dialog-scoped
  key): needs exactly the unavailable shortcut; the pending word needs a
  cleanup lifecycle on every browser exit path or a stale target hijacks the
  next open. Weakest fit.
- **D — Ctrl+digit on a free slot opens the browser**: repurposes landed §15
  behaviour (digit/chord on a free slot carves a New file — tested).
  Rejected on shipped-behaviour grounds.

## 7. Staging (repo norms: build 4 modes + full suite green per stage)

0. **Plan + probes — DONE (2026-12-27).**
   - Baseline: 3080-mode **193/193 GREEN** (smoke run, log
     `/tmp/openbuf-smoke-3080.log`); the four-mode sweep (2480/3080/4880/
     6080, log `/tmp/openbuf-baseline-all.log`) was still running when this
     section was written — numbers get appended here when it lands. Toolchain
     verified end-to-end: docker `easyxdt99:3.6.5-cpython3.14-slim`
     assembly + js99er harness from the worktree.
   - **Runbook for this worktree (learned the hard way, relayed to the
     orchestrator for the other lanes):** `export
     JS99ER_HOME=/Users/filipvv/github/js99er` before every `run.sh` — the
     default resolution from a worktree two levels deep lands on
     `ti994a/js99er`, a NEWER checkout whose sources moved to
     `emulator/devices/` while the harness still probes the legacy
     `emulator/classes/ti994a.ts` (machine.cjs loads it too). `tests/
     node_modules` copied into the worktree up front (it can vanish between
     sessions — `npm install` otherwise). TAP output block-buffers under
     nohup: an empty log does not mean a hung run.
   - **Probe (a) resolved** — see §5/D2: close core lifts cleanly; the
     confirm is inline two-answer key-state machinery the new dialog
     replicates; `edb.file.slotsDirty` is the gating helper.
   - **Probe (b) resolved — with a correction:** `edb.dirty` (struct+6) and
     `edb.filename.ptr` (struct+20) ARE resident (edb.struct = >a500, CPU
     RAM, readable from any bank, no window needed). But `edb.tbl.count` /
     `edb.tbl.cur` are `edb.table.win + edb.tbl.hdr.*` — they live BEHIND
     the FCB-table window and must be read inside an `_edb.table.enter` /
     `_edb.table.exit` pair (the exact pattern `edb.file.close` phase 1 and
     prepare's Q4 use). The skip-gate therefore costs one window pair plus
     two resident compares — still cheap, but the original "no table window
     needed" expectation was half wrong; recorded so nobody re-derives it.
1. **Core pass-through — LANDED (S = 7520515b).**
   `fm.loadfile.slot` wrapper entry (parm7 -> canonicalised cap check ->
   @parm2 -> shared body by branch at `fm.loadfile.target`; Shape A — the
   two frame instructions are the only duplication) + prepare contract/
   Remarks updates naming the two caller classes (digit/chord stop after
   prepare; fm.loadfile.slot loads). Claim-busy backstop MESSAGE deferred
   to stage 2 — the resident string segment is full (data.strings.asm:
   txt.err.toomany needed a 16-byte trim pair; "butts against main at
   >3ea6 with no slack"), so the honest "buffer in use" string must be
   budgeted with the stage-2 dialog strings (dialog-page strings have
   their own home on the SAMS dialog pages) or paired with another trim;
   the route stays unreachable behind the slotsDirty gate meanwhile (§4).
   Harness: the descriptor-driving e2e case moves to stage 2 (DEVIATION,
   deliberate: with no UI caller there is no black-box path to the
   wrapper; the target claim+carve mechanics themselves are covered by
   the landed chord/dialog-digit tests, WIP §15/§19). Status detail in
   §9 (bank-2 ceiling) — ruling landed 2026-12-27 (Option 1, minimum-
   footprint): rebalance rode first as R = a4bd9875 (docs D = 8ad5a773),
   wrapper stash popped onto it, build ×4 + full suite ×4 baseline-equal
   (sole known 4880 ^N-linum), pushed as S = 7520515b. Wrapper footprint
   84 B: bank 2 >7DAC/476 → >7E00/392 ok; banks 1/3 untouched.
2. **UI (Option B).** New action rebound for `key.enter, id.dialog.open`
   (catalog-trigger branch preserved); skip-gate; "Load into buffer" prompt
   dialog (new ID < 100, goto pattern); digit/A parsing + cap check;
   confirm-replace wiring per probe (a); `fm.loadfile` parm7 plumbing;
   strings (header/hint/confirm/error). Bank report (banks 1/2 tight —
   action code prefers bank 8 + stub; keymap entries ~2 B each in bank 1).
3. **Docs.** This file -> LANDED notes; `docs/function-table.md`,
   `docs/function-bank-overview.md`; final commit.

## 8. Test plan (tests/cases/multifile.test.cjs + picker/fileio patterns)

1. Targeted load into a FREE slot N: tag `#N` shows the name, slot in use,
   runs carved, content correct, neighbouring buffers (incl. dirty ones)
   preserved.
2. Skip-gate: cold start without RESUME -> ENTER on a file loads straight
   into #1, NO prompt (the user's rule); after RESUME / after a carve /
   after any close-reseed -> prompt appears.
3. Occupied target (D2): discard -> close runs, file lands in #N; save ->
   saved then replaced; cancel -> open aborted, nothing claimed, slot
   intact, pending state gone.
4. D1 duplicate: same file open in #1, targeted load into #3 -> both rows
   listed, independent close/save-all; normal reopen still dedupe-switches.
5. Prompt parsing: digit -> right slot (0 -> #10); A/empty -> auto; digit
   past FILES cap -> error, prompt stays, nothing loaded; F9 -> abort, no
   side effects.
6. Mid-load failure (DSR error / EOF / interrupt) on a targeted slot: abort
   path leaves the slot as `[New file]`, name unstaged (existing behaviour,
   now covered for the target path).
7. History: the targeted load records the file once (auto-path behaviour
   unchanged).
8. Insert/Append regression: untouched (scope guard).

Harness lessons carried (WIP §15.5): sample state words per frame — PC
sampling after `machine.combo()` misses the dispatch window.

## 9. Risks & lessons carried from the WIP log

- Bank headroom: banks 1/2/4/7 are the tight set; new keymap entries cost
  ~2 B each in bank 1; action code goes bank 8 + stub where possible.
- §15.2 bug 1: `_edb.table.exit` is a tail return — never `bl` it inside a
  helper that then returns through r11; reuse `_edb.file.claim` verbatim.
- §15.2 bug 2: cap/range checks use `c @edb.table.limit,tmp` + `jle`, never
  `S`+`JLE` sign-flag tricks.
- §15.2 bug 3: carry words on the stack across table-window exits.
- §29/§30: cross-bank far-return/context traps — keep new code bank-local,
  established stub patterns only.
- Operand-order idiom (A leaves its sum in the SECOND operand) — the
  corruption class this codebase has hit three times (§15.2, lookup draft,
  allocix scan).
- ~~The close-confirm lift (D2) is the only genuinely uncertain piece~~ —
  RESOLVED by probe (a): replicate the two-answer micro-state-machine in the
  new dialog (§5/D2); no shared-routine refactor, no redesign budget left.
- Worktree environment: JS99ER_HOME export + node_modules copy + TAP
  buffering — see the §7 stage-0 runbook (applies to every lane working in
  a worktree two levels deep).
- Merge order per the orchestrator (2026-12-27): bitmap crash-fix (01a2b3ac)
  first, then dirtyrow-redraw (01a2b8f3), then open-into-buffer LAST.
  Expect trivial disjoint-section conflicts in `equ.asm` (dialog ID) and
  `build/vector-registry.txt` (stage-2 bank-8 vector) — this lane rebases.
  dirtyrow added bank-6 vectors 33/34 and lowered the bank-6 code-ceiling
  guard to >7f60; v1 of this lane adds NO bank-6 vectors (action code rides
  bank 8 + resident stub, `edk.act.buf.jump` precedent), so the guard does
  not bite — re-check the registry after any rebase if that changes.
  Shapes CONFIRMED at dirtyrow's 2026-12-27 heads-up: they pushed 0f97aa25
  (equ.asm fb-struct tail now ends +255, flag block >a3c6..>a3ff; registry
  bank-6 slots 33/34 + stubs in banks 1/4/8) — overlaps this lane's
  @stubs bank1/bank6 edits → expect keep-both positional conflicts at
  rebase; resolve + regenerate via gen_vectors, never hand-edit.
- **CAPACITY BLOCKER — bank 2 is at its ceiling on this lineage (recorded
  2026-12-27, escalated to the orchestrator, ruling pending).** Stash-
  verified fact: the re-based tree (origin/dev ecf94207; src confirmed
  IDENTICAL to origin/multi-file-buffer, so the base move did not cause
  this) builds green with **bank 2 ending at >7F84 against the >7f88
  limit — 4 bytes spare, flagged LOW** by bank_report before any of this
  lane's edits. The stage-1 wrapper (frame duplication .pushregs 2 /
  .pushparms 8 — mandatory, the shared epilogue pops the same frame — plus
  canonicalisation and the branch, est. ~60-90 B) trips the
  `.error 'Aborted. Bank 2 cartridge program too large!'` guard in
  stevie_b2.asm; all four modes fail. Attribution is clean (stash test:
  base alone green). No shave reaches 4 B: comments cost zero, the frame
  symmetry is forced by Shape A, and every alternative that routes a
  target through bank 2's fm.loadfile body needs at least the wrapper's
  footprint IN bank 2 (in-band parm signalling = the stale-word trap;
  duplicating the load half in bank 8 = Shape-A violation; extracting the
  post-prepare half into a bank-2 routine = +overhead bytes > 4). Options
  on the table for the orchestrator: (1) a bank-2 rebalance commit first —
  move cold, already-vectored modules out (candidates: the fm.browse.
  fname.prev/next/updir trio, registry slots 7-10 with existing stubs;
  and/or fh.file.load.bin/ea5, the harmonize doc's "different operation
  class") — precedented by the §11.17/§11.23 rebalances and the
  edk.act.buf.jump-to-bank-8 move; (2) host the wrapper in bank 8 (~506 B
  spare) behind a new vector+stub for fm.loadfile.target — keeps bank 2 at
  4 B spare, brittle for every lane, and adds an unusual internal-label
  vector to the shared registry; (3) defer — stage 1 ships docs-only and
  the wrapper folds into stage 2 with whichever fix is chosen. Context for
  sequencing: harmonize-file-handling measured bank 2 at 402->564 B free
  ON ITS OWN LINEAGE (branched from options-file); this lineage diverged
  (multi-file work filled bank 2 down to 4 B), so a future harmonize merge
  interacts with whatever is chosen here.

  **RULING RECEIVED 2026-12-27 (orchestrator):** OPTION 1, minimum-footprint
  variant — relocate ONLY the fm.browse quartet; loader pair stays put;
  authorship delegated (precedent §11.17/§11.23) with five mandatory
  conditions (single mechanical commit, zero behavioural/caller-source
  change; host from a FRESH report avoiding banks 8/6; tooling-only registry
  edits with check green and no dead/dangling slots introduced; before/after
  recorded in §7/§9; FULL suite ×4 gates the push) and sequencing
  [rebalance] → [stage-1 wrapper] → stage 2.

  **EXECUTED 2026-12-27** — what landed:

  - Move unit: the fm.browse quartet (fname.set/prev/next/updir; listing
    footprints 182/92/102/124 B ≈ 500 B gross). Loader pair stayed in
    bank 2 per the ruling.
  - Host: **bank 3**, chosen from the fresh pre-move report (906 B spare);
    bank 8 (506 B — reserved for the stage-2 prompt module) and bank 6
    (dirtyrow tightening it toward ~890 B) avoided per condition 2; bank 5
    rejected outright (256 B spare < quartet footprint).
  - Registry: bank2 slots 7-10 → TRAP (numbering preserved, no renumber
    ripple); bank3 island slots 40-43 ← prev/next/set/updir (relative order
    preserved; the 7+33=40 alignment is coincidence). Stub lines retargeted
    in sections 1/3/6; bank3's orphaned fname.set stub REMOVED (dialog.file.*
    callers became intra-bank post-move); residual-caller coverage ADDED
    (bank2: edk.cmdb.fav.toggle; bank6: the five edk.cmdb.filebrowser.*);
    `helper bank3` trampoline record in section 1. All edits via
    gen_vectors.py generate/check — check green, nothing hand-edited.
  - **TRAP (cost two build rounds; house-wide lesson):** lean-jmp stubs
    reference `_trampoline.bankN.ret`, emitted AT the section's `helper
    bankN` record position, and a bare jmp has a hard short range. Round 1
    put the four stubs at the section top → refs ran ahead of the label
    (Unknown symbol) and overshot; round 2 inserted them BETWEEN an existing
    neighbour group and its helper record → stretched TWO neighbouring
    lean-jmp stubs past range (Out of range ±0x8a / ±0x80). Round 3 (green)
    places the block IMMEDIATELY AFTER the matching helper record — the
    bank6-proven geometry (definition first, refs tens of bytes below).
    Rule for future moves: relocate-as-a-block adjacent-after-helper, never
    interleaved into an existing group's tail; geometry-grep the trampoline
    label vs the new stub labels before building.
  - Measurements (fresh before/after runs; full 4-mode build clean,
    skipped-modes=0, bins regenerated):

    | bank | before         | after          | delta |
    |------|----------------|----------------|-------|
    | 2    | >7F84 / 4 LOW  | >7DAC / 476 ok | net 472 B freed |
    | 3    | >7BD6 / 906 ok | >7DC0 / 416 ok | absorbed 490 B |
    | 1    | >7EE2 / 166    | >7EE2 / 166    | identical — pure permutation (correctness signal) |

    Arithmetic closes: b2 freed = ~500 gross out − ~28 (new stub + helper
    trampoline) back = 472; b3 absorbed = 500 gross − ~10 orphan-stub
    removal = 490. All other banks byte-identical ends, verified row-by-row
    against the fresh before-run (this doc's older "bf 5764" figure was a
    stale pre-multifile number; fresh runs show 5804 on both sides). The
    stage-1 wrapper's 60-90 B need now fits with ~390-420 B to spare.
  - vector_report: 0 duplicate targets, 0 broken references; all four
    quartet slots referenced — slot 42 (fname.set) reached from THREE stub
    sections (bank1+bank2+bank6), exactly matching the caller map. Five
    DEAD slots are PRE-EXISTING legacy outside this diff (bank6 vec.28
    sams.pool.freecnt; bank8 vec.2-5 edb.table.alloc/free/save/load):
    untouched, noted per the ruling; a strict-zero-dead reap would mean
    editing other lanes' vestigial entries inside a mechanical-move commit
    (condition-1 purity), and some may be pointer-reached where the report
    cannot see → candidate for a separate hygiene pass. Loose reading of
    condition 3 ("no NEW dead/dangling + check green") flagged to the
    orchestrator for confirmation.
  - Conditions status: (1) ✓ single logical commit, zero behavioural/
    caller-source edits (diff = copy lists + registry + generated files +
    artifacts per the 9167888c convention); (2) ✓ host from fresh report,
    8/6 avoided, numbers self-verified; (3) ✓ tooling-only, check green
    (dead-slot caveat above); (4) ✓ this record; (5) ⏳ FULL suite ×4
    running (--no-build against the fresh bins) — push gated on green;
    expected delta vs baseline: none (the recorded 4880 ^N-linum failure
    stays attributed to base state per the ruling).
  - Sequencing: [R rebalance commit — local, push-gated] → [stage-1 wrapper
    commit — stash pops onto R, own build ×4 + suite gate] → stage 2 from
    the §6 sketch. Rebase collision with dirtyrow 0f97aa25 anticipated in
    the merge-order bullet above.
- **dirtyrow carry-ins (WIP-dirtyrow-redraw.md §7, measured on-platform):**
  L1 — the parm block is SCRATCH across any stub/farjump boundary (@parm1
  marker written natively before `bl @<cross-bank stub>` reads back destroyed
  after return; @outparm1 as a RETURN channel verified stable) → the stage-2
  confirm path must shield/reload anything read after edb.file.close /
  edb.file.name; never trust @parmN post-call. L3/L4 — verify any "free" RAM
  zone by watching it across idle frames before parking the pending-state
  word there, and resolve addresses via tests/harness/symbols.cjs, never
  hand-computed struct offsets. L5 — grep the build log for errors before
  believing ANY probe result (failed modes leave stale roms in place).

## 10. Decision record

| # | Question | Decision |
|---|----------|----------|
| D1 | File already open in another buffer | Honor the target; duplicates allowed (dedupe stays for normal opens) |
| D2 | Target slot occupied | Confirm-replace via the close flow (save/discard/cancel); cancel aborts the open |
| D3 | How the user picks the slot | Option B: "Load into buffer" prompt after the file pick; SKIP the prompt in the boot-pristine state (auto -> #1) |
| —  | Insert/Append scope | Open only; Insert/Append untouched (no buffer is created there) |
| —  | Favorites / resume | Stay auto in v1 (structural: they bypass the dialog) |

Update history: the skip-rule interpretation (§6) was FLAGGED for veto and
is now **ruled APPROVED as written** (orchestrator, 2026-12-27; small revert
if the user objects later). The confirm-lift probe (§5/D2) and the gate-word
probe (§7 stage 0) are RESOLVED. Remaining soft spot (non-blocking):
prompt default display (proposed: `A`, polish candidate: last-used or
active-buffer number later).
## 11. Completion revision (open-flow-autoslot lane, branch open-flow-autoslot)

The arc this document planned closes here. The user directive: make the
second step optional - "normally auto is the default behavior so no need
to show the 2nd step. Just for the user to press ENTER." Approved spec:
(1) skip-by-default, (2) conditional surface only when really needed,
(3) an explicit chord inside step 1 for always-choose users.

What shipped:

- **Skip-by-default (D3 superseded).** ENTER at step 1 (id.dialog.open)
  chains straight into the >ffff auto load from ANY state - the
  boot-pristine probe gate in edk.act.cmdb.load is gone; every dialog
  now behaves the way pristine Open used to. D3's "skip in the
  boot-pristine state" special case is retired: the skip IS the rule.
  The stage-2b prompt machinery (bank 9) is unchanged and still owns
  parse/confirm/proceed; the bank-8 pristine probe (vec.32) stays
  compiled but DORMANT - nothing calls it, and dropping its registration
  would move the vector registry.
- **D2-unreachability on the skip path, by construction.** parm7 =>ffff
  is canonicalised by fm.loadfile.slot (out-of-range drops to =>ffff
  too) before prepare's 0z; _edb.file.claim - the only writer of a
  SPECIFIC slot state - sits behind prepare's explicit-target branch,
  which the normal flow never takes; the auto flow allocates exclusively
  through edb.table.alloc's state==0 scan, and Q4 reuse demands an
  untouched, sole-occupant [New file]. The same chain makes fail.busy
  unreachable there as well (one analysis, double duty).
- **Explicit chord: FCTN B under id.dialog.open** (edk.act.cmdb.load.pick,
  bank 1) raises the picker explicitly (normal-hint parm1=0). Chord
  evidence: key.fctn.b equate live (>be), exactly ONE global use
  (pane.focus.fb -> edk.act.botscr 'Screen bottom', help x4 documented);
  dialog scope shadows focus bindings per the ^K fav-toggle precedent in
  the same keymap block; not in keymap_repeat.actions (single-press).
  Inside the prompt: digit target end-to-end, bare ENTER = auto, F9
  cancel, invalid-char error-stay - all guarded by loadbuf.test.cjs.
- **Conditional surface (item 2) DEFERRED by orchestrator ruling
  option (a).** Source-mapped taxonomy: the only rescuable failure
  branch is table-full (fail.noslot corridor, edb.file.open.asm,
  'Too many files.'); surfacing the picker there REQUIRES same-slot
  replace semantics under pressure first, because today's replace-proceed
  loads with an AUTO target and closes outgoing AFTERWARDS without
  checking fm.loadfile.slot's return - under a genuinely full table that
  re-hits table-full and then frees the outgoing slot anyway (buffer
  lost, nothing loaded). Pool-exhaustion corridors (fail.tx/fail.ix,
  edb.file.carve.asm) release-then-error honestly and no slot choice
  helps; duplicate activation is designed behavior; Q4-reuse is a
  success path. Follow-up lane seeds carried in the lane report.
- Docs: user-manual §8.1 documents the straight-load default + the FCTN B
  picker route; the dialog key legend (txt.keys.open) and help x4 were
  deliberately NOT touched (line-width pressure + concurrent-sibling
  needle exposure - multifile.test.cjs pins 'F9 Back'); discoverability
  rides the manual + this note until a rebalance pass revisits legends.

Tests: loadbuf.test.cjs rewritten around the new contract (8 cases:
straight-load pristine + non-pristine, chord raise, bare-ENTER auto,
digit confirm-replace, digit free-slot, F9 cancel + hygiene, invalid
error-stay, empty-line chord guard). The multifile 4K-boundary flood
case fails IDENTICALLY pre/post (elimination-run against base e2fd8633):
pre-existing, disputed, annotate-not-chase per lane protocol.

---

## 36. Full-table routing + same-slot takeover: LANDED (fix-toomany-slot-route lane)

The DEFERRED conditional surface above shipped as owner decision option
(A), paired with the same-slot replace semantics the ruling anticipated.

**Crux verdict (ii): the beside-load secretly requires a transient free
slot.** Pre-fix trace of confirm-replace (edy_loadbuf_proceed): the
confirm path parks the outgoing slot in loadbuf.outgoing, switches
pending.slot to >ffff (auto) and calls fm.loadfile.slot - under a FULL
table prepare's alloc returns >ffff (fail.noslot) yet the UNCONDITIONAL
postclose still closes the outgoing slot afterwards. Headless capture
(cap poked to 3): slots-in-use fell 3 -> 2 with nothing loaded and the
'Too many files.' pane up. Owner-hardware repro matches exactly, with
one extra observation decoded: the owner targeted their ACTIVE buffer,
so edb.file.close ran case B (activate the next in-use slot FIRST, then
free) - hence "jumps to #2". Slot-state writers on the path, in order:
edb.table.alloc (first-free scan, auto path only), _edb.file.claim (the
only writer of a SPECIFIC slot state; explicit-target path),
edb.table.free (via edb.file.close release), edb.table.save/load (cur /
edb.slot.num mirrors only). The unconditional-prologue lead was RULED
OUT: the confirm response routes dispatcher -> proceed directly; the
raise/init prologue is never re-entered on that path.

**The fix, two seams, zero new vectors/stubs:**

1. CENTRAL REROUTE at _edb.file.prepare.fail.noslot (bank 8, the ONE
   branch every staged-file flow funnels through: Open-dialog bare
   ENTER, Recent-files pick and Favorites pick all stage via
   edk.act.cmdb.load -> heap.top first). It replaces the dead-end
   'Too many files.' display with the SAME vec.8 farjump hand-off
   edk.act.cmdb.load.pick uses (~+10B in a bank that had 14B spare -
   measured 4B left after). Bank 9 discriminates at the entry on the
   NEW loadbuf.inflight word (>a6f4, ledger gap a6f6..a6fe remains):
   inflight=1 (a loadbuf-routed load is in flight) -> error-stay;
   inflight=0 -> the fresh raise with heap.top staged. Plain opens
   clear inflight at edk.act.cmdb.load entry; init-on-entry and cancel
   clear it too (dangling-word discipline).
2. SAME-SLOT TAKEOVER for confirm-replace under a full table: proceed
   scans the cap through edb.file.slotsDirty (no resident count mirror
   exists - edb.tbl.count lives behind the table window); a free slot
   found anywhere keeps the proven beside+deferred-close shape, and
   ONLY a fully occupied table releases the outgoing slot FIRST through
   the M2.4 teardown (edb.file.close: runs freed, active case activates
   another in place) and loads INTO the freed digit target itself.
   Activation lands on the TRUE target slot; the count stays stable at
   the cap. Data-loss assessment: the confirmed-outgoing buffer dies
   under ANY failed load both before (postclose ignored the load result)
   and after (close precedes the carve/load) the change - the window is
   not widened, and D2 confirm already means discard-and-proceed for
   clean AND dirty slots. No rollback invented (none existed; inventing
   one would be a new lifecycle rule).

**Error-stay (bare ENTER auto under a full table):** the auto attempt
fails at fail.noslot, reroutes into the prompt entry, and instead of
re-initialising/re-raising (a silent loop) restores the prompt scope +
pane and swaps the hint to the new third variant
(txt.hint.loadbuf3 = 'No free buffers - digit chooses a slot' -
WORDING FLAGGED FOR OWNER REVIEW). Each retry is user-driven; digits
and F9 work from the stayed prompt.

**Side effects flagged:** txt.err.toomany ('Too many files.') now has
ZERO references (kept in resident RAM - the string segment is full and
removal shifts the >3ea6 abutment; owner call whether to reclaim later).
edy_loadbuf_fail_full leaves the cmdb.cmd buffer untouched (F3 clears;
the original raise nulls it - noted, deliberately minimal). The bank-8
probe (vec.32) stays retired: no code reference resurrects it on any
confirm-path trace.

Tests: loadbuf.test.cjs grew seven cases (cap lowered by poking
edb.table.limit - the harness CAN lower it; assertions read the cap
back, never hardcode): routed Open ENTER + staging white-box, takeover
completes at the true target, owner-repro chord + DIRTY occupied target,
F9 clean cancel + recovery, error-stay wording + no-loop + digit escape,
Recent-files routing (history entry freed WITHOUT freeing a slot - the
takeover chain; a save-based seed does NOT work because saving RENAMES
the resident buffer and dedupes), Favorites routing (white-box cfg.fav
list seeding - the ^K catalog choreography is out of scope tonight; the
binding is keymap-identical to Recent). Regression guards kept: free-
slot opens still auto-carve without the picker, 'Index full.' (fail.out)
untouched, FCTN B explicit raise untouched, invalid-char error-stay
untouched. Build-log discipline note: build.sh exits 0 even on assembly
failure AND prints 'Assembly aborted' (lowercase) - the task-specified
grep pattern missed it once; check case-insensitively AND the composite
build/bin/stevie*_8.bin mtimes, which are the real freshness signal.
