# WIP — split-screen editing (two buffers visible at once)

Planning artifact, night session of 2026-12-30. Grounded against origin/dev @ `4657dbdb`
(#151 merged). **Status: PLANNING ONLY — no source code exists for this feature and none is
to be written until the owner greenlights execution** (S0 ratification of the open decisions
below comes first). No branch yet; when execution starts, this file travels with the S0/S1
branch and becomes its living log, per the house pattern of WIP-multi-file-buffer.md.

> **EXECUTION UPDATE — 2026-12-31 night:** owner greenlit execution ("Start working on the
> split view requirement... new branch starting from dev"). Branch `feat-split-view` created
> from origin/dev @ `4b07f4d9`; **S0 (design spike) EXECUTED** by an autonomous worker lane
> under documented provisional decisions (owner absent, revisitable at PR review). Findings
> are folded into §§3/4/5/7/12/13 below marked `[S0]` and carried in full in the new
> **§15 execution log**. No source code was written — S0 delivers locked constants, chord
> picks, allocations and go/no-go per the phase contract in §10. Measured numbers supersede
> the nominals where they differ; the nominals are kept as the record of what was hypothesized.

> **EXECUTION UPDATE — 2026-12-31 night:** owner greenlit execution ("Start working on the
> split view requirement... new branch starting from dev"). Branch `feat-split-view` created
> from origin/dev @ `4b07f4d9`; **S0 (design spike) EXECUTED** by an autonomous worker lane
> under documented provisional decisions (owner absent, revisitable at PR review). Findings
> are folded into §§3/4/5/7/12/13 below marked `[S0]` and carried in full in the new
> **§15 execution log**. No source code was written — S0 delivers locked constants, chord
> picks, allocations and go/no-go per the phase contract in §10. Measured numbers supersede
> the nominals where they differ; the nominals are kept as the record of what was hypothesized.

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

**[S0] VERIFIED by harness dump — the nominals hold, with one framing correction.** The
definitive per-mode table (pool = rows 0..botrow−1, i.e. the identity row PLUS the fb window;
chrome = botrow only) and the derived split nominals live in §15.2. Headline: pools 23/29/59
at base geometry → strips consume 2 → **10+10 / 13+13 / 28+28 with ONE slack row in every
mode** (the doc's hypotheses assumed a 20/26/56 pre-deduction pool; the measured pool is one
row larger per mode because row 0 — today's global identity line — becomes available as
pane-A's strip). A dedicated divider row (D3 option b) fits EXACTLY at base geometry in all
three modes (1+10+1+10+1 = 23 etc., zero slack); the strip-styled option preserves the slack
row for §7 chrome-pressure shrink — see the D3 ratification in §12.

**[S0] VERIFIED by harness dump — the nominals hold, with one framing correction.** The
definitive per-mode table (pool = rows 0..botrow−1, i.e. the identity row PLUS the fb window;
chrome = botrow only) and the derived split nominals live in §15.2. Headline: pools 23/29/59
at base geometry → strips consume 2 → **10+10 / 13+13 / 28+28 with ONE slack row in every
mode** (the doc's hypotheses assumed a 20/26/56 pre-deduction pool; the measured pool is one
row larger per mode because row 0 — today's global identity line — becomes available as
pane-A's strip). A dedicated divider row (D3 option b) fits EXACTLY at base geometry in all
three modes (1+10+1+10+1 = 23 etc., zero slack); the strip-styled option preserves the slack
row for §7 chrome-pressure shrink — see the D3 ratification in §12.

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

**[S0] AUDIT VERDICT — the words FIT above tv.free; R1 CLOSED; no alternative home needed.**
Measured facts (method in §15.3): tv.free = tv.struct+232 (>a2e8, equ.asm) with fb.struct at
>a300 → **24 contiguous unused bytes**; a src-wide literal/equate sweep (>a2e*>a2f*) and a
build/list label-address sweep over >a2e8..>a2ff come back clean except the tv.free marker
itself. Candidate set fits with room to spare: `tv.split.mode`(+232), `tv.split.active`(+233),
`tv.split.aSlot`(+234), `tv.split.bSlot`(+235), `tv.split.posA`(+236) — all byte-typed (slot
values ≤ edb.table.max=10, so the >ff-unbound sentinel is valid on a byte; posA max 58 fits a
byte), word-pad to +238 → 7 bytes used, 17 spare. Lens state needs NO new resident storage:
the FCB snapshot already carries fb.topline/column/vwco/fbrow (@232/234/236/250 — richer than
§0 finding 1 stated, which cited only topline/fbrow) and edb.table.asm holds the symmetric
save/restore pair (verified :339-356 save, :432-448 restore). Transient render words
(prevcursor/yxsave/curtoggle/cursor.state/scroll) need no persistence because pane switch
repaints fully anyway (v1 semantics). rambuf shadow budget (R3): the dumpdirty-family loop
state slices are INTRA-CALL exclusive by documented design (fb.dumpdirty.asm memory map);
serialized per-pane copies reuse one slice — no duplication, budget untouched (§15.4).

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

**[S0] CENSUS COMPLETE — full surface map, shortlists, live-validated provisional picks in
§15.5.** Headline findings: (a) the law held — ALL 26 ctrl+letters plus ctrl-comma/dot/slash/
space are bound in editor scope; (b) FOUR globally inert distinct chords exist and were
live-validated inert through the emulator (screen-identical after press, control chord fires):
**FCTN+Q (>c5), FCTN+N (>c4), FCTN+, (>b8), ctrl+plus (>9d)**; (c) FCTN+W (>7e) is unbound but
NOT silent — it types '~' (measured: edk.fb.char passes any code >20..>7e through as a
character; pre-existing fallthrough behavior, reported not fixed — outside this lane);
(d) FCTN+a/c/f/g/i/o/p/r/t/u/z equate to >00 — indistinguishable, unusable; (e) bare symbols
in editor scope type into the buffer (unusable as global chords); (f) no native double-chord
engine exists — stateful prompts/dispatchers are the house substitute. Provisional picks
(owner ratifies): switch = **FCTN+N**, detach = **FCTN+Q** (Q-exit ladder rationale + flagged
adjacency risk), S3 resize = **ctrl+plus grow / FCTN+, shrink** (the last inert pair; census
notes the global silent-chord space is then EXHAUSTED — future chords must take the
contextual-dispatcher shape).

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

**[S0] MEASURED COEXISTENCE FACTS + FLOOR NUMBERS (detail in §15.2/§15.6).** One discovery
changes how S1 must compute budgets: **the error/info-pane shrink is LAZY** —
`pane.errline.show` calls `fb.calc.scrrows` BEFORE raising `tv.error.visible`
(source order verified, pane.errline.asm:173-175), so while a pane is visibly up,
`fb.scrrows` still reads the unshrunk max (measured: 22 at 2480 during display); the
recompute lands on the next editing action (measured: 22→19 after one typed character).
Consequence (prerequisite P1 for S1): the split budget calculator must DERIVE its pool from
`fb.scrrows.max` minus the deduction terms at engage-time and must never trust the
`fb.scrrows` word blindly; force a recompute after any visibility transition. Also measured:
`tv.error.visible` reads >ffff right after show and normalizes to 1 after recompute — tests
must treat it as nonzero, not ==1. D5 floor proposal from these numbers: **minimum 4 text rows
per pane (strips excluded); refuse-to-engage threshold pool−2 < 8; S3 clamp max = pool−2−floor(other)**
— every measured state passes with margin (smallest pool 19 → 17 text rows ≥ 8).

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

**[S0 executed 2026-12-31 night lane — results, go/no-go per phase and the revisit matrix live
in §15; the S0 bullet below is the original contract, kept as written.]**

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

**[S0] STATUS: all decided provisionally by the execution lane (owner absent by directive).
Every entry below is ORCHI-PROVISIONAL and flagged REVISITABLE at PR review; rationale carries
the measurement evidence so a revisit costs minutes, not a spike.**

- D1. ~~Vertical confirmation~~ **RESOLVED — owner ruling 2026-12-31 morning: stacked-only;
  vertical discarded.** Closed; no further action.
- D2. Pane-close semantics: detach (recommended) vs true-close vs both-later.
  **[S0] ORCHI-PROVISIONAL: DETACH (option a), per the doc's own recommendation. True-close
  (F6-style dirty-confirm machinery) noted as the future option after usage. REVISITABLE.**
- D3. Divider visuals: dedicated row vs strip-styled separator vs blank gap (±1 row math).
  **[S0] ORCHI-PROVISIONAL: STRIP-STYLED SEPARATOR. Evidence-based decision (§15.2): a
  dedicated row FITS exactly at base geometry in all three modes but consumes the ONLY slack
  row each mode has; the strip-styled option keeps that slack for the §7 chrome-pressure
  policy (pane-shown shrink eats pane B first) and reuses an existing render idiom (#172
  dialog-parity header: >01-filled rule row) at zero row cost. The dedicated-row-fits finding
  is recorded here so the owner can reverse with full information. REVISITABLE.**
- D4. Ruler in split: active-pane gutter vs hidden (hide recommended v1).
  **[S0] ORCHI-PROVISIONAL: HIDDEN in split v1 (per recommendation). Per-pane gutters multiply
  dumpdirty composite cost and the pool already runs tightest at 2480. Revisit belongs with
  S3/S5 if owners miss it. REVISITABLE.**
- D5. Minimum pane floor (rows) + degenerate-refusal threshold.
  **[S0] ORCHI-PROVISIONAL from measured pools (§15.2/§15.6): floor = 4 text rows per pane
  (identity strips excluded); refuse-to-engage when pool − 2 strips < 8; S3 clamp max =
  pool − 2 − floor(other pane). All measured states pass with margin. The 4-vs-5 comfort
  question is taste — REVISITABLE.**
- D6. Horizontal scroll: shared v1 (recommended) vs per-pane from day one.
  **[S0] ORCHI-PROVISIONAL, refined by evidence: scroll KEYS route to the active pane (the
  single-active model forces this anyway), and NO explicit shared-state mechanism is needed —
  fb.vwco already round-trips PER SLOT through the FCB snapshot (@236, verified in
  edb.table.asm), so each pane naturally keeps its own offset across switches. The doc's
  "shared vs per-pane" framing dissolves; v1 gets per-slot persistence for free. REVISITABLE
  only if the owner wants BOTH panes visibly scrolled in lockstep (a §14 non-goal anyway).**
- D7. Active-pane visual language: inverted strip vs '(here)' marker vs both.
  **[S0] ORCHI-PROVISIONAL: BOTH, and they fit. Evidence (§15.7): per-cell F18A attributes
  give inverted-video strips (tv.topcolor precedent colors the identity row; cellColors harness
  reads per-cell ink/paper); the '(here)' vocabulary exists verbatim (txt.loadbuf.here,
  dialog.loadbuf.panel.asm:303, used at row columns [69..74]); the strip column map has room
  (slot tag 0-2, name 3-51, marker zone 52+, per edb.file.slottag.asm's documented layout) —
  an 80-column strip carries '#N NAME*' plus a right-zone '(here)' cleanly. Inverted strip =
  primary glanceable indicator; '(here)' = unambiguous textual backup. REVISITABLE (taste).**
- Chords: owner picks switch/detach/(resize) from the S0 census shortlist.
  **[S0] PROVISIONAL PICKS MADE (§15.5, live-validated inert): switch = FCTN+N (>c4, "Next
  pane"); detach = FCTN+Q (>c5, Q-exit ladder: contextual ^Q clears search results → FCTN+Q
  detaches a pane → ^Q quits — adjacency risk WITH the ^Q quit family FLAGGED for the owner);
  S3 resize = ctrl+plus (>9d) grow / FCTN+, (>b8) shrink, documented as a split-mode pair.
  Runners-up and rejected surfaces all documented in §15.5. OWNER RATIFIES AT REVIEW.**
- Q4/Q5 flavor questions: ^K on-screen marker style; session-persistence of split layout
  (recommended: no for v1).
  **[S0] Q4 ORCHI-PROVISIONAL: mark pane-bound slots in the buffer-list rows with '(A)'/'(B)'
  parentheticals in the EXISTING spacer columns [69..73] of the bufrow layout — distinct from
  the dirty '*' ([65..66]) and locked 'L' ([67..68]) marks, reusing the parenthesized-word
  house style, zero layout displacement (§15.7). Q5 ORCHI-PROVISIONAL: NO cross-session
  persistence in v1 (per recommendation; split layout is session-global UX per §4). REVISITABLE.**

## §13. Risks register

- R1 tv.struct saturation (words may not fit above +232) → S0 audit; alternative scratch home.
  **[S0] CLOSED — fits: 24 unused bytes above tv.free, candidate set uses 7 (§4 verdict, §15.3).**
- R2 Lens-swap fails under stale fb-pointer tenants → S0 tenant sweep; fallback duplicated
  per-pane structs if RAM allows.
  **[S0] MITIGATED — GO on single-struct lens-swap: no cached-pointer tenants found (all
  consumers read live words; house rule documented at edb.find.replace.asm:219); the
  duplicated-struct fallback has NO 256B-contiguous resident home and buys nothing in v1
  (§15.4). Fallback stays NOT-GO unless S1 discovers a hidden tenant class.**
- R3 rambuf shadow duplication exceeds budget → serialize copiers per lens-switch; worst case
  per-pane full redraws on switch (acceptable at these sizes).
  **[S0] DOES NOT MATERIALIZE in v1 — serialized copiers reuse the intra-call-exclusive state
  slices; no duplication needed (§15.4).**
- R4 2480 degeneracy → floor + refusal rules convert it into honest behavior.
  **[S0] ADDRESSED by the D5 numbers: every measured 2480 state (worst pool 19) clears the
  2×floor+strips threshold with margin; refusal path remains for S3 resize extremes.**
- R5 kbd-latency regression from routing consult → S1 acceptance measures against pin references.
- R6 Chord-space exhaustion (ctrl letters proven全bound 2026-12-30) → census-before-promise.
  **[S0] CENSUS DONE — four inert chords found, live-validated, and allocated (switch/detach/
  grow/shrink); silent global chord space is EXHAUSTED after these picks — any FUTURE chord
  must use the contextual-dispatcher shape (§15.5).**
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

------------------------------------------------------------------------

## §15. S0 EXECUTION LOG — 2026-12-31 night lane

Status: COMPLETE. Branch `feat-split-view` from origin/dev @ `4b07f4d9`. Lane scope honored:
this doc + untracked `scratch/splitview-s0/` probes only; zero source/test/manual edits.
Every number below cites its measurement method. Honesty notes: anything not measured in-lane
is marked SOURCE-DERIVED or ESTIMATE and listed in §15.9 OPEN items.

### §15.1 Method & tooling

- Baseline build gate: `bash build/build.sh 2480 3080 6080` on a pristine provisioned worktree
  (real spectra2 copy from wip-srchpersist lineage, tests/node_modules symlink, JS99ER_HOME=
  /Users/filipvv/github/js99er). Gate results per shipping §5: abort-grep clean (only the known
  "bank under 128 bytes spare" warnings), three fresh 131072-byte composites,
  `gen_vectors.py check` = "src matches registry" (with the four known '@vectors header
  declares X/52' WARNs).
- Probes (all scratch, all user-producible states only): `probe-geometry.cjs` (12-state screen
  dump × white-box peeks), `probe-paneshrink.cjs` (lazy-shrink timing), `probe-chords.cjs`
  (chord inertness + firing control). Idioms reused from prior art: probe-panechrome.cjs raw
  name-table reads, errpane.test.cjs info-pane route (dirty + FCTN+M), linenum.test.cjs /
  settings.test.cjs ruler routes (STEVCFG 'RULER = ON'), symbolAddress peeks.

### §15.2 Definitive geometry table (MEASURED)

Screen chrome is identical in structure across modes (verified by dump): row 0 = pane.topline
identity/message row (slot tag '#N' cols 0-2, filename from col 3, op-message overlays);
rows 1..fb.scrrows.max = framebuffer text window (vdp.fb.toprow.sit = sit.base+>50 → row 1);
final row = shared botrow status/key row. fb.scrrows.max = pane.botrow−1 = **22 / 28 / 58**
(measured peeks; equ.vdp.*.asm constants 23/29/59 confirm).

POOL = rows available to the split layout (row 0 + fb window) = scrrows.max + 1 base:

| State (deduction sources)              | 2480 | 3080 | 6080 | Method            |
|----------------------------------------|------|------|------|-------------------|
| Base (no chrome)                       | 23   | 29   | 59   | measured peek+dump|
| Ruler on (−1)                          | 22   | 28   | 58   | measured (STEVCFG)|
| Error/info pane visible (−tv.error.rows=3) | 20   | 26   | 56   | measured (FCTN+M route); tv.error.rows=3 peeked in all modes |
| Ruler + pane                           | 19   | 25   | 55   | measured          |
| Master-catalog special file (−1)       | —    | —    | —    | SOURCE-DERIVED ONLY (fb.calc.scrrows.handle.mc; not exercised in probes — §15.9) |

Split nominals (strip-styled separator per D3; strips consume 2 rows):

| Mode | Pool (base) | Text budget | Nominal split | Slack |
|------|-------------|-------------|---------------|-------|
| 2480 | 23          | 21          | **10+10**     | 1     |
| 3080 | 29          | 27          | **13+13**     | 1     |
| 6080 | 59          | 57          | **28+28**     | 1     |

Deduction coexistence (§7 policy, shrink eats pane B first): worst measured state 2480
ruler+pane gives pool 19 → 17 text rows after strips → e.g. 10+7 or 8+9; floors hold (D5).
Dedicated-divider variant (D3 option b, recorded for revisit): fits EXACTLY at base geometry
in every mode (1+A+1+B+1 = pool, zero slack) but consumes the slack row that §7 shrink policy
wants for pane B under chrome pressure — the evidence behind the D3 strip-styled pick.

LAZY-SHRINK discovery (measured, probe-paneshrink.cjs): during visible info pane at 2480,
fb.scrrows read 22 (unshrunk); one typed character later it read 19. Cause verified in source:
pane.errline.show computes scrrows BEFORE setting tv.error.visible (:173-175). Also observed:
tv.error.visible = >ffff right after show, 1 after recompute. Prerequisite P1 for S1 follows
(§15.8). This also means the existing error pane visually overlaps the bottom 3 fb rows until
the next recompute — partial-dump copies of those rows could in principle paint over the pane;
not probed further (outside S0 scope) but flagged for the S2 error-pane coexistence work.

### §15.3 tv.struct allocation audit (MEASURED) — R1 CLOSED

- tv.free = tv.struct+232 = >a2e8 (equ.asm:366, confirmed); fb.struct begins >a300 → 24
  contiguous bytes unused.
- Sweep 1: grep src for literals/equates matching >a2e?/>a2f? — no hits.
- Sweep 2: build/list label-address scan over >a2e8..>a2ff — only the tv.free marker itself
  (emitted in all 16 banks' listings).
- Candidate words (house style): tv.split.mode(+232) 0=off/1=stacked-h; tv.split.active(+233)
  0=A/1=B; tv.split.aSlot(+234)/tv.split.bSlot(+235) slot indices (>ff unbound — valid on a
  byte since edb.table.max=10); tv.split.posA(+236) pane-A text-row budget (max 58, byte).
  Word-pad to +238 → 7 bytes, 17 spare.
- Lens state needs NO new resident storage: FCB snapshot carries fb.view anchors ALREADY —
  edb.fcb.topline@232, .column@234, .vwco@236, .fbrow@250 (equ.asm:685-694; richer than §0
  finding 1 claimed) — with symmetric save/restore code verified in edb.table.asm (:339-356
  writes fb→FCB incl. the comment "the pair is all a slot needs"; :432-448 restores FCB→fb).
  Pane switch = activate-slot machinery, which already round-trips these.
- Alternative homes surveyed and rejected as unnecessary: fh tail 20 B (+236..+255), edb tail
  34 B (+222..+255), heap tail 32 B (>f8e0..>f8ff), core1/core2 pages fully tenant-mapped.

### §15.4 rambuf shadow budget + lens-swap feasibility (ANALYZED vs source) — R2 GO, R3 clear

rambuf (= core2.top, >a100) tenant map (equ.asm anti-collision artifact + fb.dumpdirty.asm
memory notes): +0..+7/+0..+4 mknum digit scratch; +8..+14 fb.linenum.dump-owned; +16..+22 raw
 copier loop state; +32..+113 transient filename/dirty-list compose areas; +48..+56 gutter
copier loop state; +120..+255 RESERVED tv.unsaved.msg. The copier slices are documented
INTRA-CALL exclusive ("cooperative execution means no task/interrupt interleaves mid-call",
fb.dumpdirty.asm header). Serialized per-pane copies reuse ONE slice set → no duplication,
no budget breach. Concurrent dual-half copying would need a second ~8 B slice ONLY if S1
interleaves mid-call — not planned (v1 repaints on activate). R3 does not materialize.

Lens-swap tenant sweep (the tv.pane.type-sweep template applied to fb view state):
- Consumers of fb.prevcursor/yxsave/cursor.state/current/top.ptr/row/column/vwco span ~30
  modules (grep census); ALL read through live words at point of use. The house rule is
documented verbatim at edb.find.replace.asm:219: "addressed through @fb.top.ptr instead of
keeping pointers alive." No cached-pointer tenant found anywhere in src.
- Swap set: the 4 view anchors ride the FCB round-trip (§15.3); transient render words
  (prevcursor, yxsave, curtoggle, cursor.state, scroll flag, row.length/row.dirty) are
  invalidated/recomputed by the repaint-on-activate that v1 mandates anyway; the 29-word
  fb.rowdirty block clears on swap via the existing @film idiom; fb.dirty/status.dirty raise
  to force the full repaint.
- Cost: ~10-15 word MOVs + flag-block clear + the full SIT repaint (≤58×80) — the repaint
  dominates and happens on EVERY buffer activate today. The always-on routing consult (R5)
  is one word-read (tv.split.active) before handler dispatch.
- Duplicated-struct fallback (R2): fb.struct is exactly 256 B with the tail fully used
  (fb.free "+256 — **none**", equ.asm:418); no other ≥256 B contiguous resident CPU-RAM block
  exists (tails above; >a000->afff is the SAMS page-#04 mapped window per the dirtyrow
  placement trap; the edb table maps through the >b000 window). A fallback would require a
  SAMS-window remap — invasive, and buys NOTHING in v1 because the inactive pane renders
  STATIC from last-painted SIT rows regardless. **VERDICT: GO single-struct lens-swap;
  fallback NOT-GO unless S1 finds a hidden tenant class.**

### §15.5 Chord census (EXHAUSTIVE) — surfaces, shortlists, picks

Surfaces mapped (all read-only source verification + emulator validation):
1. Keymap tables: data.keymap.actions.asm (assembled bank-1 ONLY — the single inclusion site,
   verified) with editor (pane.focus.fb), cmdb (pane.focus.cmdb) and dialog-ID scopes; first
   match wins; scope test = word-compare against tv.pane.focus OR cmdb.dialog
   (edk.key.process.asm steps 5-8). Unbound keys fall through to addbuffer → edk.fb.char.
2. ctrl+letters: ALL 26 bound in editor scope (law re-confirmed entry-by-entry). ctrl symbols:
   comma/dot/slash/space bound; **ctrl.plus (>9d) UNBOUND**. Observed duplicates inside the
   editor table: ^L (del_eol first, cmdb.lock later) and ^G (dialog.goto first, block.goto.m1
   later) — first-match-wins shadows the later entries in fb scope; lock/goto remain reachable
   via menu paths. Reported for owner awareness; NOT touched (read-only lane).
3. FCTN+letters: distinct non-zero scancodes exist for b,d,e,h,j,k,l,m,n,q,s,v,w,x,y plus
   digits 0-9 and symbols dot/comma/plus (equ.keys.asm hardware table). Bound: b,d,e,h,j,k,l,
   m,s,v,x,y + digits + dot + plus. **Unbound-and-silent: q (>c5), n (>c4), comma (>b8).**
   **Unbound-but-NOT-silent: w (>7e) types '~'** (measured — edk.fb.char passes any code in
   >20..>7e through as a character; pre-existing fallthrough, reported not fixed). Zero-code
   letters (a,c,f,g,i,o,p,r,t,u,z ≡ >00): indistinguishable from each other/no-key — unusable.
4. Bare symbols/letters in editor scope: type into the buffer (measured behavior of the
   fallthrough) — dead as global chords; some dialogs swallow ranges (SPACE-close fallback,
   id≥100 pickers).
5. Special paths: ctrl+space answered by direct CRU read before the keymap (block.mark);
   ENTER/F9/etc. reserved to dialogs.
6. Double-chord idioms: NO native two-key sequence engine in the tree; the house substitutes
   are stateful prompts (replace prompt rebinding ENTER/^R/^N/^A) and single-dispatcher
   keycode readers (dialog.bufs.key, edk.act.loadbuf.key, edk.act.quit.key). Avoid double
   chords in v1.
7. Contextual precedents (the models): dialog-ID-scoped shadowing; state-dependent retarget —
   contextual ^Q search-clear (branch fix-search-exit-key, 5016abac/3ec928e8/6470076f, pending
   merge at S0 time); tonight's busy-line channel (pane.botline.busy.on bottom-row transient,
   fdbb9a51).
8. Live validation (probe-chords.cjs, 3080, settled presses): fctn+q / fctn+n / fctn+, /
   ctrl+plus all left the screen TEXT-IDENTICAL and changed no dialog/lines state; control
   fctn+m FIRED (info pane up). Caveat recorded: emulator keycode1 peeks read 0 at sample time
   (post-release clearing) — positive scancode arrival rests on the equ.keys.asm hardware
   table + spectra2 having no interception of >c5/>c4/>b8/>9d (grep clean), NOT on emulator
   observation. S1 acceptance must pin arrival (prerequisite P5).

SHORTLISTS AND PICKS (ORCHI-PROVISIONAL; owner ratifies at review):

| Chord | Pick | Scancode | Status | Reasoning | Runner-up |
|-------|------|----------|--------|-----------|-----------|
| Switch pane | **FCTN+N** | >c4 | inert (validated) | "Next pane" mnemonic survives the manual's shortcuts table cleanly; sits outside the documented FCTN nav cluster (J/K words, E/X lines) so no family confusion | FCTN+Q (>c5, inert; weaker mnemonic, ^Q-family adjacency) |
| Detach pane | **FCTN+Q** | >c5 | inert (validated) | Q-exit ladder: contextual ^Q clears search results → FCTN+Q detaches a pane → ^Q quits the app — one semantic family, three levels. ADJACENCY RISK FLAGGED: users may confuse FCTN+Q with the documented ^Q quit contract | Ride the ^K File-Buffers dispatcher (zero new global chord; F6-close-buffer precedent zone; more friction); FCTN+, (>b8, inert, zero baggage, zero mnemonic) |
| Resize grow (S3) | **ctrl+plus** | >9d | inert (validated) | "plus adds rows" — the only self-documenting resize direction available; meaningful only when tv.split.mode=1 → document as split-mode pair | — |
| Resize shrink (S3) | **FCTN+,** | >b8 | inert (validated) | No minus scancode exists (fctn-minus/ctrl-minus not in the hardware table); comma is the last silent chord left. Pair-doc it with ^+ | Context dispatcher inside the ^K dialog (dialog.bufs.key already reads keycode1; zero global collision) if the owner rejects ',' |

Census law noted for the future: after these four picks the globally silent chord space is
EXHAUSTED — any further chord MUST take the contextual-dispatcher shape (state-gated meaning)
rather than a new global binding.

Doc implications of the picks (S2 work): manual §7.x movement/§8.2 several-files sections +
the shortcuts table gain the switch/detach rows; the resize pair lands in the future split
section; optionally the Shortcuts menu panel could carry switch/detach as marked actions (the
panel's vocabulary is toggle-centric today — taste call at S2).

### §15.6 Floors & refusal thresholds (D5 input, from §15.2 numbers)

- Minimum floor: **4 text rows per pane** (identity strips excluded — they are fixed chrome).
- Refuse-to-engage: pool − 2 strips < 2×floor (=8) → honest status hint, never engage
  (extends the §7 rule with concrete numbers). Every measured state passes: smallest pool 19
  (2480 ruler+pane) → 17 ≥ 8.
- S3 clamp: posA ∈ [floor, pool − 2 − floor]; per-mode maxima derive from the §15.2 table.
- Comfort question (4 vs 5 rows) is owner taste — the numbers don't bind either way at v1
  nominals (10/13/28 far above both).

### §15.7 Indicator vocabulary survey (D7/Q4 input)

Existing marks (all verified in source): dirty '*' at bufrow columns [65..66] and botrow's
INS-zone '*'; locked 'L' at [67..68]; '(free)' for free slots (txt.bufs.free); '(here)' for
the ACTIVE slot in the Load-into-buffer panel (txt.loadbuf.here, dialog.loadbuf.panel.asm:303,
used at [69..74]); spacer columns [69..73] otherwise empty; count column [74..78]. Top line:
'#N' tag cols 0-2 (edb.file.slottag.asm documents the full column map incl. the col-52 marker
zone), filename 3+, one-shot op overlays transient. Per-cell F18A ink/paper attributes exist
for every cell (cellColors harness reads them; tv.topcolor/tv.botcolor color the chrome rows)
→ inverted-video strips are implementable with existing machinery.

Q4 proposal: '(A)'/'(B)' parentheticals in the [69..73] spacer of bufrow rows for pane-bound
slots — distinct from '*' and 'L', house-style-consistent, zero layout displacement.
D7 proposal: inverted-video active strip (primary) + '(here)' in the strip's right zone
(backup); 80-column strips fit both cleanly given the column map above.

### §15.8 Bank inventory, residency plan & go/no-go (items 5, 7)

Measured headroom at head `4b07f4d9` (build-log bank table; CORRECTS the doc's remembered
numbers — b9 is 3502 not ~3570, b3 is 70 not 74; b2=6/b6=38/b1=42/b8=70 confirmed):

| Bank | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | a-d | e | f |
|------|---|---|---|---|---|---|---|---|---|-----|---|---|
| Spare B | 42 | **6** | 70 | 374 | 266 | 38 | 138 | 70 | **3502** | 7998 ea | 3474 | 5776 |

- Host: **bank 9** — the only roomy STUB-capable bank (gen_vectors STUB_BANKS = 1..9; banks
  a-f are EMPTY_STUB_BANKS placeholders). Slots ≤32 avoid extension islands; bank 9 declares
  16/52 used today. Projected size ESTIMATE (method: line-count proxy calibrated by the
  2026-12-26 bank-3→9 move precedent, dialog.hist+fav ≈ 744 lines ≈ 914 B measured): split
  engine + strips renderer + open-B/detach glue ≈ 600-800 lines ≈ **1.5-3 KB** → fits b9 with
  ~0.5-2 KB margin. ESTIMATE, not measurement — S1 re-measures after first assemble.
- Stub/vector needs: keymap action entries live in the BANK-1 table → each new cross-bank
  action costs a bank-1 stub record (~12 B measured precedent, dumpdirty comment) + a b9
  vector slot. Estimate 2-4 stubs ≈ 24-48 B against bank 1's 42 B spare — TIGHT. Relocation
  trigger: bank 1 below ~20 B spare after stubbing, OR engine above ~3.4 KB → prefer
  size-neutral stub-form swaps first (bank-refactor pitfall law), overflow host banks a-d
  (7998 B each, requires the gen_vectors EMPTY_STUB_BANKS promotion procedure).
- b2 = 6 B stands as a hard law for any dialog-adjacent change S1/S2 makes.
- Registry-last-commit strategy (S1): hand-edit build/vector-registry.txt ONLY; run
  gen_vectors.py generate then check (gate); never hand-edit generated rom.vectors/rom.stubs/
  equ.rom.build; sources+registry land together in the implementation commit; regenerated
  artifacts follow shipping §6 hygiene (ride the source commit or a realign chore); docs and
  tooling get their own commits.

GO/NO-GO PER SUB-PHASE:

- **S1 (core engine): GO.** Prerequisites discovered in S0:
  - P1: budget calculator DERIVES pool from fb.scrrows.max − deductions at engage-time; never
    trusts fb.scrrows blindly (lazy-shrink quirk, §15.2 measured); force recompute after
    visibility transitions.
  - P2: bank-1 stub budget is tight (42 B) — measure stub cost EARLY in S1, before writing
    engine code that assumes headroom.
  - P3: row-0 overlay coexistence — today's identity row hosts op-message one-shots ('Load
    done'/'Save done' observed in dumps), Find: messages and the col-52 marker zone; the
    strips inherit that row, so S1 must decide overlay routing (transient overlays paint over
    strips is the simple v1 answer; verify no persistence leaks).
  - P4: special-file auto-collapse rides the existing activate/redraw path (no new machinery;
    the −1 master-catalog deduction stays SOURCE-DERIVED until an S1/S2 probe exercises it).
  - P5: first splitview test pins chord scancode ARRIVAL (the emulator keycode1 sampling
    caveat, §15.5 item 8), not just inertness.
  - Regression watch per §11: multifile.test.cjs (activation interplay — the FCB round-trip
    is now load-bearing for splits), find/replace suites, boot smoke; kbd-timing pins watched
    for the routing consult (one word-read expected negligible).
- **S2 (integration depth): GO**, conditional on S1 landing green; the error-pane coexistence
  item inherits the lazy-shrink facts + the overlap-until-recompute observation (§15.2).
- **S3 (movable splitter): GO with the chord-space warning** — the resize pair consumes the
  LAST silent global chords (§15.5); clamps derive from §15.6/§15.2 numbers; copier
  generalization applies the #151 seed convention (seed = rows+1) per §9.
- **S5 (polish/docs): GO**, unchanged from plan.

Re-run matrix if the owner revisits a provisional decision at review:

| Revisit | Cost | What re-runs |
|---------|------|--------------|
| Chord picks | minutes | probe-chords.cjs only (the census tables stand; scancodes are hardware facts) |
| D3 (divider style) | none | §15.2 table already prices both options; recompute nominals from it |
| D5 (floors) | none | arithmetic on §15.2 pools |
| D7/Q4 (indicator style) | none | §15.7 vocabulary survey stands |
| D2 (true-close instead of detach) | NEW analysis | F6 dirty-confirm machinery study — outside what S0 measured |
| D4/D6 | none | source facts recorded in §12 folds |

### §15.9 OPEN items (honesty ledger — not measured / not done in-lane)

1. Master-catalog −1 deduction: SOURCE-DERIVED (fb.calc.scrrows.handle.mc read), not
   exercised in an emulator probe (special-file boot path out of tonight's scope). P4 covers.
2. Real-HW scancode arrival for the four picked chords rests on the equ.keys.asm hardware
   table; the emulator validated INERTNESS only (keycode1 sampling caveat). Recommend a
   real-hardware smoke at S1 acceptance if owner hardware is available.
3. FCTN+W '~'-typing fallthrough and the >20..>7e pass-through class are PRE-EXISTING
   behaviors reported, not fixed (outside this lane's boundary; arguably worth a bug lane).
4. Duplicate keymap entries (^L, ^G in editor scope) reported for owner awareness, untouched.
5. Error-pane overlap-until-recompute painting risk (§15.2 last paragraph) flagged for S2,
   not probed further.
6. Projected module size is an ESTIMATE calibrated from one precedent (§15.8); S1 measures.
7. Probe scripts remain untracked scratch per lane boundaries; if the orchestrator wants any
   promoted to tests/probe-*.cjs permanent homes, that is a separate decision (they are
   written to run as-is from tests/ context with relative requires adjusted).

## §16. S1 CORE ENGINE — EXECUTION LOG (2026-12-31 night lane, staged commits on feat-split-view)

Mission: execute S1 per §10 in four bisectable stage commits (each ×3-mode build clean +
tests green before the next). This log records stages 1–2; stages 3–4 remain.

### §16.1 Stage 1 — commit 355dbd47 (state words, budget calculator, gated init)

- Five WORD fields in the audited unused tail: tv.split.mode/.active/.aslot/.bslot/.posa
  (>a2e8..>a2f1), tv.free +232→+242; constants split.mode.off/stack, split.unbound=>ffff,
  split.floor=4 (D5), split.strips=2. Names lowercase (xas99 symbol tables are lowercase —
  camelCase EQU names were unresolvable from the harness; real bug fixed mid-stage).
- src/modules/split.calc.budget.asm — P1 implementation: pool derived from fb.scrrows.max
  minus deductions (ruler / special file / error pane); NEVER reads fb.scrrows (the lazy-shrink
  window, prerequisite P1); refuses when text pool < 2×floor; pane B absorbs the slack row.
- tv.reset seeds the five words on every reset path (power-on-garbage rationale).
- Tests: tests/cases/splitview.lib.cjs (shared family helper: symbol-resolved geometry +
  equ ground-truth drift guard + peek-only + per-mode GEOM table) and
  splitview.stage1.test.cjs (4 tests incl. the LAZY-SHRINK regression pin and mode-0 smoke).
- Gates: build ×3 clean; boot/multifile/replace/quitdialog green ×3; golden capture
  IDENTICAL (mode=0 byte-compat); kbd-timing reds A/B-isolated on pristine = pre-existing
  known-red floor (2 drop-pins, tolerated per owner ruling).

### §16.2 Stage 2 — this commit (FCTN+N engage, strips, lens-swap dance, paint gate)

Wiring (all cross-bank hops in the proven direct `bl @rom.farjump / data bankN.rom,vec.M,bankid`
form or generated b9 stub records; NO resident-chain additions — see below):
- edk.key.repeat (bank 8): FCTN+N intercept at routine top — keycode1== >c4, editor-focus
  gate, then hop to split.engage (slot 18). ~30 B of bank 8's 70 B spare... measured after:
  bank 8 spare 22 B. The earlier edk.key.process prescan approach was reverted.
- split.engine.asm (bank 9, new module, ~1.9 KB): split.engage (guards G1 idempotence /
  G2 pane-up refusal / G3 special-file refusal / G4 occupancy walk via edb.file.slotsDirty
  picking the first other occupied slot as pane B / G5 ruler-off D4 / G6 budget; bind
  commit; blank-band; strips; two-step activate dance returning the lens to pane A through
  the REAL FCB snapshot path — zero duplicated swap logic), split.paint (slot 19: activate-
  gate body — strips + cursor for bound panes; foreign activates fall back to fb.restore
  via a new bank-9 stub record, interim until stage-3 routing), split.blank.b, 
  split.copy.pane (STAGED — see findings), split.strip.one/render.strips (D7: '#N' tag +
  name + '(here)' col 70 active-only; inverted-video TAT on the active strip),
  split.refresh.task (slot 22, exported but UNWIRED — see findings).
- edb.file.switch (bank 8): activate mode gate → hop to split.paint; mode=0 keeps the plain
  fb.restore path byte-compatible (golden proves it).
- pane.vdpdump: refresh handoff gate DEFERRED (bank-1 guard admits no bytes tonight —
  see findings); documented in-place so nobody re-adds it blind.
- Registry v5: slots 18/19/22 = split.engage/paint/refresh.task; new bank-9 fb.restore
  record (bank4 vec.6, same target as the existing bank1/3/8 records).

Stage-2 tests: tests/cases/splitview.stage2.test.cjs — 3 tests ×3 modes green:
engagement (bindings, nominal posa = floor((pool−2)/2) = 10/13/28, dual strips with names
and '(here)', honest blank band, lens round-trip), idempotence (repeat chord: state and
screen untouched), post-engage editing (band stays blank, strips stand). Chord ARRIVAL
(P5) pinned behaviourally (mode-word flip; keycode1 peeks read 0 post-release in the
emulator) — real-hardware smoke still recommended at acceptance (§15.9 item 2 stands).

Full battery at stage-2 head: boot 5/5, stage1 4/4, stage2 3/3×3 modes, multifile 58/58,
replace 10/10, quitdialog 9/9 all green; kbd-timing 6 pass + the 2 known-red drop-pins;
golden capture IDENTICAL ×3 modes; gen_vectors check green; three fresh 131072-B composites.

Bank headroom measured at this head (build tool report; guards respected everywhere):
b1 38 · b2 6 · b3 70 · b4 374 · b5 266 · b6 38 · b7 138 · b8 22 · b9 1634 · a–d 7998 ·
bE 3474 · bF 5776. (S0 baseline was b1≈40–42, b8≈70, b9≈3502 — deltas are this lane's.)

### §16.3 Findings, corrections and disclosed gaps (honesty ledger)

1. RESIDENT CHAIN IS FROZEN: adding ANY module to ram.resident.asm crashes the boot
   (rom.farjump assert near >3148; reproduced mid-list and tail-append, twice each).
   Entire split family hosts in bank 9 instead. Prerequisite P2 resolved accordingly.
2. BANK-1 REFRESH HANDOFF IMPOSSIBLE TONIGHT: the pane.vdpdump gate (~30 B) dropped b1
   spare to ~6 B and overflowed the bank-1 guard in mode 3080 (measured). split.refresh.task
   stays exported-but-unwired; stage 3 must give the trigger a cheaper home or none. Do not
   re-add a b1 gate without re-checking all three modes' spares (noted in-place too).
3. slotsDirty STUB ANOMALY (unexplained, worked around): the generated bank-9 stub record
   for edb.file.slotsDirty (form=jmp trampoline + @trmpvector deref) CRASHES when called
   from engage's nested-farjump context, while the identical DIRECT rom.farjump form works
   and the sibling bank-9 record for edb.file.activate works from the very same spot.
   Workaround in place (direct form, commented in-line). AUDIT ITEM for S2/S3: sweep the
   rom.stubs.bank9 form=jmp family against their real callers.
4. copy.pane DATA-SOURCE PREMISE WAS FALSE (measured): @fb.top.ptr is the single unpacked
   WORK ROW (edb.find.replace usage class), not a full-image base. Band-content rendering
   therefore needs the both-halves full-redraw pipeline (§7 repaint note) — stage 3. Until
   then pane B's band is BLANKED (split.blank.b): the screen never carries stale single-view
   rows disguised as content. copy.pane kept (staged, banner-disclosed) for stage-3 reuse
   of its geometry walk.
5. Bugs found and fixed en route: tag off-by-one (slot+1 indexing showed '#2' for pane A
   and ran past tag10 for slot 9); the <<8 MOVB length-fetch error (every real name looked
   like an overrun and was skipped); four short-range jmps converted to B-relays after a
   marker-induced overflow exposed the margin (hardening, kept).
6. Carried disclosures (unchanged from stage-2 design notes): M1/M2 marked-line colorization
   not replicated in split v1; inactive pane's dirty star unavailable (resident edb.dirty
   describes only the lens slot — v1 gates the star on active∩lens-match); Find:-message mode
   rides the strips' absence as interim; engage refusal hints use module-local split.msg.*
   stria (PROVISIONAL wording, kept out of data.dialogs.asm per fence); G5 clears the ruler
   flag BEFORE the budget call, so a budget refusal leaves the ruler hidden until toggled
   back (minor wart, disclosed not fixed).
7. Both pane strips showed the SAME buffer name in single-FIX probes because slot 1's table
   state made it a legitimate pane-B candidate holding FIX-named content; the committed test
   uses a deterministic two-file fixture (ONE/TWO) instead. Not a code defect.

### §16.4 S2/S3 readiness

- Stage 3 (routing + FCTN+N switch + refresh trigger home) can start from this head; its
  prerequisites: decide the refresh-trigger home given finding 2 (candidates: statlines gate
  inside an existing bank-1 budget, or fold strip refresh into the paint path only and accept
  event-lag on strips), and the slotsDirty-family audit (finding 3).
- Owner review points added by this stage: nothing new beyond §12 — refusal-hint wording and
  the blank-band interim are engineering-visible consequences of ratified decisions, flagged
  here for awareness, not new decisions.

### §16.5 Stage 3a — FCTN+N switch, the framed-hop law, native occupancy scan (this commit)

Scope delivered: G1' pane switch (toggle tv.split.active + lens follows through the real
activate path), trigger-home consolidation with two measured necessities (frame-wrap + flap
dedup), G4 rewrite NATIVE (kills the phantom-slot crash class), G5 ruler wart fixed, strip
event-tracking home live (pane.topline gate -> bank-9 slot 20 task), '(here)' relocated
clear of a resident clobber zone. Tests: splitview.stage3.test.cjs 5 tests ×3 modes green;
stage2 suite updated (switch supersedes idempotence; INPUT-LIVENESS pins added — the old
band-blank assertion had passed VACUOUSLY under the then-dead pipeline); family total 12/mode.
Golden IDENTICAL ×3 (mode=0 byte-compat holds through every change below).

**Finding L1 — THE FRAMED-HOP LAW (house-law candidate, skills-append material).** Measured
chain: an UNFRAMED `bl @rom.farjump` hop from key-handling context (tested at both edk.key.process
mid-frame and edk.key.repeat top) kills the whole key pipeline afterwards — emit stuck >ffff,
repeat engine never runs again, no recovery, no crash dump. The identical raw form works from
hook top-level and from framed action routines (edk.act.cmdb.load.pick's `.pushregs 0 "r11 frame"`
contract; its exit comment names it: "Return to the keymap dispatcher (r11 = hookok) or to a
cross-bank caller"). Wrapping the hop in r11 save/restore (the frame idiom) makes key-context
hops safe. All cross-bank hops from key/event paths in this lane now carry the wrap. Corollary
diagnosis tool: a "dead keyboard with emit stuck" signature after a new hop means unwrapped-framing.

**Finding L2 — slotsDirty hop DATA CORRUPTION from nested-farjump context.** The stage-2 direct-form
hop to edb.file.slotsDirty returned out-of-contract values from engage (measured: value 1 for a
slot the ^K buffer list renders as "(free)"). Consequence chain: phantom pane-B binding -> activate
dance loads half-alive table state -> first edit crashes (>3598/>2589 family; deterministic on
single-file fixtures). This REVERSES the stage-2 verdict that "the direct form works" — it worked
for edb.file.activate (verified round-trips) but not for slotsDirty results; the anomaly was never
about stub-vs-direct forms alone. FIX SHIPPED: G4 rewritten NATIVE — map the FCB table page with
the sams.gc _gc.ton/_gc.toff idiom (xsams.page.set, proven reachable from bank 9) and apply
edb.file.bufrow's OWN eligibility test (raw FCB state == >ffff = in use; anything else = "(free)"
exactly as the buffer list renders). Zero cross-bank calls inside the walk; single-buffer disks
now refuse engagement honestly (need2 hint) instead of binding phantoms. The obligation-(c)
morning-review line: #179-era loadbuf slotsDirty reuse runs in the open-into-buffer prompt flow,
NOT engage's nested-farjump context, and its suites are green on this base — anomaly-shape does
not presently threaten it, but any future call site inside farjump-target code should prefer the
native-read pattern until root cause is known.

**Finding L3 — the resident clearmsg clobber zone.** pane.topline.oneshot.clearmsg (ram.resident —
uneditable tonight; armed by edb.lock/unlock/find/cfg flows) space-fills row 0 columns 50..71. It
ran after engage and ate the '(he' of '(here)' at column 70. Fix: marker moved to column 72..77
(fully outside the zone, still right-anchored; star zone tops out at col 67). Disclosed edge:
buffer names longer than ~46 chars can still be clipped by the task under lock-flow events until
S2 polish.

**Finding L4 — event-tracking home (closes the §16.4 question).** pane.topline (bank 4, 374 B
spare) gets a mode+overlay gate: engaged-and-dialog-free frames hand row-0 ownership to the new
slim bank-9 task split.strip.task (registry slot 20) = render.strips repaint. Banks 1/6/8 cannot
afford gates tonight; bank 4 can and hosts the natural chokepoint. Find:-message role rides the
strips' absence as interim (§16.3 item 6, S2 scope).

**Finding L5 — REGRESSION DISCLOSED: kbd-timing :125 'white-box lifecycle' red @2480, caused by
the b8 intercept block's PRESENCE.** A/B bisect chain (all against this session's builds):
dev-era repeat.asm (no split block) GREEN ×2; stage-1 commit build GREEN; stage-2 HEAD build RED;
intercept short-circuited (dead code kept) RED; intercept slimmed (byte-form compare, b8 spare
6->10) RED; main-checkout pristine binary GREEN ×4 contemporaneous. Conclusion: NOT execution
flow (dead-code variants flip it too) — a bank-8 layout/presence-class effect, mechanism UNRESOLVED
(hypothesis: shifted b8 tail modules vs some address-sensitive structure; morning-review lead:
diff build/list/stevie_b8.lst module addresses red-vs-green, and try the generated inline-plain
stub-record variant which moves the bytes into rom.stubs.bank8.asm's own placement). The test file
is outside this lane's fence, so the red stands disclosed rather than edited or excused: observed
reds at head = {:125@2480 [new, caused-by-me, A/B-proven]}, {:196/:213 [documented drop-pin
members]}. @3080 = drop-pins only; @6080 = :213 only (member).

**Baseline-integrity caveat (must travel with the stage-2 acceptance record).** The stage-2 battery
(including its "kbd-timing 6+2" citation) ran against leftover working-tree composites that did NOT
match HEAD source exactly — which is how :125 stayed hidden until today's per-mode membership sweep.
All stage-3 claims above were re-verified against freshly built binaries from the committed tree.
Lesson candidate: golden/battery runs must rebuild from the exact commit being certified.

**Bank tables at stage-3a head (build tool, all three modes clean):** b1 38 · b2 6 · b3 70 ·
b4 342 · b5 266 · b6 38 · b7 138 · b8 **10** · b9 1486 · a–d 7998 · bE 3474 · bF 5776. Deltas
vs stage-2 head: b4 −32 (topline gate + relay), b8 −12 (frame-wrap + dedup, net of slim-down),
b9 −38 (G0/G1'/native-walk/strip.task/(here)-shift). b8 at 10 B spare is the tightest legal point
on the branch tonight — any further b8 growth requires relocation or offsetting cuts.

**Obligations status drafted here, answered in full in the final report:** (a) above; (c) the
loadbuf-reuse verification line above; (d) G5 fixed via parm7 carrier restore on the budget-refusal
path; (e) honored — data.keymap.actions.asm untouched, no PR-set file edited (the process-gate
experiment was fully reverted; trigger lives in edk.key.repeat/b9/registry-vectors only); (f) the
SWITCH arrival pin is splitview.stage3.test.cjs test 1 (behavioural; hardware smoke still
recommended); (g) the FIX-slot curiosity resolved INTO finding L2 (it was the phantom-bind crash
source; native scan excludes it by the list's own predicate — no open-ended chase remained).

### §16.6 Stage 3b/4 DESIGN CARRY-FORWARD (analysis bank; not yet implemented)

Everything below was derived from source measurement this session so the next dispatch does not
re-walk it. Banks/spare figures are at stage-3a head (6b3e264b).

**3b — mirror-image band pipeline (makes pane B genuinely usable).** Core insight chain:
1. fb.refresh renders the editor buffer into the FRAME BUFFER image (@fb.top.ptr base, pitch
   @fb.colsline=80, height fb.scrrows.max=22/28/58); the VDP screen gets content ONLY through
   dump paths whose mapping is image-row r -> physical row r+1 via the EQU constant
   vdp.fb.toprow.sit (= sit.base+>50, compiled into many modules — NOT runtime-reconfigurable).
2. Therefore the layout must live IN the image: **image = permanent layout mirror** — rows
   0..budgetA-1 = pane A text; row posa = strip-B SIT-byte row OR flag-excluded row; rows
   posa+1..posa+budgetB = pane B text; fits exactly at every mode (2480: 10+1+11<=22; 6080:
   28+1+29... verify budgetB slack arithmetic per §15.2 when implementing). Full dumps then
   repaint the correct layout for free; dumpdirty needs ZERO edits (scans flags 0..scrrows-1,
   copies flagged rows through @fb.top.ptr — both consistent with shifted bases).
3. Offset mechanics chosen: keep ONE image and shift **@fb.top.ptr** (single writer = fb.init in
   tv.reset path — audited: resets self-heal both shift and split words) PLUS a resident
   `tv.split.imgoff` (row offset of the active window inside the image: 0 for A, posa+1 for B)
   consumed by the two machinery hunks:
   - fb.markrow (bank 6, 38 B spare): flag index must equal IMAGE row (dumpdirty maps flag r ->
     image row r -> physical r+1). Hunk = unconditional `a @tv.split.imgoff,tmp0` after the
     @fb.row load (~3-4 B; imgoff=0 when off => byte-compatible, no gate needed).
   - vdp.cursor.tat.fb (bank 6): its hide/show paths each apply `ai tmp0,>0100 ; Topline
     adjustment` before yx2pnt; add `a @tv.split.wxyoff,tmp0` after EACH (~4 B each; wxyoff =
     imgoff<<8 resident word, 0 when off). Both hunks together ~12-16 B vs 38 spare — MEASURE
     the guard, bank 6 is unforgiving (tool spare vs guard discrepancy already burned bank 1).
   - fb.calc.pointer / edb.line.unpack.fb / dumpdirty / linenum / vdpdump.full: NO EDITS —
     they all derive from @fb.top.ptr at runtime (verified: unpack dst = top.ptr+parm2*pitch;
     calc.pointer formula reads the word). Cursor-move family verified RELATIVE (wyx inc/dec/a-
     deltas; down/up helpers = @hb$01-style row-field adds) — only the two b6 conversion hunks
     above touch absolute coordinates.
4. fb.refresh (bank 4, 342 B spare) split-mode hunk: when mode!=0 render the ACTIVE window into
   image rows [imgoff .. imgoff+budget-1] instead of [0..scrrows): loop bound + erase_eob bound
   gated; scroll fast-path DISABLED under split (force full rebuild — the shift loops would drag
   the inactive pane's mirror rows); budget words tv.split.budA/.budB staged by the engine on
   every engage/switch/paint (calc.budget derivation runs there; refresh reads the cached words,
   no cross-bank call per refresh).
5. Engine tasks: band-render = for each row: colors.line(normal)+xpym2v(image row -> SIT band row)
   using the strip.one addressing idiom (NEVER `@<numeric-equ>` in `a` operands — reads RAM at the
   constant's value address; measured trap). Strip-B ownership decision pending measurement:
   (a) flag-exclude image row posa in every split flag-raising path (simplest; strips never dumped)
   vs (b) mirror strip-B SIT bytes into image row posa (survives full-dump storms; needs CPU-side
   row construction since xutst0 writes VDP directly). Recommend (a) for 3b, revisit if full-dump
   frequency proves problematic.
6. Paint tail cursor: split.paint sets wyx from the parked YX (window-relative invariant holds);
   with wxyoff live, hardware placement rides the b6 hunks automatically — verify empirically.
7. Test plan (splitview.stage3b.test.cjs or extend stage3 file): band-B content pins (distinct
   fixture names visible under each strip), B-active typing lands in B's band (coordinate-correct),
   cursor visibility band checks via TAT reads if harness supports, scroll-in-either-pane pins,
   dialog-dismiss both-halves repaint pin (§7), full-dump-after-edit pin (the 'BBB 12' resurrection
   case becomes CONTENT-CORRECT once mirror lands — flip the disclosed-interim comment in
   splitview.stage2.test.cjs accordingly).
8. Known traps carried: conditional branches short-range (B-relay law); ci takes register
   operands (abs idiom for memory); gen_vectors scanner eats literal 'vec.N'/'bankN vec.M' tokens
   in COMMENTS (sanitise prose); build.sh exits 0 on assembly failure (always grep logs);
   bank guards stricter than tool spare numbers (b1 lesson); stash/pop discipline around
   build artifacts (restore bin/list/.buildinfo explicitly BEFORE pop; never blanket build/).

**4a — open-B flow:** reuse dialog.bufs/^K + edk.act.cmdb.load.buf machinery as-is where possible
(fenced surfaces: read/run only). Targeting rule per §6: loads target the ACTIVE pane's slot;
occupied targets route through the #179-era confirm path AS IT EXISTS on this base (dialog.bufs
key.enter slotsDirty branch + confirm cluster — do not fork). Expected integration shape: when
engaged, the activate-gate foreign-fallback becomes REBIND-active-pane semantics instead of plain
fb.restore (split.paint's mismatch branch is the seam). VERIFY against data.dialogs fences: any
new wording = module-local stria pattern (split.msg.*) until owner ratification.

**4b — FCTN+Q detach (§8a):** same intercept shape as FCTN+N (framed hop + dedup; chord >c5 per
§15.5). Semantics: mode->0, clear imgoff/wxyoff/budA/budB, restore top.ptr shift (fb.init reruns
only on reset — engine must undo the shift itself: subtract or reload base constant), activate the
SURVIVING pane's slot through the normal path (full single-view redraw happens naturally because
the activate gate goes quiet at mode=0), other buffer stays alive in its slot (no close calls).
Remaining-pane choice: the ACTIVE one at detach time (user's current focus) — provisional, flag
for owner. Strips vanish with the last paint's... verify no residue rows (blank band area returns
to normal topline/fb flow via the gate going quiet + one forced full repaint).

**4c — §7 coexistence:** calc.budget already derives deductions (ruler/special/error) from
scrrows.max (P1); extend policy per D5: shrink eats pane B first down to floor 4; refuse-to-engage
threshold pool-2 < 8 already enforced (need2/room hints exist); lazy-recompute on visibility
transitions happens naturally IF refresh/paint re-run calc.budget per use (engine caches into
budA/budB — recompute at every paint/switch, which cover all transitions observed so far; audit
pane.errline show/hide flows for any transition that bypasses them). Special-file auto-collapse (P4):
G3 refuses engage while special file displays; AUTO-collapse hook site = wherever edb.special.file
gets set/shown — locate before committing to an approach; if the hook site is fence-bound, ship
refusal-only + disclose. Error-pane-visible switch skip already implemented in G1' (silent).

**Sequencing note:** 3b is the highest-value next unit (without it pane B is display-only);
4b/4c are independent of 3b internals and can interleave; 4a touches the most fenced surface —
schedule it with the widest review margin. The :125@2480 disclosure (§16.5 L5) does NOT block 3b/4
(engine/b4/b6/b9 bytes only) but DOES warrant an orchestrator ruling before more key-context work
stacks on the current trigger placement.

### §16.7 Stage-2 CLOSURE CERTIFICATION + morning-lead refinement (post-ruling addendum)

Per the orchestrator ruling (integrity caveat condition (a)), the ENTIRE stage-2 acceptance set
was re-run against VERIFIED-FRESH composites built from the stage-2 commit itself (33d485bd,
detached checkout, full ×3 build, zero-error gate sweep, composite mtimes postdating the source
checkout):
- splitview.stage1 4/4 + splitview.stage2 3/3 (the era's own test files) ×3 modes {2480,3080,6080}
- boot / multifile / replace / quitdialog: all green
- golden capture: IDENTICAL vs baseline
- kbd-timing per mode: **2480 = 5 pass/3 fail {:125 white-box lifecycle, :196 short-taps pin,
  :213 fast-seq pin} · 3080 = 6/2 {:196,:213} · 6080 = 7/1 {:213}**
⇒ Two record corrections stand certified: (1) **:125@2480 red originates in the STAGE-2 commit**
(the intercept block's presence) with the exact same per-mode signature as the stage-3a head —
it was NOT introduced by stage 3a and is not a floor member; (2) the original stage-2 citation
"kbd-timing 6+2" rested on a leftover composite; every OTHER stage-2 number reproduces exactly.

Morning-lead refinement (ruling asked for the cheap discriminant): :125's peek targets are FIXED
workspace words (WS_CODE >8375, WS_NEW >837C, ISRWS >83C6.. — tests/cases/kbd-timing.test.cjs:44-47);
these RAM addresses do NOT shift with bank-8 program END, so the address-brittleness class is
excluded FOR THE PEEK TARGETS themselves. The observed failure mode is behavioural (an extra
WS_NEW>=>20 pulse inside the 6-frame hold window, or latch-window phase relative to the test's
3-frame wait), which points adjudication at whatever the intercept block's presence does to
bank-8 execution/timing of the keyboard path — not at address drift.

Headroom ledger (measured tool tables, clean builds; dev-era baselines from S0 records):
- b1: 42 → 38. NO committed hunk in this lane edits bank-1 code or its generated artifacts
  (git diff dev..head: only bank-9 generated files moved; pane.vdpdump change is comment-only;
  the edk.key.process gate experiment was fully reverted pre-commit). The −4 B residual is
  UNATTRIBUTED at hunk granularity — open item for morning review (candidate classes:
  iteration-log variance in the mid-stage measurement, or assembler/table regeneration ripples
  inside the b1 image). Bank 1 remains off-limits for additions tonight regardless.
- b4: 374 → 342 (stage-3a topline gate + range relay ≈ −32). Legal room remaining.
- b8: 70 → 22 (stage-2: intercept ≈ −25, activate switch-gate ≈ −23) → 10 (stage-3a: frame-wrap
  + dedup, net of the byte-form slim-down ≈ −12). **10 B spare is the tightest legal point on
  the branch**; any further b8 growth needs offsetting cuts or relocation. ALT data point (ruling
  asked for it): the generated inline-plain stub-record variant of the trigger OVERFLOWS the
  bank-8 guard even with the hand-written gate slimmed to `bl @split.engage` — the stub's own
  emitted sequence plus residue exceeds the ceiling; the mid-abort tool table (spare 70) is
  worthless, the guard is authoritative. Trigger relocation therefore requires cutting b8 bytes
  elsewhere first (playbook surgery) — not attempted tonight.
- b9: ~3502 (S0 tool) → 3406 (stage-1 era log; calc.budget + module frame) → 1736 (stage-2;
  split.engine ≈ 1.66 KB + fb.restore record) → 1486 (stage-3a; G0/G1'/native-walk/strip.task/
  (here)-shift, net −38). 1486 B spare confirms the S0 prediction held through three stages.
- b6/b2/b3/b5/b7/a–d/e/f: unchanged this arc (b2 6, b3 70, b6 38, b7 138 remain LOW-class flags
  carried from earlier lanes).

Freshness-gate compliance: every battery number cited in the final report of this run derives
from composites built AFTER the last source edit of the referenced tree (closure re-run above;
stage-3a head verification at 6b3e264b; this appendicitis-free addendum commits docs-only over a
clean tree). Protocol adopted for the next dispatch per ruling (b).

### §16.8 Stage 3b — mirror-image band pipeline + refusal-hint defect fix (this commit)

Scope delivered: pane-B band content via the mirror-image pipeline (§16.6's
highest-value unit); strip-event-tracking question CLOSED (answer: no new
wiring — see below); refusal-hint paths TESTED (need2 pinned; the other
three dispositioned honestly, see Open-question closures); the latent
cross-bank hint-pointer DEFECT found and fixed; three resident mirror words
allocated and audited; five machinery hunks shipped across banks 4/6/9 only
(b8 untouched — guardrail 2 compliance provable from the headroom table:
bank-8 program end >7F7E identical pre/post). Stage 4 items dispositioned
as carry-forward with the 4c hook-site discovery CLOSED (§16.6's open flag
is mine to close — closed: see below). Capacity honesty applies: 3b alone
consumed the session's verified budget; 4a/4b/4c-impl are inventoried below
with enough analysis that the next dispatch does not re-walk them.

**DESIGN DEVIATION D-1 — the §16.6 offset mechanics are internally
inconsistent as sketched; the shipped scheme is derived-and-corrected.**
The sketch said: shift @fb.top.ptr by the lens offset AND add imgoff in
fb.markrow (flags become image-row-indexed) AND leave fb.dumpdirty zero-edit.
Those three cannot coexist: with image-row flags, dumpdirty's source read
(src = @fb.top.ptr + i*pitch, i = flag index) double-shifts (it would read
image row imgoff+i for flag i); with window-relative flags the shifted base
makes the SOURCE right but leaves the SIT DESTINATION at physical row w+1 —
pane-B text would smear over rows 1..budB (strip A + pane-A band). Only two
self-consistent schemes exist (fix dst-side, or fix src-side). SHIPPED:
shift the base, keep flags WINDOW-relative, shift the DESTINATION instead —
(a) fb.refresh's split path seeds parm2=0 against the engine-shifted base
(band-local render, bound = @tv.split.budlim, scroll fast path disabled but
its request still consumed); (b) fb.markrow UNTOUCHED (window flags compose
correctly through the shifted source — the design's ~4B markrow hunk became
unnecessary); (c) fb.dumpdirty adds the layout shift to its SIT dst seed via
@parm2 staged verbatim by fb.vdpdump (the §9.1 sanctioned crossing pattern —
bank 6 keeps its no-tv.* dump-path discipline, L7 intact); (d) fb.vdpdump's
FULL path overrides the source base to fb.top while engaged (the design's
"vdpdump.full: NO EDITS" claim is corrected here with the same derivation:
under a shifted base the full dump would drag the active band to
single-view coordinates and past the mirror end); (e) vdp.cursor.tat.fb adds
@tv.split.wxyoff (imgoff<<8, zero when off) at the hide-merge label and both
show-adjustment sites — @wyx stays window-relative everywhere else, so
get_cursorcolor/block.match keep seeing marker-space rows (cosmetic M1/M2
corner under split+markers stays inside the existing v1 colorization gap).
Every add is an unconditional resident-word load that reads 0 when off —
mode=0 behaviour identical by value, golden-verified (below).

**DESIGN DEVIATION D-2 — no cached budA/budB words.** One word (budlim) is
staged by split.paint from the split.calc.budget call paint ALREADY makes
(outparm2/3 → the target pane's budget). Fewer RAM words, no second
cache-drift class, refresh reads exactly one word. Foreign-activate and
budget-degrade paths stage budlim = fb.scrrows so a split-mode refresh
degrades to the full window (honest single view) instead of rendering
nothing.

**Hunks shipped + measured bank deltas** (guardrail-5 obligation CLOSED by
post-implementation measurement — the only reliable xas99 byte-delta method;
build-log headroom table, clean builds):
- b6: 38 → **14 spare** (−24 B, arithmetic exact: 3 cursor-TAT adds × 4 B
  (`a @word,reg`) = 12 B; dumpdirty raw-seed + gut-seed stagings × 6 B
  (`mov @parm2,tmp1` + `a tmp1,tmp0`) = 12 B). GUARD HELD but b6 is now
  critical LOW-class: any further b6 growth is relocation-or-cut territory.
  The design's estimate (markrow 4 + tat 8×2 = 12–16 B) was overtaken by
  events twice over: markrow freed 4, the dst-offset hunks the design missed
  (dumpdirty seed + vdpdump full-base, D-1) cost 12+.
- b4: 342 → 222 (−120: the bounded split render path incl. its local
  prexit trampoline — first-draft `jeq/jmp fb.refresh.prexit` hit the panel
  range rule THREE times ("Out of range: FB.REFRESH.PREXIT +/- 0x93" at all
  three modes; house law re-confirmed with fresh measurement), the vdpdump
  staging pair + full-base override).
- b9: 1486 → 1426 (−60 net: paint rebuild + staging/unstage/degrade helpers
  + hint RAM-staging fix − the removed split.blank.b interim routine).
- b1/b2/b3/b5/b7/b8/a–d/e/f: program-end positions identical (b8 end >7F7E,
  spare 10 — zero b8 edits this stage, provable from the diff as well as
  the table).

**Resident allocation**: tv.split.wxyoff (+242), tv.split.dstoff (+244),
tv.split.budlim (+246); tv.free → +248 (8 B spare above). Region re-audited
unused before allocation (src literal/equate sweep + build/list label sweep,
both clean — the >a2f2/>a2ff hits are the equ comment itself + tv.free's own
definition line). Word-stored per the SAMS page-#04 constraint; tv.reset
seeds all three to 0 beside the stage-1 block; check_structs reports 218
fields, no stale .free markers. Reset self-heal holds: fb.init restores the
image base, tv.reset zeroes the words, mode=0.

**DEFECT FIX (probe-proven, latent since stage 1): refusal hints rendered
GARBAGE.** Mechanism: info.display/error.display run in BANK 6; the bank-9
stub hop swaps banks BEFORE the callee dereferences @parm1 — a pointer at
split.msg.* (bank-9 ROM, e.g. >7770) then reads BANK-6 ROM at the same
offset. Measured: after a need2 refusal, tv.error.msg held
`...r.I.K..0.`...` glyphs instead of the hint (probe:
scratch/splitview-s1/probe-hint.cjs + the node -e variant). Latent because
the hint TEXT was never asserted until this stage's suite. Fix: stage the
message into RAM at the split.engage.hint chokepoint (all four hints flow
through it) using edk.act.save.all's proven shape for this exact consumer
([len][chars] at rambuf+24, len = char count, error.display's movb/srl-8
read idiom mirrored verbatim), with the module's flat-copy r11 discipline
(xpym2m's aligned-copy return path does not preserve r11 — nothing between
the bl and the frame exit relies on it; bl @info.display re-establishes it;
.popregs reads the stack slot) and the odd-source CONFIG bit-0 clear. The
split.msg.* literals gained `even` alignment (the idiom is proven against
even-aligned txt.* stria). Committed pin: need2 hint text (PROVISIONAL
wording marked in both the module and the test — owner taste ratification
pending). The other three hint paths share the fixed chokepoint (mechanics
source-verified; producers dispositioned under Open-question closures).

**Engage hides the line-number gutter (PROVISIONAL engineering call — owner
ratification flagged).** D4-shaped dance extended: parm7 carries the ruler
save (existing), parm8 the linenum save; the budget-refusal path restores
BOTH. Rationale: the gutter composite numbers rows from topline+image-row,
which cannot be correct for pane-B band rows while the mirror offset exists
(wrong numbers = visible lies); the ruler precedent (D4) is the sanctioned
shape; calc.budget does not read linenum.visible, so budgets are unaffected.
Disclosed corner: the user can re-toggle the gutter mid-split (no toggle
gate tonight — same exposure class the ruler D4 accepted); the gut copier
receives the dst offset defensively (text lands row-correct) but numbering
stays wrong until S2.

**Strip event-tracking closure (task item "typing-path refresh currently
unwired"): resolved as NO NEW WIRING NEEDED.** Measurement: edk.fb.char and
edk.fb.del already raise fb.status.dirty on every editing frame, and the
dump section of pane.vdpdump raises it after every content dump — so every
typing/move frame reaches the statlines pass, where the committed pane.topline
gate (stage 3a) hands row-0 ownership to split.strip.task. With the mirror
pipeline carrying band content through the STANDARD dump paths (bounded
refresh + dst-offset partials + full-dump base override), the remaining
roles of the unwired split.refresh.task (alpha glyph, botline, strips,
flag consumption) are all covered by existing machinery. split.refresh.task
(slot 22 export) and split.copy.pane are hereby marked SUPERSEDED in their
banners — S2 cleanup-pass removal candidates (registry slot left stable
tonight; removal = registry surgery not warranted mid-arc).

**Strip-B ownership decision (§16.6 item 5, "pending measurement"): option
(a) flag-exclusion CONFIRMED by construction + empirically.** Window-relative
flags can never index the strip-B row (pane-A flags span 0..budA−1; pane-B
flags span imgoff..imgoff+budB−1 = posa+1.. — posa itself unreachable from
either pane). The residual exposure is the FULL-dump path copying the stale
image row posa over the on-screen strip: self-healing WITHIN THE SAME FRAME
(the dump section raises fb.status.dirty unconditionally → the statlines pass
redraws both strips immediately after) — observed in probes, no extra
machinery needed. Option (b) (mirror strip bytes into the image) stays
available if full-dump frequency ever argues for it.

**Binding reality (test-authoring fact, measured):** the engage dance binds
pane A = the CURRENT slot (the LAST opened file) and pane B = the first other
occupied slot — so with ONE-then-TWO fixtures, band A shows TWO/'BBB'. The
stage-2 suite's own strip pins (stripA includes DSK1.TWO) already encoded
this; the 3b suite derives every needle from tv.split.aSlot/bslot via
contentOfSlot() instead of hardcoding bands. Future suites: derive, don't
assume.

**Probe hygiene lesson (new, for the skills-append bank):** machine.peek8
reads through the RAW byte decoder (memory.cjs getByte without the CPU
context) while peek16/respects SAMS+banking — framebuffer/image probes at
>d000 via peek8 returned garbage that briefly masqueraded as "image not
rendered". peek16 (or memory.readText) is the correct lens for CPU-memory
forensics in mapped regions. Caught by cross-checking against screen truth;
cost one diagnostic round-trip. Recorded here so the next lane does not
re-learn it expensively.

**Verification trail (freshness-gated throughout).** Build gates: zero
error-signature hits per §5 checklist on every build cited below; composites
131072 B ×3 each; gen_vectors check "src matches registry" + check_structs OK
after every rebuild; main-checkout build/ leakage checks empty. Freshness
protocol note (this session ran A/B isolation cycles that temporarily
reverted/restored sources via pathspec stashes — mtime ordering alone could
not certify the batteries mid-cycle): every headline number below is cited
against the FINAL shipping composite, rebuilt after the last source touch
(zero src files newer than the composites, verified by find -newer), md5s
recorded in scratch/splitview-s1/bins-post-stage3b-final.md5; the pre-stash
batteries ran against composites from byte-identical sources (clean stash
pop + diff inspection) and agreed with the final-composite re-runs.
- splitview family: 18 tests × {2480,3080,6080} = **54/54 green** on the
  final composite (stage1 4 · stage2 4 · stage3 5 · stage3b 6-new; the
  stage-2 honest-blank pin flipped to a mirror-content pin — disclosed
  interim closed, supersession commented in-file; the stage-3 KNOWN INTERIM
  header note resolved).
- Golden capture: **IDENTICAL ×3 modes** vs scratch/splitview-s1/golden-baseline.txt
  (final composite; the mode=0 byte-compat invariant holds through every hunk
  above — the unconditional-zero-add design paid off exactly as intended).
- Regression batteries (pre-stash composites, byte-identical sources; the
  stash cycles were content-neutral — clean pops + diff inspection): batch A
  boot/editing/multifile/replace/quitdialog = 90/90/88 applicable, **0 fail**
  all modes; batch B dirtyrow/gutterdump/errpane/pool/hscroll/linenum =
  38/38/38, **0 fail except the single pre-existing linenum '^N cursor' red
  @6080** (Reds ledger item 2 — branch-pre-existing, A/B-proven today);
  final combined re-run on the shipping composite (batch A + dirtyrow/
  gutterdump/errpane/pool/hscroll, linenum excluded per its disclosed red) =
  117/117/115 applicable, **0 fail** all modes.
- kbd-timing membership sweep (final-composite era): 2480 = {:125,:196,:213}
  5/3 ✓ §16.7 record; 3080 = {:196,:213} 6/2 ✓ record; 6080 = {:196,:213}
  6/2 — **:196@6080 is a NEW floor member, caused by THIS stage** (see Reds).

**REDS LEDGER (updated membership — morning queue).**
1. NEW, CAUSED BY 3b, DISCLOSED-UNEDITED: kbd-timing :196 'short taps drop
   deterministically' @6080. Causality chain: pristine stage-3a head GREEN
   today (detached A/B build, single-test run) AND green in the §16.7 closure
   record on this same machine; this build RED deterministic ×3 (plus the
   full-battery run). Mechanism hypothesis (leading): the draw-load-scaled
   scan-sample pin class — the test's own lore records the identical break
   history ("the old 3-frame assert missed by one frame at 6080 after the
   #133-era dump changes moved retirement lag"); this stage adds 2–4
   instructions to the per-frame dump/cursor hot paths (b4/b6), slowing
   frames enough to flip sample attribution. Quantified sensitivity: the tap
   scenario lands 'TEUCBONOJM' vs pinned 'TEUCBONOJMS' (one trailing char);
   the fast-seq pin shifts more widely ('TEIKONXUS'). Alternative hypothesis
   kept alive for the morning: code-layout/presence effects (:125's unresolved
   class). Discriminator lever recorded: capture the KBD-LATENCY release-lag
   log lines on both builds (pristine vs 3b) at 6080 — inflated lag confirms
   the draw-cost class directly. Pin NOT edited (timing-contract fixture;
   rebaseline needs owner/orchestrator ruling — :125 precedent stands).
   Guardrail note: this red touches NO b8 byte (bank-8 end position identical
   pre/post); it originates in b4/b6 hot-path cost, not the trigger region.
2. PRE-EXISTING ON BRANCH, newly characterized, NOT caused by 3b: linenum
   '^N leaves the cursor on the row it was on' @6080 (25 !== 24 on the
   gutter-OFF toggle; deterministic). A/B chain today: origin/dev GREEN ·
   stage-1 (355dbd47) GREEN · stage-3a head (31fdeda8) RED identical signature
   · this build RED identical signature ⇒ introduced somewhere in the
   stage-2/stage-3a commits — the b8-intercept presence/timing era, sharing
   the :125 suspect class. Not edited, not excused; morning-review material
   alongside :125 (the two may share a root cause — worth one bisect session:
   stage-2 33d485bd was NOT tested tonight; it is the natural next probe).
3. Unchanged disclosed floor: :125@2480 (stage-2-caused, mechanism open,
   address-brittleness excluded per §16.7 refinement) · :196/:213@3080 ·
   :213@6080 baseline members.

**§16.6 open-question closures.**
- **4c hook site: FOUND.** The ONLY writer that SETS edb.special.file is
  tib.uncrunch.prg.asm:299 (`mov tmp0,@edb.special.file` at
  tib.uncrunch.prg.done — TI BASIC programs loaded through uncrunch); every
  other site CLRs (edk.act.cmdb.load.buf:360, edk.cmdb.file.load:110,
  fm.callbacks.edb:453) or reads. The site is NOT fence-bound. Auto-collapse
  implementation DEFERRED to the stage-4 lane with two options on the table:
  (i) hook at the set site (call a bank-9 collapse entry through the registry
  — framed-hop law applies to whatever context uncrunch runs in); (ii) lazy
  detection at paint/refresh (no new hook, but per-frame coverage needs a
  chokepoint and the bank-1 gate problem resurfaces). G3's refusal stays the
  honest interim either way. Recommendation for the 4-lane: measure option
  (i)'s context first.
- **Room-hint reachability: computed UNREACHABLE by construction at every
  mode.** Refusal needs text-pool < 2×floor = 8; text pool = scrrows.max+1
  − deductions − 2 strips ⇒ required deductions > 13 (2480) / > 19 (3080) /
  > 39 (6080); the maximum plausible deduction stack (ruler 1 + special 1 +
  error.rows ~3–5) tops out near 7. The room guard is defensive-only — no
  user-producible state can fire it, so no committed pin can exist (house
  rule: user-producible states only). Mechanics remain source-reviewed;
  disclosure replaces testing.
- **Pane-hint (G2) producer:** needs a message pane raised before FCTN+N;
  the cheap emulated producers (I/O-failure injection, quit-guard dialogs)
  carry semantics entangled with §7 coexistence proper (stage-4c) — pinning
  them tonight would pin unratified behavior. Dispositioned to hardware
  smoke + the 4c lane.
- **Spec-hint (G3) producer:** requires a tokenized TI BASIC program on the
  fixture disk; no BASIC-token fixture precedent exists in tests/harness
  (checked). Hardware-smoke item; mechanics source-reviewed.
- **need2 hint: PINNED** (first hint-path coverage this family has ever had
  — and it immediately earned its keep by exposing the garbage-render
  defect above).

**Stage-3c carry-forward inventory (cursor/band bound clamping — the named
gap behind the test-suite's mid-band discipline).** Today a move key can
walk fb.row past the active pane's band: up from pane B's first row reaches
the strip-B exclusion row and then pane-A rows; down from pane A's last row
crosses into pane B. Typing at an escaped position writes the WRONG band's
mirror rows (data-plane corruption, visually coherent-looking). The clamp
cluster, all bank 4 (222 B spare — room exists but each site needs a
red-green): fb.cursor.up/down (scroll-trigger threshold + row clamps:
threshold becomes the cached band bound, not fb.scrrows−1), fb.cursor.
top/bot/topscr/botscr (file/window jumps land outside bands), edk.fb.
mov.paging (page math assumes window height), fb.goto.nextmatch/prevmatch/
toprow (match rows can land anywhere — need clamp-or-scroll-to-match),
fb.keep.cursor (snapshot rows stay window-relative ✓ consistent once the
others clamp). Strip-row resting is flag-safe (marks never fire there from
a pane's own walk) but a cursor parked ON the strip row is unpolished.
Estimated 6–10 sites, ~4–10 B each + tests; sized as its own stage
(stage-3c) rather than rushed into 3b's review surface.

**Remaining stage-4 dispositions (capacity honesty).** 4b FCTN+Q detach:
the chord intercept home IS the b8 trigger region (edk.key.repeat dispatcher)
— guardrail 2 puts ANY touch there behind STOP-and-escalate, and b8 sits at
10 B spare (further growth is relocation territory per §16.7's ALT data
point). NOT ATTEMPTED; escalation memo goes in the stage report. 4a open-B
routing: touches the widest fenced surface (#179/#180 dialog.bufs +
load.buf machinery — read/run only tonight); the seam is identified (the
activate-gate foreign-fallback becomes rebind-active-pane semantics in
split.paint's mismatch branch, where the unstage+fallback currently lives)
but the confirm-semantics routing needs the fenced surfaces' behavior pinned
first — designed-for-now inventory in the report. 4c coexistence math
(D5 clamp policy, shrink-eats-B-first): split.calc.budget extension is
well-understood (b9 bytes cheap) but belongs with the errpane-transition
audit (§16.6: "audit pane.errline show/hide flows for transitions that
bypass paint/switch") — inventory in the report; NOT half-implemented
tonight (a partially-ratable clamp policy is worse than a clean
carry-forward).

**Hardware-smoke checklist (updated for owner acceptance — supersedes the
digest's 5-item list; detach entry joins when 4b wires it).**
1. FCTN+N engage scancode arrival on real metal (unchanged — P5 emulator
   limitation; stage-3 behavioral pin stands as the emulated proxy).
2. Switch cycle + hold-no-flap + release/re-press (unchanged).
3. VISUAL, UPDATED for 3b: both bands render their OWN buffers at engage and
   survive switch rounds (the blank-band interim item is RETIRED — replaced
   by: band content correctness under sustained typing in BOTH panes; strip
   B survival across full-dump frames with no visible flicker — the
   same-frame smear+self-heal is microsecond-scale in emulation, confirm on
   metal; cursor TAT cell lands INSIDE the active band at both lenses and
   after every switch).
4. Refusal-hint wording taste (UNCHANGED subject, CHANGED state: hints now
   actually render — owner can finally taste the provisional stria; need2
   wording is test-pinned, so a taste change updates split.msg.* + the test
   constant together).
5. Ruler behavior across engage/refusal cycles post-G5-fix (unchanged) PLUS
   the NEW provisional gutter-hide: confirm the D4-style linenum hide on
   engage feels right and the refusal-path restore works on metal.
6. (NEW) Typing feel at 60-row mode with the split up — the :196@6080 pin
   drift is an emulator-timing measurement; on real metal, confirm ordinary
   typing cadence is unaffected (draw-cost delta is 2–4 instructions/frame;
   expected imperceptible — verify, don't trust).
(FCTN+Q/detach chord entry joins when stage-4b lands.)

**Headroom ledger continuation (measured tool tables, clean final builds).**
b1 38 (unchanged; the stage-3a −4 B residual stays unattributed/open) ·
b2 6 · b3 70 · b4 342→**222** (refresh bounded path −~96, vdpdump staging +
base override −~24) · b5 266 · b6 38→**14** (CRITICAL — see hunks above;
next b6 need = relocation-or-cut conversation FIRST) · b7 138 · b8 **10**
(untouched this stage — end >7F7E identical) · b9 1486→**1426** (paint
rebuild + staging + hint fix − blank.b removal) · a–d 7998 · bE 3474 ·
bF 5776. Version stays 2.4.8. Zero artifact commits (working-tree bin/list/
.buildinfo churn left for the orchestrator's realign chore per fence #6).

### §16.9 Stage-4 night package — execution log + analysis bank (this lane)

Anchoring certified before any edit: branch feat-split-view, HEAD eaa7ef59,
origin/dev unmoved at 4b07f4d9, sources clean. Disclosed anchor nuance:
build/{bin,list,.buildinfo} carried MODIFIED tracked files at handoff —
md5-verified byte-identical to bins-post-stage3b-final.md5, i.e. the prior
lane's certified final composites deliberately left uncommitted under
hard-law-5 ("zero artifact commits … left for the orchestrator's realign
chore", §16.8). Nothing staged; treated as expected residue.
Environment note for the morning: the repo-root js99er (/Users/filipvv/
github/ti994a/js99er) is the DECOY layout the shipping skill warns about
(no src/app/emulator/classes/); the harness-correct checkout is
JS99ER_HOME=/Users/filipvv/github/js99er (classes/ layout + ts-node deps).

**§16.9.1 Stage-3c — the band-clamp cluster (PKG-1, this commit).**

Scope delivered: arrow-key and jump-key movement can NO LONGER walk fb.row
out of the active pane's band — the §16.8 carry-forward hazard class
(type-at-escaped-position wrote the WRONG band's mirror rows; with lens B
staged an escaped row addressed past the image end into resident RAM) is
closed with red-green pins per behavior class. Five hunks shipped, all
gated on tv.split.mode with values identical when off (the gate-zero
discipline that has protected the golden invariant since stage 2):
- b9 split.paint ENTRY CLAMP (~30 B, split.stage.done): the activated
  lens's FCB-restored fb.row is clamped into [0, budlim-1] and the
  caller-built cursor YX (@parm1) is RE-STAGED when the clamp bites —
  activate rebuilds the YX from the UNCLAMPED row before the farjump and
  fb.restore's tail places the hardware cursor from @parm1; leaving it
  stale would park the TAT cell outside the band while fb.row sits inside.
  Covers EVERY entry path into an out-of-band state (engage dance, switch,
  any future rebind) in one place, zero hot-path cost.
- b4 fb.cursor.down scroll threshold (~14 B): trigger becomes the cached
  band bound (budlim-1) instead of fb.scrrows-1 while engaged; the band
  SCROLLS at the floor instead of the cursor escaping. HOT-PATH DISCLOSURE:
  +2 instructions per down-key EVENT frame when off (abs+jeq); zero
  idle-frame cost — the kbd-timing sweep below confirms no membership change.
- b4 fb.goto.toprow offset assert (~16 B): parm2 asserts against the
  EFFECTIVE window height. All current callers pass parm2=0 (in-band
  trivially) — this hunk is CONTRACT-COMPLETION for the named site (and
  covers nextmatch/prevmatch/paging/topscr landings structurally), not a
  user-producible-red fix; disclosed as such.
- b4 fb.cursor.botscr bottom row (~12 B): "bottom of screen" = band floor
  while engaged (pre-clamp min(scrrows,lines)-1 escaped the band at every
  mode: 21/27/29 vs 9/12/27).
- b4 fb.cursor.bot page math (~22 B): the whole-buffer-fits guard and the
  last-page derivation use the effective height (pre-clamp 6080 skipped the
  jump outright — lines 30 ≤ scrrows 58 — and elsewhere the "last page"
  overshot band content). Double-gated subtract (tmp0-only register
  contract; event-driven chord path).
Measured bank deltas (build tool tables, clean builds): b4 222→**170**
(−52 aggregate across the four hunks), b9 1426→**1396** (−30). b1/b2/b3/b5/
b6/b7/b8/a–d/e/f program-end positions IDENTICAL (b8 end >7F7E unchanged —
guardrail-2 compliance provable from the table AND the diff: zero b8 bytes).
Guards held everywhere; no relocation conversation needed.

Named-site dispositions (§16.8 inventory, complete):
- fb.cursor.up: **NO HUNK NEEDED** — its guards (signed row>0 test +
  topline==0 stop) floor fb.row at 0, and the band-local refresh keeps the
  scroll inside the band. Pinned empirically anyway (T3 regression net, both
  panes, green pre- AND post-clamp by design).
- edk.fb.mov.paging (FCTN+4/6, ^E/^X): **BANK-BLOCKED — measured in BANK 1**
  (stevie_b1.asm include), correcting §16.8's "all bank 4" assumption.
  Bank 1 is off-limits for additions tonight (§16.7 ledger) and outside
  this lane's hunk-site set → NOT edited. Hazard class analyzed and found
  NON-corrupting: both page actions land through fb.goto.toprow(parm2=0)
  => row 0, in-band by construction; only the page-height SEMANTICS
  overshoot (topline steps by fb.scrrows instead of the band budget — UX
  class, pages skip/drag relative to the window). Morning design recorded
  here so the fix needs no re-walk: same gated-height pattern as
  fb.cursor.bot — ppage sanity compare + subtract, npage guard-add +
  adjust-add, four @fb.scrrows reads total, est. +20–28 B… which BANK 1
  (38 B spare) cannot afford anyway → relocation-or-cut conversation FIRST
  if the owner wants band-height paging semantics.
- fb.goto.nextmatch/prevmatch (^./^,): route through goto.toprow(parm2=0)
  → covered structurally by the toprow hunk; no search fixture precedent
  exists in the harness (§16.8 checked) → no producer-side pin tonight
  (source-review + hardware-smoke disposition, house precedent).
- fb.keep.cursor: **NO HUNK NEEDED** — snapshots are window-relative and
  stay consistent once the walkers clamp (§16.8's own read); its producers
  (save/print/clip command flows) have no cheap emulation fixture →
  disclosed, pinned candidate for the fixture library's future.
- Cursor resting ON the strip-B exclusion row (§16.8's "unpolished" note):
  unreachable from pane walks post-clamp (flags never index it; rows clamp
  below it); the FULL-dump smear+self-heal closure of §16.8 stands.

RED→GREEN evidence (splitview.stage3c.test.cjs, 6 tests × 3 modes):
- RED phase ran against the CERTIFIED PRE-CHANGE composites (the handoff
  binaries, md5-matched): @2480 five classes failed with values matching
  the derivations exactly — T1 row=15≠9, T2 ZZ landed in pane B's mirror
  (bandA assertion false), T4 row=16≠10, T5 row=21≠9, T6 topline=8≠20;
  T3 (up-ceiling net) green as designed. Every walked state is produced by
  real chords on the standard ONE/TWO 30-line fixtures (house rule intact;
  peeks observe, never fabricate).
- GREEN phase on the stage-3c composite: **18/18** (6×{2480,3080,6080});
  full family **24/24 ×3 = 72/72** (stage1 4 · stage2 4 · stage3 5 ·
  stage3b 6 · stage3c 6 — the stage3b KNOWN CARRY-FORWARD header flipped
  for the closed class in this commit).
- Golden capture: **IDENTICAL ×3 modes** vs scratch/splitview-s1/
  golden-baseline.txt (mode=0 byte-compat holds through all five hunks).
- Regression batteries batch A+B (boot/editing/multifile/replace/quitdialog
  + dirtyrow/gutterdump/errpane/pool/hscroll): 117/117/115 applicable,
  **0 fail** all modes — exact match with the §16.8 combined-run record.
  linenum: 11/11/10 — the single @6080 '^N cursor row' red is the
  DISCLOSED PRE-EXISTING member (branch-origin stage-2|3a, §16.8 Reds item
  2), signature unchanged, not caused by this stage.
- kbd-timing membership sweep (final composite): 2480 = 5/3 {:125,:196,
  :213} ✓ record · 3080 = 6/2 {:196,:213} ✓ record · 6080 = 6/2 {:196,
  :213} ✓ record. **NO new timing-class reds** — the +2-instr/event-frame
  additions did not flip any further pins (the :196 draw-load class was
  not extended: zero idle-frame cost by construction).
- Freshness attestation: composites rebuilt AFTER the last source touch
  (find src -newer build/bin/stevie24_8.bin → empty); md5 manifest
  scratch/splitview-s1/bins-post-stage3c.md5 (template: the stage-3b
  final manifest); battery numbers above all cite THIS composite; build
  gates zero error-signature hits ×3, gen_vectors "src matches registry",
  check_structs OK (218 fields), main-checkout build/ leakage empty.
  The two failed intermediate builds (assembler errors, logs
  build-stage3c-impl*.log) left STALE composites that were NOT tested
  against — the gate sweep caught both, as designed.

Skills-append material (NOT edited here — .agents/** fence #182; for the
morning): TWO fresh xas99 traps measured this session — (1) a label-only
line followed by another label line (including a '!' numeric label) fails
with "Invalid continuation for label" + cascading unknown-symbol errors in
LATER files of the same bank translation unit; keep label-only lines
immediately followed by their instruction (comments do not reliably break
the adjacency class). (2) Bare `b <label>` is NOT a house idiom — every
`b` in the tree takes an @ indirect operand or *register; direct branches
are `jmp <label>` / conditionals. Inventing `b label` costs a confusing
"Invalid register: <LABEL>" diagnostic.

**§16.9.2 Stage-4c (§7 coexistence proper) — D5 clamp policy + errpane-transition audit (this package).**

Policy shipped (split.calc.budget.asm, b9, net −50 B → 1346 spare): the
ALLOCATION step now branches on the resident mode word as a SELF-DESCRIBING
call-shape selector — a fresh engage (mode still 0; it commits only after
the call returns) derives the nominal halves exactly as before, while any
RE-STAGE (mode committed: every split.paint / copy.pane call) anchors pane
A at the committed posa so SHRINK EATS PANE B FIRST down to the ratified
floors (refuse threshold T<8 unchanged above; upper clamp A ≤ T−floor; the
lower clamp A ≥ floor is unreachable by construction — engage writes the
nominal half of a T≥8 pool and only the upper clamp ever lowers it,
derivation in the module comment). Side effect worth naming: the anchored
path RETIRES THE POSA/BUDLIM DRIFT CLASS — pre-policy a shrunken pool
re-derived smaller halves than the committed posa, leaving strip positions
(posa-derived) and band budgets inconsistent between re-stages (measured
live in the RED run: budlim 9 under posa 10).
Process honesty: the FIRST implementation carried two defects in one block
(a compare against `floor` instead of `T−floor` because `s tmp1,tmp0`
leaves tmp1 untouched, and the clamp consumed T before the budgetB
subtraction could use it) — caught at posA=4 by the green phase itself,
before any battery ran; fixed with the sanctioned single-word stack park
(carry convention 3). The RED record below stands from the PRE-policy
composite; the defective intermediate build was never cited for anything.

ERRPANE-TRANSITION AUDIT (§16.6's "audit pane.errline show/hide flows for
transitions that bypass paint/switch" — answer: EVERY transition bypasses
them, by construction and by fence):
- Raise: FCTN+M (save-all → message machinery → pane.errline.show, bank 6).
  Fall: any dialog raise (pane.cmdb.show hides — errpane.test.cjs:412 route)
  or the hide flow itself. NEITHER wires a re-stage: the producers live in
  FENCED modules (errline/error.display — edit-forbidden #181-adjacent).
- G1' (ratified stage-2/3 rule) silently skips FCTN+N while the pane is up
  ("no lens swap beneath it") — so the switch chord is NOT a re-stage
  trigger mid-pane. The ONLY live bound-activate producer measured usable
  with the pane up: the ^0..^9 buffer-access chords (Q10 refinement →
  edk.act.buf.jump → edb.file.activate directly, NO dialog, pane stays up;
  keymap key.ctrl.N scope pane.focus.fb, focus provably stays fb under the
  pane — stage-1 typing precedent + probe). The suite uses ^1/^2 as its
  re-stage producer.
- Save-all's INTERNAL activate did NOT re-stage mid-flow (measured:
  geometry frozen across the whole fctn+m cycle — its view-restore only
  fires when the walk moved the view).
- Dialog dismiss does NOT auto-re-stage either (measured: state frozen
  after menu-close until the next bound activate).
- CONSEQUENCE (disclosed latency model): staged geometry stays stale from
  any visibility transition until the next bound activate; the D5 policy
  makes the eventual re-stage correct, and the screen stays honest
  throughout (interim: the pane overlaps the bottom 3 physical rows — the
  §15.2 lazy-shrink class, now bounded at re-stage time). Full transition
  wiring OPTIONS for the morning (none implemented; each has a cost center):
  (i) task-gated re-stage consulting tv.error.visible (new bank-9 work or
  an extended strip-task gate — per-frame cost touches the :125/:196
  timing classes; expanded-reds discipline says owner-visible first);
  (ii) hooking pane.errline show/hide — fence-bound, needs orchestrator/
  owner dispensation or PR coordination;
  (iii) extending G1' to allow switch-under-pane with a full re-layout
  dance — product-semantics change, owner signature;
  (iv) ship the measured latency + this audit (tonight's disposition).

FINDINGS that refine prior records (both probe-proven, logs/probes in
scratch/splitview-s1/: probe-coexist*.cjs, probe-row0.cjs):
1. §16.8's strip self-heal closure holds ONLY when no overlay is active.
   Under save-all's one-shot "Save done" message the pane.topline gate
   (mode!=0 AND cmdb.visible==0 — pane.topline.asm:32-39) withholds strip
   ownership: row 0 wears the message (the identity row doubles as the
   message row in mode=0 too — pre-existing class) and a full-dump smear
   over the strip-B image row (stale pre-engage bytes 'BBB 11') persists
   UNTIL THE NEXT EDITOR EVENT retires the overlay and heals both strips
   (measured: post-m rows 0/11 worn, post-Y fully healed). C1 pins the
   steady state + the heal; the refinement travels with this entry.
2. ACTIVE/LENS DIVERGENCE after a buf.jump activate: tv.split.active does
   not follow the lens move ('(here)' strip keeps claiming the old pane;
   strips render from active/aslot). Pinned ON PURPOSE as current behavior
   (stage-1 P1-net precedent — fails on purpose if semantics change); it
   feeds the PKG-4 rebind-active-pane seam analysis directly.
3. openFile as a cross-slot producer under an engaged split STALLS (probe
   evidence: re-open of the current slot works but dialogs clear the pane
   first; re-open of the OTHER slot timed out at the harness load-completion
   wait with a visually healthy screen — #179-era occupied-target confirm
   routing territory). Not a regression proof — a producer-availability
   finding for PKG-4's seam analysis; suite avoided the surface entirely.

RED→GREEN evidence (splitview.stage4c.test.cjs, 3 tests × 3 modes):
- RED pre-policy on the stage-3c composite: C2 failed exactly as derived
  (@2480 budlim actual 9 vs D5 expectation 8; the lens-A leg showed the
  9≠10 posa-drift); C1/C3 green as designed (transition-audit + recovery
  nets are policy-independent by construction). C1's first draft ALSO
  caught finding 1 live (strip assert amid the overlay window) — revised
  to pin measured reality (steady state + heal), never the false
  immediate-heal expectation.
- GREEN on the stage-4c composite: **9/9**; full family **27/27 ×3 =
  81/81** (stage1 4 · stage2 4 · stage3 5 · stage3b 6 · stage3c 6 ·
  stage4c 3).
- Golden capture: **IDENTICAL** (full-file diff empty) vs baseline — the
  policy branches only on mode!=0 paths; mode=0 values untouched.
- Batteries batch A+B: 117/117/115 applicable, **0 fail** (record match).
  linenum: 11/11/10 — disclosed pre-existing @6080 red only, signature
  unchanged. kbd-timing sweep: membership IDENTICAL to the floor record
  ({125,196,213}@2480; {196,213}@3080/6080) — zero new timing-class reds
  (the policy adds zero hot-path instructions; all its work is event-driven).
- Freshness: composites rebuilt after the last source touch (find -newer
  empty); manifest scratch/splitview-s1/bins-post-stage4c.md5; build gates
  zero error-signature hits ×3 (logs build-stage4c-impl*.log); gen_vectors
  "src matches registry" + check_structs OK; main-checkout leakage empty.
- Bank deltas: b9 1396→**1346** (−50: policy block + park). Every other
  bank IDENTICAL (b8 end >7F7E — guardrail 2 untouched again).

Hardware-smoke checklist additions (join the §16.8 six-item list):
7. BAND-CLAMP acceptance on metal (§16.9.1): hammer arrows/pages/jumps at
   both bands' edges in BOTH panes (incl. hold-repeat at the floor), type
   at the band floor, CTRL+B/FCTN+B jumps mid-split — no escape, no mirror
   corruption, strips intact; confirm the emulated pins feel right at
   real-human repeat rates.
8. COEXISTENCE acceptance on metal: raise/dismiss the info pane mid-split
   (FCTN+M, f9 route), ^-digit jumps under the pane, watch the save-all
   overlay window + strip heal timing at human rates; confirm the pinned
   active/lens divergence feels acceptable or want it fixed via 4a.

Headroom ledger continuation (measured tool tables, clean stage-3c builds):
b1 38 · b2 6 · b3 70 · b4 222→**170** · b5 266 · b6 14 (CRITICAL, untouched
this stage) · b7 138 · b8 **10** (untouched — end >7F7E identical) ·
b9 1426→**1396** · a–d 7998 · bE 3474 · bF 5776. Version stays 2.4.8.
Zero artifact commits (working-tree bin/list/.buildinfo churn again left
for the orchestrator's realign chore).

Headroom ledger continuation (post-4c, measured tool tables):
b1 38 · b2 6 · b3 70 · b4 170 · b5 266 · b6 14 (CRITICAL, untouched) ·
b7 138 · b8 **10** (untouched — end >7F7E) · b9 1396→**1346** · a–d 7998 ·
bE 3474 · bF 5776. Version stays 2.4.8. Zero artifact commits.

**§16.9.3 Stage-4d — special-file auto-collapse (PKG-3, this package).**

Shipped: `split.collapse` (bank 9, vector slot 21 re-minted from TRAP
padding per the cfg.hist.save precedent; −36 B → b9 **1310**) = mode:=0 +
full mirror unstage via the LOCAL split.paint.unstage — idempotent-safe
(mode==0 returns immediately), no activate (see deviation below), bindings
deliberately left committed (mode gates every reader; the next engage
overwrites — no speculative clearing). Hook: tib.uncrunch.asm right after
`bl @cmdb.dialog.close`, same bindirect call+return shape as the dialog.close
stub two lines up (dialog.bufs precedent; the adjacency PROVES the form at
this exact context). Registry: bank-9 slot assignment + a new `helper bank9`
and stub record in @stubs bank7 (tail-appended — existing b7 stub addresses
stable); gen_vectors generate/check round-trip clean.

DESIGN DEVIATION D-3 (vs §16.8's recommended option (i) "hook at the SET
site"): the hook sits at the flow's CONVERGENCE point — post-dialog-close,
in tib.uncrunch itself — not at the SET site (tib.uncrunch.prg.done). 
Measured derivation: §16.8 said "measure option (i)'s context first"; the
measurement shows the SET site runs with the TI-BASIC dialog STILL MAPPED
(§3.2 caution class) and machinery between it and the flow's authoritative
redraw (SAMS f000 remap, dialog close + beneath-repaint). Coverage is
IDENTICAL because tib.uncrunch.prg has exactly ONE caller (grep-verified:
tib.uncrunch.asm only) and the SET→consume span crosses zero user-visible
frames (one cooperative call chain) — while the exposure window shrinks to
zero: unstage lands two lines before the flow's own fb.refresh rebuilds
the window CLASSIC through the unstaged geometry. The SET site itself stays
UNTOUCHED (the edb.special.file writer census is unchanged).
Survivor semantics — second disclosed deviation from §16.6-4b's provisional
"active pane" choice: NO activate at all. The load flow's subject IS the
buffer that just received the program; activating another slot would yank
the view away from it (and brush §3.2 should the hook ever move). The
survivor is therefore whatever buffer the load targeted — forced by flow
mechanics, recorded for owner awareness alongside 4b's frozen chord question.
"Honest hint if space-degenerate": collapsed-to-single-view is never
degenerate; the degenerate-space voice for special files remains G3's
refusal hint (split.msg.spec, mechanics pinned in the family since stage 2;
wording PROVISIONAL per §16.8). An extra "split collapsed" toast would be a
new product-semantics surface → owner-signature item → report-don't-implement.

PRODUCER REACHABILITY (disclosure — why no committed pin tonight): the full
chain is mapped — dialog.basic digits (key.num.N, id.dialog.basic) → raw
 TibasicN stubs (rom.stubs.bank1.asm) set tib.session → session run →
autounpk gate → tibasic.uncrunch stub → farjump bank7 vec.5 → prepare/prg
(SET) → close → HOOK → classic refresh. tib.session originates ONLY from
the TI BASIC console environment: boot.test.cjs pokes it directly (probe
class, resets after) — that poke IS the evidence the chord path needs real
TI BASIC state no Stevie-only harness fixture can produce (§16.8's
BASIC-token-fixture check stands). House rule (user-producible states only)
forbids a committed pin; verification instead rides the safety net: build
gates ×3 zero-hit, gen_vectors round-trip, family **81/81**, FULL battery
INCLUDING the load-family/#181 suites (fileio + loadbuf added to the standard
A+B list for this package's blast radius): **145/145/143 applicable, 0 fail**,
golden **IDENTICAL** (structural mode=0 proof: the hook is abs+jeq-no-op on
every existing flow; collapse is unreachable without a special file),
kbd-timing membership IDENTICAL to the floor record, linenum disclosed-red
only. Freshness attested: bins-post-stage4d.md5, find -newer empty,
no main-checkout leakage. Morning options if emulated coverage is wanted:
(i) harness capability for a Tibasic-session fixture (disk-format research —
multi-night scope, NOT attempted blind); (ii) scratch probe-class exercise
with poked session+special-file (forensic only, never committed); (iii)
real-metal acceptance via smoke item 9.

FINDING — BANK-7 HEADROOM SEMANTICS (measurement hygiene; travels to the
morning ledger + bank-refactor material): the build table's "b7 spare 138 /
end >7EFE" is FIXED-TAIL DOMINATED — stevie_b7.asm code+stubs+data run
contiguously, then `aorg >7d00` anchors data.scrpad.asm and the `.ifge $,
>7f88` guard measures POST-anchor positions. Consequences, both measured
tonight: (a) b7 CODE growth is invisible to the table number until it
collides with the anchor — the true code→anchor gap is ≈3 KB (this
package's ~60 B of stubs+hook moved the pre-anchor terminus to >70FE vs
the >7d00 anchor), so b7 is NOT actually tight-class for additions and the
ledger's 138 has been over-restrictive since S0; (b) OPEN QUESTION: what
xas99 does if code grows INTO >7d00 (backward-aorg error vs silent overlap)
— the guard cannot catch a gap collision. NOT resolved tonight (tooling/
semantics changes need orchestration visibility); recorded here so the
morning headroom ledger for b7 carries both numbers.

Hardware-smoke checklist addition:
9. SPECIAL-FILE AUTO-COLLAPSE on metal (the only acceptance route tonight):
   with AutoUnpack enabled and a split engaged, load a tokenized TI BASIC
   program through the session path — the split must collapse to a clean
   single view showing the program (strips gone, no residue rows, cursor at
   1:1); FCTN+N afterwards must refuse honestly with the spec hint while
   the special file displays, and re-engage normally once a normal file is
   back in the buffer.

Headroom ledger continuation (post-4d, measured tool tables):
b1 38 · b2 6 · b3 70 · b4 170 · b5 266 · b6 14 (CRITICAL, untouched) ·
b7 table-138 UNCHANGED but see the semantics finding above (true code gap
≈3 KB; pre-anchor terminus >70FE) · b8 **10** (untouched — end >7F7E) ·
b9 1346→**1310** · a–d 7998 · bE 3474 · bF 5776. Version stays 2.4.8.
Zero artifact commits.

**§16.9.4 PKG-4 — stage-4a open-B seam ANALYSIS ONLY (no implementation; #179/#180 pins pending owner merge).**

The seam, EXACTLY: split.engine.asm `split.paint` binding-match decision
(the block cited at the MISMATCH comment: two compares of edb.slot.num-1
against tv.split.aslot/bslot; on mismatch today -> split.paint.unstage +
fb.restore bank-9 stub + pop-and-discard of the parked YX = honest
single-view degradation). Every load-family activation while engaged ends
here unless the target coincidentally equals a bound slot.

RATIFIED TARGETING CONTRACT (§6 matrix, quoted): picker/menu loads "Target
ACTIVE pane's slot; occupied -> existing confirm-replace (takeover
primitives of 2026-12-30 reused)"; ^K list "ENTER/digits activate INTO the
active pane (confirm if occupied)"; ctrl-digit "Replacement-into-active-
pane semantics (v1); never auto-rebind both panes". TWO producer families
therefore converge on the seam: (i) the dialog.loadbuf/^K family,
(ii) the ctrl-digit buf.jump chords — whose CURRENT under-split behavior
is exactly the disclosed active/lens divergence artifact (§16.9.2 finding
2, pinned on purpose): 4a must give BOTH the replacement-into-active-pane
semantics; fixing one without the other leaves the class half-closed.

Base machinery inventory (read/run-only surfaces, cited): edk.act.loadbuf.key
— single keycode1 dispatcher ("Pattern follows dialog.bufs.key convention
per house style"), FCTN.9-cancel vs ENTER paths; confirm-pending state word
@loadbuf.confirm with swallow-all-except-ENTER/F9 discipline (:177-185);
digit parse via tv.uint16.pack with '0'=slot 9 + past-#9 error-stay;
bare-ENTER auto-target via >ffff canonicalisation (dedupe + first-free);
occupied gate = edb.file.slotsDirty on @parm2 NOT @parm1 ("critical
divergence documented", :239-242 — intra-bank-8 call, "no farjump today");
D2 confirms BOTH clean and dirty targets; proceed -> fm.loadfile.slot
(@parm7=target) -> edb.file.activate -> the gate. #179 delta pins REQUIRED
before implementation (digest :571 + D3 drift note): B-1 same-slot replace
(slotsDirty-result detection -> Q4 auto-route; clr edb.dirty mirror align;
EDGE pin honest) REPLACES the base "outgoing buffer in the target slot is
closed first" (D2 confirm-replace comment :184) — implementing against the
pre-#179 outcome guarantees rework; registry UNCHANGED on #179 (slotsDirty
reuse — so the L2 NATIVE-READ lesson still binds any farjump-target-context
reimplementation: split.paint runs AS a farjump target (bank-8 gate vec.19),
so a slotsDirty stub hop from inside paint would repeat the corrupted-return
class — native mapped-table eligibility reads only, G4 idiom).

MERGE-DEPENDENCY ORDERING: owner merges #179 -> feat-loadbuf-nav retargets
and merges (digest :573 enforces #179-first) -> this branch syncs with
ancestry proof per shipping §3 (git merge-base --is-ancestor <pr-tip>
origin/<dependent-branch>) -> 4a implements on post-#179 dev. Tonight's
base predates both; the seam design below is therefore written against the
POST-#179 outcome shape with the base-vs-#179 difference called out at
every decision point.

HUNK SKETCH (analysis only; all bytes land in b9 — 1310 spare — zero
b4/b6/b8, zero hot-path: paint is event-driven):
1. In the mismatch branch, BEFORE unstage+fallback: classify the foreign
target with the NATIVE eligibility idiom (mapped FCB page read; raw state
== >ffff test — never slotsDirty from here, L2).
2. Decision point DP-1 (ratified by §6, PROVISIONAL marking carries per
   G-guard structure until owner tastes it): replacement-into-ACTIVE-pane —
   commit tv.split.<active pane>Slot := resident target slot; the evicted
   buffer stays alive in its old slot (no close calls — §8a detach safety
   carried over); posa/active/lens/budgets untouched; the normal staging
   path then runs unchanged (resident lens IS the active pane's new content
   — base/offsets already correct when the lens was already active; a
   lens-flip case degrades to today's fallback plus the binding commit).
   Strips repaint through the existing render.strips tail (strip.one
   re-queries the name tenant per draw — source-checked, no staleness);
   Q4 '(A)/(B)' bufrow markers (S2 surface) pick up the new binding
   automatically from the committed words.
3. "Never auto-rebind both panes" holds structurally: one binding word
   moves per operation.
4. Anything the classification cannot resolve keeps TODAY'S degradation
   (honest fallback stays the default path — G-guard structure).
Estimate ~40-70 B b9 + tests; the engine-side work is small BECAUSE the
fenced machinery (parse/confirm/proceed/activate) is reused as-is.

REQUIRED PINS for the implementation lane (all user-producible; needles
derived from state words per the binding-reality lesson):
- confirm-over-frozen-split: raise ^K panel mid-split, ENTER an occupied
  target -> confirm UI over the frozen layout -> answer ENTER -> post-#179
  same-slot-replace outcome: the active pane's band shows the new content,
  strips renamed, the OTHER pane byte-intact, no crash (both clean and
  dirty target cases — D2).
- F9-cancel-mid-confirm: split fully intact (state words + screen).
- bare-ENTER auto-load mid-split: canonicalised dedupe/first-free routing
  outcome pinned (which pane receives it per §6).
- free-slot target mid-split: rebind outcome per DP-1 + evicted-buffer
  liveness (reopen check via ^K list).
- ctrl-digit chord mid-split: replacement-into-active-pane (closes the
  §16.9.2 finding-2 divergence ON the 4a path; the current-behavior pin in
  stage4c C2 fails on purpose here — expected, update it together).
- active/lens/(here)-consistency assert after EVERY rebind variant.
- Interaction note verified by reading: dialogs hold focus away from fb, so
  G0 blocks FCTN+N engage/switch under any loadbuf/confirm dialog — the
  confirm-pending × lens-switch interleaving is unreachable, no guard needed.

VERDICT: design-for-now COMPLETE; implementation waits on (#179 + nav
merges, owner DP-1 taste pass, branch sync). Nothing half-implemented —
a partially-ratable rebind semantic is worse than a clean carry-forward
(brief's capacity-honesty rule, applied).

**§16.9.5 PKG-5 — FCTN+Q detach TRIGGER-HOME options matrix (ANALYSIS ONLY; implementation FROZEN pending owner morning decision).**

Frozen-state compliance: ZERO b8 bytes touched this package (end >7F7E
provable from every build table above); no keymap-table edits; no new
global bindings; the engine-side teardown body exists ALREADY as
split.collapse (stage 4d) minus a survivor-activate tail (~+30-50 B b9
when unfrozen — the hard problem is purely the trigger home + product
semantics: §16.6-4b's survivor choice was flagged PROVISIONAL anyway).
Trigger facts: chord reserved key.fctn.q = >c5 (equ.keys.asm:102; grep:
unbound in data.keymap.actions — nothing squats it); current FCTN+N intercept
home = edk.key.repeat (b8) keycode1 test + kb.repeat.key flap-guard + r11
frame-wrap (~30 B of b8's former 70); b8 sits at 10 B spare (guardrail 2:
ABSOLUTELY off-limits; relocation-or-cut conversation FIRST; relocating
trigger-region bytes mid-:125-investigation would confound live forensics).
FRAMED-HOP LAW binds any key-context rom.farjump (r11 frame-wrap); kb.repeat
dedup discipline binds chord handling (one toggle per physical press; the
40-frame-hold test template); G-guard structure binds refusal wording
(provisional-marked, mechanics tested).

OPTIONS MATRIX:
| # | Candidate shape | Residency / byte cost | Key-context law fit | Timing-class interaction | Fence/scope status | Verdict |
|---|-----------------|----------------------|---------------------|--------------------------|--------------------|---------|
| 1 | Extend the EXISTING b8 intercept with a second keycode test (>c5 beside >c4), reusing the flap-guard + frame-wrap infra verbatim | b8: ~+12-18 B (spare 10 => OVERFLOW; needs offsetting cut or relocation surgery first) + 2-4 instr on EVERY held-key frame (the repeat loop runs per frame) | Perfect (infra already framed+deduped; the hop itself shared) | WORST class: adds per-frame presence to the exact loop implicated in :125@2480 and the :196 draw-load hypothesis — grows the suspect set of three disclosed reds | Guardrail 2 STOP-and-escalate; b8 surgery = bank-refactor playbook w/ orchestration visibility | BYTE-BLOCKED tonight; preferred SHAPE only if the owner accepts b8 surgery AND the morning adjudicates the reds first (discriminator levers: KBD-LATENCY release-lag logs pristine-vs-new A/B + single-test runs, §16.8 lever recorded) |
| 2 | Keymap binding (key.fctn.q -> new dispatcher action) + CONTEXT-DISPATCHER module, the dialog.bufs.key (b3) / edk.act.quit.key (b8) / edk.act.loadbuf.key pattern: one exported routine branching internally on keycode1; dispatcher may live in ROOMY bank 9 (seq-33c precedent: quit-enter moved OUT of ceiling-bound b8 into b9) | keymap table entry ~4-6 B — BUT data.keymap.actions.asm assembles BANK-1 ONLY (stevie_b1.asm:155) => b1 bytes (38 spare; §16.7: off-limits for additions tonight; outside owned hunk set). Dispatcher body b9: trivial (bytes cheap) | GOOD: dispatcher fires per processed key EVENT (zero idle-frame cost); internal hops carry the r11 wrap; dedup = one action per press by construction (add the 40-frame-hold test) | BEST class: event-driven only — no per-frame presence anywhere; timing-neutral vs the three-red floor | BLOCKED tonight three ways: b1 budget ruling needed; fence #180 (data.keymap.actions); brief forbids new global bindings | ARCHITECTURALLY CLEANEST + timing-safest; the recommendation IF the owner unfreezes detach and opens the fence — needs an explicit b1-bytes ruling (38 B: a 2-entry binding + comment fits NUMERICALLY, but the off-limits ledger line is the blocker, not the arithmetic) |
| 3 | New per-frame chokepoint gate in a roomy bank (statlines/strip.task-style mode gate on some editor event path) | b4/b9 cheap | Requires NEW wiring into the key pipeline that does not exist today (key events ride b8 dispatcher/b1 tables, not statlines) — invented mechanism | Invented per-frame presence in a quiet bank = fresh :125-class exposure with no precedent | No fence technically, but scope-widening | REJECTED: more risk, less precedent than 1/2 |
| 4 | PRODUCT OPTION — defer the detach chord entirely; v1 ships auto-collapse-only (stage 4d machinery) as the sole teardown | Zero bytes | n/a | n/a | None | LEGITIMATE owner option that deletes the whole trigger problem — disclosed consequence: NO user-initiated exit from an engaged split exists (collapse fires only on special-file load), which is a real UX gap the owner must weigh against requirement 5 (§8 detach) |

RECOMMENDATION (analysis-only, for the morning decision): keep FROZEN
tonight (compliant); if detach proceeds — candidate 2 (keymap+dispatcher)
as primary plan with an explicit b1-bytes ruling + fence opening + the
standing checklist (framed-hop, native-read preference, kb.repeat dedup +
hold test, G-guard provisional wording, survivor-choice ratification);
candidate 1 ONLY via the b8 surgery playbook AFTER the morning adjudicates
the three-red class (stacking more presence onto an unresolved timing
suspect is how floors become floods); candidate 4 on the table whenever
the owner decides manual detach can wait. Engine-side readiness: the
survivor-activate tail + mode-clear ordering is a half-day b9 job once the
trigger lands somewhere legal.

**§16.9 wrap-up — S2-integration-depth readiness refresh + honesty ledger.**
S1 feature-complete status MINUS the frozen detach chord: engage/switch/
band rendering/clamping/coexistence-policy/auto-collapse all landed and
pinned (family 27 tests ×3 modes green at head 165435be). S2 integration
depth candidates in arrival order: (1) the 4a rebind layer (§16.9.4, gated
on #179/nav merges + DP-1 taste); (2) detach's trigger home (§16.9.5
decision); (3) strip-B image mirroring (§16.6 option b) IF full-dump
frequency ever argues for it (today's flag-exclusion + heal closure holds);
(4) the errpane transition-wiring options matrix (§16.9.2 — four options,
none implemented); (5) gutter/ruler re-toggle exposure corners (§16.8
D4-class disclosures, unchanged); (6) paging band-height semantics pending
the b1 ruling (§16.9.1 disposition); (7) search/keep.cursor fixture
producers for the two dispositioned named sites (§16.9.1).
Withheld claims (honesty over polish): NOTHING in this lane was verified
on real metal (every acceptance claim is emulated-proxy, hardware-smoke
items 1-9 stand); the stage-4d collapse path has ZERO dynamic coverage
(producer unreachable — source-review + safety-net batteries only); the
b7 headroom-semantics finding is MEASURED-but-unadjudicated (backward-aorg
behavior unknown, not probed); the :196@6080 leading mechanism (draw-load
class) remains a HYPOTHESIS inherited from §16.8 — this lane added no
idle-frame cost and the membership sweep stayed flat, which is consistent
with but not proof of the hypothesis; the gen_vectors header-count WARNs
on banks 3/4/6/8 are PRE-EXISTING tooling debt (§160 story) — only the
bank-9 header was corrected here (my edit's section).

### §16.10 Defect-fix lane — strip colour tenant + @wyx park/restore (fix-splitview-strips branch, 2027-01-01)

Status: BOTH owner-authorized triage defects FIXED, red-green pinned, family green. Branch
`fix-splitview-strips` off `origin/feat-split-view` @ fa712972 — deliberately NOT stacked onto
feat-split-view: #184's reviewed head stays stable; the fixes travel as their own reviewable
unit (stack-or-rebase later, central decision). Owner hands-on-tested draft #184 and ruled GO
on the two field-triage defects root-caused by the DIAGNOSTIC lane (REPORT.md, outside the
tree; cited by section throughout). Worktree `wip-splitview-fix/stevie`, spectra2 sibling
provisioned per §4. Appended-section discipline honoured: nothing above this line rewritten.

**FIX D1 — strip colour tenant (commit 8ea4b467).** Mechanism (diagnosis §1.3, re-derived in-
lane): `split.strip.one` read DEAD WORD `tv.topcolor` at three sites (no writer anywhere in
the tree; measured >0) → `vdp.colors.line`/xfilv filled both strips' VRAM attribute rows >00
→ black-on-black identity strips ("the header line disappears"). Shipped: reader-side swap to
the LIVE mode-0 topline idiom `tv.color & >00ff` (pane.colorscheme.load.asm:255-262; measured
>1e on fixtures). The named-path TAT block computes the masked byte ONCE before the active/
plain dispatch (two 4B loads replaced by one mov+andi → net ZERO bytes there); the defensive
unbound/blank path takes the idiom inline (+6B). `tv.topcolor` NOT resurrected as a written
word; no config surface added; the equ definition stays but is now UNREAD tree-wide — dead-word
retirement flagged for the S2 cleanup pass (equ.asm sits outside this lane's owned set).

**FIX D2 — @wyx park/restore (commit a729290e).** Mechanism (diagnosis §3.3, shared root of
owner items 3+4b): `strip.one` writes `@wyx` at four segment points (tag/name/star/'(here)',
last-writer-wins) with no save/restore — the invariant the REPLACED pane.topline.asm kept
(:19/:233) was silently dropped. After engage/switch/event-pass repaints `@wyx` held strip
residue → `vdp.cursor.tat.fb` drew/hid the block from stale coords while fb.row/column told
the truth: stray blocks (12,4)/(15,4)/(30,4) at engage-settle, column-stuck drift under
movement, and at 6080 the image-absolute residue + wxyoff DOUBLE-COUNT landed the block on
the shared bottom chrome row (59,72) — the owner's bottom-row signature, reproduced verbatim
in-lane (scratch attr-evidence-PRE-final.txt). Shipped: the WHOLE render entry
(`split.render.strips`) wrapped in the house single-word stack park (carry convention 3;
cmdb.refresh_prompt/dialog.bufs proven forms) — covers EVERY caller (engage, paint,
strip.task, future ones) and any later segment write, per the brief's preferred variant;
cost +10 B (sketch band +8-12). Frame-hop law: untouched — no framing altered, no new
farjmp; the park is balanced before .popregs and farjump-target safe (strip.task rides the
existing framed hop; split.paint/vdp.cursor.tat.fb prove the shape in target context).

**Test infrastructure — the family's FIRST colour/TAT assertions.** New suite
`tests/cases/splitview.fixes.test.cjs` (7 tests: 3× D1 colour class, 4× D2 wyx class) +
shared helpers in `splitview.lib.cjs` (themeAttr/invertAttr computed from the LIVE tenant
word — read+derive, no hardcoded constant; attrGrid/attrRow/attrHist scrape aids;
cellBlinks deterministic single-cell blink probe; logicalCursorYX/expectedDrawnCell derived
from resident words per the binding-reality lesson). D1 pins: engage/switch/dialog-round-trip
strip rows themed, inversion tracking tv.split.active. D2 pins per state: (A) user-visible —
the EXPECTED cell's attribute must BLINK (block signature; bounded 48-frame poll); (B)
white-box — @wyx == (fb.row<<8)|fb.column (mid-op render is not user-observable; end states
are chord-producible; peek-only observation per the stage-3b staging-pin precedent). Design
history disclosed: the first-draft FULL-GRID frame-diff locator was REJECTED for committed
pins after measuring racy behaviour (dump passes carrying mirror-image attrs overwrite the
blink cell inside the sampling window — NONE-found flakiness at 2480 switch/navigate legs
post-fix); it survives only in the untracked scratch evidence tool. Naive fixed-window scans
are phase-LUCK outright: task.vdp.cursor's measured half-period is ~15 frames on settled
states (the diagnosis probes' 6-frame windows caught cells by coincidence).

**RED-FIRST evidence (final committed test shapes).** D1 class: 3/3 tests ×3 modes RED on
the pristine fa712972 composite with the measured black-on-black signature (strip-row
histograms ">0x80" vs expected >e1/>1e). D2 class: 4/4 ×3 modes RED on BOTH the pristine
composite AND the Fix-1-only intermediate (commit-8ea4b467) composite — signatures quoted
from the runs: engage settle wyx=>b04/e04/1d04 vs logical 0 with drawn blocks at (12,4)/
(15,4); switch wyx=>b48/… vs 0 with the block measured at (59,72)=BOTROW @6080; navigate/
type legs drew OFF the attribute grid entirely (relative carry: wyx=>e48/2048 vs logical
300/302). GREEN: 7/7 ×3 modes on the final composite; family 34/34 ×3 = 102/102.

**Bank deltas (build tool tables; guards respected everywhere).** Baseline (pristine
rebuild-verified): b1 38 · b2 6 · b3 70 · b4 170 · b5 266 · b6 14 · b7 138 · b8 10 ·
b9 1310 · a–d 7998 · bE 3474 · bF 5776. After D1: b9 1304 (−6). After D2: b9 1294 (−10
cumulative −16). EVERY other bank program-end byte-identical throughout (b8 end >7F7E —
guardrail-2 compliance provable from table AND diff; b6 14 CRITICAL untouched; b4 170
untouched). The LOW spare warnings (b1/b2/b3/b6/b8) are the branch's disclosed floor and
were NOT moved by either commit.

**Golden discipline (disclosed-scope result).** Canonical golden capture (the stage-1
tool, copied verbatim into lane scratch): PRE (pristine composite) vs POST (final composite)
= BYTE-IDENTICAL ×3 modes. Structural reason, verified not assumed: the capture reads SIT
TEXT + a fixed peek set (fb.scrrows.max/.scrrows/topline/row/column, edb.lines) and its
scenarios never engage the split — D1 moves ONLY VRAM attribute bytes and D2 restores a word
outside the peek set; the tool is blind to both fixed surfaces BY CONSTRUCTION (the same
blindness diagnosis §1.3 flagged from the defect side). NOTE FOR THE RECORD: no *committed*
golden baselines exist in ANY branch (`git ls-files` + `git log --all -- "*golden*"` clean) —
golden artefacts have always been untracked scratch; the PRE/POST pair lives under
`scratch/splitview-fix/` in the lane worktree for the orchestrator. The pixel-level truth of
the fixes rides the ATTRIBUTE-EVIDENCE captures instead (same tool, PRE-final vs POST):
every changed line maps to an authorized fix — D1: strip rows {>0x80}/{>0x80} →
{>e1x80}/{>1ex80} at engage with the inversion pair swapping to {>1ex80}/{>e1x80} after
switch (tracks tv.split.active); D2: every polluted wyx => equal to logical, drawn cells
(12,4)/(15,4)/(30,4)/(23,72)/(29,72)/(59,72) → the expected logical cells, navigate/type
legs returning from off-grid invisibility to correct draws ((18,0)/(33,0)/(33,2) etc.).
ZERO unjustified drift; pre-engage lines unchanged. Honest residual: the forensic grid
locator still prints occasional best-effort NONEs post-fix (window/overwrite luck — its
own header discloses it); the committed single-cell pins assert and PASS in those exact
states (suite green ×3).

**Gate tallies (final composite; positive-with-exits).** Build ×3 explicit modes: zero
error-signature hits (house raw set, case-insensitive), composites 131072 B each,
gen_vectors "src matches registry", check_structs OK (218 fields). Splitview family:
stage1 4 · stage2 3 · stage3 5 · stage3b 6 · stage3c 6 · stage4c 3 · fixes 7 = 34/34 per
mode, exit 0, ×3 modes. Untouched-area batteries vs their recorded floors: kbd-timing
membership EXACT — {:125,:196,:213}@2480 (5/3), {:196,:213}@3080 (6/2), {:196,:213}@6080
(6/2); line anchors re-verified in-tree (:125 white-box lifecycle, :196 short taps, :213
fast-seq) — zero new timing-class reds (both fixes are event-driven b9; zero hot-path
instructions by construction). slotpanel @6080: 3 pass/4 fail — the disclosed floor-in-this-
tree quartet (fa712972 predates the #185 heal), membership unchanged. loadbuf @3080: 15/15
green (this tree's own pre-#179/#180 behaviours; nothing imported from dev expectations).
linenum @6080: 10/11 — the single disclosed pre-existing "^N leaves the cursor on the row
it was on" red, signature unchanged. Freshness attestation: composites rebuilt after the
last source touch (find src -newer → empty); md5 manifest scratch/splitview-fix/
bins-post-final.md5; pristine-recheck cycle isolated by SOURCE identity (git checkout
fa712972 -- split.engine.asm; bank table byte-matched the baseline; the only md5 delta
across rebuilds is the embedded buildinfo timestamp — tracked-artifact churn left for the
orchestrator's realign chore per branch convention, zero artifact commits from this lane).
Main-checkout build/ leakage: the 25 modified entries predate this session (mtimes 15:49 vs
lane builds 17:44+) — same disclosure as the diagnosis lane; untouched by it.

**Baseline citation (pre-edit, pristine fa712972 in-lane).** Family 81/81 green (27 tests ×
3 modes — exact match with the §16.9 certification record); the three disclosed branch-caused
timing reds live OUTSIDE the family (kbd-timing/linenum) and their memberships were measured
above against the §16.7/§16.8 floor records. No new red beyond baseline+floor anywhere in
this lane's runs.

**Surprises.** (1) The cursor-task blink half-period (~15 frames) makes naive frame-diff
scrapers phase-dependent — committed tests needed the flip-aware/single-cell redesign (the
diagnosis probes' 6-frame windows got lucky). (2) Pre-fix deep-state residue draws OFF the
attribute grid at every mode (row arithmetic walks past the screen bottom) — the user-visible
symptom there is an INVISIBLE cursor plus transition ghosts, not a misplaced block; the
invariant layer is what reds those legs. (3) Full-grid attribute diffs race the dump paths'
mirror-image attribute writes even POST-fix — scrapers for committed pins must be
single-cell-and-patient. (4) The canonical golden tool's blindness to both defects cuts both
ways: it could never have caught them, and it cannot certify the fix — the attribute-evidence
pair is the visual-change receipt the owner-authorized scope required.

**Withheld claims.** Nothing verified on real metal — every rendering claim is emulator-VRAM-
authoritative (hardware-smoke items below stand; the diagnosis's ink-nibble-0 nuance inherits
unchanged). The D7 "which member is active" taste question stays open for owner ratification
NOW THAT THE INVERSION IS ACTUALLY VISIBLE (diagnosis §8: unratifiable-in-practice until D1).
The special-file collapse transition under split remains harness-unproducible (§16.9.3 house
rule) — cursor behaviour across a collapse unprobed by this lane either.

**Hardware-smoke checklist additions (join the §16.8/§16.9 lists).**
10. STRIP VISIBILITY on metal: engage — both identity strips readable in the theme colours
    with the ACTIVE strip visibly inverted; FCTN+N — the inversion and '(here)' move together
    to the other pane; ^K round-trip — strips come back themed.
11. CURSOR TRUTH on metal: after engage, switches, band-edge movement, typing, and jumps the
    drawn block sits ON the logical cursor cell (status-line L:C agrees); no block ever rests
    on the shared bottom chrome row; no missing cursor after repeated switches.

**Headroom ledger continuation (post-fix, measured tool tables).**
b1 38 · b2 6 · b3 70 · b4 170 · b5 266 · b6 14 (CRITICAL, untouched) · b7 138 (fixed-tail
semantics caveat §16.9.3 stands) · b8 **10** (untouched — end >7F7E) · b9 1310→**1294**
(−16 across the two fixes) · a–d 7998 · bE 3474 · bF 5776. Version stays 2.4.8 (bugfix
carries no bump per skill §7). Zero artifact commits.

 S0 complete: locked geometry (§15.2), allocation
verdict (§15.3/R1 closed), lens-swap GO (§15.4/R2), census + picks (§15.5/R6), floors (§15.6),
indicator vocabulary (§15.7), residency plan (§15.8), open items (§15.9). S1 stages 1–3b landed
(§16): engage wiring, dual strips, lens round-trip, FCTN+N switch, mirror-image band pipeline
(pane B genuinely usable), hint-defect fix. Remaining original-S1 scope: stage-3c band clamping
(inventoried §16.8), stage 4a/4b/4c-impl (dispositions + 4c hook-site FOUND in §16.8).
D2–D7/Q4/Q5 ratified ORCHI-ENDORSED (provisional at PR review). Next lane: S1 stage 3.

## §17. Owner field-trial round 2 — DIAG-2 verdicts; fix commissions ON HOLD (2027-01-01 evening)

Owner tested the FIXED-build binaries (PR #189 handoff set) and reported three items: (1) flicker —
"both header rows are cleared and content rewritten on each scroll ... seems a buffer row too many
is written. Is there a need to clear and refresh both header lines?"; (2) "pressing ENTER confuses
splitview and cursor then does not longer respect view boundaries"; (3) question — with 6 buffers
open, how is the split pair chosen?

Diagnostic lane #2 (read-only; dual-tree attribution PRE fa712972 vs FIXED b2ac9102; composites
proven code-identical — cmp -l 3-byte diff = build timestamp) resolved all three. Report of record:
`/Users/filipvv/github/ti994a/wip-splitview-diag2/REPORT.md` (534 lines; probes untracked in that
worktree; logs preserved). Attribution headline: **none of the three was caused by the fix commits**
— the strips now render, so pre-existing write-churn and cursor escapes became VISIBLE for the first
time (PRE-EXISTING-but-now-VISIBLE class; censuses byte-identical on both trees).

### §17.1 F1 — scroll flicker / "row too many": REPRODUCED, PRE-EXISTING, made visible
Measured frame-by-frame: (a) SMEAR — image row posA canonically holds stale bytes; every event frame
the full dump writes them onto strip-B's screen row (content-match proven: "AAA 14" == image[13]);
(b) POLICY — `split.render.strips` (split.engine.asm:831-841) unconditionally clears+rewrites BOTH
strips per event (strip.task deliberately state-free), though the minimal correct scope for a pure
scroll is ZERO repaints (invariance argument: strip pixels depend only on tag#/name/active-flag/
dirty-star-gate, none of which a scroll changes; measured: no strip endpoint ever changed).
Jump-events additionally fully blank strip-A row 0 for one tick (~16 ms — the visible flicker); that
writer is NOT instruction-attributed (withheld; do-not-commission-blind rule stands). "Row too many"
adjudicated literally: no geometry row is written that shouldn't exist (off-by-one candidate classes
refuted except separator double-write, CONFIRMED as a class), but two extra rows take write traffic
per event that shouldn't be touched at all. Fix sketches READY, NOT COMMISSIONED (owner hold):
S1 de-smear (keep image row posA holding strip-B's rendered SIT bytes so the dump reproduces instead
of smearing; ~+20-30 B, bank 9) → S2 scope the event pass to the ACTIVE strip only (~±0-10 B b9;
requires S1 first; engage/paint keep dual renders); combined ~+30-50 B all bank 9 (1294 B spare).
S3 (jump-blank) forensic-first. Pin sketch `splitview.scrollscope`: bounded single-cell polls, RED
today on both trees, green expected under S1(+S2), modes ×3.

### §17.2 F2 — ENTER boundary escape: REPRODUCED + ROOT-CAUSED, PRE-EXISTING
Root cause (file:line): `edk.act.newline` (edk.fb.mod.asm:53-75, BANK 1) bounds its row-walk against
raw `@fb.scrrows` (window), missing the stage-3c band clamp (@tv.split.budlim) that fb.cursor.down /
fb.goto.toprow / paint-entry carry. Trigger pinned: ENTER with cursor at fb.row == budlim−1 →
escapes to budlim (drawn block measured ON strip-B's row); repeated ENTER walks the logical cursor
across pane B's ENTIRE band to scrrows−1 while down-keys stick-scroll the window beneath it;
recovery via pane-switch or up-key measured empirically. Isolation SEQ A-D deterministic on BOTH
trees. Keymap binds edk.act.enter twice (fast-repeat :16 + :62) — both routes share the defect.
Fix sketch READY, NOT COMMISSIONED: fb.cursor.down idiom verbatim (~+8 B) — lands against bank 1's
38 B LOW-watchlist spare (fits ~30 B over; if bank-reorg S2 proceeds the pressure evaporates);
scrolled-branch semantics + the second @fb.scrrows read at :64 belong to the commissioned lane;
mode-0 behaviour provably unchanged (gate reads 0 → classic bound). Pin `splitview.enterband`:
red-green, user-producible positioning only, fails today on both trees. Same-family audit: 10
further tenants read @fb.scrrows with zero budlim reads (edk.fb.del/goto/mov.paging/mov.word/
mov.leftright, fb.cursor.up/home, goto.nextmatch/prevmatch, edk.fb.ruler) — VERIFICATION WORKLIST,
not findings (some plausibly indirectly protected).

### §17.3 F3 — pane-B pairing rule: ANSWERED (probe-confirmed, 5 setups × both trees)
Implemented rule (split.engine.asm:221-268/:325-347, engage G4 walk): scan slots ASCENDING; in-use
iff raw FCB state == >ffff via native table read (NOT slotsDirty — measured phantom-slot corruption);
**pane B = FIRST in-use slot != current**; pane A = current slot; focus stays A. With 6 buffers open
(#1..#6 in slots 0..5): sitting on #3 splits **#3 vs #1** (lowest-numbered occupied ≠ current — NOT
the neighbour); on #6 likewise #1. Refusal hint "Split needs two open buffers." when <2 in-use. The
bind comment marks the rule PROVISIONAL ("deterministic v1 — owner may revisit; picker-targeted
open-B flow lands at stage 4") → owner acceptance-or-redesign is a pending product decision
(interacts with the survivor-choice item: collapse survivor is FLOW-driven; the binding choice has
no influence on it). Doc divergences flagged: WIP:752 slotsDirty oracle superseded (ledger drift;
one-line correction when the doc next ships); '(here)' col 70-vs-72 comment staleness (actual 72-77).

### §17.4 Parked alongside + HOLD state
- Dirty-marker finding (owner, during S1-testing): "file changed marker of the first buffer is not
  on row 0, near row 12". Triage so far: dirtyrow suite 3/3 green @3080 on dev-equivalent tree;
  fb.rowdirty = internal partial-dump flag block (invisible plumbing); the visible dirty '*' lives
  in the strip identity line cols 65-66 (lock 'L' 67-68); **bank-reorg S1 is byte-proven inert**
  (#188 acceptance: all bins identical ×3 modes except stamps) ⇒ cannot be S1-caused on any build.
  Awaiting owner: surface identification, producing state, build provenance.
- **OWNER HOLD (Jan 1 evening): "Do not proceed."** No fix lane commissioned; PR #189 stays draft
  at b2ac9102; this section is an uncommitted working-tree note (commit decision deferred to owner).
  Resume protocol: on GO, commission F1 (S1→S2 order, S3 forensic-first) and F2 (clamp + pin +
  sibling worklist) as disjoint lanes per shipping §2 brief law; red-green pins mandatory.

### §17.5 INTEGRATION RECORD — central assembly of the fork-A landing lineage (orchestrator, 2027-01-01 night; committed with the F3 ratification hunk)
Lineage (all LOCAL, push-gated behind recert): b2ac9102 (former PR-head) → b4e3fffa
(§17 ledger harvest — backup at scratch/integration/WIP-preintegration-backup.md, md5
d0727d32…) → cherry-picked copies, authors/messages preserved, lane branches kept intact
as provenance: e793c183→d004854f, 7c462cc1→afc33cb0, 988721f7→7474c415 (F1 scrollscope
trio) · 390c1877→e57ea156, c6b05e4f→db9b4406 (F2 enterband pair). Cumulative surface vs
b2ac9102: FIVE files, +697/−0 — WIP-split-view.md +74 · edk.fb.mod.asm +30 (band clamp) ·
split.engine.asm +78 (S1 de-smear) · splitview.enterband.test.cjs +251 ·
splitview.scrollscope.test.cjs +264. File-disjointness blob-proven (no lane touched
another's surface; WIP untouched by both lanes).
Build attestation @ db9b4406: exit 0 recorded NEVER trusted · verify-by-grep ci-group 0
hits · gen-group 0 hits UNFILTERED (no FINALGROM triage needed) · composites 131072×3
fresh · gen_vectors "src matches registry". Post-docs-commit rebuild = final-tip
attestation (receipts appended to the integration log when run).
Recert expectations (locked for the dispatched lane): family total 40 tests (34 baseline
+ scrollscope 2 + enterband 4) ×3 modes · mode-0 editing subset 8 · goldens compare per
§16.10 pattern · b9 headroom measured (≈1188 expected excluding detach; ≈1130 if the
owner opts inclusion — detach branch fix-splitview-detach @22ee6f17 rebases under
988721f7; cherry-pick of its two commits onto this tip expects NIL conflicts) ·
WATCHLIST LINE carried verbatim: "edk.act.newline band-bound hunk LANDED +10 B, tightest
spare 3080=20B" (b1 spares like-modes 26/20/28; old 38B ledger figure was 6080-class).
F3 RATIFICATION FLIP: the OUTPUT-comment PROVISIONAL marker (engage routine header) is
now RATIFIED per owner ruling 2027-01-01 ("accept v1 + queue picker"); picker-targeted
open-B remains the staged destination queued as fast-follow. The OTHER two PROVISIONAL
markers (:286 restore-dance engineering call, :1332 strings taste note) are deliberately
UNTOUCHED — separate owner items, scope discipline. Comment-only change, zero code bytes.
Artifact realignment: DEFERRED to the merge-prep pass alongside the registry EOF
union-resolve — branch lineage stays source-minimal for reviewability; the 28-file
unstaged build-artifact churn in this tree is NOT part of any commit here.
Push-gate law: origin/fix-splitview-strips updates ONLY after integrated recert GREEN;
then fast-forward push (linear descendant of b2ac9102 ✓), PR-body refresh with all
receipts, #189 flips READY; #184 central prep (registry union-resolve + body) proceeds
independently. Detach inclusion = owner call (default D2: fast-follow immediately after).
