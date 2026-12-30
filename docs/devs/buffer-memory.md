# Buffer memory: how SAMS pages are handed to open files

This document explains where an open file's text and index live in SAMS
memory, how those pages are allocated, grown, moved and released, and what
the failure messages mean. All modules named here live in `src/modules/`;
addresses and constants are equated in `equ.asm`. For the CPU-side RAM and
VDP layout see [memory-map.md](memory-map.md); for SAMS bank mappings see
[sams.md](sams.md); for the cross-bank calling machinery see
[function-bank-overview.md](function-bank-overview.md).

Every statement cites the file and routine it comes from, so you can check
it against the source.

## Glossary

Each term is defined once here. Later sections use the terms freely.

| Term | Meaning |
| --- | --- |
| page | One 4 KiB SAMS bank page, numbered >00 through >ff. The unit everything below is counted in. |
| pool | The 211 SAMS pages from >20 through >f2 that open files share. Pages outside the pool are never given to files (equ.asm sams.pool.base, sams.pool.last, sams.pool.count). |
| bitmap | 211 RAM bytes at >a60a, one byte per pool page. 0 means free, >0100 means committed, >0200 means reserved-but-uncommitted (sams.pool.asm module banner; edb.file.bitmap.asm _edb.file.mark, _edb.file.markresv). |
| run | A contiguous block of pool pages owned by one file. Each open file owns exactly two runs: a text run and an index run. |
| text run | The run holding the file's line data. Recorded in the FCB as txstart (first page) and txlen (page count) (equ.asm edb.fcb.txstart, edb.fcb.txlen). |
| growth corridor | Up to 2 extra pages reserved above a text run's used pages so the run can grow without a new allocation. They carry soft bitmap marks and count as taken for everyone else (equ.asm edb.text.resv; edb.file.bitmap.asm _edb.file.markresv). |
| index run | The run holding the file's line index: one word per line, 2048 lines per page. Recorded as ixstart and ixlen (equ.asm edb.fcb.ixstart, edb.fcb.ixlen; sams.idx.reorg.asm banner). |
| slot | One of the 10 positions in the file table. Slot i is buffer #(i+1) on screen (equ.asm edb.table.max; edb.table.asm banner). |
| FCB | File control block: the 256-byte table entry that holds one open file's editor-state snapshot plus its run bookkeeping (equ.asm edb.table.slotsize, edb.fcb.*). |
| table | The FCB table itself: 10 slots on SAMS page >1f, outside the pool (edb.table.page) (edb.table.asm banner). |
| snapshot | The copy of resident editor state stored inside an FCB by edb.table.save and put back by edb.table.load (edb.table.asm). |
| guard page | The free page that must sit directly below a relocated index run, so the moved run never caps another run's growth (sams.pool.asm sams.pool.allocg). |
| shadow | The RAM words tv.sams.b000 and tv.sams.c000 that record which SAMS page each window is supposed to show. Temporary remaps restore the windows from the shadows (equ.asm tv.sams.b000, tv.sams.c000; edb.table.asm _edb.table.exit). |
| window | The CPU address ranges >b000->bfff (index window, idx.top) and >c000->cfff (text window). SAMS pages are mapped into them with xsams.page.set (equ.asm idx.top; edb.file.carve.asm window setup). |
| reloc (relocation) | Moving an index run to a new block of pages when it can no longer grow in place (edb.file.ixreloc.asm). |
| compaction / GC | Rebuilding the pool layout so free pages form large contiguous blocks. Planned, not implemented (see *Planned: compaction* below). |

## The pool

The pool is the shared editor range, SAMS pages >20 through >f2. That is
211 pages, 844 KiB (equ.asm sams.pool.count; sams.pool.asm banner). Two
regions sit outside it and are never handed to files:

* Pages >00 through >1f sit below the pool and are never handed to
  files. Page >1f holds the FCB table (equ.asm edb.table.page; edb.table.asm
  banner).
* Pages >f3 through >ff hold the TI-Basic dump region: session dumps
  >f3 through >fe and the scratchpad page >ff (sams.pool.asm banner;
  sams.md *Dumps of TI Basic sessions*).

The free state lives in RAM, not on the card. The pool struct sits at the
tail of idx.struct:

| Address | Field | Meaning |
| --- | --- | --- |
| >a608 | sams.pool.free.cnt | Free page count, maintained by every pool operation (equ.asm). |
| >a60a->a6dc | sams.pool.bitmap | One byte per pool page, >20 through >f2 (equ.asm; sams.pool.asm banner). |
| >a6de | edb.block.end | Highest page the resident text bump may grow into, exclusive (equ.asm edb.block.end). |
| >a6e0 | idx.run.end | End of the active index run, exclusive (equ.asm idx.run.end). |
| >a6e4 | edb.table.limit | Runtime cap on simultaneously open files (equ.asm edb.table.limit). |

