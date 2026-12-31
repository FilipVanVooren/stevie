# Bug-fix report — dialog list/table placement (branch `fix-dialog-list-position`)

Owner report (verbatim): *"the table with the buffer slots in the 'Load into buffer'
dialog starts at the top row. That is wrong. It should be the same as for the
'File Buffers' dialog. We have the same type of bug in the Favorites and 'Recent
files' dialogs. So you can make it a combined fix."*

Lane worktree: `/Users/filipvv/github/ti994a/wip-bufdiag/stevie`, branch
`fix-dialog-list-position` off `origin/dev` @ `1c06cf84`. Version stamps untouched
(2.4.6 everywhere). Nothing pushed; no PRs; local commits only.

---

## 1. Ground truth: four-surface geometry BEFORE the fix

Captured headlessly (js99er, `scratch/probe-surfaces.cjs` pattern — screen rows +
per-row colour profiles via `harness/screen.cjs`; raw captures in
`wip-bufdiag/scratch/{before,after}-{2480,3080,6080}.txt`). Fixtures: File Buffers
with two buffers open (one dirty-marked), Recent files after two loads, Favorites
seeded via STEVFAVS, Load-into-buffer panel over one dirty buffer.

Rows are ABSOLUTE screen rows. Chrome (title bar / hint / keys) is drawn by the
shared `pane.cmdb.draw` machinery and is IDENTICAL on all four surfaces — the only
divergence is the content block above it.

