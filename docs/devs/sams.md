# SAMS banks

## Introduction

stevie requires a 1MB SAMS card to run.

Depending on the mode currently active, SAMS banks are paged-in and out.
This is for the most handled via the subroutines in the spectra2 module
``/modules/cpu_sams_support.asm``

There are some additional high-level modules in stevie for dealing with SAMS
banks.

* ``/modules/mem_sams_setup.asm``
* ``/modules/mem_sams_layout.asm``

There's also boot-specific SAMS setup code in ``stevie_b0.asm``.

## Editor mode

In editor mode -that is when not calling any external program or TI basic
session-, SAMS banks are configured as follows:

* banks 20-3f are reserved for the index and are paged-in at >b000.
  This allows for a maximum of 65536 lines to be indexed (32 pages x 2048
  slots; the file loader stops at 65534 lines - see
  [Index reorganisation](#index-reorganisation)).

  |  >2000 | >3000 | >a000 | >b000  | >c000  | >d000 | >e000 | >f000 |
  |--------|-------|-------|--------|--------|-------|-------|-------|
  |   >00  |  >01  |  >04  | >20-3f | >40-ff |  >05  |  >06  |  >07  |

* banks 40-ff are reserved for the editor buffer itself. The editor follows a
  copy-on-write approach. When the text in a line is updated and
  the content does not fit in the existing space reserved for that line, a new
  line is added to the end of the editor buffer and the line pointer in
  the index is changed accordingly.

  |  >2000 | >3000 | >a000 | >b000  | >c000  | >d000 | >e000 | >f000 |
  |--------|-------|-------|--------|--------|-------|-------|-------|
  |   >00  |  >01  |  >04  | >20-3f | >40-ff |  >05  |  >06  |  >07  |

## Dialogs mode

  SAMS pages #2 (>b000) and #3 (>c000( are activated while rendering 
  a dialog menu (Main menu, File menu, ...)

  |  >2000 | >3000 | >a000 | >b000 | >c000 | >d000 | >e000 | >f000 |
  |--------|-------|-------|-------|-------|-------|-------|-------|
  |   >00  |  >01  |  >04  |  >02  |  >03  |  >05  |  >06  |  >07  |

## Index reorganisation

  The index holds one word per line: `[MSB: 8-bit SAMS page | LSB: offset x16]`.
  Inserting or removing a line shifts the slots after it by one. The shift
  runs in chunks of at most 8192 slots, each chunk inside its own five-page
  window: the five index pages the chunk needs are mapped into
  >b000 through >ffff, the copy happens inside that window, and the normal
  layout is restored before the next chunk maps its own window.

  A window is anchored at the chunk's base page: SAMS pages
  `[idx.sams.lopage+W .. +W+4]` map to >b000 through >f000, where `W` is
  the window offset (`W = (lo & >F800) >> 11`). While a chunk is mapped,
  slot `S` lives at `idx.top + 2*(S - base)`, `base = lo & >F800`. Insert
  shifts top-down (descending copy, `dst = src+1`); delete shifts
  bottom-up (ascending copy). Both keep the property that a destination
  slot is written only after its source has been consumed.

  Chunk fit: with `lo = max(parm1, cur_hi-8191)`, `cur_hi - base <= 10238`,
  so slots `[lo..cur_hi+1]` always lie inside the window anchored at
  `base` - the same five-page hardware fact (>b000 through >ffff = 5 SAMS
  pages) the old single-pass reorg relied on, now applied per chunk.

  Before, the single-pass shift inside one window capped the buffer at
  5 x 2048 = 10240 lines and crashed above that. Now the index spans its
  full 32-page range (>20 through >3f = 65536 slots); `fh.file.read.edb`
  loads up to 65534 lines (`>fffe` - the reorg may shift one slot past the
  last line) and reports "Index full." beyond that, or when the editor
  page range (>40 through >ff) runs out.

  Entry points (vector slots 23-25, bank 6):

  | Slot | Label                 | Purpose                                 |
  |------|-----------------------|-----------------------------------------|
  | 23   | `sams.idx.shift.up`   | insert driver (from `idx.entry.insert`) |
  | 24   | `sams.idx.shift.down` | delete driver (from `idx.entry.delete`) |
  | 25   | `sams.idx.clear`      | index page clear (from `idx.init`)      |

  The resident stubs `idx.entry.insert` / `idx.entry.delete` (RAM, bank 0
  image) cannot hold the chunking logic - bank 0 has no room - so they far
  jump to the bank 6 drivers via `xrom.farjump`. The far jump must return
  to the ROM bank of the caller (the stubs' callers sit in banks 2, 4 and
  5), so callers pass their bank write address in `@parm3`; the drivers
  take their parameters from `@parm1`/`@parm2` per the farjump contract.

  `_sams.idx.mapwindow.on` / `_sams.idx.mapwindow.off` map and restore the
  chunk window. `off` reloads the five windows from the `tv.sams` shadow
  table, which always holds the normal layout - including the dialog
  mapping of pages >02/>03 into >b000/>c000 while a dialog is up. These
  generalise the old `_idx.sams.mapcolumn.on/off` (offset 0), which are
  gone.

  `sams.idx.clear` splits the index clear in two: the first call after
  power-on clears all 32 index pages (SAMS holds arbitrary content after
  power-on) and remembers it in `@idx.booted` (magic `>1234`); later
  calls clear only `lopage` through `hipage+2`, the pages the previous
  buffer actually used, clamped to `idx.pages`. Clearing the full range
  on every load cost about a second per file open through the SAMS window.

  For details see stevie module ``/modules/sams.idx.reorg.asm`` (bank 6)
  and ``/modules/idx.asm`` (the resident stubs).

  Example - a window anchored at the index base page (W = 0):

  |  >2000 | >3000 | >a000 | >b000  | >c000 | >d000 | >e000 | >f000 |
  |--------|-------|-------|--------|-------|-------|-------|-------|
  |   >00  |  >01  |  >04  |   >20  |  >21  |  >22  |  >23  |  >24  |

  A chunk anchored one page higher (W = 1) maps >21 through >25 instead:

  |  >2000 | >3000 | >a000 | >b000  | >c000 | >d000 | >e000 | >f000 |
  |--------|-------|-------|--------|-------|-------|-------|-------|
  |   >00  |  >01  |  >04  |   >21  |  >22  |  >23  |  >24  |  >25  |

## SAMS page pool

The editor buffer's pages come from a run-list free-page allocator
(`sams.pool.asm`, bank 6) instead of a bare bump pointer. The pool struct
lives in the idx.struct tail (`>a608`, see [memory-map.md](memory-map.md));
the core is `sams.pool.alloc` / `sams.pool.free` / `sams.pool.freecnt`
(vector slots 26-28), reached from bank 2 (the file loader) and bank 5
(`edb.clear.sams`) through stubs.

**M0/M1 geometry** - one pool instance covering the editor range `>41->f2`
(178 pages). Page `>40` is the buffer's fixed base page: the boot layout
maps it and the loader/pack paths write into it without allocating, so it
is never pool-managed. Pages `>f3->ff` are reserved for the TI-Basic dump
region (session dumps `>f3->fe` + scratchpad `>ff`), so the pool never
hands them to the editor. The index range `>20->3f` stays statically
reserved for the index; per-file index/text runs arrive with the multi-file
work (M1), which reconfigures the pool for the shared range `>20->f2`.

**Consistency (M0)** - the editor buffer is a single contiguous range
`>40..@edb.sams.hipage`, and the resident growth path (`edb.hipage.alloc`,
RAM) still bumps `hipage` without touching the pool. Every pool operation
therefore resyncs first (`_sams.pool.sync`): the free run is rebuilt from
the current buffer top, so the pool reflects reality no matter which path
grew the buffer. `sams.pool.alloc` also advances `@edb.sams.hipage` to the
allocated page, which keeps the resync fresh during a load. M1 drops the
resync adapter when per-file runs make the struct authoritative.

**Allocation** - first fit over the free-run list, splitting the run; free
coalesces the returned prefix back into the run. Page numbers are 16-bit
words (the 4/8 MB card work reuses them unchanged). The "SAMS: N free"
value is `sams.pool.freecnt` (resyncs, so always fresh).

## External program

Before calling an external program or when returning from an external program,
SAMS banks are configured as follows:

* banks 10-13 are paged-in for storing or retrieving a copy of the 16K of VDP
  memory used by Stevie.

|  >2000 | >3000 | >a000 | >b000 | >c000 | >d000 | >e000 | >f000 |
|--------|-------|-------|-------|-------|-------|-------|-------|
|   >00  |  >01  |  >04  |  >10  |  >11  |  >12  |  >13  |  >07  |

```assembler
    bl  @sams.layout
        data mem.sams.external ; Load SAMS page layout for calling an
                               ; external program.
```

## TI Basic session

When calling TI Basic or when exiting Stevie, the banks are switched to
the default order. This is for assuring external programs behave as
expected. With default order the same bank mapping is meant as when
powering on the SAMS card.

### SAMS layout while a TI Basic session is running

|  >2000 | >3000 | >a000 | >b000  | >c000  | >d000 | >e000 | >f000 |
|--------|-------|-------|--------|--------|-------|-------|-------|
|   >02  |  >03  |  >0a  |   >0b  |   >0c  |  >0d  |  >0e  |  >0f  |

## Dumps of TI Basic sessions

The 16K VRAM, 32K memory expansion and scratchpad memory used by a TI Basic
session is dumped to SAMS upon exit from the TI Basic session.
The idea behind being that a dumped TI Basic session can be resumed later.
There is space reserved for dumping up to 3 parallel TI Basic sessions.

The SAMS pages used for storing each dump are hardcoded and defined in the file
'data.sams.layout.sams'. Note that the dumps are stored in reversed order at the
end of the 1MB SAMS address page range, going downwards.
With this bank order there's more space for editor buffer(s) and indexes 
if few TI Basic sessions get dumped.

### SAMS pages

| Session    | VRAM  | 32K   | Scratchpad |
|------------|-------|-------|------------|
| TI Basic 1 | fb-fe | xx-xx | ff         |
| TI Basic 2 | f7-fa | xx-xx | ff         |
| TI Basic 3 | f3-f6 | xx-xx | ff         |
| **FREE**   | ec-ef | xx-xx | ff         |
| **FREE**   | e7-ea | xx-xx | ff         |

### Scratchpad dumps in SAMS page >ff

The scratchpads of the 3 TI Basic sessions are always dumped to page >ff,
each in a specific memory range within that page.

| Address      | Scratchpad dumps     |
|--------------|----------------------|
| >f000 - f0ff | Temporary copy       |
| >f100 - f1ff | TI Basic session 1   |
| >f200 - f2ff | TI Basic session 2   |
| >f300 - f3ff | TI Basic session 3   |
| >f400 - f4ff | **FREE**             |
| >f500 - f5ff | **FREE**             |

### Auxiliary stuff in SAMS page >ff

Each of the TI Basic sessions dump some auxiliary stuff to page >ff,
each in a specific memory range within that page, e.g. 
TI Basic program file name captured by Stevie helper ISR in TI Basic.

| Address      | Auxiliary memory     |
|--------------|----------------------|
| >f600 - f6ff | TI Basic session 1   |
| >f700 - f7ff | TI Basic session 2   |
| >f800 - f8ff | TI Basic session 3   |
| >f900 - f9ff | **free**             |
| >fa00 - faff | **free**             |

## Locked pages

|  >2000 | >3000 |
|--------|-------|
|   >00  |  >01  |

The memory regions ``>2000 - >2fff`` and ``>3000 - >3fff`` contains spectra2  
modules, Stevie core memory and Stevie resident modules. These memory regions
are locked to pages ``>00`` and ``>01``. This is required so that the mapper can
be turned off and the program/data that resides there can still be executed.
This is important for memory setup when chaining to another FinalGROM cartridge.