There is no run list and no ceiling on the number of runs. Allocation scans
the bitmap for N consecutive zero bytes, so fragmentation cannot overflow
the bookkeeping the way a sorted run list would (sams.pool.asm module
banner).

The bitmap carries two mark tiers (equ.asm edb.text.resv comment;
edb.file.bitmap.asm banners):

* **Hard mark, byte >0100**: committed pages. Every allocator treats any
  non-zero byte as taken. Only a hard mark refuses a run extension.
* **Soft mark, byte >0200**: reserved-but-uncommitted pages, the growth
  corridor. Other allocations see them as taken; the owning run's loader
  walks through them (sams.pool.asm sams.pool.extend).

Byte values look odd because of a TMS9900 MOVB quirk: a byte operand in a
register is its high byte, so a stored 1 is >0100 (sams.pool.asm module
banner).

### Boot state

`sams.pool.init` runs on the first `sams.idx.clear` after power-on
(sams.idx.reorg.asm). It clears the whole bitmap, marks exactly two pages -
page >20, slot 0's index base, and page >40, slot 0's text base - sets
free.cnt to 209, and seeds the bound words and the file cap (sams.pool.asm
sams.pool.init). Each run then starts at one page and grows through extend;
the old static index reservation >20 through >3f is gone
(sams.pool.asm module banner; equ.asm sams.pool.base comment).

Every Stevie entry forces this reseed: `main.stevie` clears the boot magic
and drops the table magic, so the next access rebuilds the table and reruns
the full clear plus pool init. Without this, a previous session's FCB
table and bitmap would survive as phantom slots and a shrunken cap
(main.asm, the power-on-parity block; edb.table.asm lazy-init banner).
Each entry therefore starts from the freshly seeded pool; no open buffer
is carried over.

### Layout shape

Text runs ascend from the pool bottom. Index runs are placed from the pool
top downwards. Both grow upward through extend, so the two families move
toward each other and meet only when the pool is nearly full
(sams.pool.asm sams.pool.allocix, sams.pool.allocg banners;
WIP-multi-file-buffer.md §11.12).

```mermaid
flowchart TD
    dumps["Pages >f3 through >ff<br/>TI-Basic dumps, outside the pool"]
    top["Page >f2, pool top<br/>index runs placed downward from here"]
    guard["Guard rule:<br/>a relocated index run needs<br/>a free page directly below it"]
    holes["Free pages and holes<br/>accumulate in the middle"]
    txt["Text runs ascend from the bottom<br/>each carves 1 page plus a 2-page corridor"]
    base["Page >20, pool base<br/>slot 0's index run seeds here"]
    sys["Pages >00 through >1f<br/>system pages, FCB table on >1f"]
    dumps --> top
    top --> guard
    guard --> holes
    holes --> txt
    txt --> base
    base --> sys
```

The reason for the two directions is recorded in the code: first-fit
packing puts a second file's index run directly above its own text run,
and since both grow upward, a file longer than one page could never load
(WIP-multi-file-buffer.md §11.12; sams.pool.asm sams.pool.allocix banner).
Top-down index placement keeps index runs clear of every text run's growth
path until the pool nears exhaustion, where "Index full." is then honest
(sams.pool.asm sams.pool.allocg banner).

## Keeping the bitmap true

The bitmap is a derived cache of the FCB run records, rebuilt by
`_edb.file.rebuild` (edb.file.bitmap.asm). The rebuild walks all ten
physical slots and, for every slot marked in use:

* soft-marks the corridor, the pages between txend and the top of the
  carve-time allocation;
* hard-marks the used text extent, txstart through txend;
* hard-marks the whole index run, ixstart through ixstart+ixlen-1, and the
  used index extent up to idxhi;
* recomputes free.cnt as pool count minus marked bytes, soft marks
  included;
* recomputes edb.block.end as the first marked page above the active
  slot's reservation, or the pool end when nothing is marked above
  (edb.file.bitmap.asm _edb.file.rebuild banner).

Rebuild runs before every allocation (prepare step 1b), after every carve
(prepare step 7), after every load (edb.file.loaddone) and on every buffer
switch (edb.file.activate). The resident text bump and the index page walk
consume pages without marking them, so this rebuild is what stops a later
allocation from handing out a page the active buffer already grew into
(edb.file.open.asm step 1b comment). Marked ranges are clamped into the
pool, so a stale FCB field cannot scribble on resident RAM below the
bitmap (edb.file.bitmap.asm _edb.file.mark, §36 clamp).

Because the recount counts soft marks, the displayed free number shrinks by
the corridors reserved by open files even though those pages hold no data
yet (edb.file.bitmap.asm _edb.file.rebuild.count).

## The file table

