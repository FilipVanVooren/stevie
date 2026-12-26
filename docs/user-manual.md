# Stevie User Manual

**Stevie** is a source code editor for the Texas Instruments TI-99/4A, built
around 80-column text on an F18a or PICO9918 video processor. It ships as a
128 KB bank-switched cartridge image, which leaves nearly all of the console's
RAM available to the file you are editing. The editor buffer and its line index
live in SAMS expansion memory rather than CPU RAM, so Stevie handles very large
files — on the order of 65 000 indexable lines — without you having to think
about memory management.

This manual describes version **2.2.13**.

- [Requirements](#requirements)
- [Starting up](#starting-up)
- [The editor screen](#the-editor-screen)
- [Basic editing](#basic-editing)
- [Menus](#menus)
- [Searching and replacing](#searching-and-replacing)
- [Moving around](#moving-around)
- [Working with files](#working-with-files)
- [Blocks and the clipboard](#blocks-and-the-clipboard)
- [Display and options](#display-and-options)
- [The settings file](#the-settings-file)
- [TI BASIC](#ti-basic)
- [Keyboard reference](#keyboard-reference)
- [Tips and troubleshooting](#tips-and-troubleshooting)

Throughout this manual:

- **FCTN** means the function key on the TI-99 keyboard (the key labelled
  `FCTN` near the top right). `FCTN S` means "hold FCTN and press S".
- **`^X`** means "hold CONTROL and press X". The two notations are equivalent:
  `^S` and `CTRL S` are the same key.
- A key shown in `caps` is pressed on its own; a menu choice shown in *bold*
  is selected by typing its first letter.

## Requirements

| | |
|---|---|
| Console | TI-99/4A, or the classic99 / js99er emulators |
| Video | An F18a or PICO9918 VDP upgrade (80-column text). Stevie refuses to run on a plain TMS9918. |
| Memory | At least 1 MB of SAMS expansion |
| Storage | A disk interface: TIPI, DS/DD disk controller (DSK1-9), SCS small-computer interface, or IDE |
| Cartridge | A FinalGROM99 (or similar) to run the cartridge image on real hardware |

Stevie is offered in four screen formats, chosen by the cartridge image you
load:

| Image | Format | Video |
|---|---|---|
| `stevie24_8.bin` | 24 rows × 80 columns | F18a / PICO9918 |
| `stevie30_8.bin` | 30 rows × 80 columns | F18a / PICO9918 |
| `stevie48_8.bin` | 48 rows × 80 columns | PICO9918 |
| `stevie60_8.bin` | 60 rows × 80 columns | F18a |

## Starting up

Load the Stevie cartridge image (for example into a FinalGROM99) and start the
console. After the console title screen, the cartridge menu appears; choose the
**STEVIE** entry — its name carries the version and the screen format, for
example `STEVIE 2.2.13-30` (usually by typing its number, or by pressing SPACE
on it). Stevie clears the screen, initialises, and drops you into the editor
with an empty buffer:

![The Stevie editor with an empty buffer](images/manual/01-editor-empty.png)

The top line reads `[New file]` until you load or save a file. The editor is
ready for typing immediately — there is no mode to switch into.

## The editor screen

The screen is divided into four regions:

- **Top line** — the name of the file being edited (or `[New file]`), and the
  line count or position at the right. During a load or save it shows progress
  instead.
- **Editing area** — up to 80 columns of text, in the font and colour scheme
  you have chosen.
- **Status line** — directly below the text: the help hints on the left
  (`F9-Menu`, `^H-Help`), the editing mode (`INS` or `OVR`), a lock icon when
  the file is read-only, and the cursor position as `line:column`.
- **Bottom help line** — context-sensitive key hints for whatever pane has
  focus.

![The editor with a few lines typed](images/manual/02-editor-text.png)

## Basic editing

Type away and characters appear at the cursor. Stevie starts in **insert**
mode (`INS`): typing pushes existing text to the right. Press **FCTN .** (the
period key) to toggle **overwrite** mode (`OVR`), where typing replaces the
character under the cursor. The status line always shows which mode you are in.

**Auto-Insert** is on by default: at the end of a line, pressing ENTER opens a
new line instead of overwriting. You can turn it off in the Options menu (it
is also the `AUTOINSERT` setting — see [The settings
file](#the-settings-file)).

### Cursor movement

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
| FCTN 7 / `^7` | Next / previous tab stop |

### Deleting and inserting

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

## Menus

Press **F9** to open the **Main Menu**. It is the gateway to everything else.
Press **F9** to close it. **SPACE** instead opens the list of open buffers
(see [Several files at once](#several-files-at-once)).

![The Main Menu](images/manual/03-main-menu.png)

The Main Menu offers:

| Choice | Opens |
|---|---|
| **F**ile | File operations: New, Open, Save, Insert/Append, Delete, Print, Run, Cat, Hist/Favs |
| **B**asic | TI BASIC session controls |
| **C**art | Cartridge type / FinalGROM options |
| **S**hortcuts | The toggle panel (see below) |
| **O**ptions | Configuration: Auto-Insert, Clipboard, Clock, Font, Line-Length, Save settings |
| **H**elp | The help screens |
| **L**ock / **U**nlock | Make the editor read-only, or unlock it |
| **Q**uit | Leave Stevie |

Select a choice by typing its first letter. Sub-menus work the same way; F9
backs out one level.

### The Shortcuts menu

The **Shortcuts** menu (Main Menu → **S**, or **`^/`** in the editor) is a
one-key toggle panel for the things you switch often:

![The Shortcuts menu](images/manual/04-shortcuts.png)

| Choice | Toggles |
|---|---|
| **C**olors | Cycle the colour scheme (same as `^Z`) |
| **F**ind / **R**eplace | Open the Find or Replace dialog |
| **G**oto | Open the Goto-line dialog |
| **U** | Show or hide the column ruler |
| **T** | Show or hide the line-number gutter |
| **M1** / **M2** | Set the block start / end marker |

Each entry is marked with the letter that triggers it. Pressing the letter
toggles the option and closes the menu. The markers are not always the first
letter of the label: **R** already opens Replace, so the ruler is marked with its
**U**, and **G** and **U** are taken, so the gutter is marked with the **T** of
"Gutter".

### The File menu

Main Menu → **F** opens the File menu:

![The File menu](images/manual/12-file-menu.png)

It gathers the file operations that are also available as control keys: New,
Open, Save, Buffers, Insert/Append, Delete, Print, Run, Cat and Hist/Favs —
H opens the file history, F the favorites list and B the list of buffers that
are open at the same time.

## Searching and replacing

### Find

Press **`^F`** to open the Find dialog. Type your search string and press
ENTER; Stevie scans the whole buffer and builds a match index.

![The Find dialog](images/manual/06-find.png)

- **`^,`** — go to the previous match
- **`^.`** — go to the next match
- **`^C`** — toggle case sensitivity (the dialog hint shows `^C Case`)

### Replace

Press **`^R`** to open the Replace dialog. It reuses the same match index, so
you can replace matches one at a time or all at once:

![The Replace dialog](images/manual/07-replace.png)

The prompt that walks the matches answers with:

- **`^R`** (or ENTER) — replace the current match and move to the next
- **`^N`** — skip the current match
- **`^A`** — replace the current match and all that follow
- **F9** — leave the walk; **`^C`** toggles case sensitivity here too

Replace honours the marked block range (see
[Blocks](#blocks-and-the-clipboard)), so you can limit a replace-all to a
region of the file.

## Moving around

### Goto line

Press **`^G`** to open the Goto dialog, type a line number (or `0` for the end
of the file), and press ENTER.

![The Goto dialog](images/manual/08-goto.png)

### Horizontal scroll

When a line is wider than the screen, slide the view window with:

- **FCTN 5** — scroll the window right
- **`^5`** — scroll the window left

This is how you reach columns beyond column 80.

### Tabs

**FCTN 7** moves to the next tab stop, **`^7`** to the previous one. Tab stops
are shown when the ruler is on (see [Display](#display-and-options)).

## Working with files

Stevie reads and writes DV80 text files. The line-termination character
(CR, CR/LF, or none) is configurable per file and in the settings.

### Open

Press **`^O`** (or File menu → Open). Type the device and filename — for
example `DSK1.MYFILE` — and press ENTER. The last character of a device name
must be a period.

![The Open file dialog](images/manual/09-open.png)

Press **`^K`** to flag or unflag the selected file or directory as a favorite
(see [Favorites](#favorites)).

### Several files at once

Opening another file does not throw the first one away: Stevie keeps up to
**FILES** buffers in memory side by side (settings key `FILES`, 1 - 10), each
with its own text, its own cursor position and its own unsaved changes.
**B** in the File menu — or **SPACE** on the Main Menu — opens the buffer
list:

![The Open buffers list](images/manual/19-buffers.png)

ENTER switches to the highlighted buffer, the number keys 1 - 0 jump straight
to it, F6 closes it (Stevie asks first when it has unsaved changes) and F9
backs out. Switching never asks to save: a dirty buffer simply waits for you,
and **FCTN M** saves every dirty buffer in one go (see the quit dialog below).
Opening past the FILES limit is refused with *Too many files.* rather than
eating into memory something else owns.

### Save

Press **`^S`** (or File menu → Save) to write the buffer to a file.

![The Save file dialog](images/manual/10-save.png)

**F6** toggles the line-termination character for the save (the dialog hint
shows the current state). If the buffer has unsaved changes and you try to
leave, Stevie asks: **F6** or **SPACE** to proceed anyway, **ENTER** to save
first.

### Insert and append

- **`^I`** — insert a file at the cursor line
- **`^A`** — append a file to the end of the buffer

### The catalog browser

The catalog (File menu → Cat, or **`^O`** → catalog navigation) browses
devices and directories:

![The Catalog browser listing DSK1](images/manual/11-catalog.png)

| Key | Action |
|---|---|
| FCTN E / X | Up / down |
| `^E` / `^X` | Previous / next page |
| `^S` / `^D` | Previous / next column |
| SPACE | Parent directory |
| `^V` | File preview on / off |
| `^K` | Flag or unflag the selected file or directory (in the Open dialog) |
| `^0` | TIPI |
| `^1`-`^9` | DSK1 - DSK9 |
| `^A`-`^C` | SCS1 - SCS3 |
| `^I`-`^G` | IDE1 - IDE3 |

The header shows the volume name, file count and free/used space. Selecting a
file copies its path into the input line, so you can edit it before opening.

**`^V`** swaps the browser for a single-column list with a preview pane on
the right: the selected DIS/VAR or DIS/FIX 80 file's first lines appear there
and follow the cursor as you move up and down. Any other file type gets a
*No preview available* hint. The preview is read in the background, so moving
through the catalog stays quick, and `^S`/`^D` column jumps stand still while
the preview is on. **Options → Save settings** stores the mode as the
`PREVIEW` setting, so the browser can open with the preview already on.

![The catalog browser with the file preview on](images/manual/16-preview.png)

### File history

Stevie remembers the ten most recent files you loaded or saved. Press **`^Y`**
(or File menu → History) to pick from the list:

![The file history dialog](images/manual/14-history.png)

| Key | Action |
|---|---|
| FCTN E / X | Select previous / next |
| ENTER | Open the selected file |
| FCTN 1 | Drop the selected file from the list |

If the editor buffer has unsaved changes, Stevie asks before the picker opens
(the *Unsaved changes* guard — see
[Tips and troubleshooting](#tips-and-troubleshooting)).

The history is kept in `DSK1.STEVHIST` and read back at startup, so the list
grows across sessions. The `HISTFILE` setting stores it elsewhere.

With `RESUME = ON` in the settings file, Stevie opens the most recent file of
the list automatically at startup — the option is off by default, and does
nothing while `HISTORY` is off. Hold the space bar down while Stevie boots to
skip it and start with an empty editor.

### Favorites

Files and directories you flag yourself are kept in a favorites list. In the
Open dialog, **`^K`** flags or unflags the selected file or directory — the
dialog reports *Added to favorites*, *Favorite removed* or *Favorite list
full* on the top line. **`FCTN-Y`** in the editor, or menu **File → Hist/Favs** (F),
opens the picker:

![The Favorites picker](images/manual/15-favorites.png)

| Key | Action |
|---|---|
| FCTN E / X | Select previous / next |
| ENTER | Open the highlighted path |
| FCTN 1 | Remove the selected entry |
| F9 | Back |

The highlighted path is copied into the input line, so you can edit it before
opening; a path that ends with a period is a directory, and ENTER enters it —
the catalog is shown in the Open dialog, so its keys browse the directory from
there.
An empty list says *No favorites yet - flag one with ^K in the Open dialog*.

The picker raises the same *Unsaved changes* guard before it opens as the Open
dialog does, so ENTER can not silently discard a dirty buffer.

The list holds up to 20 paths of up to 60 characters and is mirrored in
`DSK1.STEVFAVS`, read back at startup. Blank lines and remarks (a line that
starts with a hash sign) are skipped and blanks around a path are trimmed, so
the file survives hand editing; the case of a path is kept as written. Unlike
the history, nothing is recorded automatically — only **`^K`** or the
picker's **F1** changes the list, and the list is read even when no settings
file exists. The `FAVORITES` setting stores the file elsewhere; menu
**Options → Save settings** writes it back.

### Print and run

- **`^P`** — print the file (or the marked block) to any device
- **`^J`** — load and run a program image (EA5)

During any long operation, press **FCTN-4** to abort it — this is the
console's BREAK key, and Stevie reports *File operation aborted by user
(break)*. (FCTN-4 is the page-down key during ordinary editing; it acts as
BREAK only while a file operation is running.) Failures report the DSR status
code so you can tell what went wrong.

## Blocks and the clipboard

You can mark a range of lines and operate on it as a block.

1. Move the cursor to the start of the range and press **`^SPACE`**. Stevie
   puts marker **M1** on that line — and **M2** with it, so the marked range
   starts out as a single line:

   ![Marker M1 placed on line 3](images/manual/17-block-m1.png)

2. Move to the end of the range and press **`^SPACE`** again to set marker
   **M2** there. The lines between the markers invert, the top line shows
   `M1=` and `M2=` with their line numbers, and the help line at the bottom
   lists the block actions — copy, move, delete, save, print and the three
   clipboards:

   ![The marked range with the block actions on the help line](images/manual/18-block-marked.png)

With a range marked:

| Key | Action |
|---|---|
| `^C` | Copy the block (to the line clipboard) |
| `^M` | Move the block |
| `^D` | Delete the block |
| `^S` | Save the block to a file |
| `^1`-`^3` | Copy the block to clipboard 1, 2 or 3 |

The three file-backed clipboards let you stash blocks in files and bring them
back later with **`^C`** (Copy clipboard to line). Copy and move refuse a
destination inside the marked range, so you cannot accidentally destroy the
block you are working on.

## Display and options

Press **F9** then **O** to open the Options menu:

![The Options menu](images/manual/13-options.png)

| Choice | What it does |
|---|---|
| **A**uto-Insert | ENTER opens a new line at end-of-line instead of overwriting |
| **C**lipboard | Configure the clipboard device and filename prefix |
| **C**lock | Show a clock (needs a PI.CLOCK device) |
| **F**ont | Choose between the two fonts |
| **L**ine-Length | Show the length of the current line in the status line |
| **S**ave settings | Write the current options to `DSK1.STEVCFG` |

### The ruler

With the ruler on, a column ruler appears above the text showing tab stops and
column positions — handy for aligned columns and wide tables:

![The editor with the ruler on](images/manual/05-ruler.png)

Toggle it from the Shortcuts menu (the **U** marker) or with the `RULER` setting.

### The line-number gutter

With the gutter on, a line number appears at the left of every row and the text
starts a few columns further right:

```
    1 THIS IS THE FIRST LINE
    2 AND THIS IS THE SECOND
    3
```

The numbers follow the view window, so they stay correct as you scroll through a
long file, and empty rows are numbered too. Rows below the end of the file carry
no number.

Toggle it with **`^N`** in the editor, from the Shortcuts menu (the **T** marker),
or with the `LINENUM` setting. Turning it on or off does not change the text:
the numbers sit beside the file, they are not part of it, and a file saved with
the gutter on is byte-for-byte the file you would have saved with it off.

### Colour schemes and font

Press **`^Z`** to cycle through the twelve colour schemes. The current scheme
number is what the `COLORSCHEME` setting stores. The font (of two) is chosen in
the Options menu. Colours come from F18a position attributes, so each character
can have its own foreground and background.

## The settings file

Stevie remembers your options across reboots through a settings file,
`DSK1.STEVCFG` (a DIS/VAR 80 file). Menu **Options → Save settings** writes
it; Stevie reads it back from DSK1 at startup.

The file is plain text, one option per line:

```
KEY = VALUE  # remark
```

Blank lines, unknown keys and out-of-range values are skipped, so a hand-edited
file never blocks the editor. An option whose value is a device or filename
gets a blank line, with its remark above the key instead.

| Key | Remark | Values |
|---|---|---|
| `AUTOINSERT` | Open a new line on ENTER | ON / OFF |
| `RULER` | Show tab positions above the cursor | ON / OFF |
| `LINENUM` | Show line numbers in the editor | ON / OFF |
| `CLOCK` | Show a clock (needs a PI.CLOCK device) | ON / OFF |
| `LINELEN` | Show length of the current line | ON / OFF |
| `AUTOUNPACK` | Uncrunch a TI BASIC program when returning | ON / OFF |
| `AUTOLOCK` | Lock the editor after a file is loaded | ON / OFF |
| `FONT` | Font | 1 - 2 |
| `COLORSCHEME` | Colour scheme (same number as `^Z` shows) | 1 - 12 |
| `LINETERM` | ASCII code of the line terminator, or OFF | e.g. 13, OFF |
| `DEVICE` | Default device in file dialogs | e.g. DSK1. |
| `CLIPBOARD` | Device and filename prefix of the clipboard | e.g. DSK1.CLP |
| `PRINTER` | Device or filename used when printing | e.g. TIPI..P |
| `HISTORY` | Remember the last 10 files loaded or saved | ON / OFF |
| `HISTFILE` | File that holds the history | default DSK1.STEVHIST |
| `RESUME` | Open the most recent file at startup (needs HISTORY) | ON / OFF |
| `PREVIEW` | Show a file preview in the catalog browser | ON / OFF |
| `FILES` | How many files may stay open at once | 1 - 10 |
| `FAVORITES` | File that holds the favorites list | default DSK1.STEVFAVS |
| `FAVORITES` | File that holds the favorites | default DSK1.STEVFAVS |

For example, to always show the ruler and the clock, and to lock files when
they load:

```
RULER    = ON   # show tab positions above the cursor
CLOCK    = ON   # needs a PI.CLOCK device
AUTOLOCK = ON   # lock the editor after a file is loaded
```

## TI BASIC

Stevie has three TI BASIC sessions, reachable with **FCTN 0**. You can
uncrunch a session's program into the editor at the cursor (press **SPACE**,
or automatically on return when Auto-Unpack is on), and type `END` to go back.
Tokenised programs are decoded through the full token table, so what you see in
the editor is readable source rather than tokens.

The **B**asic menu and the `^0` TI BASIC submenu control the sessions.

## Keyboard reference

The complete reference, grouped by context. (This mirrors Stevie's built-in
help, reached with **F9** → Help.)

### Editor — cursor and view

| Key | Action |
|---|---|
| FCTN S / D / E / X | Left, Right, Up, Down |
| FCTN H / L | Home, End of line |
| FCTN J / K | Previous word, Next word |
| FCTN 4 / `^X` | Page down |
| FCTN 6 / `^E` | Page up |
| FCTN V / `^V` | Screen top / File top |
| FCTN B / `^B` | Screen bottom / File bottom |
| FCTN 5 | Move view window right |
| `^5` | Move view window left |
| FCTN 7 / `^7` | Next / previous tab |
| `^G` | Goto line |
| `^,` / `^.` | Goto previous / next match |
| `^N` | Show or hide the line-number gutter |

### Editor — file operations

| Key | Action |
|---|---|
| `^O` | Open file |
| `^S` | Save file |
| `^I` | Insert file at line |
| `^A` | Append file |
| `^P` | Print file |
| `^J` | Run program image (EA5) |
| `^Y` | File history |
| FCTN Y | Favorites |
| `^C` | Copy clipboard to line |

### Editor — editing

| Key | Action |
|---|---|
| FCTN 1 | Delete character |
| FCTN 2 | Insert character |
| FCTN 3 | Delete line |
| FCTN 8 | Insert line |
| `^L` | Delete end of line |
| FCTN . | Toggle Insert / Overwrite |
| `^U` | Unlock editor (when a file is locked) |

### Block mode

| Key | Action |
|---|---|
| `^SPACE` | Set M1 / M2 marker |
| `^C` | Copy block |
| `^M` | Move block |
| `^D` | Delete block |
| `^S` | Save block to file |
| `^1` - `^3` | Copy block to clipboard 1 - 3 |

### File picker (catalog)

| Key | Action |
|---|---|
| FCTN E / X | Up / Down |
| `^E` / `^X` | Previous / next page |
| `^S` / `^D` | Previous / next column |
| SPACE | Parent directory |
| `^K` | Flag or unflag the selected file or directory |
| `^0` - `^9` | Catalog TIPI / DSK1 - DSK9 |
| `^A` - `^C` | Catalog SCS1 - SCS3 |
| `^I` - `^G` | Catalog IDE1 - IDE3 |

### Dialogs and menus

| Key | Action |
|---|---|
| F9 | Back / close menu (in dialogs: Back) |
| SPACE | Close menu |
| F3 | Clear (the dialog's input line) |
| ENTER | Accept / confirm |
| `^C` | Toggle case sensitivity (Find / Replace) |
| F6 | Toggle line termination (Save); proceed (unsaved-changes guard) |

### Everything else

| Key | Action |
|---|---|
| `^Q` (FCTN +) | Quit |
| `^H` | Help screens |
| FCTN 0 | TI BASIC session |
| `^0` | TI BASIC submenu |
| `^Z` | Cycle colour schemes |
| F9 → Help | The help screens |

## Tips and troubleshooting

**The editor will not let me type.** A loaded file may be read-only — either
because you locked it, or because `AUTOLOCK` is on. The lock icon in the status
line and a message on the top line say why. Menu **Unlock** (or **`^U`**)
restores editing.

**I have unsaved changes.** When you try to leave, load another file, or open
the history or favorites picker, Stevie warns you. Press ENTER to save first,
or F6 / SPACE to discard and proceed.

**A file operation failed.** Stevie reports the DSR status code in the message
pane. The code tells you whether the problem was the device, the file, or the
operation (for example "bad open" usually means the device or filename is
wrong). See `docs/devs/file-io-diagnostics.md` for the full table.

**A long operation is stuck.** Press FCTN-4 (BREAK) to abort it.

**The screen is garbled or Stevie refuses to run.** Stevie needs an F18a or
PICO9918 VDP. On a plain TMS9918 it will not start. If the machine crashes, a
banner reports the ROM bank that was active — note it down when reporting a
problem.

**My settings did not stick.** Options are saved to `DSK1.STEVCFG` only when
you choose Options → Save settings, and are read back from DSK1 at startup.
Make sure you saved, and that DSK1 is the drive you expect at power-up.

---

*Stevie is free software, licensed under the GPLv3 or later. This manual
describes version 2.2.13.*