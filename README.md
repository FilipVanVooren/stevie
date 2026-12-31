# Stevie

A source code editor for the Texas Instruments TI-99/4A, written in TMS9900 assembly and
built around 80-column text on an F18a or PICO9918 VDP. It ships as a 128 KB bank-switched
cartridge (16 banks), so nearly all RAM is available to the file you are editing.

Version 2.4.7 · GPLv3 · [User manual](./docs/user-manual.md) · [Issues](https://github.com/FilipVanVooren/stevie/issues)

## Features

**Editing** — Insert and overwrite modes, with Auto-Insert so ENTER opens a new line instead of
overwriting at end of line. Character and line operations, word and page navigation, horizontal
scroll, tab stops, goto line (`^g`), line numbers in a left gutter (`N` in the Shortcuts menu,
kept as `LINENUM` in the settings file), read-only lock, unsaved-changes guard. Two-speed key
autorepeat: cursor motion is fast, catalog browsing repeats gently enough to stop on one entry.

**Blocks** — `^SPACE` sets M1/M2 markers; copy, move, delete, save, print and clipboard copy act
on the marked range. Copy and move refuse a destination inside it.

**Search** — Find scans the whole buffer into a match index; `^,` and `^.` walk the matches.
Results stay with their buffer across buffer switches.
`^C` toggles case sensitivity in Find and Replace. Replace (`^R`) reuses the same match index
and the M1/M2 range: replace one match, skip it, or replace all that follow.

**Files** — Load, save, insert and append DV80 text, with a configurable line-termination
character. Print a file or block to any device. Catalog browser with columns and pages, device
shortcuts on the command line (`^0` TIPI, `^1`–`^9` DSK, `^a`–`^c` SCS, `^i`/`^f`/`^g` IDE),
three file-backed clipboards, load and run EA5 images. Flag files and directories as favorites:
**`^K`** in the Open dialog flags or unflags the selected path, and **`FCTN-Y`** in the editor, or
menu **File → Recent/Favorites** (F), opens the list (FCTN E/X to choose, ENTER to open, FCTN/1 to drop
an entry) — up to 20 paths of up to 60
characters, mirrored in `DSK1.STEVFAVS` and read back at startup, with `FAVORITES` storing it
elsewhere. Break aborts a long operation; failures report the DSR status code.

**Options** — Auto-Insert, ruler, colour scheme, font, line termination and default devices are
menu choices that survive a reboot: menu **Options → Save settings** writes `DSK1.STEVCFG`
(DIS/VAR 80) and Stevie reads it back from DSK1 at startup. One option per line as
`KEY = VALUE  # remark`, padded so every remark starts in the same column; an option whose value
is a device or filename gets a blank line and its remark above its key instead, the remark
starting in column 1 and its key keeping a single blank (`DEVICE = DSK1.`).
Blank lines, unknown keys and values out of range are skipped, so a hand-edited file never blocks
the editor.
`AUTOLOCK = ON` locks every file that is loaded against accidental changes (off by default). The
locked icon in the status line and the message on the top line say why typing does nothing, and
menu **Unlock** (`^u`) restores editing.

**Recent files** — on by default, Stevie keeps the ten most recent files you loaded or saved, and
rewrites `DSK1.STEVHIST` (one device and filename per line, most recent first) after each of
those operations. `HISTFILE = DSK2.OLDSTUFF` stores it elsewhere. Re-opening a file moves it to
the front instead of listing it twice; the file is read back at startup, so the list grows
across sessions. `^Y` in the editor, or menu **File → Recent/Favorites** (E), picks from that list: one path
per line, `^E`/`^X` to choose, ENTER to open, FCTN/1 to drop the selected file from the list —
the picker carries no input field of its own; ENTER opens the highlighted path. `RESUME = ON` opens the
most recent file of the list automatically at startup (off by default, and only while history is
tracked); hold the space bar down while Stevie boots to skip it.

**TI-Basic** — Three sessions reachable with `fctn 0`. Uncrunch a session's program into the
editor at the cursor (`SPACE`, or automatically on return with Auto-Unpack), and type `END` to go
back. Tokenized programs are decoded through the full token table.

**Display** — 24×80 and 30×80 on F18a or PICO9918, 60×80 on PICO9918. Per-character
color from F18a position attributes, switchable color schemes (`^z`), selectable fonts, column
ruler, and a clock when a `PI.CLOCK` device is present.

**Scale** — Editor buffer and line index live in SAMS pages rather than CPU RAM: about 65 000
indexable lines, copy-on-write storage, buffer growing across every free page. A crash banner
reports the ROM bank that was active.

## Requirements

TI-99/4A, or classic99 / js99er, with an F18a or PICO9918 VDP and at least 1 MB of SAMS memory.
FinalGROM99 cartridge for running Stevie cartridge image on the TI-99/4a.

## Build

    build/build.sh                        # default 30x80 image -> build/bin/stevie30_8.bin
    build/build.sh 2480 3080 4880 6080
    build/buildrpk.sh 3080                # cartridge image + RPK package
    tests/run.sh                          # assemble, then test on an emulated console

You need Docker with an `easyxdt99` image (or `xas99.py` on `$PATH`), `python3`, and Spectra2.
Details: [docs/devs/building.md](./docs/devs/building.md).

## Layout

    src/        TMS9900 sources: one main file per ROM bank, plus modules/, macros/, assets/
    build/      build scripts, Python tools, vector registry, outputs
    tests/      behaviour tests: the cartridge image booted in an emulated TI-99/4A (js99er)
    docs/devs/  developer documentation

Start with [docs/devs/code-map.md](./docs/devs/code-map.md): how the banks fit together, module
naming, calling across banks, and what a change usually touches.

| Document | About |
| --- | --- |
| [building.md](./docs/devs/building.md) | Toolchain, entry points, trampoline tooling, definition of done |
| [code-map.md](./docs/devs/code-map.md) | Architecture, conventions, where to start |
| [function-bank-overview.md](./docs/devs/function-bank-overview.md) | Which routine lives in which bank, headroom playbook |
| [memory-map.md](./docs/devs/memory-map.md) | CPU-side RAM layout and struct ownership |
| [sams.md](./docs/devs/sams.md) | SAMS page usage per mode |
| [function-table.md](./docs/devs/function-table.md) | Per-function banks, registers, parameters, calls |
| [file-io-diagnostics.md](./docs/devs/file-io-diagnostics.md) | Disk status codes, record lengths and the "I/O error code:" message |

## Atariage threads

Discussions regarding Stevie mainly take place on Atariage

- Development of Stevie: https://forums.atariage.com/topic/286304-stevie-development-thread/
- Release announcements and general questions: https://forums.atariage.com/topic/316847-stevie-v1910-released/#comment-4746341

## License

Copyright © 2018-2026 Filip van Vooren. Licensed under GPLv3 or later; see
[COPYING.md](./COPYING.md). This program comes with ABSOLUTELY NO WARRANTY.