The table holds up to 10 FCBs, one per open file, on SAMS page >1f
(edb.table.page). Ten slots of 256 bytes plus an 8-byte header fill 2568
bytes, which fits the single 4 KiB page (equ.asm edb.table.max comment).
No window is free, so the table is reached through a temporary remap of
>b000: `_edb.table.enter` maps page >1f into >b000, operations use
window-relative offsets, and `_edb.table.exit` restores >b000 from the
tv.sams.b000 shadow (edb.table.asm banner). Table work is flow-level -
open, close, switch - never per keystroke, and must not run while a SAMS
dialog is mapped, because dialogs point >b000 at a dialog page without
updating the shadow (edb.table.asm banner; mem.sams.dialogs.on.asm).

The header is initialized lazily on first access, marked with magic >5a74
(equ.asm edb.table.magic.val; edb.table.asm _edb.table.enter). The lazy
init seeds slot 0 as the boot buffer: state in use, text run at >40 with
txlen 3 (1 page plus the corridor), index run at >20 with ixlen 1, count 1,
cur 0 (edb.table.asm _edb.table.enter seed block).

The runtime cap is the resident word edb.table.limit, boot default 10
(equ.asm edb.table.limit.def). The STEVCFG option FILES moves it, accepted
only within 1 through edb.table.max (data.cfg.asm FILES entry;
cfg.apply.number range check; sams.pool.init seeds the default). Slot-walk
loops read the word, and the buffer-list dialog shows exactly that many
rows (edb.table.alloc; dialog.bufs.asm).

An FCB slot is 256 bytes (equ.asm edb.table.slotsize). The fields that
matter for memory:

| Offset | Field | Meaning |
| --- | --- | --- |
| +0 | edb.fcb.edb | 222-byte image of edb.struct: buffer pointers, next_free, sams.page/lopage/hipage, dirty flag, inline filename (equ.asm; edb.table.asm save banner). |
| +226/+228/+230 | idxlo / idxhi / idxpg | The per-file index state, mirroring idx.sams.lopage/hipage/page (equ.asm edb.fcb.idxlo..idxpg). |
| +232/+234/+236 | topline / column / vwco | View state (equ.asm). |
| +238 | txstart | First page of the text run (equ.asm edb.fcb.txstart). |
| +240 | txlen | Allocated text-run pages, corridor included (equ.asm edb.fcb.txlen). |
| +242 | txend | Highest used text page, the resident bound (equ.asm edb.fcb.txend). |
| +244 | ixstart | First page of the index run (equ.asm edb.fcb.ixstart). |
| +246 | ixlen | Index-run pages (equ.asm edb.fcb.ixlen). |
| +248 | state | 0 free, >ffff in use (equ.asm edb.fcb.state). |
| +250 | fbrow | Cursor row; the column rides +234 (equ.asm edb.fcb.fbrow). |

### What a snapshot carries

`edb.table.save` copies the 222-byte edb image, the three idx.sams words,
the view state, the cursor row, and refreshes txend to the current
edb.sams.hipage (edb.table.asm edb.table.save). The run fields
txstart/txlen/ixstart/ixlen are written once at open and are NOT touched by
save (edb.table.asm save banner). A snapshot therefore preserves a file's
position in the pool exactly: switching buffers never moves runs. Only
relocation moves an index run, and it commits the new position to the FCB
before anything else observes it (edb.file.ixreloc.asm).

`edb.table.load` restores the image and marks the slot active
(cur = i, edb.slot.num = i+1). It does not map the windows; the activate
sequence does that after the load (edb.table.asm edb.table.load banner).

Slot allocation and release are plain walks: `edb.table.alloc` takes the
first slot whose state is 0, marks it >ffff and bumps the header count, and
returns >ffff when the cap is reached; `edb.table.free` clears the state,
lowers the count, and deactivates cur when the freed slot was active
(edb.table.asm).

## Opening a file

`edb.file.prepare` (bank 8, vector slot 7) is the spine of the open flow.
Callers: fm.loadfile and fm.loadfile.slot in bank 2, the buffer-list
dialog's digit path in bank 3 - both through generated stubs - and the
digit chord edk.act.buf.jump in bank 8, which calls it directly
(build/vector-registry.txt @stubs records; edk.act.buf.jump.asm; edb.file.open.asm
banner). The steps, in order (edb.file.open.asm banner and body):

1. Flush the uncommitted framebuffer row into the SAMS text run, so the
   snapshot below is complete (edb.file.open.asm step 0; WIP §11.15).
2. Snapshot the outgoing buffer into its slot (step 1).
3. Rebuild the pool bitmap from the run records, before any allocation
   (step 1b).
4. Dedupe: if the file is already open, activate that slot and return
   >ffff; the caller skips the load (step 2; edb.file.find in
   edb.file.lookup.asm).
5. Q4: an untouched "[New file]" sitting alone in slot 0 is reused; its
   boot runs grow into the new file (step 3).
6. Otherwise take a free slot with edb.table.alloc. A full table shows
   "Too many files." and returns >fffe (step 4; edb.file.carve.asm
   fail.noslot).
