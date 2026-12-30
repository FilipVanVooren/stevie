---
name: user-manual
description: Update docs/user-manual.md (and its PDF edition) for the Stevie TI-99/4A editor — document a new or changed feature, refresh screenshots, and keep version stamps, tables and the coherence checker in step with the build. Use when adding a feature that users can see or press, changing a key binding or menu marker, changing a settings-file key, or when the manual's version or content has drifted from the build.
---

# Stevie user manual

`docs/user-manual.md` is the shipped, user-facing manual; `docs/user-manual.pdf`
is built from it and committed alongside. It is prose a person reads on a
screen — not a feature list, and not a changelog. The spine of the document is
its numbered sections (§1 … §14, subsections §N.M) and the Contents list at
the top; cross-references between sections use the §number, never "below" or
"see the section about …".

The manual rots quietly, because a feature can merge without anyone editing
it. Two checks catch most of the rot before you start:

```bash
node tests/manual/check.cjs                              # mechanical coherence
grep -n "describes version" docs/user-manual.md          # vs README and the ROM
grep -n "^Version" README.md
grep -rn "STEVIE 2\." src/modules/rom.header.asm         # what the cart actually says
```

The manual is only up to date when **all four** agree: the intro stamp, the
closing note, the cartridge-name example (`STEVIE <version>-<rows>`), and the
README version line — and all four must match what the product self-reports
(`rom.header.asm`, the title strings and about-line in `data.dialogs.asm`).
The 2.3.0/2.4.1 bumps once updated only the header; README and manual lagged
for months. Bump every place, or none.

## The rule that matters most

**Never write a key, marker or setting name from memory. Read it out of the
source.** This manual has already shipped a wrong marker once (Shortcuts said
`R` for Ruler, while the code marks it `U` because `R` opens Replace), and the
multi-file rework silently moved two chords (`^5`→`^W` scroll-left,
`^7`→`^T` previous tab) when the digit keys became buffer-access chords.

The authoritative places:

| What you are documenting | Read this |
|---|---|
| A keyboard action (`^X`, `FCTN X`) | `src/modules/data.keymap.actions.asm` |
| A menu entry and its marker letter | `src/modules/data.dialogs.asm` (`txt.info.*` + `pos.info.*`) |
| What a bar, prompt or dialog actually says | `src/modules/data.strings.asm` (`txt.keys.*` bars) and the hint lines in `data.dialogs.asm` |
| A help-screen line | `src/modules/data.help.<mode>.asm` (one file per VDP mode) |
| A settings-file key, remark or range | `src/modules/data.cfg.asm` (`cfg.key.*`, `cfg.rem.*`); ranges live in `equ.asm` |
| A boot default | `src/modules/tv.asm` (auto-insert OFF, auto-lock OFF, resume OFF, history ON, lineterm off/CR) |
| Dirty-buffer semantics | the head comments of the `dialog.*.asm` modules — they record why a guard exists or was removed |
| An exact message text | grep the `stri` — quote it verbatim (*Too many files.*, *Target must be outside M1-M2*, *NO F18A OR PICO9918 FOUND. CANNOT RUN.*) |

Three facts about the keymap that bite:

- **Dispatch is linear, first match wins.** A second entry for the same key
  and scope is dead code (there are two such shadows: a second `^G` and a
  second `^L`). Grep the whole file for the key before believing an entry.
- **Entries are scoped**: `pane.focus.fb` (editor), `pane.focus.cmdb`
  (command line, dialogs, catalog) or a dialog id. The same chord means
  different things per pane (`^V` = file-top in the editor, preview-toggle in
  the catalog; `^0`–`^9` = buffer jump in the editor, device select in the
  catalog). Record the scope whenever the meaning differs.
- **Screen hints abbreviate FCTN**: `FE/X`, `F0`, `F1` on screen mean FCTN E/X,
  FCTN 0, FCTN 1. The manual spells FCTN out and decodes the shorthand once in
  its Notation section.

A marker letter is *not* the first letter of the label. When a letter is
taken, the code marks another letter of the word and says so in a comment —
read the comment, then verify: `pos.info.*` holds **column indices into the
label string**, so compute which character each marker lands on rather than
eyeballing it (ruler → `U`, gutter → `T`, clock → the `o` of Cl**o**ck because
`C` is Clipboard, M1/M2 → the digits `1`/`2`). If drawing and binding ever
disagree, the binding is what the keyboard does; report the drawing.

## Procedure

1. **Find the drift.** Diff what the build offers against what the manual
   describes; features that landed recently are the usual culprits:

   ```bash
   git log --oneline -20                 # what changed
   grep -n "FEATURE" docs/user-manual.md # is it mentioned at all?
   ```

   Check the places a feature normally belongs and do not forget any: the
   prose section, the **Keyboard reference (§13)**, the relevant menu/settings
   tables, and — if the user should see it there — the built-in help screens
   (`data.help.*.asm`). A feature can be in one and missing from the others.

2. **Keep the tables in step.** Every new toggle needs a row in the Shortcuts
   table (§5.1) and the settings table (§11), or an explicit reason for being
   in neither. The settings table must carry every `cfg.key.*` — the checker
   enforces presence; you check the values and ranges against `equ.asm`. No
   duplicate rows (the table shipped a doubled FAVORITES row once).

