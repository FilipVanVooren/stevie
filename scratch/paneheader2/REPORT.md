# Pane-header refinement report (fix-paneheader-refine)

Owner directives (verbatim, PR #165 follow-up feedback):
1. "The foreground color of the header line in the Info message pane should be
   the same as for all dialogs."
2. "Also the 1st character of the header line should be a line character
   (same as 2nd character of header line)."

Both are refinements of #165, not contradictions: #165's corner-equality
assertion (pane hdr[0] == dialog dlgCodes[0]) and its tv.cmdb.color attribute
pin are SUPERSEDED by this owner decision (2026-12-31), cited in every reworked
pin and in the source comments.

## 1. Dialog truth — decoded >17/>71 split and the feeding mechanism

Probed live (js99er harness, File Buffers dialog via ^K, 3080 mode; see
scratch/paneheader2/probe.cjs and the cross-check test):

The File Buffers title row carries TWO attribute regions in the VDP colour
table (F18A position-attribute mode — one raw byte per cell, high nibble ink,
low nibble paper, NO transparency/blink bits; those exist only in TMS9918
name-table format, which Stevie does not use for colour here):

| columns   | byte | ink/paper (palette per data.colorscheme.asm header) | meaning            |
|-----------|------|------------------------------------------------------|--------------------|
| 0..62     | >71  | cyan on black                                        | rule/title run     |
| 63..79    | >17  | black on cyan                                        | version-banner seg |

- >71 IS the low byte of @tv.cmdb.hcolor under default scheme 1 (peek16 verified
  equal at runtime; the test now asserts this tie explicitly).
- Mechanism chain for the dialog title-bar foreground:
  - `tv.cmdb.hcolor` — src/modules/equ.asm:329 (`tv.struct + 38`,
    "FG/BG-color cmdb header line").
  - Loaded from color-scheme word 3 (MN nibbles) by pane.colorscheme.load.asm,
    section "MNOP) Colors CMDB header line" (`mov *tmp0,tmp1 / srl tmp1,8 /
    mov tmp1,@tv.cmdb.hcolor`).
  - Painted onto the dialog title bar by pane.colorscheme.load.asm, section
    "Dump colors for CMDB header line (TAT)" (`cmdb.vdptop` + hcolor via
    xfilv), including the whole CMDB body ("Same color as header line").
  - The SAME variable is already the house answer for "CMDB header colour"
    elsewhere: pane.errline.hide (`mov @tv.cmdb.hcolor ... ; Get colors of
    CMDB header line`) and pane.botline.asm.
  - The right-hand >17 segment (cols 63..79) is written by the adjacent
    "Dump colors for CMDB Stevie logo (TAT)" block (vdptop+63, 17 cells —
    step-probe confirmed this block is the writer: the split appears exactly
    when ctrl+k triggers pane.colorscheme.load). Its value reaches the TAT as
    the nibble-INVERTED hcolor (>17 = black-on-cyan vs >71 = cyan-on-black):
    the banner renders inverted against the rule. The exact nibble handling
    happens inside the xfilv firmware routine (not vendored in this repo), so
    the inversion is reported empirically, not claimed from static reading.
    It is dialog furniture (the Stevie version banner), NOT part of the
    "header line foreground" the owner directive addresses — the floating
    pane header has no banner and stays uniformly the rule byte.

## 2. Divergence root cause (what the owner saw)

#165's pane.errline.show painted the info pane (header AND message rows) with
`@tv.cmdb.color` (equ.asm:328, scheme word 1 EF — the dialog BODY/menu colour,
>f1 = white-on-black under scheme 1). The dialog TITLE BAR uses
`@tv.cmdb.hcolor` (>71 = cyan-on-black). Same paper, different ink: the pane
header rendered white where every dialog header renders cyan. That one-word
divergence is the bug.

## 3. Implementation choice (parity mechanism)

One-line swap in pane.errline.show: `mov @tv.cmdb.color,tmp1` ->
`mov @tv.cmdb.hcolor,tmp1`. Rationale: reuse the SHARED theme variable that
the dialog drawer itself paints the title bar with — no duplicated constant,
follows the active color scheme automatically, and matches the mechanism
pane.errline.hide/pane.botline already use for "header colour". The whole pane
(header + message rows) takes hcolor because drawcolor colours all pane rows
with one parameter — which also MIRRORS the dialogs more closely: their CMDB
body rows are painted "Same color as header line" (hcolor) too. The #165
rule==message-row pin therefore still holds (both rows share the parameter).

Binary delta (verified by A/B rebuild diff): exactly 3 changed code bytes —
the two literal glyph bytes (>04->>01) and one symbol-address byte in the mov
operand (cmdb.color struct+36 -> hcolor struct+38, +2). Everything else in the
composite diff was embedded build-timestamp string churn (pre-existing on
every rebuild).

## 4. Info/Error uniformity verdict

- Directive 2 (leading char) applies IDENTICALLY to both: they share the
  txt.pane.header.* literal family and one renderer; both literals went
  `byte len,4,1` -> `byte len,1,1` (length bytes unchanged => size-neutral,
  title placement/padding conventions untouched, fill-to-79 untouched). Both
  variants are covered by the reworked assertHeader pins (error paths tested
  via refused-delete and failed-load).
- Directive 1 (foreground parity) applies to INFO ONLY, deliberately:
  the owner named "the Info message pane", and the Error pane's white-on-dark-
  red (>00f6) is long-standing behaviour pinned since before #165 ("as
  always") with dedicated tests. Dialogs have no red counterpart; switching
  the error header to hcolor would destroy the error identity without an
  owner ask. Disclosed as an intentional, evidence-backed divergence.

## 5. Before/after header row mockups (name-table glyph codes)

Dialog title bar (unchanged, reference — txt.head.* untouched):

    before & after:  >04 >01 ' File Buffers ' >01 ... >01  [attrs >71 x63 | >17 x17 banner]

Info pane header, scheme 1:

    before:  >04 >01 ' Info message ' >01 x64...   attrs >f1 (white/black) x80
    after:   >01 >01 ' Info message ' >01 x64...   attrs >71 (cyan/black)  x80  == dialog rule

Error pane header:

    before:  >04 >01 ' Error message ' >01 ...     attrs >f6 (white/dark-red) x80
    after:   >01 >01 ' Error message ' >01 ...     attrs >f6 (unchanged)

Width/placement: identical cell counts (literal length bytes 16/17 kept, the
renderer's >01 fill-to-col-79 pass untouched), title text still starts at
column 3 — only column 0's glyph changed. Confirmed live post-change:
codes[0..2] = >1,>1,>20 and title at cols 3..12/3..13 as pinned.

## 6. Pins reworked (tests/cases/errpane.test.cjs)

Supersession basis for all: OWNER DECISION 2026-12-31 (quoted in-file).

1. `assertHeader` codes[0]: was CHROME_LEAD (>04, "#165 corner lead") ->
   now CHROME_LINE (>01) "same as column 1". Supersedes #165's corner-lead
   expectation; rationale recorded (floating header, no box sides).
2. Cross-check test: `hdr[0] == dlgCodes[0]` (corner equality) REMOVED as
   superseded; replaced by hdr[0]==hdr[1]==dialog-derived fill code. The
   reference-side sanity `dlgCodes[0]==CHROME_LEAD` is KEPT — dialogs still
   lead with the corner; only the pane stopped copying it.
3. Attribute pin: old "every header cell == tv.cmdb.color&0xff" (this was the
   bug) -> "every header cell == the MODAL attribute byte of the LIVE dialog
   title row captured via colorRows while the dialog is up", plus a mechanism
   tie asserting that byte == peek16(tv.cmdb.hcolor)&0xff. Full-byte equality
   = ink+paper parity; position-attribute cells carry no transparency bits
   (documented in-test). Banner-segment divergence (dialog cols 63..79) is
   documented as intentional non-parity (no banner on the floating pane).
4. KEPT intact: zero-0x2d-dash scan over the whole row; fill-to-column-79;
   title placement/padding assertions; rule-row==message-row attribute pin;
   error-red pins (cellColors deepEqual {ink:f,paper:6}); white-box peeks
   (tv.error.visible, tv.pane.type); the 6080 coloursFor-null guard precedent
   (tall-mode VDP exposes fewer colour-table rows — attribute section skips,
   text/char assertions still run).

Red-green evidence:
- PRE-change binary: 6 errpane cases FAIL on "column 0 must carry the
  line-fill glyph ... got >4"; standalone attribute-red demo printed
  "dialog rule byte: >71, pre-change pane header col0: >f1 — RED".
- POST-change binary: 8/8 pass in all three modes.

## 7. Headroom discipline

Bank 6 (renderer home): spare 44 B BEFORE and AFTER, identical end address
>7F34 across every build — size-neutral, nothing relocated, no threshold
lifted, guards untouched in the committed diff. gen_vectors check: PASS on
every build. Vector delta: ZERO slots/targets — the only registry edit is the
COMMENT TEXT of slot 37 bank6 (synced with the src inline comment, which the
generator emits from the registry; check requires them consistent). No stub
discipline needed beyond that comment sync; disclosed loudly per instructions.

## 8. Gates & battery evidence

Builds (bash build/build.sh 2480 3080 6080): six total runs (three for the
gate set, one pristine-dev A/B baseline, one intermediate, one final). Every
run: EXIT=0; 0 case-insensitive hits for '.error|aborted|unsupported|file
not found'; 0 'Skipping to next mode' (the benign 'Skipping copy to
/Volumes/FINALGROM' notice is present identically on baseline and changed
trees); fresh 131072-byte composites; bank 6 spare 44.

Battery on the final tree (emulator suites, STEVIE_TEST_MODE per mode):

| suite      | 2480 | 3080          | 6080                  |
|------------|------|---------------|-----------------------|
| errpane    | 8/8  | 8/8           | 8/8                   |
| multifile  | 57/57| 57/57         | 55 pass + 2 design-skips |
| loadbuf    | 15/15| 15/15         | 15/15                 |
| srchpersist| 5/5  | 5/5           | 5/5                   |
| quitdialog | 9/9  | 9/9 (+final re-run) | 9/9             |
| samsgc     | 5/5  | 5/5           | 5/5                   |

- multifile 6080 skips verified as the documented `test.skip` design-skips
  (multifile.test.cjs lines 1042, 1076); the L499 anchor ("typing across 4K
  boundaries between packed buffers does not crash") is GREEN in all three
  modes.
- kbd-timing@3080: 6/8 — the two DROP_REFERENCE pins ("short taps…", "fast
  sequential…") fail. A/B isolation: a PRISTINE origin/dev build in this same
  worktree/environment fails the identical two pins with the identical landed
  strings, three consecutive isolated re-runs included (per the concurrency
  caveat). Pre-existing environment/pin drift, NOT introduced by this branch;
  the branch's diff cannot affect KSCAN sampling (3-byte, non-timing delta).

## 9. Notes for the orchestrator

- CAPTURE REFRESH OWED POST-MERGE: docs/user-manual.png capture 21-save-all.png
  (and the PDF regeneration that embeds it) show the OLD pane header (>04
  corner lead, white-on-body-colour ink). This branch ships code+tests only —
  NO files under docs/** were touched (hard boundary; concurrent worker owns
  the manual lane). Commission the capture refresh after this branch merges.
- ARTIFACT ALIGNMENT: build/** (composites, listings, .buildinfo timestamps)
  is deliberately left UNCOMMITTED, matching the #165 precedent (src+tests
  commit, later `chore(build)` realign). Expect a possible realign-if-
  conflicted note when siblings rebump; the embedded build-timestamp string
  makes composites churn on every rebuild regardless.
- BASE DRIFT: branch is cut from origin/dev@1c06cf84; dev has since advanced
  6 commits — ALL docs/** only (PR #170 manual lane), zero overlap with this
  diff; rebase/merge expected conflict-free. Orchestrator owns upstream ops.
- VERSION STAMPS: stay 2.4.6 (only build-info timestamp churn, uncommitted).
- PRE-EXISTING QUIRK FOUND, NOT FIXED (out of scope): pane.colorscheme.load's
  "Dump colors for error pane (TAT)" path recolours a VISIBLE pane with the
  hardcoded >00f6 red regardless of @tv.pane.type — cycling the color scheme
  while the INFO pane is visible will repaint it red. Predates this branch
  (#165-era gap); flagged for a future lane.