# SAMS banks

## Introduction

stevie requires a 1MB SAMS card to run.

Depending on the mode currently active, SAMS banks are paged-in and out.
This is for the most handled via the subroutines in the spectra2 module
``/modules/cpu_sams.asm`` (``sams.page.set`` / ``xsams.page.set``).

There are some additional high-level modules in stevie for dealing with SAMS
banks.

* ``/modules/mem.sams.setup.asm``
* ``/modules/mem.sams.layout.asm``

There's also boot-specific SAMS setup code in ``stevie_b0.asm``.

For how open files get their SAMS pages - the pool geometry, the FCB
table, run carving, growth and relocation - see
[buffer-memory.md](buffer-memory.md). That document is the current source
of truth for buffer allocation; this file covers the bank mappings and the
index reorg mechanics.

## Editor mode

In editor mode -that is when not calling any external program or TI basic
session-, the two editor windows point at the pages of the file that is
active:

* >b000 shows the active file's current index page (``tv.sams.b000``
  shadow, ``idx.top`` in equ.asm).
* >c000 shows the active file's current text page (``tv.sams.c000``
  shadow).

Both pages come from the shared SAMS page pool, pages >20 through >f2
(211 pages; equ.asm ``sams.pool.base`` / ``sams.pool.last``). Each open
file owns a contiguous text run and a contiguous index run carved from
that pool, so the pages behind >b000 and >c000 move as buffers are opened,
switched, grown or closed (equ.asm ``edb.fcb.txstart`` / ``edb.fcb.ixstart``;
edb.file.carve.asm window setup). Pages >f3 through >ff stay reserved for
the TI-Basic dump region and never enter the pool (sams.pool.asm banner).

History: before the multi-file buffer work, editor mode used a static
partition - banks >20 through >3f were reserved for the index and >40
through >ff for the editor buffer. That partition is gone; the index range
is no longer statically reserved and every file's runs arrive from the
pool (sams.pool.asm banner; WIP-multi-file-buffer.md §12).

Line edits are packed back by appending: the new line content is written
at ``edb.next_free.ptr`` inside the text run and the index entry is
repointed to it (``idx.entry.update``, edb.line.pack.fb.asm). The old
bytes stay where they were until the run is cleared. One helper, ``edb.line.merge``,
instead rewrites the stored record in place for scrolled rows
(edb.line.merge.asm Remarks). Growth of the text run goes through
``sams.pool.extend`` while loading and through the bounded resident bump
``edb.hipage.alloc`` while editing (fh.file.read.edb.asm step 1a2;
edb.hipage.alloc.asm).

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
  5 x 2048 = 10240 lines and crashed above that. Now the chunked shift
  lifts that cap; `fh.file.read.edb` loads up to 65534 lines (`>fffe` -
  the reorg may shift one slot past the last line; the comment there
  counts 32 index pages x 2048 slots minus the margin) and reports
  "Index full." beyond that, or when the file's index run cannot grow
  any further - the run is a contiguous pool block, grown by extend or
  moved by relocation, and "Index full." then means the pool cannot
  supply the block (edb.file.ixrun.asm edb.file.ixensure;
  edb.file.ixreloc.asm). History: the old wording tied the cap to the
  statically reserved index range (>20 through >3f); that reservation is
  gone with the pool model.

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

The editor buffer's pages come from a byte-per-page free-bitmap allocator
(`sams.pool.asm`, bank 6). The pool struct lives in the idx.struct tail
(free.cnt at `>a608`, the 211-byte bitmap at `>a60a`; see
[memory-map.md](memory-map.md)); the core is `sams.pool.alloc` /
`sams.pool.free` / `sams.pool.freecnt` / `sams.pool.extend` /
`sams.pool.allocix` / `sams.pool.allocg` (vector slots 26-30 and 32),
reached from banks 2, 5 and 8 through stubs.

The pool is the shared editor range `>20->f2` (211 pages). There is no
statically reserved index range any more: every open file owns a
contiguous text run plus a contiguous index run carved from the pool
(sams.pool.asm banner; equ.asm `sams.pool.count`). Pages `>f3->ff` are
reserved for the TI-Basic dump region (session dumps `>f3->fe` +
scratchpad `>ff`), so the pool never hands them to the editor.

**Consistency** - the pool struct is authoritative; there is no resync
adapter and no `edb.sams.hipage` side effect (the M0 model is gone).
`sams.pool.init` seeds the bitmap once per Stevie entry, from the
first-boot branch of `sams.idx.clear`: everything free except slot 0's
index base `>20` and text base `>40`, free.cnt = 209 (sams.pool.asm
`sams.pool.init`; sams.idx.reorg.asm). The bitmap is re-derived from the
FCB run records by `_edb.file.rebuild` before every allocation and after
every load and switch (edb.file.bitmap.asm).

**Allocation** - `sams.pool.alloc` scans the bitmap ascending for N
consecutive zero bytes (first fit); `sams.pool.allocix` takes one page
from the pool top for index runs; `sams.pool.allocg` takes N pages
top-down with a free guard page below, for relocation blocks. Free clears
bitmap bytes and counts only previously-marked pages back into free.cnt;
no coalescing is needed because there is no run list (sams.pool.asm
banners). Page numbers are 16-bit words (the 4/8 MB card work reuses them
unchanged). The "SAMS free: N pages" figure in the buffer-list footer is
`sams.pool.free.cnt` (edb.file.bufinfo.asm edb.file.showfooter); it counts
total free pages, not contiguous capacity - see
[buffer-memory.md](buffer-memory.md) *Why "Index full." can appear with
pages free*.

History: the first pool version (M0) was a sorted run-list allocator over
`>41->f2` with a resync adapter. It was replaced by the bitmap pool when
the multi-file buffer landed (WIP-multi-file-buffer.md §12; sams.pool.asm
banner).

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