3. **Write the prose in the manual's voice.** Short declarative sentences. Say
   what happens, not how it is implemented — no module names, no bank numbers,
   no assembly. Describe the effect a user can see. Match the surrounding
   section's length; a new feature is normally one short paragraph plus a table
   row, not a chapter. Keep the established notation: **FCTN S** for function
   keys, **`^N`** for control keys, *bold* for a menu choice, `caps` for a key
   on its own. Headings stay ASCII and free of slashes and parentheses — they
   become anchor slugs.

4. **Number discipline.** New sections take the next number; renumbering a
   section means updating its Children in Contents and every §reference to it.
   The checker verifies references resolve; only you know whether a reference
   still points at the right place after a renumber.

5. **Refresh the screenshots** if any screen the manual shows has changed:

   ```bash
   node tests/screenshots/capture.cjs [output-dir]
   ```

   Read `tests/screenshots/capture.cjs` first — it needs `JS99ER_HOME` and
   `LAB_HOME` (both default to sibling checkouts), and each screen is captured
   from a fresh boot. A screen that fails to navigate is skipped and reported,
   so check the output rather than trusting the exit code. Images live in
   `docs/images/manual/` and are committed; every image there should be
   referenced by the manual — an unreferenced one is a smell (either document
   the screen or drop the file). Verify the text on a screenshot before
   committing it; a capture that landed on the wrong dialog looks fine and is
   wrong. Captions must match what the pixels show.

6. **Update the version stamps** — all four places listed at the top. Only
   bump them when the manual actually describes that version; bumping the
   number without adding the missing content makes the manual wrong in a new
   way.

7. **Rebuild the PDF** and run the checker:

   ```bash
   node tests/manual/pdf.cjs        # docs/user-manual.pdf via headless Chrome
   node tests/manual/check.cjs      # anchors, §refs, images, versions, dup rows, cfg keys
   ```

   The PDF builder converts a documented subset of markdown (headings, pipe
   tables, fenced code, lists with indented continuations, rules, and the
   inline bold/italic/code/link/image forms). Stay inside the subset or extend
   `tests/manual/pdf.cjs` deliberately — anything outside it renders as plain
   text. `pdf.cjs --html` dumps the generated HTML for debugging.

## Known source-side quirks

Traps found while the manual was last reworked (2.4.1, multi-file-buffer era).
Re-verify before trusting either side — some may be fixed, others may have
moved:

- `txt.keys.block` still advertises `^1-3 Clipb` on the block help line, but
  `edk.act.fb.clip.save.[1-3]` has no keymap binding: stashing a block into a
  clipboard file is unreachable. The manual documents the paste side (`^C` →
  *Copy clipboard to line*) and flags the save side as not active.
- `txt.info.run` (*Feature not yet available.*) in `data.dialogs.asm` is a
  dead string — nothing references it. The Run path is wired
  (`edk.act.cmdb.file.run` → `fm.run.ea5` → `mem.run.ea5`) and the help
  screens list `^J` as an ordinary key, so the manual documents Run as a
  feature. Do not reintroduce the "unavailable" caveat from that string.
- The generic *Unsaved changes* guard (ENTER saves, F6/SPACE proceeds, F9
  backs out) survives only for the destructive operations — New, Run, and
  loading a FinalGROM cartridge image. Opening, switching, and the recent-files and
  favorites pickers snapshot the dirty buffer and switch without a prompt
  (commit 8049a962, "picker dirty gates gone"). Closing a dirty buffer and
  quitting have their own confirmations with different key meanings. Do not
  reintroduce guard claims for the pickers.
- `data.help.3080.asm` says "ctrl ^0..^9 Catalog DSK1-DSK9" loosely: in the
  cmdb scope `^0` is TIPI and `^1`–`^9` are DSK1–DSK9; the IDE devices are
  `^I`/`^F`/`^G`, not a contiguous range.
- `build/build.sh` comments call 60×80 an F18a mode while `equ.vdp.6080.asm`,
  `README.md` and `data.dialogs.asm` say PICO9918; the harness config agrees
  with build.sh. The manual follows the 3-vs-1 majority (PICO9918) — settle
  it with the hardware owner before "fixing" either side.

## Verifying

The checker covers the mechanical half. The half that needs a human:

- Every key and marker in the manual exists in the keymap/dialogs **in the
  pane scope the manual implies**. Grep for each one you touched.
- Every `cfg.key.*` value/range matches `equ.asm`; every default matches
  `tv.asm`.
- Screenshots show what their caption claims, and the caption matches what
  `capture.cjs` navigates to.
- §references point where the reader should land after your edit.

The manual is documentation only: it needs no ROM rebuild and no test run. Do
not commit `build/` changes with a manual edit.

## Committing

Follow the repo convention — one commit for the manual, its PDF and any
images:

```
Document <feature> in the user manual
```

Body says what changed and, if it corrected something, what was wrong before.
Tooling changes (`tests/manual/*`, `tests/screenshots/*`) and skill changes
(`.agents/skills/user-manual/`) go in their own commits, separate from the
manual and from any source or build commit.