7. Carve the runs (shared tail, edb.file.carve.asm):

   * Text run: ask `sams.pool.alloc` for 1 + edb.text.resv = 3 pages,
     ascending first fit. Under pool pressure the request degrades to the
     bare 1 page and tight packing returns - honest behaviour, recorded in
     the banner (edb.file.carve.asm step 4; WIP §32). If even one page is
     missing, the slot is released and the flow fails with "Index full."
   * Index run: one page from `sams.pool.allocix`, taken from the pool top,
     clear of the text growth path. If it fails, the full allocated text
     extent - corridor included - goes back to the pool, the slot is
     released, and the flow fails with "Index full." (edb.file.carve.asm
     fail.ix).
   * Record txstart, txlen, txend, ixstart, ixlen = 1 and idxhi in the
     slot's FCB (edb.file.carve.asm record block).
   * Point the windows: the tv.sams.b000 shadow gets ixstart, the
     tv.sams.c000 shadow gets txstart, then both windows are mapped and
     edb.sams.page/lopage/hipage point at the text run base
     (edb.file.carve.asm window setup).
   * Zero the index run page by page through >b000 and the text page
     through >c000, so a fresh buffer never shows a previous tenant's
     bytes (edb.file.carve.asm _edb.file.prepare.ixclear and txzero).
   * Set the idx.clear.skip one-shot so tv.reset's index clear does not
     wipe other open files' runs (edb.file.carve.asm skipflag;
     sams.idx.reorg.asm).
   * Run tv.reset for a fresh editor, clear dirty and autoinsert, then
     snapshot the fresh state, mark the slot active and rebuild the
     bitmap (edb.file.carve.asm steps 6-7).
   * Resync fh.sams.hipage to the new text-run top, or the first grow of
     the load asks for the wrong page count (edb.file.carve.asm step 8;
     WIP §23).

A targeted open (@parm2 naming a slot below the cap, from the digit/chord
handlers and fm.loadfile.slot) validates the target, claims it directly and
skips dedupe and Q4 - the caller already verified the slot free
(edb.file.open.asm prologue and step 1c; WIP §15).

Prepare returns the slot index on success, >ffff when the file was already
open and is now activated, or >fffe on failure after showing the message
(edb.file.open.asm OUTPUT banner). Callers treat all three as "done"
(fm.loadfile.asm banner).

```mermaid
flowchart TD
    start["Open a file, fm.loadfile"] --> prep["edb.file.prepare, bank 8"]
    prep --> dup{"Already open?"}
    dup -->|"yes"| act["Activate that slot,<br/>return >ffff, skip the load"]
    dup -->|"no"| q4{"Untouched New file<br/>alone in slot 0?"}
    q4 -->|"yes"| reuse["Reuse slot 0,<br/>its boot runs grow into the file"]
    q4 -->|"no"| alloc["edb.table.alloc,<br/>first slot with state 0"]
    alloc -->|"none free"| toomany["Show 'Too many files.'<br/>the open-file cap, not SAMS space.<br/>Return >fffe"]
    alloc -->|"slot found"| carve["Carve the text run:<br/>3 pages first fit, degrade to 1<br/>under pool pressure"]
    carve -->|"no page at all"| failtx["Release the slot,<br/>show 'Index full.', return >fffe"]
    carve -->|"pages got"| ix["Carve the index run:<br/>1 page from the pool top, allocix"]
    ix -->|"pool top full"| failix["Return the text extent,<br/>release the slot,<br/>show 'Index full.', return >fffe"]
    ix -->|"page got"| record["Record the runs in the FCB,<br/>point the windows,<br/>zero both runs, tv.reset"]
    record --> load["The caller loads:<br/>text grows by extend,<br/>index grows by ixensure"]
    load -->|"extend refused"| abort["Close the file, free the partial<br/>pages, show 'Index full.'"]
    load -->|"loaded"| done["edb.file.loaddone:<br/>snapshot, rebuild, done"]
```

### The carve, call by call

```mermaid
sequenceDiagram
    participant C as Caller (load, dialog or chord)
    participant P as edb.file.prepare, bank 8
    participant T as FCB table, SAMS page >1f
    participant A as sams.pool, bank 6
    participant R as tv.reset, bank 7
    C->>P: farjump bank8 vec.7, descriptor in @parm1
    P->>P: flush the framebuffer row
    P->>T: snapshot the outgoing slot, then rebuild the bitmap
    P->>T: table.alloc, first slot with state 0
    P->>A: farjump vec.26, alloc 3 pages for the text run
    A-->>P: start page, or 0
    Note over P,A: on 0, retry with alloc 1,<br/>the degraded bare page
    P->>A: farjump vec.30, allocix one page from the pool top
    A-->>P: index page, or 0
    P->>T: record txstart, txlen, txend, ixstart, ixlen, idxhi
    P->>P: map >b000 at the index page, >c000 at the text page
    P->>P: zero the index run and the text page
    P->>R: farjump bank7 vec.7, fresh editor state
    P->>T: snapshot the fresh state, mark the slot active
    P->>P: rebuild the bitmap from the table
    P-->>C: slot index, or >fffe with the message shown
```

