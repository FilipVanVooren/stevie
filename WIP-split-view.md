# WIP — split-screen editing (two buffers visible at once)

Planning artifact, night session of 2026-12-30. Grounded against origin/dev @ `4657dbdb`
(#151 merged). **Status: PLANNING ONLY — no source code exists for this feature and none is
to be written until the owner greenlights execution** (S0 ratification of the open decisions
below comes first). No branch yet; when execution starts, this file travels with the S0/S1
branch and becomes its living log, per the house pattern of WIP-multi-file-buffer.md.

> **DECISION UPDATE — owner ruling, 2026-12-31 morning:** the split follows the HORIZONTAL
> (stacked-panes) approach ONLY. The VERTICAL (side-by-side) option is **discarded**, not
> deferred — the orientation question is closed. Affected sections adjusted in place: §2
> (analysis kept as the record of WHY), §4 (state word simplified), §10 (S4 spike retired),
> §12 (D1 resolved), §13 (R7 retired), §14 (scope note). Everything else stands as written.

Goal (owner request, verbatim substance): explore what horizontal — and perhaps even vertical
— split would mean, so two editor buffers can be on screen at the same time. Requirements as
stated: (1) two buffers visible simultaneously; (2) exactly ONE active buffer at a time;
(3) a shortcut to switch between the two visible buffers; (4) each buffer gets its own top
row, but there is only ONE bottom row; (5) the ability to close a buffer on screen, going
back from two-visible to one-visible; (6) the splitter between the halves should be movable —
later stage, but considered in the design now. The owner asked for a detailed plan for
possible later execution, exploration included, code excluded. The 2026-12-31 morning ruling
narrows requirement (1)'s geometry to stacked panes; requirements (2)–(6) are untouched.

------------------------------------------------------------------------

## §0. Exploration results — what the tree already gives us

Five verified findings shape everything below (each traced in source on dev `4657dbdb`):

1. **Per-slot view persistence already exists.** The FCB snapshot carries `edb.fcb.topline`
   (@232) and `edb.fcb.fbrow` (@250, the cursor row, WIP §24 of the multi-file lore). Every
   buffer already round-trips its viewport anchor and cursor line across activates. A split
   pane binding is therefore just "activate slot X into pane Y" — no new persistence layer is
   needed for view state at all.
2. **A focus-toggle precedent exists.** `fb.yxsave` (+24) saves the cursor YX "for toggling
   fb/cmdb" — the editor↔command-pane focus swap is established machinery. Split extends that
   model from {fb, cmdb} to {paneA, paneB, cmdb} instead of inventing a focus system.
3. **The display is one lens over one framebuffer.** `fb.struct` holds `fb.topline` (+4,
   first visible file line), the cursor row, `fb.scrrows` (+30) computed by
   `fb.calc.scrrows.asm` as `fb.scrrows.max` minus deductions (ruler −1, master-catalog special
   file −1, error/info pane −3 per the info-pane work of 2026-12-30). Refresh runs through
   `fb.dumpdirty.asm`, the RAW partial copier whose countdown seeds from scrrows (the
   off-by-one fix of #151 lives there — seed = rows+1 is now a documented convention).
4. **Search state is resident-global and cannot serve two panes as-is.** `edb.srch.*` fields
   live in edb.struct; the match index is one shared pair in fixed CPU RAM (rows >f100, cols
   >f500). Results survive buffer switches (fix of 2026-12-30), but two simultaneous result
   sets would need a redesign v1 does not attempt — search scopes to the ACTIVE pane (§6).
5. **Budget realities that bound the design.** `tv.free` sits at +232 after the info-pane
   insertion of 2026-12-30 (the struct is getting crowded — state words need an allocation
   audit); rambuf (= core2.top) doubles as dirty-copy shadow/scratch territory and hosts
   paninfo output plus tv.unsaved.msg @+120 (budget-sensitive, WIP §38 warnings of equ.asm);
   bank 9 is the only roomy code home (~5.5–6 KB spare), banks 1/4/8 are ceiling-tight; and
   ALL 26 ctrl+letters are bound (proven by the contextual-^Q census of 2026-12-30) — every
   chord in this plan is census-gated, never promised.

Line-width context for §2: editor lines routinely reach 78 characters (test fixtures stage
78-col lines; string budgets measured at 76 columns from X=2). Modes are {2480, 3080, 6080}
= 24/30/60-row geometries, 80 columns.

------------------------------------------------------------------------

## §1. Current architecture baseline

Single-framebuffer editor model: one viewport (`fb.topline` anchor + cursor row) rendering
through `fb.dumpdirty` into the VDP text window; chrome = bottom status/key rows (botrow-N
idiom), optional ruler, transient full-width 3-row error/info pane region; dialogs are modal
over everything using filv-clear composition on top of frozen beneath-state. Multi-file
machinery: up to N config-driven slots (boot default 10, max `edb.table.max`), FCB snapshots
in the SAMS table page, activate paths restoring per-slot view state, `^K` buffer-list
navigator, ctrl-digit jumps, recent/favorites pickers, and (as of the 2026-12-30 night's
lanes) same-slot takeover semantics for occupied-target replaces plus honest failure routing
into the Load-into-buffer prompt.

## §2. Split orientation — DECIDED: stacked panes only (owner ruling 2026-12-31 morning)

Terminology proposed for the manual: a HORIZONTAL split draws a horizontal divider — two
STACKED panes, each full 80 columns wide, sharing vertical space. A VERTICAL split would draw
a vertical divider — two SIDE-BY-SIDE panes, each ~38–39 columns, sharing full height.

**Decision:** the horizontal/stacked approach is the design and the implementation target.
The vertical option is DISCARDED outright — no prototype, no reserved state values, no
future-spike phase. Reopening it would take a new owner decision plus fresh analysis; the
record below is kept because it explains WHY, and because the column economics may inform
other width-budget decisions someday.

Record of the analysis that led here (verified constraints, 2026-12-30 night):

- Column economics break this codebase's contracts at 38 columns: real lines reach 78 chars
  (clip loses most of the line; wrap desynchronizes the line-index contract — goto-line,
  search row math, ruler and every fixture assume one stored line = one displayed line),
  hint/string budgets are measured at 76, and catalog/bufrow layouts assume full width.
- Stacked split preserves every full-width contract untouched; it costs ROWS, and rows are
  viable even at 2480 (§3 nominal 10+10).

What the decision simplifies downstream: single layout math (§3), a one-mode state word (§4),
one routing path (§5), no clip/wrap policy questions anywhere, no per-pane hscroll instances,
and a risk register one item lighter (§13). Execution phasing loses its speculative tail (§10).

## §3. Layout model and per-mode math (nominal — S0 verifies by harness dumps)

Proposed stacked layout:

```
 row 0              : pane-A top strip (slot # + name + dirty mark; identity line)
 rows 1..hA         : pane-A text (own viewport anchor)
 row hA+1           : divider (optional — decision D3; may be styled into pane-B's strip)
 rows ..hA+1+hB     : pane-B text
 remaining          : SHARED bottom chrome (one bottom row, unchanged; optional active tag)
```

Nominal usable-text-row splits before chrome deductions (S0 produces the definitive table per
mode × ruler × error-pane combinations): 2480 ≈ 20 → 10+10 (tight, hence floor rules §7);
3080 ≈ 26 → 13+13; 6080 ≈ 56 → 28+28.

Implementation shape: rather than hacking more deductions into `fb.calc.scrrows`, compute a
PER-PANE budget pair alongside it — split mode consumes `scrrows.max` as budgetA + budgetB
(+ divider if D3 picks one); renderers take their own row ranges. Existing shrink consumers
(ruler, error pane) reduce the POOL the pair splits from; coexistence rules in §7.

Top-strip contents (proposal; strings await owner taste): `#slot NAME*` truncated to strip
width, plus an unmistakable ACTIVE indicator (decision D7: inverted-video strip, '(here)'-style
marker, or both — the `(here)`/`(free)` parenthesized-word house style from the Load-into-buffer
panel is available precedent). The `Find:` message role of today's pane.topline appears only
on the ACTIVE pane's strip (§6 scope rule).

## §4. State model (new resident words — allocation audited in S0)

Tentative names, house style:

- `tv.split.mode`   : 0 = off (today's behavior byte-compatible), 1 = stacked-h — THE ONLY
                      IMPLEMENTED ORIENTATION (vertical discarded per owner ruling; no reserved
                      value is kept for it)
- `tv.split.active` : 0 = pane A, 1 = pane B (keyboard/cursor focus owner)
- `tv.split.aSlot` / `tv.split.bSlot` : slot indices into edb.table (>ff = unbound)
- `tv.split.posA`   : pane-A text-row budget — THE single source of truth for the movable
                      splitter (§9); v1 writes the nominal half so resize machinery has one home

Allocation audit required: tv.free headroom above +232 (post info-pane), or a fresh contiguous
scratch region if the tv struct saturates (risk R1). NONE of this rides the FCB snapshot — view
layout is session-global UX, not a buffer property — while per-pane VIEW state rides the
EXISTING fcb.topline/fbrow snapshot for free (§0 finding 1). Persisting the split layout
across sessions is explicitly out of v1 (question Q5/D-list).

## §5. Focus, input routing, and the switch chord

Active-pane model extends the fb↔cmdb toggle precedent (§0 finding 2): exactly one pane owns
cursor and keystroke routing; cmdb/dialogs remain modal over both, beneath-state frozen per
existing dialog conventions.

Routing rule: every editor-family action (cursor moves, insert/delete, open-line, hscroll,
goto-line, search chords, …) resolves against `tv.split.active`'s context BEFORE reaching
existing handlers — a thin dispatch layer, handlers stay single-pane-shaped (minimal diff
surface, maximal reuse). Engine shape proposal: treat the existing fb struct as a swappable
LENS — physically save/restore the view-bearing state (topline, cursor row/col, scroll,
hscroll, shadow pointers) on pane switch, yxsave-style, keeping ONE struct as "current lens"
rather than duplicating the struct ×2. S0 validates feasibility against struct size, swap cost,
and stale-pointer tenants (prevcursor/yxsave/cursor.state sweeps — the tv.pane.type sweep of
2026-12-30 is the template; risk R2 fallback = duplicated structs if RAM allows).

Inactive pane renders STATIC (last painted state); its slot-level dirty flag may still change —
strip indicators update, half-content repaints on activate (the FCB view round-trip serves it).
No hidden background editing exists (single-user modal keyboard), so no coherence hazards
beyond repaint-on-activate.

SWITCH CHORD: deliberately NOT chosen here. Exhaustive census first (S0): FCTN+letter space,
FCTN+symbols, bare symbol keys, double-chord idioms; constraints = zero collisions with
documented bindings (manual §8.9 + shortcuts table + keymap tables including 2026-12-30's
additions); preferred patterns = tonight's precedents (contextual dispatcher where sensible).
Census output reaches the owner as a shortlist with per-option doc implications. Same discipline
applies to the detach chord (§8) and later resize chords (§9).

## §6. Feature scoping matrix (v1 defaults)

| System               | v1 behavior                                                                    | Rationale |
|----------------------|--------------------------------------------------------------------------------|-----------|
| Editing/cursor       | Active pane only                                                               | Core requirement |
| Pickers/menu loads   | Target ACTIVE pane's slot; occupied → existing confirm-replace (takeover primitives of 2026-12-30 reused) | Proven machinery |
| ^K buffer list       | Unchanged navigator: ENTER/digits activate INTO the active pane (confirm if occupied); NEW: on-screen marker for bound panes (distinct from dirty `*`) — question Q4 | Reuse beats invention |
| ctrl-digit jumps     | Replacement-into-active-pane semantics (v1); never auto-rebind both panes      | Predictable |
| Search family        | ACTIVE pane only; Find: on active strip only; index/count semantics unchanged  | Shared global index RAM cannot serve two result sets (§0 finding 4) |
| Goto-line            | Active pane                                                                    | Natural |
| Error/info panes     | Transient full-width region wins while visible; split resumes on dismissal (§7)| Existing shrink-consumer behavior |
| Ruler                | Decision D4 — hide-in-split recommended v1                                     | Per-pane gutters multiply cost |
| Quit/save-all flows  | UNCHANGED (they enumerate slots, not screens); dialogs draw full-width over split | Zero regression surface |
| Special files        | Split DISABLED while a special file displays (auto-collapse; honest hint if space) | Exclusive-screen assumption precedent |
| Detach/close pane    | §8 — detach recommended                                                        | Owner requirement 5 |
| Horizontal scroll    | Decision D6 — shared state v1 recommended                                      | Lens-swap carries current offset; divergence later |

## §7. Coexistence rules

- Error/info pane visible: pool shrinks by 3 rows (existing calc.scrrows consumer); per-pane
  budgets recompute per policy — proposal: fixed floors preserved, shrink eats pane B first,
  never below the minimum floor (D5).
- Ruler visible: −1 row from the pool, same policy.
- Dialogs (all families, including the enriched Load-into-buffer panel): modal full-width over
  frozen beneath-state; on dismiss BOTH halves fully repaint (simplicity beats incremental
  heroics at these sizes; avoids partial-copy staleness bugs of the dumpdirty class).
- Any geometry leaving usable text rows < 2×floor: split REFUSES to engage with an honest
  status hint — never render a degenerate one-row pane.

## §8. Closing a pane (owner requirement 5) — decision D2

Two readings, both viable:

(a) DETACH (recommended v1): remove the pane from screen; the BUFFER stays fully alive in its
    slot (dirty state, view state, SAMS runs untouched); re-openable via ^K/digits/pickers into
    either pane; the view collapses to the remaining buffer at full height through the existing
    activate/redraw path. Safe, reversible, zero data-semantics change.
(b) TRUE CLOSE (later option): actually close the buffer with the F6-style dirty-confirm
    machinery. More destructive; worth it only if the owner wants screen-cleanup == slot-cleanup.

Recommendation: ship (a); revisit (b) after usage. Its chord joins the S0 census shortlist.

## §9. Movable splitter (designed-for now, implemented in S3)

`tv.split.posA` is the single source of truth; renderers, calculators and routing derive from
it. v1 writes the nominal half. S3 adds grow/shrink chords (census-assigned) with clamp rules:
per-pane minimum floor (D5), maximum = pool − other-minimum − divider, per-mode maxima from §3.
Render generalization: the dumpdirty-family copier accepts variable window ranges — applying
the #151 lesson directly (countdown seeds scale with window rows, seed = rows+1 convention)
plus dedicated off-by-edge tests for the exact bug class that stalled displays earlier. Resize
repaint = full redraw of both halves; frame cost measured against kbd-timing expectations at
S3 acceptance (risk R5 governs the always-on routing consult).

## §10. Execution phases (each independently shippable/reviewable; NO code before greenlight)

- **S0 — design spike** (~1 session): harness-dump exact chrome geometry per mode × ruler ×
  error-pane → definitive §3 table + floor proposals; tv.free headroom audit → state allocation
  (§4) or alternative home; EXHAUSTIVE chord census → switch/detach/(resize) shortlist → owner
  picks; lens-swap feasibility validation (§5); rambuf shadow-budget check (concurrent per-half
  regions vs serialized copiers — measures whether risk R3 materializes); bank inventory for
  projected modules (~b9 host; stub needs; registry-last-commit strategy). Deliverable: locked
  constants + chords + allocation + go/no-go per sub-phase, with D2–D7 ratified (D1 closed by
  the 2026-12-31 ruling).
- **S1 — core engine** (~1–2 sessions): mode word + budget calculator; dual strips; lens-swap
  routing; switch chord; open-B flow via picker/takeover targeting; detach + collapse;
  repaint-on-activate. Tests: new splitview case family (per-mode layout asserts, routing,
  detach/reattach cycles, refusal cases). Full ×3 suites; regression watch: multifile.test.cjs
  (activation interplay), find/replace suites, boot smoke.
- **S2 — integration depth** (~1 session): search scoping + Find:-strip; goto-line; ^K
  on-screen markers (Q4); special-file auto-collapse; error-pane coexistence; quit-flow soak;
  slottag/topline wording; manual .md sources (new section + shortcuts table) — regen screenshots
  flagged for the canonical pass (new figures: split view per mode).
- **S3 — movable splitter** (~1 session): posA machinery, resize chords, clamps, copier
  generalization + off-by-edge tests, resize perf check.
- **S4 — RETIRED.** Was "vertical feasibility spike"; cancelled by the owner ruling of
  2026-12-31 morning (orientation question closed). Phase letter kept as a tombstone so any
  notes referencing S0–S5 phase labels stay unambiguous.
- **S5 — polish/docs**: regeneration inputs, PDF pass coordination; noted-not-planned extras
  (cross-pane synchronized scrolling belongs here as pure exploration if ever).

## §11. Testing & verification strategy (patterns proven 2026-12-30)

Headless-first: screen-text scanners, colorRows attribute reads, symbolAddress peeks; staged
DSKs with distinguishable tokens; USER-PRODUCIBLE STATES ONLY in committed tests (no memory
pokes — house precedent). Coverage ×3 modes {2480,3080,6080}; known-red-floor discipline
(currently {kbd drop pins ×2} post-#151); kbd-timing watched for indirect regressions from the
routing consult. Build discipline per the night's accumulated lessons: case-INSENSITIVE abort
grep (build.sh prints lowercase 'Assembly aborted'), explicit-path build/ restores (never
blanket over hand-edited inputs — the registry hazard), gen_vectors check after any registry
contact, bank_report before placing code in tight banks. Fence awareness for future execution
lanes: multifile/replace/loadbuf case files, manual §8.x proximity zones, pane.cmdb.draw
neighbors — merge sequencing stays central.

## §12. Open decisions for owner (none block S0 except chords)

- D1. ~~Vertical confirmation~~ **RESOLVED — owner ruling 2026-12-31 morning: stacked-only;
  vertical discarded.** Closed; no further action.
- D2. Pane-close semantics: detach (recommended) vs true-close vs both-later.
- D3. Divider visuals: dedicated row vs strip-styled separator vs blank gap (±1 row math).
- D4. Ruler in split: active-pane gutter vs hidden (hide recommended v1).
- D5. Minimum pane floor (rows) + degenerate-refusal threshold.
- D6. Horizontal scroll: shared v1 (recommended) vs per-pane from day one.
- D7. Active-pane visual language: inverted strip vs '(here)' marker vs both.
- Chords: owner picks switch/detach/(resize) from the S0 census shortlist.
- Q4/Q5 flavor questions: ^K on-screen marker style; session-persistence of split layout
  (recommended: no for v1).

## §13. Risks register

- R1 tv.struct saturation (words may not fit above +232) → S0 audit; alternative scratch home.
- R2 Lens-swap fails under stale fb-pointer tenants → S0 tenant sweep; fallback duplicated
  per-pane structs if RAM allows.
- R3 rambuf shadow duplication exceeds budget → serialize copiers per lens-switch; worst case
  per-pane full redraws on switch (acceptable at these sizes).
- R4 2480 degeneracy → floor + refusal rules convert it into honest behavior.
- R5 kbd-latency regression from routing consult → S1 acceptance measures against pin references.
- R6 Chord-space exhaustion (ctrl letters proven全bound 2026-12-30) → census-before-promise.
- R7 ~~Vertical ambition creep~~ RETIRED — the scope decision closed it (owner ruling
  2026-12-31 morning; see §2/D1). No gate needed; recorded so the register's history stays legible.
- R8 Merge collisions with the pending night-batch lanes (data.dialogs/manual proximity) →
  execution schedules AFTER the batch lands; fences re-scoped at spawn.

## §14. Non-goals for v1 (explicit)

Three-way splits; persistent split layout across sessions; cross-pane synchronized scrolling;
search spanning both panes; mouse/pointing anything; per-pane fonts or colorscheme divergence.
VERTICAL split is no longer a "goal question" at all — it is DISCARDED by owner ruling
(formerly listed here as a deferred non-goal; the distinction matters for scope honesty).
Everything else in this section remains future-exploration candidates only; none scheduled.

— End of WIP plan (v2, post-ruling). Awaiting owner greenlight + S0 ratification of D2–D7 and
the chord census. Orientation question CLOSED.