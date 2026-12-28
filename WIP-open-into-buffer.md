# WIP — open a file into a specific buffer (target-slot load)

Status: **PLAN ONLY — no code written.** All four design decisions are
settled (user, planning session): entry point = **Option B post-pick prompt
with a skip rule**, occupied slot = **confirm-replace via the close flow**,
duplicates = **honor the target**, scope = **Open only**. Ready for stage
0/1 sign-off (§7). Companion docs: `WIP-multi-file-buffer.md` (the
multi-file machine, §12.5 open flow, §15 target-slot carve),
`WIP-harmonize-file-handling.md` (the fh.file tiers).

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

- **`fm.loadfile` gains an optional target input.** Preferred shape: a new
  parm word (`@parm7` = target slot, `>ffff` = none) read in the prologue and
  moved into `@parm2` before the prepare call — or a `fm.loadfile.slot`
  wrapper that sets `@parm2` and falls into `fm.loadfile` (Shape A
  discipline: no second copy of the algorithm; the §15 lesson). All existing
  callers stay untouched (they leave the new word unset -> `>ffff`).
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
| occupied          | confirm naming "#N FILENAME" (+ dirty marker) — **save / discard / cancel**, reusing `edb.file.close`'s M2.4b confirm states; then the targeted load proceeds on the freed slot; **cancel aborts the whole open** (nothing claimed, file never loaded, pending target dropped) |

Sequencing: confirm-replace = `edb.file.close(slot N)` (frees runs, releases
the slot, activates a remaining slot or reseeds a New file — cases B/C
already handled) -> slot N is genuinely free -> `_edb.file.claim` succeeds ->
normal prepare steps 0/1 flush+snapshot whatever is now active -> load. No
new confirmation machinery invented; the close core is bank-8 and live since
§11.21.

**Stage-2 probe (risk):** the confirm STATES live in `dialog.bufs.key`
(dialog-scoped). Raising them from the new prompt context needs verification
— if the states cannot be raised outside the buffer dialog, the fallback is
a minimal confirm drawn by the new dialog itself (same three answers, same
strings). Decide at stage 2 with a probe, not on paper.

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

**Flagged for the user:** this is my interpretation of "all buffers are
empty" — veto welcome before stage 2; the gate is a few instructions either
way.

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

0. **Plan + probes.** Baseline suite run. Probes: (a) can `edb.file.close`'s
   confirm states be raised outside `dialog.bufs` scope, or does the new
   dialog need its own minimal confirm (D2 risk)? (b) confirm the Q4-state
   gate words are readable without the table window (expected: yes —
   `edb.tbl.count`, `edb.tbl.cur`, `edb.dirty`, `edb.filename.ptr` are
   resident/page-0).
1. **Core pass-through.** `fm.loadfile` optional target (parm7/wrapper) +
   prepare contract update + claim-busy backstop message. Harness cases
   driving `edb.file.prepare`'s target path WITH a descriptor (bank-8
   vector) — no UI yet; proves claim+carve+load lands the file in the named
   slot, and that close-then-target works (D2 sequencing).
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
- The close-confirm lift (D2) is the only genuinely uncertain piece —
  probe (a) in stage 0 decides between reusing the states and drawing a
  minimal confirm; budget for the fallback, not for a redesign.

## 10. Decision record

| # | Question | Decision |
|---|----------|----------|
| D1 | File already open in another buffer | Honor the target; duplicates allowed (dedupe stays for normal opens) |
| D2 | Target slot occupied | Confirm-replace via the close flow (save/discard/cancel); cancel aborts the open |
| D3 | How the user picks the slot | Option B: "Load into buffer" prompt after the file pick; SKIP the prompt in the boot-pristine state (auto -> #1) |
| —  | Insert/Append scope | Open only; Insert/Append untouched (no buffer is created there) |
| —  | Favorites / resume | Stay auto in v1 (structural: they bypass the dialog) |

Remaining soft spots (non-blocking): the skip-rule interpretation (§6 —
strict Q4-state; veto welcome), the confirm-lift probe result (stage 0),
prompt default display (proposed: `A`, polish candidate: last-used or
active-buffer number later).