The pool calls cross banks: prepare lives in bank 8, the allocator core in
bank 6, reached through generated stubs and rom.farjump (build/vector-
registry.txt @stubs bank8; function-bank-overview.md *Calling across
banks*). Parameters travel in the @parm RAM block, because the trampoline
overwrites tmp0-tmp2 with its own values and the caller's ROM is unreadable
after the switch (code-map.md *Calling across banks*).

## Where a file's bytes live

### Text

A DIS/VAR record carries at most 80 characters, fh.rec.length (equ.asm
fh.rec.length). The loader stores each line length-prefixed and rounds the
next-record pointer up to a multiple of 16 bytes (fh.file.read.edb.asm
step 3c), so text packs densely into the text run.

During a load, the text run grows one page at a time. At a 4 KiB boundary
the loader calls `sams.pool.extend` with the run base and length; extend
takes the page directly above the run when it is free, soft or unmarked,
and refuses when that page carries another run's hard mark (fh.file.read.
edb.asm step 1a2; sams.pool.asm sams.pool.extend). A refusal aborts the
load: the file closes, the partial pages above the base go back to the pool,
the buffer name resets to "[New file]", the windows are restored, and the
"Index full." callback fires (fh.file.read.edb.asm memfull and abort
blocks; fm.callbacks.edb.asm fm.load.cb.memfull).

While you type, growth does not go through the pool. The resident path
`edb.hipage.alloc` bumps edb.sams.hipage directly, bounded by
edb.block.end - the first marked page above the active file's reservation,
recomputed by every rebuild (edb.hipage.alloc.asm; edb.file.bitmap.asm
_edb.file.rebuild.block). Passing the bound crashes the system
(edb.hipage.alloc.asm crash path). Graceful refusal of edit growth is
scoped but not shipped (WIP-multi-file-buffer.md §26.4 and §33). The
corridor is what buys typing headroom: 2 pages, about 8 KiB, roughly 100
long lines per buffer (equ.asm edb.text.resv comment).

### Index

The index holds one word per line: the high byte is the SAMS page, the low
byte the offset times 16 (sams.idx.reorg.asm banner). A page holds 2048
slots, and the index resolves a line's page as lopage + line/2048, so the
run must be contiguous and cover every page the line count reaches
(edb.file.ixrun.asm edb.file.ixensure banner).

At every 2048-line boundary the loader calls `edb.file.ixensure` with the
line number (fh.file.read.edb.asm step 2f). The helper computes
needed = line/2048 + 2 - the page holding the line, the pages below it,
and one margin page, because the reorg may shift one slot past the last
line (edb.file.ixrun.asm edb.file.ixensure). It grows the run page by page
with `sams.pool.extend`, committing ixlen to the FCB at the end
(edb.file.ixrun.asm).

A fresh slot's index run is capped at one page on arrival: allocix packs
index runs down from the pool top while runs grow upward, so the page
above a fresh run is out-of-pool (>f3) or another file's run, and the
first growth attempt ends in relocation, not in extension
(edb.file.ixreloc.asm Remarks; WIP-multi-file-buffer.md §23.2).

### When the index cannot grow: relocation

`_edb.file.ixreloc` runs when extend refuses (edb.file.ixrun.asm
extok/fail branch; edb.file.ixreloc.asm banner):

1. Compute want = max(needed, 2 * ixlen). Doubling amortises repeat moves
   (edb.file.ixreloc.asm want block).
2. Unmap the table, then ask `sams.pool.allocg` for want contiguous pages,
   scanned top-down. allocg additionally requires the page directly below
   the block to be free, waived when the block starts at the pool base, so
   a moved run never lands directly above another run's top and caps its
   growth (sams.pool.asm sams.pool.allocg banner; WIP §11.12 adjacency
   pathology). A rejected candidate resumes the scan one page below its
   start, so overlapping lower runs stay in play (sams.pool.allocg reject
   block).
3. If no guarded block fits, return 0 and change nothing. The caller shows
   "Index full." - exhaustion or fragmentation, reported honestly
   (edb.file.ixreloc.asm fail path).
4. On success, copy the run wholesale with `_edb.file.ixmove`: per page,
   the source maps into >b000 and the destination borrows the text window
   >c000, 2048 words are copied, and >c000 is reloaded from the
   tv.sams.c000 shadow before returning (edb.file.ixrun.asm _edb.file.ixmove).
