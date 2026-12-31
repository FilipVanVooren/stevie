# Memory map

Stevie requires at minimum a 1 MB SAMS expansion to run.

## CPU RAM (32K address space)

The following table reflects the CPU-side RAM layout derived from `equ.asm`.  
Sizes are approximate where structures contain many small fields; see `equ.asm`
for exact offsets and field names.

| Address    |  SAMS  | Size | Purpose                                         |
|------------|--------|------|-------------------------------------------------|
| >2000-2fff |  #00   | 4096 | Resident spectra2 and Stevie modules            |
|------------|--------|------|-------------------------------------------------|
| >3000-3fff |  #01   | 4096 | Resident spectra2 and Stevie modules            |
|------------|--------|------|-------------------------------------------------|
| >a000-a0ff |  #04   |  256 | Stevie core 1 RAM                               |
|            |        |      | >a006-a016 : parm1..parm9 (input parameters)    |
|            |        |      | >a018-a024 : outparm1..outparm7 (output params) |
|            |        |      | >a026-a02b : keyboard flags / keycodes          |
|            |        |      | >a02c-a031 : unpacked/packed uint16 workbuffers |
|            |        |      | >a034      : trampoline vector                  |
|            |        |      | >a036-a043 : keyboard autorepeat state          |
|            |        |      | >a044      : `cfg.keepcase` keep value case     |
|            |        |      | (the history reader keeps paths as written)    |
|            |        |      | >a048      : `tv.fontidx` current font (base 1) |
|            |        |      | >a04a-a063 : free / temporary workspace         |
|            |        |      | >a064-a0b3 : timers (80 bytes)                  |
|            |        |      | >a0b4-a0d3 : TI-Basic session management area   |
|            |        |      | >a0d4-a0f9 : TI-Basic temporary/free area       |
| >a100-a1ff |  #04   |  256 | Stevie core 2 RAM                               |
|            |        |      | >a100-xxxx : RAM workbuffer                     | 
| >a200-a2ff |  #04   |  256 | Shared Stevie editor structure (`tv.struct`)    |
|            |        |      | `tv.sams.*`, color scheme, cursor, pane focus,  |
|            |        |      | pointers to font, error msg, device path, ...   |
| >a300-a3ff |  #04   |  256 | Frame buffer structure (`fb.struct`)            |
|            |        |      | framebuffer pointers, current row/col, ruler,   |
|            |        |      | colorize flags, cursor toggle, dirty flags, ... |
| >a400-a4ff |  #04   |  256 | File handle structures (`fh.struct`)            |
|            |        |      | `dsrlnk` workspace, PAB pointers, I/O status,   |
|            |        |      | file memory buffer, callbacks, EA5 trans. state |
| >a500-a5ff |  #04   |  256 | Editor buffer structure (`edb.struct`)          |
|            |        |      | buffer pointers, index ptr, lines count,        |
|            |        |      | insert/autoinsert flags, block marks, filename, |
|            |        |      | search state, lock and autolock flags           |
| >a600-a6ff |  #04   |  256 | Index structure (`idx.struct`)                  |
|            |        |      | >a600 : `idx.sams.page` current SAMS page       |
|            |        |      | >a602 : `idx.sams.lopage` first index page      |
|            |        |      | >a604 : `idx.sams.hipage` highest page ever     |
|            |        |      |        activated by `_idx.samspage.get`         |
|            |        |      | >a606 : `idx.booted` full-clear magic (>1234)   |
|            |        |      | >a608 : SAMS page pool (`sams.pool.edb`) -      |
|            |        |      |        byte-per-page free-bitmap allocator:     |
|            |        |      |        >a608 `free.cnt`, >a60a 211-byte         |
|            |        |      |        bitmap (pool pages >20->f2),             |
|            |        |      |        >a6dd pad, >a6de `edb.block.end`,        |
|            |        |      |        >a6e0 `idx.run.end` - see                |
|            |        |      |        [sams.md](sams.md) *SAMS page pool*      |
|            |        |      | >a6e2 : `idx.free` end of used idx-page memory  |
| >a700-a7ff |  #04   |  256 | Command buffer structure (`cmdb.struct`)        |
|            |        |      | history buffer pointer, pane sizing, dialog ids,|
|            |        |      | current command buffer and pane header buffers  |
| >a800-a8ff |  #04   |  256 | Stevie value stack (SP2 stack pointer R9)       |
|            |        |      | Stack grows down from >a8ff towards >a800       |
| >a900-a9ff |  #04   |  256 | Settings file structures (`cfg.struct`)         |
|            |        |      | work line (80 chars) + key/value pointers,      |
|            |        |      | walk state of the settings table, file name to  |
|            |        |      | open, history read/record state                 |
| >aa00-aceb |  #04   |  748 | File history (`cfg.hist.struct`)                |
|            |        |      | enabled flag, entry count, history file name,   |
|            |        |      | path being recorded, ten paths (most recent     |
|            |        |      | first) as length-prefixed strings               |
| >acec-ad9f |  #04   |  180 | Replace/search string buffers (`edb.rpl.*`,     |
|            |        |      | `edb.srch.stru/case/cmpptr`)                    |
| >ada0-adff |  #04   |   96 | FREE - RESUME flag (`cfg.hist.resume`) at       |
|            |        |      | >ada0, history write-pending flag               |
|            |        |      | (`cfg.hist.pending`) at >ada2                   |
| >ae00-aeff |  #04   |  256 | Paged-out scratchpad memory (maps >8300-83ff)   |
| >af00-afff |  #04   |  256 | Far-jump / cartridge bankswitch trampoline stack|
|------------|--------|------|-------------------------------------------------|
| >b000-bfff |  #02   | 4096 | Dialogs (Text, Positions, Key markers, Colors)  |
| >b000-bfff | #10-1f | 4096 | Index / bankswitched pages (EA5 image, index)   |
|------------|--------|------|-------------------------------------------------|
| >c000-cfff | #30-xx | 4096 | Editor buffer pages (bankswitched via SAMS)     |
|------------|--------|------|-------------------------------------------------|
| >d000-dfff |  #05   | 4096 | Frame buffer area and uncrunch space            |
|            |        |      | >d000-dfff : framebuffer                        |
|            |        |      | >d960-dcff : uncrunch area for TI-Basic lines   |
|------------|--------|------|-------------------------------------------------|
| >e000-efff |  #06   | 4096 | Frame buffer / file catalog / command buffers   |
|            |        |      | catalog and filename lists starting at >e220    |
|------------|--------|------|-------------------------------------------------|
| >f000-ffff |  #07   | 4096 | Heap, strings, search indices and misc          |
|            |        |      | >f000-f0ff : heap & strings (heap.top = >f700)  |
|            |        |      | >f100-f4ff : search results index (rows)        |
|            |        |      | >f500-f6ff : search results index (cols)        |
|            |        |      | >f900-f9ff : command history buffer             |
|            |        |      | >fa00-ff21 : favorites list (`cfg.fav.struct`)  |
|            |        |      |              count (>fa00), file name (62),     |
|            |        |      |              20 paths of 62 bytes (>fa40),      |
|            |        |      |              list walk state (>ff18-ff1f),      |
|            |        |      |              write-pending flag (>ff20-ff21),   |
|            |        |      |              1314 bytes total                   |
|            |        |      | >ff22-ff7b : file preview (`pv.*`)              |
|            |        |      |              mode flag (>ff22), pending flag    |
|            |        |      |              (>ff24), snapshot index (>ff26),   |
|            |        |      |              render row (>ff28), record buffer  |
|            |        |      |              (>ff2a, 82 bytes), 90 bytes total  |
|            |        |      | >ff7c-ffff : free (132 bytes)                   |
|------------|--------|------|-------------------------------------------------|

