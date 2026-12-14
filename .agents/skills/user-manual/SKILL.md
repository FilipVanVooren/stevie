---
name: user-manual
description: Update docs/user-manual.md for the Stevie TI-99/4A editor — document a new or changed feature, refresh screenshots, and keep the version stamp in step with the build. Use when adding a feature that users can see or press, changing a key binding or menu marker, changing a settings-file key, or when the manual's version or content has drifted from master.
---

# Stevie user manual

`docs/user-manual.md` is the shipped, user-facing manual. It is prose a person
reads on a screen — not a feature list, and not a changelog.

The manual rots quietly, because a feature can merge without anyone editing it.
The version stamp is the tell: **if the manual says a version older than
`README.md`, it is out of date.** Check that first:

```bash
grep -n "This manual describes version" docs/user-manual.md
grep -n "^Version" README.md
```

## The rule that matters most

**Never write a key, marker or setting name from memory. Read it out of the
source.** This manual has already shipped a wrong marker once — the Shortcuts
table said `R` for Ruler, while the code marks it `U` because `R` opens Replace.

The authoritative places:

| What you are documenting | Read this |
|---|---|
| A keyboard action (`^X`, `FCTN X`) | `src/modules/data.keymap.actions.asm` |
| A menu entry and its marker letter | `src/modules/data.dialogs.asm` (`txt.info.*` + `pos.info.*`) |
| A help-screen line | `src/modules/data.help.<mode>.asm` (one file per VDP mode) |
| A settings-file key | `src/modules/data.cfg.asm` (`cfg.key.*`) |
| What a dialog actually says | `src/modules/data.strings.asm` |

A marker letter is *not* the first letter of the label. When a letter is taken,
the code picks another and says so in a comment — read the comment. For
instance `pos.info.shortcuts byte 0,9,14,24,32,41,49,54,>ff` pairs each label
with a marker position, and the comment above it explains that Ruler is `U` and
Gutter is `T`.

Confirm a key is really free before documenting a new shortcut, and remember the
same `^X` can mean different things in the editor versus a dialog — the keymap
entries are scoped by `pane.focus.*`.

## Procedure

1. **Find the drift.** Diff what master offers against what the manual describes.
   Features that landed recently are the usual culprits:

   ```bash
   git log --oneline -20 origin/master          # what changed
   grep -n "FEATURE" docs/user-manual.md        # is it mentioned at all?
   ```

   Check the three places a feature normally belongs and do not forget any:
   the prose section, the **Shortcuts menu table**, and the **settings-file key
   table**. A feature can be in one and missing from the other two.

2. **Check the settings table against `data.cfg.asm`.** List the keys the code
   knows and diff them against the table. Keys drift out silently:

   ```bash
   grep -oE "cfg\.key\.[a-z]+ +stri '[A-Z]+'" src/modules/data.cfg.asm
   ```

3. **Write the prose in the manual's voice.** Short declarative sentences. Say
   what happens, not how it is implemented — no module names, no bank numbers,
   no assembly. Describe the effect a user can see. Match the surrounding
   section's length; a new feature is normally one short paragraph plus a table
   row, not a chapter.

   Keep the established notation: **FCTN S** for function keys, **`^N`** for
   control keys, *bold* for a menu choice, `caps` for a key on its own.

4. **Keep the tables in step.** The Shortcuts table and the settings table are
   the two that go stale. Every new toggle needs a row in both, or an explicit
   reason for being in neither.

5. **Update the version stamp** — there are two places, and missing the second
   is easy:

   ```bash
   grep -n "2\.2\.[0-9]" docs/user-manual.md    # intro line and the closing note
   ```

   Only bump it to the version in `README.md` when the manual actually
   describes that version. Bumping the number without adding the missing
   content makes the manual wrong in a new way.

6. **Refresh the screenshots** if any screen the manual shows has changed:

   ```bash
   node tests/screenshots/capture.cjs [output-dir]
   ```

   Read `tests/screenshots/capture.cjs` first — it needs `JS99ER_HOME` and
   `LAB_HOME` (both default to sibling checkouts), and each screen is captured
   from a fresh boot. A screen that fails to navigate is skipped and reported,
   so check the output rather than trusting the exit code. Images live in
   `docs/images/manual/` and are committed.

   Verify the text on a screenshot before committing it; a capture that landed
   on the wrong dialog looks fine and is wrong.

7. **Update the contents list** at the top if a section was added or renamed.
   The links are GitHub anchor slugs — lowercase, spaces to hyphens, punctuation
   dropped.

## Verifying

There is no automated check that the manual matches the code, so the checks are
manual and worth doing:

- Every key and marker in the manual exists in the source files above. Grep for
  each one you touched.
- Every `cfg.key.*` in `data.cfg.asm` appears in the settings table, or is
  deliberately absent.
- The contents links resolve — the slug for a heading with a slash or paren is
  easy to get wrong.
- Screenshots show what their caption claims.

The manual is documentation only: it needs no ROM rebuild and no test run. Do
not commit `build/` changes with a manual edit.

## Committing

Follow the repo convention — one commit for the manual and any images:

```
Document <feature> in the user manual
```

Body says what changed and, if it corrected something, what was wrong before.
Keep it separate from any source or build commit.