5. Free the old run with `sams.pool.free` (edb.file.ixreloc.asm).
6. Shift idx.sams.lopage, idx.sams.hipage and idx.sams.page, and the
   tv.sams.b000 shadow, by the delta new - old; set idx.run.end to
   new + want (edb.file.ixreloc.asm shift block).
7. Commit the FCB: ixstart = new, ixlen = want, idxhi = new + want - 1
   (edb.file.ixreloc.asm commit block). Over-marking the unused tail is
   harmless because the run is allocated whole, and the next save
   re-establishes the true used top (edb.file.ixreloc.asm Remarks).

edb.block.end is not refreshed here; `edb.file.loaddone` runs a full
rebuild once the load lands (edb.file.ixreloc.asm Remarks;
edb.file.loaddone.asm).

```mermaid
flowchart TD
    e["ixensure: extend refused,<br/>the page above the run is taken"] --> want["want = max(needed, 2 * ixlen)"]
    want --> g["sams.pool.allocg(want):<br/>top-down scan for a contiguous block<br/>with a free page below"]
    g -->|"no block fits"| fail["Return 0, nothing changed.<br/>The caller shows 'Index full.'"]
    g -->|"block found"| copy["ixmove: copy page by page,<br/>>b000 source, borrowed >c000 destination"]
    copy --> freeold["sams.pool.free: return the old run"]
    freeold --> shift["Shift idx.sams.lopage, hipage, page<br/>and the tv.sams.b000 shadow by the delta;<br/>idx.run.end = new + want"]
    shift --> commit["Commit the FCB:<br/>ixstart = new, ixlen = want,<br/>idxhi = new + want - 1"]
    commit --> later["edb.block.end refreshes later,<br/>in loaddone's rebuild"]
```

## Switching, clearing and closing buffers

Switching (edb.file.activate, bank 8 slot 6) snapshots the active file
out, restores the target file in, rebuilds the bitmap, remaps the windows
from the file's run records and redraws (edb.file.switch.asm banner). Runs
stay where they are; a switch moves no pages.

`edb.clear.sams` (bank 5) clears the text pages and returns the text run
above the base page through `sams.pool.free`, keeping the base (edb.clear.
sams.asm). `edb.file.ixfree` shrinks the index run back to its base page,
ixlen = 1 in the FCB (edb.file.ixrun.asm edb.file.ixfree).

Closing (`edb.file.close`, bank 8 slot 21) has three cases: an inactive
slot frees its runs directly; the active slot with others remaining
activates the next in-use slot FIRST, then frees; the last slot becomes a
clean New file through edb.clear.sams and a reseed (edb.file.close.asm
case banners). The text free spans the union of the used extent and the
carve-time allocation, [txstart, max(txend, txstart+txlen-1)], because
either endpoint alone strands pages - the grown ones, or the corridor
reservation (edb.file.close.asm banner; WIP §32).

```mermaid
stateDiagram-v2
    [*] --> Free
    Free --> Claimed: table.alloc or target claim, state set in use
    Claimed --> Carved: runs carved and recorded, windows pointed, runs zeroed
    Claimed --> Free: carve failed, no text or index page, slot released
    Carved --> Loading: the caller reads the file into the slot
    Loading --> Active: loaddone, snapshot saved, bitmap rebuilt
    Loading --> Fresh: load aborted, partial pages freed, slot kept as New file
    Active --> Active: switch away and back, snapshot out and in
    Active --> Closing: edb.file.close
    Fresh --> Closing: close
    Closing --> Free: runs freed, slot released
    Closing --> Fresh: last slot closed, reseeded as a New file
```

## What "SAMS free: N pages" counts

The buffer-list dialog footer reads sams.pool.free.cnt and prints it
right-aligned in a 4-digit field: "SAMS free: NNNN pages"
(edb.file.bufinfo.asm edb.file.showfooter; dialog.bufs.asm). The counter is
maintained by every pool operation and recounted by every rebuild
(sams.pool.asm sams.pool.freecnt; edb.file.bitmap.asm).

Three things the number does not tell you:

* It counts total free pages, not the largest contiguous block. An
  allocation needs consecutive pages (sams.pool.alloc scans for N
  consecutive zero bytes), and relocation needs want = max(needed, 2 *
  ixlen) consecutive pages plus a free page below (edb.file.ixreloc.asm).
* It counts corridor pages as taken. Soft-marked reservation pages shrink
  the count even though they hold no data (edb.file.bitmap.asm
  _edb.file.rebuild.count).
* It says nothing about placement direction. Index runs need space at the
  pool top with a guard page below; text runs need space reachable from
  their own bases (sams.pool.asm allocix/allocg banners).

A second, older readout exists: the menu status hint "SAMS: ... free"
reports tv.sams.maxpage minus edb.sams.hipage - pages above the current
text top across the whole card, not a pool figure (pane.cmdb.statlines.asm;
equ.asm tv.sams.maxpage; data.dialogs.asm txt.hint.sams). Do not compare
the two numbers.