| Surface (entry)                | Column header | Rule | First list row | Last list row (cap) | Title / hint / keys |
|--------------------------------|--------------|------|----------------|---------------------|---------------------|
| **G File Buffers (^K) GOLDEN** | **2**        | **3**| **4**          | 13 (#10) + footer 15| 16 / botrow-2 / botrow (2480/3080/6080) |
| H Recent files (^Y)            | 0            | 1    | **2**          | 2+n-1               | same chrome         |
| F Favorites (FCTN-Y)           | 0            | 1    | **2**          | 2+n-1               | same chrome         |
| L Load-into-buffer panel (FCTN B in Open) | none | none | **0**      | 9 (#10)             | same chrome         |

Identical shape in all three VDP modes (2480/3080/6080); only the chrome rows move
(paneTop 16/22/47), the content offsets are mode-independent absolutes. Golden also
carries a 2-row blank margin (rows 0-1) above its header; the pickers had NO top
margin; the panel had neither margin nor header/rule.

After the fix (verified by re-probe, all three modes): G unchanged; H and F at
head=2/rule=3/first=4 — byte-shape identical to golden; L first=4, rows 4..13,
rows 0-3 clear. Per-row colour fingerprints of the four surfaces now match the
golden's row-for-row in the content band.

## 2. Root-cause verdict: SIBLINGS, one bug class — not one shared offset mechanism

There is no single shared placement routine to fix; the three offenders each carry
their own hardcoded absolute origin, and they drifted apart from the golden module:

- `src/modules/dialog.bufs.asm:50-51` (bank 3) — the golden:
  `dialog.bufs.head equ 2 ; Column header (row 2, two rows of margin)`,
  `dialog.bufs.first equ 4 ; First slot row (head + 2: header, rule)`.
  Drawn in `dialog.bufs.show` (putat/hchar at `dialog.bufs.head`, rows at
  `dialog.bufs.first`, lines ~674-701) and `dialog.bufs.rowxy` (~814).
- `src/modules/dialog.hist.asm:25-26` (bank 9) — `dialog.hist.head equ 0`,
  `dialog.hist.first equ 2`: no top margin, content jammed to the top edge.
  Used by `dialog.hist.show` (lines 317-380), `dialog.hist.rowxy` (~534).
  **Favorites shares this exact code**: `dialog.fav.asm` has no renderer of its
  own — `dialog.fav.setup` calls `dialog.hist.show/mark/command`, which dispatch
  on `@cmdb.dialog` (`dialog.list.count/base`). One constant pair drove BOTH
  picker bugs — which is why the owner saw "the same type of bug" there.
- `src/modules/dialog.loadbuf.panel.asm` (bank 9, #159) — the worst case: the row
  loop used the slot index DIRECTLY as the absolute screen row
  (`mov tmp4,tmp0 / sla tmp0,8`, old line ~253), with no header/rule at all. Its
  banner even documented the choice: "List placement follows the picker-family
  precedent (dialog.hist/fav) ... Rows run from screen row 0 down". #159 copied
  the picker family's placement instead of the File Buffers reference — the drift
  propagated.

So: independent sibling constants, one shared defect class (hardcoded absolute
list origins diverging from the golden module). The fix therefore centralises the
concept into ONE shared constant pair so the siblings cannot drift again.

## 3. The fix (placement only — no redesign)

- `src/modules/equ.asm` (copied into every bank main): new shared constants
  `dialog.list.head equ 2` / `dialog.list.first equ 4` under a comment block naming
  the golden reference and the owner directive. Values are exactly the golden
  module's originals — zero behaviour change for File Buffers / quit-confirm.
- `src/modules/dialog.bufs.asm`: `dialog.bufs.head/first` become aliases of the
  shared constants (same values; one spelling of the concept).
- `src/modules/dialog.hist.asm`: `dialog.hist.head/first` re-pointed to the shared
  constants (0→2, 2→4). Fixes Recent files AND Favorites in one stroke (shared
  renderer). Width (76), strings, colours, selection maths untouched — they all
  read the same equates (`rowxy`, empty-message puts).
- `src/modules/dialog.loadbuf.panel.asm`: one instruction added in the row loop —
  `ai tmp0,dialog.list.first` before the YX pack — plus banner/OUTPUT/comment
  updates. Bank 9 code delta: **+4 bytes total** (the only code-size change in the
  whole fix).

Deliberately NOT done (noted for the owner, left alone per scope rules):
- The panel gets NO column header/rule of its own — adding chrome would be new UI
  content, not placement. Rows 2-3 above the panel stay blank (matching the
  golden's margin rows). If the owner wants the panel to mirror the golden's
  header+rule visually too, that is a follow-up design decision.
- No scrolling/clipping work for long lists: Favorites holds up to 20 entries
  (`cfg.fav.max`) and already overflowed the 2480 pane band before this fix
  (rows 2..21 vs paneTop 16); now rows 4..23. Pre-existing class, shifted by 2,
  not introduced or worsened in kind. History (max 10) and the slot panel
  (max 10) fit every mode with room to spare (worst: row 13 < paneTop 16).

## 4. Functional contracts preserved (evidence)

- **#159 panel semantics**: row count still driven by `@edb.table.limit` (loop
  bound untouched; `loadbuf.test.cjs` full-table routing + cap tests pass);
  `(here)`/`(free)`/dirty-`*` markers intact (slotpanel accuracy test green, incl.
  all marker assertions re-based on the derived origin); digit-selection flows,
  D2 confirm gate, F9 cancel, error-stay hint — all covered by the unchanged-behaviour
  tests below, green.
- **#158 suppressed-prompt behaviour**: `pane.cmdb.draw` untouched (zero diff in
  that file); picker prompt-suppression tests (`picker.test.cjs` 9/9, picker
  no-prompt-field assertions in history/favorites suites) green.
- **Hint/key strings byte-identical**: no string touched; the probes show identical
  title/hint/key rows pre/post on all four surfaces; slotpanel stage-2b hint pin
  (`ENTER=#1(auto)` at GEOM.hint) green.
- **File Buffers / quit-confirm**: constant VALUES identical (2/4) — golden probe
  geometry byte-identical pre/post; `multifile.test.cjs` (buffer dialog suite) and
  `quitdialog.test.cjs` green at 3080+2480 (+6080 anchors).
- **Cursor/scroll state**: draw routines still save/restore `@wyx` (untouched code
  paths); multifile cursor pins green.

## 5. Pin strategies + red-green proof

Red-green protocol: rebuilt ROM FIRST, ran the untouched suites against it (RED
captured: slotpanel failures on moved rows, e.g. `actual: '<blank row 0>' expected
/^\s*#1\s+\S*ALPHA/`), then updated pins, then re-ran (GREEN).

Pin strategy = derive-from-content / live-golden cross-check (#165 technique), no
new magic numbers in the assertions themselves:

- `tests/cases/slotpanel.test.cjs`:
  - new helper `listOrigin(rows)` — first `^ {2}#\d+\s` row inside the above-pane
    region (content-derived, asserted found);
  - existing accuracy/geometry/confirm/error-stay cases re-based from absolute
    `rows[i]` to `rows[listOrigin(rows)+i]` (every edit is an index rebasing —
    cited in the diff);
  - NEW test `the panel list origin equals the live File Buffers list origin`:
    opens ^K live, reads where the golden list starts, closes, raises the picker,
    asserts equality + blank margin above the panel origin. Passes in all three
    modes (needed test-1's `waitForText` settle idiom at 6080 — see §7 surprises).
- `tests/cases/history.test.cjs`: `const LIST_FIRST = 4` named after
  `dialog.list.first` with the golden-geometry comment; `listed()` window moved
  `slice(2,..)` → `slice(LIST_FIRST,..)`; three `screen()[2]` pins →
  `screen()[LIST_FIRST]`; the two cell-colour selection-bar tests re-expressed as
  `LIST_FIRST`/`LIST_FIRST+1/+2` offsets (structure preserved); NEW golden
  cross-check test (live ^K origin == ^Y entry origin).
- `tests/cases/favorites.test.cjs`: same `LIST_FIRST` treatment (`listed()`, three
  empty-list pins) + NEW golden cross-check through the REAL fav entry point
  (FCTN-Y).
- Not touched (verified geometry-independent or unaffected): `picker.test.cjs` /
  `pickerpreview.test.cjs` (catalog browser layout — different machinery),
  `loadbuf.test.cjs` (behaviour/text/peek based), `multifile`/`quitdialog`/
  `filemenu`/`srchpersist`/`samsgc` (scan-based or chrome-only).

## 6. Headroom + gates

Bank headroom (build.sh report, last-built mode 6080; pristine tree built side by
side at `wip-bufdiag/pristine` for the comparison):

| Bank | Before end/spare | After end/spare | Delta |
|------|------------------|-----------------|-------|
| 9    | >717C / 3596     | >7180 / 3592    | **-4 B** (the `ai` instruction) |
| all others (incl. b6 = 44 B LOW, b3 = 74 B LOW) | — | — | **0** |

Semantic lst diffs (pristine vs fixed) confirm: bank 3 = comments/equ-aliases only;
bank 9 = the `ai` line + operand-value changes in the hist puts (`0001→0201`,
`0101→0301`, `0202→0402` — width-preserving); no other bank's code moved.

- Builds ×3 (`bash build/build.sh 2480 3080 6080`): exit 0; ZERO case-insensitive
  `.error|aborted|unsupported|file not found` hits; zero `Skipping to next mode`;
  fresh 131072-B composites ×3.
- `gen_vectors check: src matches registry` PASS (**zero vector delta**);
  `check_structs: OK - 9 structures, 210 fields, no stale .free markers`.
- House asm laws: single-instruction code change inside existing
  `.pushregs/.popregs` frames; column-0 labels; banners/comments updated in place;
  xas99 traps respected (C-compare loop idiom untouched; no `ci reg,reg`).

### Test matrix results (final binaries)

| Suite | 3080 | 2480 | 6080 |
|-------|------|------|------|
| slotpanel | **7/7** (6 old + 1 new) | **7/7** | 3/7 — 4 PRE-EXISTING baseline reds (§7) |
| history | **24/24** (23 + 1 new) | **24/24** | **24/24** |
| favorites | **24/24** (23 + 1 new) | **24/24** | **24/24** |
| picker | **9/9** | 8/9 + 1 pre-existing mode skip | 8/9 + 1 pre-existing mode skip |
| pickerpreview | **3/3** | **3/3** | **3/3** |
| loadbuf | **15/15** | **15/15** | **15/15** |
| filemenu | **5/5** | **5/5** | **5/5** |
| multifile | ✔ (in 76/76 anchor batch) | ✔ | ✔ (2 documented `test.skip` @6080) |
| srchpersist / quitdialog / samsgc | ✔ (same batch) | ✔ | ✔ |
| kbd-timing @3080 | 6/8 — **exactly the two documented drop-pins**, reproduced identically on pristine dev | n/a | n/a |

Anchor batch detail: 3080 `multifile+srchpersist+quitdialog+samsgc` = 76/76;
2480 full set = 162 pass / 0 fail / 1 pre-existing skip (picker column-layout,
mode-conditional); 6080 set minus slotpanel = 153 pass / 0 fail / 3 pre-existing
skips (2 multifile WIP §26.6 + 1 picker column-layout).

## 7. Surprises / findings for the orchestrator

1. **Pre-existing slotpanel@6080 reds (NOT this lane's regression)**: four tests
   (`every geometry hosts...`, `digit at an occupied slot confirms...`, `F9 cancels
   cleanly...`, `invalid input keeps the prompt alive...`) fail on PRISTINE
   `origin/dev` at 6080 with the identical signature — `assert.ok(promptUp(machine))`
   false: the FCTN/B raise never lands within the test's frame budget when raised
   straight after `openAuto` (test 1, which settles with `waitForText` between
   steps, passes). Reproduced isolated on a second run and on the pristine tree
   (`wip-bufdiag/pristine`, same build). Likely harness settling, possibly a real
   6080-mode wrinkle — worth a triage ticket, out of scope here. My new
   cross-check test uses the settle idiom and passes at 6080.
2. **kbd-timing drop-pins**: the two documented failing pins fail identically on
   pristine — baseline confirmed, not caused here.
3. The Favorites seeding path through the catalog browser (ctrl+o → ctrl+1 →
   ctrl+k) proved flaky in a raw probe once (message wait timed out although the
   RAM count incremented); disk-seeded STEVFAVS sidestepped it. Probe-only
   observation, no product implication found.
4. Golden-reference consistency check (per honesty clause): the golden dialog is
   internally consistent across all three modes (head=2/rule=3/first=4 everywhere,
   chrome identical on all four surfaces). No propagation of an inconsistency.

## 8. Screenshot-change list (deferred docs-refresh chore)

Verified by probing rendered rows before/after (fixtures differ from the manual's,
but the shift is a deterministic constant):

| Capture | Changes? | How |
|---------|----------|-----|
| `images/manual/14-history.png` (Recent files) | **YES** | header 0→2, rule 1→3, entries start 2→4 (whole list block +2 rows) |
| `images/manual/15-favorites.png` (Favorites) | **YES** | same +2-row shift |
| `images/manual/22-loadbuf-panel.png` (Load-into-buffer panel) | **YES** | slot table moves rows 0-9 → 4-13 |
| `19-buffers.png` (File Buffers) | no | golden geometry value-identical |
| `20-quit-confirm.png` (quit confirm) | no | same renderer, same values |
| all others (01-13, 16-18, 21) | no | different machinery untouched |

Post-merge note: concurrent lanes also carry rebuilt artifacts
(`build/bin/*`, `build/list/*`, `buildinfo`), so expect artifact collisions at
merge time — resolve theirs-side then refresh via the standard 3-mode rebuild +
`chore(build)` realign recipe (headroom-aware: bank 9 is the only mover).

## 9. Commits (local only, nothing pushed)

1. `fix(dialog): ...` — 4 source modules + 3 test suites (source+tests together).
2. `chore(build): ...` — artifact realignment for the three modes.
3. `docs(scratch): ...` — this report.