### rambuf scratch space (>a100)

`rambuf` (`equ core2.top`, >a100-a1ff) is Stevie's shared 256-byte scratch
buffer. Unlike the structures around it, it has **no standing owner**: many
modules keep temporaries here at offsets chosen per routine, and the set of
users shifts as the code changes. What makes it safe to reason about is a
short list of clobber contracts and one nesting rule:

| Bytes      | Clobbered by / meaning                                              |
|------------|---------------------------------------------------------------------|
| `+0 .. +4` | `mknum`: the 5 digit bytes of the buffer it is given (Stevie passes `rambuf`); destroys tmp0-tmp4 |
| `+5 ..`    | `trimnum`: a length-padded string written from index 5 of its buffer; destroys tmp0-tmp3 |
| elsewhere  | routine-local temporaries; no standing owner                        |

A routine that holds live state across a `mknum` or `trimnum` call must keep
it clear of those bytes - park it at `rambuf+8` or above; the line-number
gutter (`fb.linenum.asm`) does exactly this, keeping its row-dump loop state
at `+8..+14`, above `mknum`'s digit area. A module that holds rambuf state
across a call documents the offsets in a `* Memory usage` header comment -
see `edb.line.pack.fb.asm` (`rambuf` = saved `@fb.column`, `+2` = saved row
start, `+4` = saved row length).

`rambuf` does **not** survive a nested call: `.pushregs` saves tmp0-tmpN and
r11 only, never rambuf, and a callee is free to reuse any offset. State that
must survive a call belongs on the stack, or at offsets the callee is known
not to touch.

To audit the current users:

    grep -rn "rambuf" src/modules/

### Memory layout when activating the index

The index contains the mapping between editor buffer line numbers and 
actual line content. The index is activated when inserting or removing lines, 
or when searching.