## Why "Index full." can appear with pages free

This is the fragmentation picture, mechanism level. Quantitative
statements here are directional; measured fragmentation curves belong to
the diagnostics effort and are not claimed yet.

The pool counter and the allocator answer different questions. free.cnt
answers "how many pages are free somewhere". Every allocation asks "is
there a contiguous block of the size I need, in the right place". The gaps
between those answers are where "Index full." comes from:

* **Total versus contiguous.** Free pages scatter into holes as files open,
  grow, relocate and close at different rates. A request for N consecutive
  pages fails when every hole is smaller than N, however large the total
  free count is (sams.pool.alloc scan; sams.pool.asm banner).
* **The guard-page rule.** A relocation block additionally needs one free
  page directly below it, waived only at the pool base. A block that would
  sit directly above another run's top is rejected, and the scan resumes
  one page lower (sams.pool.asm sams.pool.allocg).
* **Doubling demand.** Relocation asks for max(needed, 2 * ixlen) pages,
  not the bare need, so the biggest index runs demand the largest blocks
  (edb.file.ixreloc.asm want block).
* **Growth collides with neighbours.** Both run types grow upward through
  extend, and a run's growth stops at the first hard mark above it -
  edb.block.end for text (edb.file.bitmap.asm _edb.file.rebuild.block),
  the page-above check for index (sams.pool.asm sams.pool.extend). Files
  opened at different times and grown at different rates leave each
  neighbour capped, so later growth requests land on smaller and smaller
  targets.
* **Corridors withhold pages.** Each open file's corridor is soft-marked
  and invisible to every allocator except its own loader
  (edb.file.bitmap.asm _edb.file.markresv; sams.pool.asm extend tier
  check). With several files open, reserved-but-empty pages subtract from
  what new allocations can use.

The message itself is shared by several distinct failures, which adds to
the confusion. "Index full." (txt.memfull.load, data.strings.asm) is shown
when: a carve could not get a text page or an index page (edb.file.carve.
asm fail handlers); a load's text extend was refused (fh.file.read.edb.asm
memfull); ixensure could neither extend nor relocate (edb.file.ixrun.asm
fail2); or the file passed 65534 lines, the index cap the loader enforces
(fh.file.read.edb.asm step 5a; the cap comment cites 32 index pages times
2048 slots minus the reorg margin). None of these necessarily means the
card has no free pages.

"Too many files." (txt.err.toomany) is different: it names the open-file
cap, edb.table.limit, and appears only when the table has no free slot.
SAMS space is irrelevant to it (data.strings.asm txt.err.toomany comment;
edb.file.carve.asm fail.noslot).

## Which banks talk to which

The allocator core lives in bank 6 (`sams.pool.asm`) and is reached
through generated stubs and rom.farjump (sams.pool.asm banner; equ.asm
comment above sams.pool.edb):

| Entry | Bank | Vector slot | Used by |
| --- | --- | --- | --- |
| sams.pool.alloc | 6 | 26 | prepare carve (bank 8) |
| sams.pool.free | 6 | 27 | prepare fail paths, ixreloc, ixfree, clear.sams, loader abort (banks 8, 5, 2) |
| sams.pool.freecnt | 6 | 28 | exported, but no stub calls it today; the buffer-list footer reads the sams.pool.free.cnt word from RAM directly |
| sams.pool.extend | 6 | 29 | loader text growth (bank 2), ixensure (bank 8) |
| sams.pool.allocix | 6 | 30 | prepare carve (bank 8) |
| sams.pool.allocg | 6 | 32 | ixreloc (bank 8) |
| sams.pool.init | 6 | - | sams.idx.clear first-boot branch, direct call |

(Vector slots: build/vector-registry.txt @vectors bank6; callers per
@stubs sections and the module banners.)

The table, carve, relocation and bitmap machinery lives in bank 8
(`edb.table.asm`, `edb.file.open.asm`, `edb.file.carve.asm`,
`edb.file.ixrun.asm`, `edb.file.ixreloc.asm`, `edb.file.bitmap.asm`).
Its entries: table alloc/free/save/load at slots 2-5, activate 6,
prepare 7, ixensure 8, ixfree 9, winrestore 10, loaddone 11, reseed 12,
close 21, showfooter 27 (build/vector-registry.txt @vectors bank8). Supporting calls: error.display in bank 4 slot 35, tv.reset in
bank 7 slot 7, the framebuffer row pack in bank 1 (build/vector-registry.
txt @stubs bank8). The page-mapping primitive xsams.page.set comes from the spectra2
library (spectra2 src/modules/cpu_sams.asm); the copy/fill primitive
film likewise (spectra2 src/modules/basic_cpu_vdp.asm), and both are
called directly - edb.file.ixrun.asm _edb.file.ixmove, edb.file.carve.asm
_edb.file.prepare.ixclear.

