# Stevie User Manual

**Stevie** is a source code editor for the Texas Instruments TI-99/4A, built
around 80-column text on an F18a or PICO9918 video processor. It ships as a
128 KB bank-switched cartridge image, which leaves nearly all of the console's
RAM available to the file you are editing. The editor buffer and its line index
live in SAMS expansion memory rather than CPU RAM, so Stevie handles very large
files — on the order of 65 000 indexable lines — without you having to think
about memory management. Stevie is free software, licensed under the GPLv3 or
later.

This manual describes version **2.4.5**.

## Contents

- [1. Requirements](#1-requirements)
- [2. Starting up](#2-starting-up)
- [3. The editor screen](#3-the-editor-screen)
- [4. Basic editing](#4-basic-editing)
  - [4.1 Cursor movement](#41-cursor-movement)
  - [4.2 Deleting and inserting](#42-deleting-and-inserting)
- [5. Menus](#5-menus)
  - [5.1 The File menu](#51-the-file-menu)
  - [5.2 The Basic menu](#52-the-basic-menu)
  - [5.3 The Cart menu](#53-the-cart-menu)
  - [5.4 The Shortcuts menu](#54-the-shortcuts-menu)
  - [5.5 The Options menu](#55-the-options-menu)
  - [5.6 The Help menu](#56-the-help-menu)
- [6. Searching and replacing](#6-searching-and-replacing)
  - [6.1 Find](#61-find)
  - [6.2 Replace](#62-replace)
- [7. Moving around](#7-moving-around)
  - [7.1 Cursor movement](#71-cursor-movement)
  - [7.2 Screen and view movement](#72-screen-and-view-movement)
  - [7.3 Through the file](#73-through-the-file)
  - [7.4 Horizontal scroll and tabs](#74-horizontal-scroll-and-tabs)
- [8. Working with files](#8-working-with-files)
  - [8.1 Open](#81-open)
  - [8.2 Several files at once](#82-several-files-at-once)
  - [8.3 Save](#83-save)
  - [8.4 Insert, append and delete](#84-insert-append-and-delete)
  - [8.5 The catalog browser](#85-the-catalog-browser)
  - [8.6 Recent files](#86-recent-files)
  - [8.7 Favorites](#87-favorites)
  - [8.8 Print, run and aborting](#88-print-run-and-aborting)
  - [8.9 Quit](#89-quit)
- [9. Blocks and the clipboard](#9-blocks-and-the-clipboard)
- [10. Display and options](#10-display-and-options)
  - [10.1 The ruler](#101-the-ruler)
  - [10.2 The line-number gutter](#102-the-line-number-gutter)
  - [10.3 Colour schemes and font](#103-colour-schemes-and-font)
  - [10.4 Clock and line length](#104-clock-and-line-length)
  - [10.5 Locking a file](#105-locking-a-file)
- [11. The settings file](#11-the-settings-file)
- [12. TI BASIC](#12-ti-basic)
- [13. Keyboard reference](#13-keyboard-reference)
  - [13.1 Cursor and view](#131-cursor-and-view)
  - [13.2 Editing](#132-editing)
  - [13.3 Files and buffers](#133-files-and-buffers)
  - [13.4 Block mode](#134-block-mode)
  - [13.5 Find and replace](#135-find-and-replace)
  - [13.6 File dialogs and the catalog](#136-file-dialogs-and-the-catalog)
  - [13.7 Menus and dialogs](#137-menus-and-dialogs)
  - [13.8 Everything else](#138-everything-else)
- [14. Tips and troubleshooting](#14-tips-and-troubleshooting)

## Notation

Throughout this manual:

- **FCTN** means the function key on the TI-99 keyboard (the key labelled
  `FCTN` near the top right). `FCTN S` means "hold FCTN and press S".
- **`^X`** means "hold CONTROL and press X". The two notations are equivalent:
  `^S` and `CTRL S` are the same key.
- A key shown in `caps` is pressed on its own; a menu choice shown in *bold*
  is selected by typing its marker letter.
- Screen hints abbreviate FCTN: `FE/X` means FCTN E or FCTN X, `F0` means
  FCTN 0, `F1` means FCTN 1, and so on. This manual always spells FCTN out.
- A marker letter is not always the first letter of the label. Where the first
  letter is already taken, Stevie marks another letter of the word and says so
  in the manuals below: the ruler is marked on its **U** (R is taken by
  Replace), the gutter on the **T** of Gutter (G and U are taken), and the
  clock on the **O** of Clock (C is taken by Clipboard).

## 1. Requirements

| | |
|---|---|
| Console | TI-99/4A, or the classic99 / js99er emulators |
| Video | An F18a or PICO9918 VDP upgrade (80-column text). On a plain TMS9918 Stevie reports *NO F18A OR PICO9918 FOUND. CANNOT RUN.* and stops. |
| Memory | At least 1 MB of SAMS expansion |
| Storage | A disk interface: TIPI, DS/DD disk controller (DSK1-9), SCS small-computer interface, or IDE |
| Cartridge | A FinalGROM99 (or similar) to run the cartridge image on real hardware |

Stevie is offered in three screen formats, chosen by the cartridge image you
load:

| Image | Format | Video |
|---|---|---|
| `stevie24_8.bin` | 24 rows × 80 columns | F18a or PICO9918 |
| `stevie30_8.bin` | 30 rows × 80 columns | F18a or PICO9918 |
| `stevie60_8.bin` | 60 rows × 80 columns | PICO9918 |

## 2. Starting up

Load the Stevie cartridge image (for example into a FinalGROM99) and start the
console. After the console title screen, the cartridge menu appears; choose the
**STEVIE** entry — its name carries the version and the screen format, for
example `STEVIE 2.4.5-30` (usually by typing its number, or by pressing SPACE
on it). Stevie clears the screen, initialises, and drops you into the editor
with an empty buffer:

![The Stevie editor with an empty buffer](images/manual/01-editor-empty.png)

The top line reads `[New file]` until you load or save a file. The editor is
ready for typing immediately — there is no mode to switch into. If the
settings file asks Stevie to resume the most recent file (§8.6), it opens that
file instead; hold the space bar down while Stevie boots to skip the resume
and start with an empty editor.

## 3. The editor screen

The screen is divided into three regions:

- **Top line** — the name of the file being edited (or `[New file]`), the
  total line count at the right, `M1=` and `M2=` with their line numbers while
  you mark a block (§9), and a hit counter during a search.
- **Editing area** — up to 80 columns of text, in the font and colour scheme
  you have chosen (§10.3). Every character can carry its own foreground and
  background colour.
- **Bottom line** — everything that reports state, on one row: the help hints
  on the left (`F9-Menu`, `^H-Help`), the editing mode (`INS` or `OVR`), a
  lock icon when the file is read-only (§10.5), and the cursor position as
  `line:column`. The same row carries the context-dependent bars: the
  search-navigation hints once a search has matches, the active TI BASIC
  session, the block actions while a range is marked (§9), the replace-walk
  prompt (§6.2), and the progress messages of a running file operation.

![The editor with a few lines typed](images/manual/02-editor-text.png)

## 4. Basic editing

Type away and characters appear at the cursor. Stevie starts in **insert**
mode (`INS`): typing pushes existing text to the right. Press **FCTN .** (the
period key) to toggle **overwrite** mode (`OVR`), where typing replaces the
character under the cursor. The bottom line always shows which mode you are
in.

**Auto-Insert** is off by default. When it is on, pressing ENTER at the end
of a line opens a new line instead of running into the margin; when it is
off, ENTER at the end of a line does not split the line. While it is on, the
bottom line shows `INS+` beside the mode. Turn it on in the Options menu
(**A**uto-Insert, §5.5); it is also the `AUTOINSERT` setting (§11).

### 4.1 Cursor movement

| Key | Action |
|---|---|
| FCTN E / X | Up / Down |
| FCTN S / D | Left / Right |
| FCTN H / L | Home (start of line) / End (end of line) |
| FCTN J / K | Previous word / Next word |
| FCTN 6 (`^E`) | Page up |
| FCTN 4 (`^X`) | Page down |
| FCTN V / B | Top / bottom of the visible screen |
| `^V` / `^B` | Top / bottom of the whole file |
| FCTN 5 / `^W` | Scroll the view window right / left (§7.4) |
| FCTN 7 / `^T` | Next / previous tab stop (§7.4) |

### 4.2 Deleting and inserting

| Key | Action |
|---|---|
| FCTN 1 | Delete the character under the cursor |
| FCTN 3 | Delete the current line |
| `^L` | Delete to the end of the line |
| FCTN 2 | Insert a blank character |
| FCTN 8 | Insert a blank line |

Stevie follows the TI-99 keyboard convention: there is no backspace key.
FCTN S moves the cursor left, and FCTN 1 deletes the character under the
cursor (the text after it closes up).

## 5. Menus

Press **F9** to open the **Main Menu**. It is the gateway to everything else.
Press **F9** again to close it. **`^K`** opens the list of open buffers
instead (§8.2). Select a choice by typing its marker letter; sub-menus work
the same way, and F9 backs out one level.

![The Main Menu](images/manual/03-main-menu.png)

The menu bar reads *File Basic Cart Shortcuts Options Help Lock Quit* —
eight choices, six of which open a sub-menu that gets its own subsection
below:

| Choice | Opens |
|---|---|
| **F**ile | File operations (§5.1) |
| **B**asic | TI BASIC session controls (§5.2) |
| **C**art | Cartridge type / FinalGROM options (§5.3) |
| **S**hortcuts | The toggle panel (§5.4) |
| **O**ptions | Configuration (§5.5) |
| **H**elp | The help screens (§5.6) |
| **L**ock / **U**nlock | Make the current buffer read-only, or unlock it (§10.5) |
| **Q**uit | Leave Stevie (§8.9) |

**Lock** and **Quit** are single actions rather than sub-menus, so they do
not get a subsection of their own. Locking makes the current buffer
read-only and swaps the menu bar's **Lock** entry to **Unlock**; while a
buffer is locked, the File menu drops its insert operations and the Options
menu drops Auto-Insert (§10.5). Quit leaves Stevie, saving first when it
can (§8.9).

### 5.1 The File menu

Main Menu → **F** opens the File menu:

![The File menu](images/manual/12-file-menu.png)

It gathers the file operations that are also available as control keys:

| Choice | Marker | Action |
|---|---|---|
| **N**ew | N | Start a new empty buffer |
| **O**pen | O | Open a file (§8.1) |
| **S**ave | S | Save the buffer (§8.3) |
| Insert/Append | I, A | Insert a file at the cursor line / append a file (§8.4) |
| **D**elete | D | Delete a file (§8.4) |
| **P**rint | P | Print the file (§8.8) |
| **R**un | R | Run a program image, EA5 (§8.8) |
| Recent/Favorites | E, F | Recent files / favorites list (§8.6, §8.7) |

Insert/Append is one label carrying two markers, marked on the respective
letters (I and A). The Recent/Favorites entry likewise carries two
markers: **E** opens the recent-files list and **F** the favorites list.
**H** still opens the recent-files list but stays unmarked; no marker sits
on the entry's R, because R runs programs. **R** opens the *Run program
image (EA5)* dialog — the same dialog as **`^J`** (§8.8): type a filename
or pick one from the catalog, and ENTER loads the image into memory and
runs it. The buffer list lives on the **`^K`** chord, not on a menu letter
(§8.2).

When the editor buffer is locked (§10.5) the menu trims to what a
read-only file allows: New, Open, Save, Delete, Print, Run and
Recent/Favorites — no insert operations.

### 5.2 The Basic menu

Main Menu → **B** opens the Basic menu, which lists Stevie's three TI
BASIC sessions:

| Session | Marker | Action |
|---|---|---|
| TI Basic #1 | 1 | Enter the first TI BASIC session (§12) |
| TI Basic #2 | 2 | Enter the second TI BASIC session (§12) |
| TI Basic #3 | 3 | Enter the third TI BASIC session (§12) |

From the Basic menu you can also bring a session's program into the editor:
**SPACE** unpacks the tokenised program of the active session into the
editor at the cursor line, and **F5** toggles AutoUnpack — with it on (the
`AUTOUNPACK` setting, §11) the program unpacks automatically when you
return from TI BASIC. To go back to Stevie, type `END` — or press F9 — in
TI BASIC. Chapter 12 covers the sessions, the token decoding and the
cursor position Stevie restores in detail. Pressing **B** while the buffer
is locked does nothing (§10.5): there is no program to unpack into a
read-only buffer.

### 5.3 The Cart menu

Main Menu → **C** opens the Cart menu, whose hint reads *Select currently
inserted cartridge*. It has a single entry:

| Choice | Marker | Action |
|---|---|---|
| **FinalGROM** 99 | F | Load a cartridge image from the SD card |

The *FinalGROM 99* dialog asks for the filename of the cartridge image
without the `.bin` extension (maximum 8 characters); the image must sit in
the same directory as Stevie. **ENTER** loads the image and runs it as a
cartridge — the console switches over to the video mode the cartridge
expects — and **F3** clears the line. Loading a cartridge image replaces
what Stevie runs, so it raises the *Unsaved changes* guard first when the
buffer has unsaved edits (§14).

### 5.4 The Shortcuts menu

The **Shortcuts** menu (Main Menu → **S**, or **`^/`** in the editor) is a
one-key toggle panel for the things you switch often:

![The Shortcuts menu](images/manual/04-shortcuts.png)

| Choice | Marker | Toggles |
|---|---|---|
| **C**olors | C | Cycle the colour scheme (same as `^Z`, §10.3) |
| **F**ind / **R**eplace | F, R | Open the Find or Replace dialog (§6) |
| **G**oto | G | Open the Goto-line dialog (§7.3) |
| **U**ser ruler | U | Show or hide the column ruler (§10.1) |
| Gu**t**ter | T | Show or hide the line-number gutter (§10.2) |
| **M1** / **M2** | 1, 2 | Set the block start / end marker (§9) |

Each entry is marked with the letter or digit that triggers it. The markers
are not always the first letter of the label: **R** already opens Replace, so
the ruler is marked with its **U**; **G** and **U** are taken, so the gutter
is marked with the **T** of "Gutter"; and M1/M2 carry the digit keys **1**
and **2**. Pressing a marker performs the action.

### 5.5 The Options menu

Main Menu → **O** opens the Options menu:

![The Options menu](images/manual/13-options.png)

| Choice | Marker | What it does |
|---|---|---|
| **A**uto-Insert | A | ENTER opens a new line at end-of-line (§4) |
| **C**lipboard | C | Configure the clipboard device and filename prefix (§9) |
| Cl**o**ck | O | Show a clock (needs a PI.CLOCK device, §10.4) |
| **F**ont | F | Choose between the two fonts (§10.3) |
| Line-**L**ength | L | Show the length of the current line (§10.4) |
| **S**ave settings | S | Write the current options to `DSK1.STEVCFG` (§11) |

Clock is marked on the **O** of "Clock" because **C** is already Clipboard.
The choices here are the options the settings file stores (§11):
`AUTOINSERT`, `CLIPBOARD`, `CLOCK`, `FONT` and `LINELEN` — **S**ave settings
writes them all out in one go. When the buffer is locked, Auto-Insert drops
off the menu — a read-only file has nothing to auto-insert (§10.5).

### 5.6 The Help menu

Main Menu → **H** (or **`^H`** in the editor) opens the built-in help — two
pages of key reference mirroring §13, with a page counter (`1/2`, `2/2`) in
the top-right corner:

- Page 1 lists the editing chords in columns: cursor movement, file
  commands and modifiers.
- Page 2 continues with the clipboard, file-picker (catalog) and block-mode
  chords, and closes with the licence note — GPLv3 or later, no warranty.

Underneath, the dialog pane always shows the build information (*Build: … —
Stevie 2.4.5 — (c)2018-2026 Filip Van Vooren*) and the bug-report address,
`https://github.com/FilipVanVooren/stevie`. **SPACE** turns to the next
page, **ENTER** closes the help and **F9** backs out.

## 6. Searching and replacing

### 6.1 Find

Press **`^F`** to open the Find dialog. Type your search string and press
ENTER; Stevie scans the buffer and marks the matches — or, when a block is
marked (§9), only the marked range. The bottom help line then offers
`^,-Prev` and `^.-Next` for walking through them:

- **`^,`** — go to the previous match
- **`^.`** — go to the next match

![The Find dialog](images/manual/06-find.png)

**`^C`** toggles case sensitivity while the prompt is open; the hint line
shows the current state (*Ignoring case* when case is off).

### 6.2 Replace

Press **`^R`** to open the Replace dialog. It asks for the text to replace,
then for the replacement text — an empty replacement deletes the match.
**`^C`** toggles case sensitivity at either prompt; the choice steers the scan
that fills the match index, so the walk itself has no case toggle.

Then Stevie walks you through the matches, one prompt at a time. The prompt
answers with:

| Key | Action |
|---|---|
| **`^R`** or ENTER | Replace the current match |
| **`^N`** | Skip the current match |
| **`^A`** | Replace the current match and all that follow |
| **F9** | Done — leave the walk |

![The Replace dialog](images/manual/07-replace.png)

## 7. Moving around

Moving around in Stevie means three different things: stepping the caret
through the text, moving the view window — the screenful of lines you see —
and jumping through the file itself. The chords all live in the editor; the
table gathers them in one place:

| Key | Action | Detail |
|---|---|---|
| FCTN E / X | Caret up / down | §7.1 |
| FCTN S / D | Caret left / right | §7.1 |
| FCTN H / L | Start / end of line | §7.1 |
| FCTN J / K | Previous / next word (within the line) | §7.1 |
| FCTN 6 (`^E`) / FCTN 4 (`^X`) | Page up / down | §7.2 |
| FCTN V / B | Caret to top / bottom of the visible screen | §7.2 |
| `^V` / `^B` | Top / bottom of the whole file | §7.3 |
| `^G` | Goto line | §7.3 |
| FCTN 5 / `^W` | Scroll the view window right / left | §7.4 |
| FCTN 7 / `^T` | Next / previous tab stop | §7.4 |

These are the same chords §4.1 lists in its cursor table; they are repeated
here so this chapter can be used on its own.

### 7.1 Cursor movement

The caret chords are the everyday ones:

| Key | Action |
|---|---|
| FCTN E / X | Up / Down |
| FCTN S / D | Left / Right |
| FCTN H / L | Home (start of line) / End (end of line) |
| FCTN J / K | Previous word / Next word |

Word jumps stay inside the line: FCTN J at the first column does nothing,
and FCTN K stops at the last character of the line. Home and End refer to
the *line*, not the file — for the whole file see §7.3. With the
line-number gutter visible (§10.2), End stops at the last visible column,
so the cursor never lands in the hidden right part of a long line.

### 7.2 Screen and view movement

**FCTN 6** (`^E`) and **FCTN 4** (`^X`) page up and down: each press moves
the view one screenful and puts the caret on the top line of the new page.
Paging respects the file ends: FCTN 6 on the first page leaves the view
where it is, and FCTN 4 stops as soon as a page holds the last line —
`^B` (§7.3) reaches the true end of the file.

**FCTN V** and **FCTN B** move the caret to the top and bottom of the
*visible* screen without scrolling anything: FCTN V jumps the caret up to
the first line now on screen, FCTN B down to the last one. To move the view
itself to the ends of the file, use `^V` / `^B` (§7.3).

### 7.3 Through the file

**`^V`** jumps the caret — and the view — to the first line of the file.
**`^B`** jumps to the end: Stevie scrolls so the last screenful fills the
view and puts the caret on the last line. When the whole file already fits
on screen, `^B` has nothing to do.

For a known destination, press **`^G`** to open the Goto dialog, type a
line number — or `0` for the end of the file — and press ENTER:

![The Goto dialog](images/manual/08-goto.png)

While a search has matches, **`^,`** and **`^.`** walk to the previous and
next match (§6.1); those chords belong to the search, not to plain
navigation.

### 7.4 Horizontal scroll and tabs

When a line is wider than the screen, slide the view window with:

- **FCTN 5** — scroll the window right
- **`^W`** — scroll the window left

This is how you reach columns beyond column 80.

**FCTN 7** moves to the next tab stop, **`^T`** to the previous one. The
ruler (§10.1) shows the column positions.

## 8. Working with files

Stevie reads and writes DV80 text files. A save can append a single
line-termination character — an ASCII code such as 13 (carriage return) — or
none; F6 toggles it in the Save and Print dialogs (§8.3, §8.8) and the
`LINETERM` setting stores the default (§11).

### 8.1 Open

Press **`^O`** (or File menu → Open). Type the device and filename — for
example `DSK1.MYFILE` — and press ENTER, or pick the file from the catalog
browser (§8.5) right inside the dialog. In a device-and-path input the last
character of the device name must be a period.

![The Open file dialog](images/manual/09-open.png)

ENTER loads the file straight away: Stevie chooses a free buffer slot for
it, or switches to the one already holding that file (§8.2). To choose the
slot yourself, press **FCTN B** instead of ENTER. The *Load into buffer*
prompt appears; type the buffer number (`1` – `9`, `0` for 10) and press
ENTER — or press ENTER alone to keep the automatic choice — and **F9**
cancels. When the slot you picked still holds a buffer, Stevie asks first
(*Buffer in use*); confirming moves the new file in beside it and closes
the old one afterwards, so nothing is lost mid-switch.

![The Load-into-buffer prompt and its slot panel](images/manual/22-loadbuf-panel.png)

When every buffer is in use, choosing a file takes you straight to this
prompt instead of refusing the open: digits select a slot, an occupied slot
asks before replacing it in place, and **F9** backs out. A bare ENTER inside
the prompt then reports *No free buffers - digit chooses a slot* until you
pick one or cancel.

Press **`^K`** to flag or unflag the selected file or directory as a favorite
(§8.7). Opening from a dirty buffer switches without a prompt: Stevie
snapshots the outgoing buffer into its slot, so the edits survive the switch
and simply wait for you (§8.2).

Loading a large file takes a moment, and **FCTN 4** aborts it: Stevie
closes the file, hands back the pages the load consumed and reports
*File operation aborted by user (break)* — the buffer stays exactly as it
was before the open (§8.8).

### 8.2 Several files at once

Opening another file does not throw the first one away: Stevie keeps up to
**FILES** buffers in memory side by side (setting `FILES`, 1 – 10, default
10), each with its own text, its own cursor position and its own unsaved
changes. A search travels with its buffer too: when you switch away and come
back, the match count and the position within the results are restored, so
**`^,`** / **`^.`** keep walking the original matches (§6.1). Opening past the
limit is no longer a refusal: with every buffer in use, choosing a file takes
you straight to the *Load into buffer* prompt (§8.1) — digits select a slot,
and an occupied slot asks (*Buffer in use*) before replacing it, so Stevie
never eats into memory something else owns without your confirmation.

The **`^K`** chord opens the buffer list — in the editor, where the bottom
shortcut row advertises it, and in the Main Menu as well.

![The Open buffers list](images/manual/19-buffers.png)

Every row shows the slot number (`#`), the filename, a `*` when the buffer
has unsaved changes, the lock icon when that buffer is locked (§10.5), and
its line count:

| Key | Action |
|---|---|
| ENTER | Switch to the highlighted buffer (or open a new file on a free slot) |
| FCTN E / X | Select previous / next buffer |
| 1 – 0 | Jump straight to buffer 1 – 10 |
| F6 | Close the selected buffer — Stevie asks first when it has unsaved changes (*F6 discard, F9 cancel*) |
| F9 | Back |

Switching never asks to save: a dirty buffer simply waits for you. From the
editor you can also jump straight to a buffer with the chord keys **`^1` –
`^9`** (buffer 1 – 9) and **`^0`** (buffer 10). **FCTN M** saves every dirty
buffer in one go — it works in the editor and inside the Save dialog; the
tally comes back on the info pane (themed colour, under an *Info message*
title bar drawn with the same horizontal-line decoration as the dialog
headers) instead of the red error pane:

![Save All: FCTN M saves every dirty buffer](images/manual/21-save-all.png)

While the *Load into buffer* prompt (§8.1) is open, the same picture
appears above the input line as a slot panel: one row per buffer, showing
the slot number, the filename, a `*` when that buffer has unsaved changes,
`(free)` for an empty slot, and `(here)` for the one you are editing. It is
a snapshot taken as the prompt opens — nothing can change underneath it
while the prompt is up — and it disappears with the prompt. Typing, ENTER
and F9 keep working exactly as described in §8.1.

### 8.3 Save

Press **`^S`** (or File menu → Save) to write the buffer to a file. With a
block marked, the same key saves the block instead (§9).

![The Save file dialog](images/manual/10-save.png)

**F6** toggles whether the save appends a line-termination character; the
dialog hint shows the current state (*Line term=off* / *Line term=on*). By
default no terminator is appended; when one is, its ASCII code comes from the
`LINETERM` setting (13, carriage return, is the usual choice). FCTN H and
FCTN L move to the start and end of the input line within the dialog.

A save writes the buffer record by record, and **FCTN 4** aborts it mid-write:
Stevie closes the file and reports *File operation aborted by user (break)*
(§8.8).

### 8.4 Insert, append and delete

- **`^I`** — insert a file at the cursor line
- **`^A`** — append a file to the end of the buffer
- **`^D`**, or File menu → Delete — delete a file: pick it in the dialog and
  press ENTER

Insert, append and delete all offer the catalog browser inside their dialog
(§8.5); none of them switches to another buffer, so unsaved edits stay put.
Insert and append read the chosen file record by record, just like Open
(§8.1), so **FCTN 4** aborts them mid-read as well (§8.8).

### 8.5 The catalog browser

The catalog browser inside any file dialog browses
devices and directories:

![The Catalog browser listing DSK1](images/manual/11-catalog.png)

| Key | Action |
|---|---|
| FCTN E / X | Up / down |
| ENTER | Open the selected file or directory |
| `^E` / `^X` | Previous / next page |
| `^S` / `^D` | Previous / next column |
| SPACE | Parent directory |
| `^V` | File preview on / off |
| `^K` | Flag or unflag the selected file or directory (in the Open dialog) |
| FCTN B | Choose the buffer slot for the file being opened — raises the *Load into buffer* prompt with its slot panel (Open dialog, §8.1) |
| `^0` | TIPI |
| `^1` – `^9` | DSK1 – DSK9 |
| `^A` – `^C` | SCS1 – SCS3 |
| `^I`, `^F`, `^G` | IDE1 – IDE3 |

The on-screen hint abbreviates the IDE keys as `^I-G`; they are in fact
`^I`, `^F` and `^G`. The header shows the volume name, file count and
free/used space. Selecting a file copies its path into the input line, so you
can edit it before opening.

**FCTN B** works while the browser is up in the Open dialog: it raises the
*Load into buffer* prompt (§8.1) with its slot panel, so you can choose the
buffer slot the selected file will occupy instead of letting Stevie pick one.
The dialog advertises the chord on its hint line — *Enter filename, or FCTN B
choose buffer.* — and the favorites flow reuses the Open dialog's bindings,
so it carries the chord too. The Insert and Append dialogs deliberately do
not bind FCTN B; theirs keeps the plain *Enter filename or pick file from
catalog.* wording.

**`^V`** swaps the browser for a single-column list with a preview pane on
the right: the selected DIS/VAR or DIS/FIX 80 file's first lines appear there
and follow the cursor as you move up and down. Any other file type gets a
*No preview available.* hint. The preview is read in the background, so moving
through the catalog stays quick; while the preview is on the list is
single-column, so the `^S`/`^D` column jumps stand still. **Options → Save
settings** stores the mode as the `PREVIEW` setting (§11), so the browser can
open with the preview already on.

![The catalog browser with the file preview on](images/manual/16-preview.png)

### 8.6 Recent files

Stevie remembers the ten most recent files you loaded or saved. Press **`^Y`**
(or File menu → Recent/Favorites → **E**) to pick from the list:

![The Recent files dialog](images/manual/14-history.png)

| Key | Action |
|---|---|
| FCTN E / X | Select previous / next |
| ENTER | Open the selected file |
| FCTN 1 | Drop the selected file from the list |
| F9 | Main Menu |

The picker opens straight away, dirty buffer or not — your edits are
snapshotted and survive (§8.1). Choosing a file that is already open activates
its slot instead of duplicating it. With every buffer in use, picking a file
that is not open takes you straight to the *Load into buffer* prompt (§8.1).
An empty list says *Nothing recorded yet - load or save a file first*.

Recording is on by default and gated by the `HISTORY` setting; the list is
kept in `DSK1.STEVHIST` (the `HISTFILE` setting stores it elsewhere) and read
back at startup, so it grows across sessions.

With `RESUME = ON` in the settings file, Stevie opens the most recent file of
the list automatically at startup — the option is off by default, and does
nothing while `HISTORY` is off. Hold the space bar down while Stevie boots to
skip it and start with an empty editor (§2).

### 8.7 Favorites

Files and directories you flag yourself are kept in a favorites list. In the
Open dialog, **`^K`** flags or unflags the selected file or directory — the
dialog reports *Added to favorites*, *Favorite removed* or *Favorite list
full* on the top line. A directory is flagged with a trailing period
(`DSK1.SUBDIR.`) so the picker can tell it from a file. **FCTN Y** in the
editor, or menu **File → Recent/Favorites → F**, opens the picker:

![The Favorites picker](images/manual/15-favorites.png)

| Key | Action |
|---|---|
| FCTN E / X | Select previous / next |
| ENTER | Open the highlighted path |
| FCTN 1 | Remove the selected entry |
| F9 | Main Menu |

ENTER opens the highlighted path; the picker carries no command line of its
own — the selection is made from the list alone. A path that ends with a
period is a directory, and ENTER enters it — the catalog is shown in the Open
dialog, so its keys browse the directory from there. An empty list says *No
favorites yet - flag one with ^K in the Open dialog*. As with the Open dialog,
the picker opens straight away and a dirty buffer is snapshotted, never
discarded (§8.1); with every buffer in use, a pick that is not open routes to
the *Load into buffer* prompt (§8.1).

The list holds up to 20 paths of up to 60 characters and is mirrored in
`DSK1.STEVFAVS`, read back at startup. Blank lines and remarks (a line that
starts with a hash sign) are skipped and blanks around a path are trimmed, so
the file survives hand editing; the case of a path is kept as written. Unlike
the recent-files list, nothing is recorded automatically — only **`^K`** in the Open
dialog adds or unflags, and the picker's **FCTN 1** removes; the list is read
even when no settings file exists. The `FAVORITES` setting stores the file
elsewhere; menu **Options → Save settings** writes it back.

### 8.8 Print, run and aborting

- **`^P`** — print the file (or the marked block, §9) to a printer device:
  the dialog asks for the device name (`PIO`, `PI.PIO`, …). The `PRINTER`
  setting stores a default. F6 toggles the line-termination character for the
  print job, as in the Save dialog.
- **`^J`** — run a program image (EA5): type a file or pick it from the
  catalog; Stevie loads the image into memory and runs it.

While Stevie reads or writes a file record by record — opening (§8.1),
inserting and appending (§8.4), saving (§8.3) — press **FCTN 4** to abort
the operation: Stevie closes the file, releases whatever the interrupted
transfer had taken, and reports *File operation aborted by user (break)*.
(FCTN 4 is the page-down key during ordinary editing (§7.2); it acts as
BREAK only while a file operation is running.) Failures report the DSR status
code so you can tell what went wrong (§14).

### 8.9 Quit

Press **`^Q`** (or **FCTN +**, or Main Menu → Quit) to leave Stevie. When
every buffer is clean, Stevie quits at once. When any buffer has unsaved
changes, a confirmation dialog lists them — slot number, filename, `*` for
dirty, line count — and answers with:

| Key | Action |
|---|---|
| ENTER | Save & quit — saves the dirty buffers and quits when none remain; nameless or special files cannot be saved automatically, and while any such buffer is left Stevie returns you to your previous file and re-raises the dialog listing just those slots, with the choice of going back (F9) to save them manually or discarding everything (F6) |
| F6 | Discard the changes and quit — deliberately a chord: a stray SPACE no longer discards |
| F9 | Back |

![The quit confirmation with two unsaved buffers](images/manual/20-quit-confirm.png)

## 9. Blocks and the clipboard

You can mark a range of lines and operate on it as a block.

1. Move the cursor to the start of the range and press **`^SPACE`**. Stevie
   puts marker **M1** on that line — and **M2** with it, so the marked range
   starts out as a single line:

   ![Marker M1 placed on line 3](images/manual/17-block-m1.png)

2. Move to the end of the range and press **`^SPACE`** again to set marker
   **M2** there. The lines between the markers invert, the top line shows
   `M1=` and `M2=` with their line numbers, and the help line at the bottom
   lists the block actions:

   ![The marked range with the block actions on the help line](images/manual/18-block-marked.png)

With a range marked:

| Key | Action |
|---|---|
| `^C` | Copy the block |
| `^M` | Move the block |
| `^D` | Delete the block — and clear the markers, ending block mode |
| `^S` | Save the block to a file (the dialog is titled *Save block to file*) |
| `^P` | Print the block (the dialog is titled *Print block*) |

Copy duplicates the marked range at the cursor line. Copy and move both refuse
a destination inside the marked range — Stevie reports *Target must be outside
M1-M2* — so you cannot accidentally destroy the block you are working on.
When the buffer is locked (§10.5) the help line trims to the read-only-safe
actions: save and print.

The **clipboard** is a set of three files that hold text between visits.
Press **`^C`** with no range marked and Stevie opens *Copy clipboard to line*:
**1** – **3** insert the contents of clipboard file 1 – 3 at the cursor, and
**F7** configures the device and filename prefix (the `CLIPBOARD` setting
stores it; the default prefix is `DSK1.CLIP`). The block help line also lists
`^1-3` for stashing the marked block into a clipboard file; those keys are
not active in this version.

## 10. Display and options

### 10.1 The ruler

With the ruler on, a column ruler appears above the text showing tab positions
— handy for aligned columns and wide tables:

![The editor with the ruler on](images/manual/05-ruler.png)

Toggle it from the Shortcuts menu (the **U** marker, §5.4) or with the
`RULER` setting (§11).

### 10.2 The line-number gutter

With the gutter on, a line number appears at the left of every row and the
text starts a few columns further right:

```
    1 THIS IS THE FIRST LINE
    2 AND THIS IS THE SECOND
    3
```

The numbers follow the view window, so they stay correct as you scroll through
a long file, and empty rows are numbered too. Rows below the end of the file
carry no number.

Toggle it with **`^N`** in the editor, from the Shortcuts menu (the **T**
marker, §5.4), or with the `LINENUM` setting. Turning it on or off does not
change the text: the numbers sit beside the file, they are not part of it, and
a file saved with the gutter on is byte-for-byte the file you would have saved
with it off.

### 10.3 Colour schemes and font

Press **`^Z`** to cycle through the twelve colour schemes. The current scheme
number is what the `COLORSCHEME` setting stores. The font (of two) is chosen
in the Options menu (**F**ont, then 1 or 2) and stored as the `FONT` setting.
Colours come from F18a position attributes, so each character can have its own
foreground and background.

### 10.4 Clock and line length

The Options menu's **Cl-o-ck** entry (marker **O**) shows a clock in the
corner of the screen; it needs a PI.CLOCK device and is stored as the `CLOCK`
setting. **Line-Length** (marker **L**) shows the length of the current line;
stored as `LINELEN`.

### 10.5 Locking a file

A locked buffer is read-only: Stevie refuses every edit until you unlock
it. The lock belongs to the *buffer*, not to the file on disk and not to
the whole session — each of the ten buffers (§8.2) carries its own lock
state. Locking buffer #1 leaves buffer #2 editable, and switching away and
back restores the buffer exactly as you left it, lock included; the buffer
list marks a locked buffer's row (§8.2).

Locking and unlocking are menu actions:

- Main Menu → **Lock** locks the current buffer, and the menu bar's
  **Lock** entry becomes **Unlock** for as long as the buffer stays locked
  (§5).
- Main Menu → **Unlock**, or **`^U`** from the editor, unlocks it.
  **`^U`** is harmless when the buffer is not locked.
- There is no chord that locks: **`^L`** deletes to the end of the line
  (§4.2), so locking starts at the menu.
- The `AUTOLOCK` setting (§11, off by default) locks a buffer automatically
every time a file is loaded.

Stevie announces both directions with an *Editor locked* / *Editor
unlocked* message on the top line; the lasting sign is the lock icon on the
bottom line (§3). Locking also clears Auto-Insert for that buffer.

While a buffer is locked, these actions are refused:

| Refused while locked | Still available |
|---|---|
| Typing and inserting characters | Moving the caret and scrolling (§7) |
| Deleting characters, lines or end-of-line | Searching (§6.1) — replacing is refused |
| Insert / Append (§8.4) — dropped from the File menu (§5.1) | Save, Print, Run, New, Open, Delete file (§5.1) |
| Auto-Insert — dropped from the Options menu (§5.5) | Quit (§8.9) |
| Block copy, move and delete (§9) | Marking blocks still works; the block help line trims (§9) |

The refusals are silent, except Replace: pressing it over a locked buffer
flashes the screen and brings back the *Editor locked* message. The
block-mode help line trims to the read-only-safe actions while locked (§9).

When you are done reading, Main Menu → **Unlock** — or **`^U`** — makes the
buffer editable again.

## 11. The settings file

Stevie remembers your options across reboots through a settings file,
`DSK1.STEVCFG` (a DIS/VAR 80 file). Menu **Options → Save settings** writes
it; Stevie reads it back from DSK1 at startup. A failed write reports *Failed
saving DSK1.STEVCFG*.

The file is plain text, one option per line:

```
KEY = VALUE  # remark
```

A hash sign starts a remark and blank lines are skipped, so a hand-edited
file never blocks the editor: blank lines, unknown keys and out-of-range
values are all ignored. When Stevie writes the file, an option whose value is
a device or filename gets its remark on the line above the key, and the
remarks are collected at the top of the file as well.

| Key | Remark | Values |
|---|---|---|
| `AUTOINSERT` | Open a new line on ENTER | ON / OFF |
| `RULER` | Show tab positions above the cursor | ON / OFF |
| `LINENUM` | Show line numbers in the editor | ON / OFF |
| `CLOCK` | Show a clock (needs a PI.CLOCK device) | ON / OFF |
| `LINELEN` | Show the length of the current line | ON / OFF |
| `AUTOUNPACK` | Uncrunch a TI BASIC program when returning | ON / OFF |
| `AUTOLOCK` | Lock the editor after a file is loaded | ON / OFF |
| `HISTORY` | Remember the last 10 files loaded or saved | ON / OFF |
| `RESUME` | Load the most recent file at startup (needs HISTORY) | ON / OFF |
| `PREVIEW` | Show a file preview in the catalog browser | ON / OFF |
| `FONT` | Font | 1 – 2 |
| `COLORSCHEME` | Colour scheme (same number as `^Z` shows) | 1 – 12 |
| `FILES` | Number of files open at once | 1 – 10 |
| `LINETERM` | ASCII code of the line terminator, or OFF | e.g. 13, OFF |
| `DEVICE` | Default device in file dialogs | e.g. DSK1. |
| `CLIPBOARD` | Device and filename prefix of the clipboard | e.g. DSK1.CLIP |
| `PRINTER` | Device or filename used when printing | e.g. TIPI..P |
| `HISTFILE` | File that holds the history | default DSK1.STEVHIST |
| `FAVORITES` | File that holds the favorites | default DSK1.STEVFAVS |

For example, to always show the ruler and the clock, and to lock files when
they load:

```
RULER    = ON   # show tab positions above the cursor
CLOCK    = ON   # needs a PI.CLOCK device
AUTOLOCK = ON   # lock the editor after a file is loaded
```

## 12. TI BASIC

Stevie has three TI BASIC sessions. The **Basic** menu (Main Menu → **B**)
lists them — pick one with **1**, **2** or **3** — and **FCTN 0** in the
editor enters the TI BASIC session directly; the help line then shows which
session is active (`F0-Basic#`).

In a session, press **SPACE** to uncrunch the session's program into the
editor at the cursor. Tokenised programs are decoded through the full token
table, so what you see in the editor is readable source rather than tokens.
**F5** in the Basic dialog toggles Auto-Unpack: with it on (the `AUTOUNPACK`
setting), the program is unpacked into the editor automatically when you
return. Type `END` — or press F9 — in TI BASIC to go back to Stevie.

## 13. Keyboard reference

The complete reference, grouped by context. This mirrors Stevie's built-in
help (F9 → Help), and the bottom help line always shows the keys that are
active on the current screen. Where the same key does different work in
different panes, the table says which.

### 13.1 Cursor and view

| Key | Action |
|---|---|
| FCTN S / D / E / X | Left, Right, Up, Down |
| FCTN H / L | Home, End of line |
| FCTN J / K | Previous word, Next word |
| FCTN 4 / `^X` | Page down |
| FCTN 6 / `^E` | Page up |
| FCTN V / B | Screen top / Screen bottom |
| `^V` / `^B` | File top / File bottom (in the catalog: preview on/off, §8.5) |
| FCTN 5 / `^W` | View window right / left |
| FCTN 7 / `^T` | Next / previous tab stop |
| `^G` | Goto line |
| `^,` / `^.` | Previous / next search match |
| `^N` | Show or hide the line-number gutter |
| `^0` – `^9` | Jump to buffer 1 – 10 (`^0` is buffer 10; in the catalog these select devices, §8.5) |

### 13.2 Editing

| Key | Action |
|---|---|
| FCTN 1 | Delete character |
| FCTN 2 | Insert character |
| FCTN 3 | Delete line |
| FCTN 8 | Insert line |
| `^L` | Delete end of line |
| FCTN . | Toggle Insert / Overwrite |
| ENTER | New line (per Auto-Insert, §4) |

### 13.3 Files and buffers

| Key | Action |
|---|---|
| `^O` | Open file |
| `^S` | Save file (with a block marked: save the block) |
| `^I` | Insert file at line |
| `^A` | Append file |
| `^D` | Delete file (with a block marked: delete the block) |
| `^P` | Print file (with a block marked: print the block) |
| `^J` | Run program image (EA5) |
| `^Y` | Recent files |
| FCTN Y | Favorites |
| `^K` | Buffer list (same chord in the Main Menu; in the Open dialog: flag/unflag favorite) |
| FCTN B | Choose the buffer slot for the file being opened (Open dialog — raises the *Load into buffer* prompt with its slot panel, §8.1) |
| `^C` | Copy clipboard to line (with a block marked: copy the block) |
| FCTN M | Save all dirty buffers |
| FCTN + / `^Q` | Quit (§8.9) |

### 13.4 Block mode

| Key | Action |
|---|---|
| `^SPACE` | Set the M1 / M2 marker |
| `^C` | Copy block |
| `^M` | Move block |
| `^D` | Delete block (clears the markers) |
| `^S` | Save block to file |
| `^P` | Print block |

### 13.5 Find and replace

| Key | Action |
|---|---|
| `^F` | Find dialog |
| `^R` | Replace dialog (in the replace walk: replace the current match) |
| `^C` | Toggle case sensitivity (at the Find / Replace prompts) |
| `^,` / `^.` | Previous / next match |
| ENTER | Search / accept |
| `^N` | Skip match (replace walk) |
| `^A` | Replace all following (replace walk) |

### 13.6 File dialogs and the catalog

| Key | Action |
|---|---|
| FCTN E / X | Previous / next entry (up / down in the catalog) |
| ENTER | Accept / open the selected entry |
| `^E` / `^X` | Previous / next page (catalog) |
| `^S` / `^D` | Previous / next column (catalog) |
| SPACE | Parent directory (file dialogs); close menu (menus) |
| F3 | Clear the input line |
| F9 | Back — in the editor and the file dialogs this opens the Main Menu |
| `^V` | File preview on / off (catalog) |
| `^K` | Flag or unflag favorite (Open dialog) |
| `^0` | TIPI |
| `^1` – `^9` | DSK1 – DSK9 |
| `^A` – `^C` | SCS1 – SCS3 |
| `^I`, `^F`, `^G` | IDE1 – IDE3 |
| FCTN H / L | Home / End of the input line |
| FCTN 1 | Delete character (input line) |
| F6 | Toggle line termination (Save, Print); proceed (unsaved-changes guard) |
| FCTN 7 | Configure clipboard device (Copy-clipboard dialog) |

### 13.7 Menus and dialogs

| Key | Action |
|---|---|
| F9 | Open / close the Main Menu; back out one level; in dialogs: Back (or the Main Menu, §13.6) |
| SPACE | Close menu; on the Main Menu: open the buffer list |
| Letter / digit keys | Choose the marked entry |
| ENTER | Accept / confirm |
| F3 | Clear the input line |

### 13.8 Everything else

| Key | Action |
|---|---|
| `^H` | Help screens |
| `^Z` | Cycle colour schemes |
| `^/` | Shortcuts menu |
| `^U` | Unlock the editor (when a file is locked) |
| FCTN 0 | TI BASIC session |
| FCTN 4 | Abort a running file operation (BREAK, §8.8) |

## 14. Tips and troubleshooting

**The editor will not let me type.** A loaded file may be read-only — either
because you locked it, or because `AUTOLOCK` is on. The lock icon on the
bottom line and a message on the top line say why. Menu **Unlock** (or
**`^U`**) restores editing (§10.5).

**I have unsaved changes.** Most operations do not ask, because they do not
destroy anything: switching buffers, opening another file, and the recent-files and
favorites pickers all snapshot the dirty buffer into its slot, and the edits
wait for you (§8.2, §8.6, §8.7). Three situations do raise a dialog. Closing a
dirty buffer from the buffer list offers *F6 discard, F9 cancel* (§8.2).
Quitting with dirty buffers raises the confirmation of §8.9: ENTER saves all
it can and quits when nothing remains (files it cannot save automatically —
nameless New files, special files — keep the dialog up over your previous
file), F6 discards and quits, F9 goes back. And the generic
*Unsaved changes* guard — ENTER saves first, F6 / SPACE proceeds without
saving, F9 goes back — remains for the destructive operations: New, Run, and
loading a cartridge image from the FinalGROM (§5.3).

**A file operation failed.** Stevie reports the DSR status code in the message
pane. The code tells you whether the problem was the device, the file, or the
operation (for example "bad open" usually means the device or filename is
wrong). See `docs/devs/file-io-diagnostics.md` for the full table.

**A long operation is stuck.** Press FCTN 4 (BREAK) to abort it (§8.8).

**The screen is garbled or Stevie refuses to run.** Stevie needs an F18a or
PICO9918 VDP. On a plain TMS9918 it reports *NO F18A OR PICO9918 FOUND.
CANNOT RUN.* If the machine crashes, a banner reports the ROM bank that was
active — note it down when reporting a problem.

**My settings did not stick.** Options are saved to `DSK1.STEVCFG` only when
you choose Options → Save settings, and are read back from DSK1 at startup.
Make sure you saved, and that DSK1 is the drive you expect at power-up (§11).

**A marked block will not stash.** The block help line lists `^1` – `^3`
for copying the block into a clipboard file, but those keys are not active
in this version (§9).

**Which keys work here?** The bottom help line changes with the screen — it
shows the search hints once a search has matches, the TI BASIC session tag
inside a session, and the block actions while a range is marked. The full
reference is §13 and the built-in help (F9 → Help).

---

*Stevie is free software, licensed under the GPLv3 or later. This manual
describes version 2.4.5.*