While the index reorg shifts slots, it maps up to five consecutive index
pages into >b000->ffff per chunk (`sams.idx.reorg.asm`, bank 6). The window
is anchored at the chunk's base page, so the pages shift up with the chunk:
the table below shows the window anchored at the index base page (#20); a
chunk anchored one page higher maps #21->#25 instead. See
[sams.md](sams.md) *Index reorganisation* for the chunking details.

Note: Other memory ranges are the same as the regular memory map.
For how the SAMS page pool behind these windows hands pages to open
files, see [buffer-memory.md](buffer-memory.md).

| Address    |  SAMS  | Size | Purpose                                         |
|------------|--------|------|-------------------------------------------------|
| >b000-bfff |  #20   | 4096 | SAMS line index                                 |
|------------|--------|------|-------------------------------------------------|
| >c000-cfff |  #21   | 4096 | SAMS line index                                 |
|------------|--------|------|-------------------------------------------------|
| >d000-dfff |  #22   | 4096 | SAMS line index                                 |
|------------|--------|------|-------------------------------------------------|
| >e000-efff |  #23   | 4096 | SAMS line index                                 |
|------------|--------|------|-------------------------------------------------|
| >f000-ffff |  #24   | 4096 | SAMS line index                                 |
|------------|--------|------|-------------------------------------------------|

### Memory layout when activating TI Basic

Note: Other memory ranges are the same as the regular memory map.

| Address    | SAMS | Size | Purpose                                        |
|------------|------|------|------------------------------------------------|
| >b000-bfff |  #10 | 4096 | TI Basic VDP buffer                            |
|------------|------|------|------------------------------------------------|
| >c000-cfff |  #11 | 4096 | TI Basic VDP buffer                            |
|------------|------|------|------------------------------------------------|
| >d000-dfff |  #12 | 4096 | TI Basic VDP buffer                            |
|------------|------|------|------------------------------------------------|
| >e000-efff |  #13 | 4096 | TI Basic VDP buffer                            |
|------------|------|------|------------------------------------------------|
| >f000-ffff |  #07 | 4096 | Stevie VDP, scratchpad, ...                    |
|            |      |      | >f000-f95f  2400  Stevie VDP scrbuf copy 80x30 |
|            |      |      | >f960-f97f    32  TI Basic scratchpad memory   |
|            |      |      | >f980-f9ff   128  FREE                         |
|            |      |      | >fa00-ff21  1314  Favorites list (cfg.fav.struct) |
|            |      |      | >ff22-ff7b    90  File preview (pv.*)           |
|            |      |      | >ff7c-ffff   132  FREE                         |
|------------|------|------|------------------------------------------------|

## VDP VRAM map

The VDP tables are kept the same, independently of the used GPU and rows mode.  
Actual allocation depends on the number of rows per screen.

| Address    | Size | VDP# | Value/Base | Purpose                            |
|------------|------|------|------------|------------------------------------|
| >0000-12bf | 4800 | #02  | >00 * >960 | Pattern name table for max 60 rows |
| >12c0-257f | 4800 | #03  | >4b * >040 | Color table (PAT) for max 60 rows  |
| >2580-27ff |  640 | #05  | >4b * >080 | Sprite SAT table. Not used /       |
|            |      |      |            | File PAB and record buffer         |
| >2800-2fff | 2048 | #04  | >05 * >800 | Pattern descriptor table           |
| >2800-2fff | 2048 | #06  | >05 * >800 | Sprite SPT table. Not used         |
| >3000-3fff | 4096 |      |            | Multi-purpose. See usage           |
| >4000-47ff | 2048 |      |            | F18a extended memory               |

Notes:

- Using position-based Pattern Color Table of max 4800 bytes (60 * 80) at >12c0.
- Sprite SAT table not used in text mode, >2580-27ff used for
  file PAB and record buffer.
- File buffer header setup by TI-Disk Controller on startup
  [Docs](https://www.unige.ch/medecine/nouspikel/ti99/disks2.htm#ROM)

### Allocation of VDP tables

#### Screen table

| PNT   | rows | end (+1) | Size | Hex   | gpu            |
|-------|------|----------|------|-------|----------------|
| >0000 | 24   | >0780    | 1920 | >780  | f18a, pico9918 |
| >0000 | 30   | >0960    | 2400 | >960  | f18a, pico9918 |
| >0000 | 48   | >0f00    | 3840 | >f00  | pico9918       |
| >0000 | 60   | >12c0    | 4800 | >12c0 | pico9918       |

#### Color table

| PCT   | rows | end (+1) | Size | Hex   | gpu            |
|-------|------|----------|------|-------|----------------|
| >12c0 | 24   | >1a40    | 1920 | >780  | f18a, pico9918 |
| >12c0 | 30   | >1c20    | 2400 | >960  | f18a, pico9918 |
| >12c0 | 48   | >21c0    | 3840 | >f00  | pico9918       |
| >12c0 | 60   | >2580    | 4800 | >12c0 | pico9918       |

#### Free space between PCT and PDT

>2580 - 27ff for file PAB and record buffer.

#### Pattern descriptor table

| PDT   | patterns | end (-1) | Size | Hex  |
|-------|----------|----------|------|------|
| >2800 | 256      | >3000    | 2048 | >800 |