Bank space drives these placements: bank 6 carries the pool, bank 8 the
multi-file machinery, and the loaders stay minimal - bank 2 sits at its
ceiling, which is why the extend status contract lives in the pool module
instead of a guard instruction at the call site (sams.pool.asm extend
banner; fh.file.read.edb.asm step 1a2 comment).

## Planned: compaction (garbage collection)

Not implemented. No code in the tree compacts or defragments the pool;
today a fragmented pool only ever gets worse within a session, and the
only recovery is closing files or restarting Stevie, which reseeds the
pool (sams.pool.init; main.asm reseed block). The relocation banner parks
the topic explicitly: "compaction is B3/GC territory"
(edb.file.ixreloc.asm Remarks).

The direction under study, attributed as planned and not shipped:

* Diagnose first. Measurement runs over user-producible open/close/grow
  patterns will rank the fragmentation patterns and find the tipping
  point, using the readable pool state - bitmap, free.cnt, FCB run fields
  - with no production-code changes (project plan PLAN-sams-gc.md, Phase
  0; held outside this repository).
* Decide the trigger. Candidates on the table: repair-and-retry when an
  allocation fails, an eager free-space threshold, or an explicit command
  (PLAN-sams-gc.md Phase 1 decision points).
* Decide the scope. Index runs only, or text plus index. An index-only
  compaction can reuse the relocation machinery: allocg blocks, wholesale
  page copies, delta shifts of the shadows and the FCB, committed
  atomically the way ixreloc commits (edb.file.ixreloc.asm as precedent).
  Text compaction must also rewrite every index word, which encodes SAMS
  pages in the high byte (sams.idx.reorg.asm banner).
* Preserve the invariants. Non-overlap, the guard-page rule after the
  move, consistent windows and shadows (tv.sams.b000/c000, idx.sams.*,
  idx.run.end), untouched dirty flags, and FCB commits atomic per the
  ixreloc precedent (PLAN-sams-gc.md Phase 1; edb.file.ixreloc.asm).

An early compaction sketch exists in [wip-sams-scaling.md](wip-sams-scaling.
md) §6.6.4. It predates the bitmap pool and describes a per-file copying
collector with generation bumps; treat it as history, not as the current
design.

```mermaid
flowchart LR
    subgraph frag["Fragmented: pages free, no fit (current behaviour)"]
        direction TB
        b1["text run"] --> b2["hole too small"] --> b3["index run"] --> b4["hole too small"] --> b5["text run"]
    end
    subgraph compact["After compaction: large contiguous block (PLANNED, not implemented)"]
        direction TB
        c1["text runs packed"] --> c2["index runs packed, guard pages kept"] --> c3["one contiguous free stretch"]
    end
    frag -->|"garbage collection, planned"| compact
```

## Source map

| File | Role |
| --- | --- |
| equ.asm | Pool constants, bitmap layout, FCB field offsets, table geometry (sams.pool.*, edb.table.*, edb.fcb.*, edb.text.resv). |
| sams.pool.asm | Allocator core: init, alloc, free, freecnt, extend, allocix, allocg (bank 6). |
| edb.file.bitmap.asm | Bitmap rebuild from the FCB records; hard/soft mark writers (bank 8). |
| edb.table.asm | FCB table: lazy init, slot 0 seed, alloc/free/save/load (bank 8). |
| edb.file.open.asm | Open-flow spine: flush, snapshot, rebuild, dedupe, Q4, target path (bank 8). |
| edb.file.carve.asm | Shared carve tail: corridor alloc, FCB record, windows, zeroing, honest failures (bank 8). |
| edb.file.ixrun.asm | Index-run growth (ixensure), wholesale page copy (ixmove), shrink (ixfree) (bank 8). |
| edb.file.ixreloc.asm | Index-run relocation: doubling, guarded block, commit (bank 8). |
| edb.file.close.asm | Close cases and the union-extent free (bank 8). |
| edb.file.switch.asm | Buffer switching: activate, winrestore, loaddone, reseed (bank 8). |
| edb.clear.sams.asm | Text-run clear and pool return (bank 5). |
| edb.hipage.alloc.asm | Resident edit-growth bump, bounded by edb.block.end (RAM-resident). |
| fh.file.read.edb.asm | Loader: text extend at page boundaries, ixensure at line boundaries, memfull abort (bank 2). |
| fm.loadfile.asm / fm.callbacks.edb.asm | Load caller and the "Index full." callback (bank 2). |
| sams.idx.reorg.asm | Index format, chunked reorg, the first-boot pool init call (bank 6). |
| main.asm | Per-entry table/pool reseed for power-on parity. |
| data.strings.asm | txt.memfull.load "Index full.", txt.err.toomany "Too many files.". |
| WIP-multi-file-buffer.md | Design lore: §11.12 adjacency, §12 run model, §15 target slots, §23 relocation, §32 corridors. Repository root. |