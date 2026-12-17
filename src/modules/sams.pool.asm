***************************************************************
* FILE......: sams.pool.asm
* Purpose...: SAMS page pool - run-list free-page allocator
***************************************************************
* The editor buffer and (from M1 on) the per-file index/text
* runs need SAMS pages from a managed pool instead of the static
* partition and the bare bump pointer (edb.hipage.alloc). This
* module is the allocator core (wip-sams-scaling.md §6/§13.3,
* WIP-multi-file-buffer.md stage M0): a sorted run list of free
* (start, len) pairs with first-fit allocation, run splitting and
* coalescing on free. Page numbers are 16-bit words from day one
* (decision D4) even though the M0 pool lives inside the 1 MB
* index-addressable range (>41->f2).
*
* M0/M1 geometry - one pool instance, the editor range:
*   base  >41   first pool page. Page >40 is the editor buffer's
*               fixed base page: mem.sams.setup.stevie maps it at
*               boot and the loader/pack paths write into it
*               without allocating, so it is never pool-managed.
*   last  >f3   one past the last pool page (>f2). Pages >f3->ff
*               are reserved for the TI-Basic dump region (session
*               dumps >f3->fe + scratchpad >ff), so the pool never
*               hands them to the editor (M1 step 1).
* The index range >20->3f stays statically reserved for the index
* in M0; M1 reconfigures this pool for the shared range >20->ff
* with per-file runs.
*
* M0 consistency model - resync: the editor buffer is a single
* contiguous range >40..@edb.sams.hipage, grown by the resident
* bump path (edb.hipage.alloc, RAM) that does not touch the pool.
* Every public entry therefore resyncs first (_sams.pool.sync):
* the free run is re-derived from the current buffer top, so the
* pool reflects reality no matter which path grew the buffer.
* sams.pool.alloc also advances @edb.sams.hipage to the allocated
* page - in the single-file model allocating a page grows the
* buffer, and the buffer top is the pool's source of truth for
* the next sync. M1 drops the resync adapter and the hipage side
* effect when per-file runs make the struct authoritative.
*
* The run list itself is M1-ready: runcnt/runs[] hold a general
* sorted run list; M0 entries specialize on the single-run state
* sync produces (free run == runs[0]) and crash on invariant
* violations instead of silently mis-managing pages. M1 generalizes
* the walk and the multi-run coalesce.
*
* Calling convention: parameters in @parm1.., results in
* @outparm1 (the farjump contract - RAM survives bank switches).
* Only tmp0-tmp3 are used (.pushregs 3), the convention every
* caller of a bank-6 driver keeps.
***************************************************************
***************************************************************
* _sams.pool.sync
* Rebuild the run list from the current editor buffer state
***************************************************************
*  bl  @_sams.pool.sync         (private - bank 6 callers only)
*--------------------------------------------------------------
* INPUT
* none - reads @edb.sams.hipage
*--------------------------------------------------------------
* OUTPUT
* Rebuilds the pool struct as a single free run:
*   start = max(sams.pool.base, @edb.sams.hipage + 1)
*   len   = sams.pool.last - start   (0 when exhausted)
*   runcnt = 1, freecnt = len
*--------------------------------------------------------------
* Remarks
* Cheap (~15 instructions) and runs before every public entry,
* so the pool never depends on callers updating it - the buffer
* top is the single source of truth in M0.
********|*****|*********************|**************************
_sams.pool.sync:
        .pushregs 2
        mov   @edb.sams.hipage,tmp0         ; Buffer top
        inc   tmp0                          ; Candidate start = top + 1
        li    tmp1,sams.pool.base           ; >41
        c     tmp0,tmp1
        jgt   _sams.pool.sync.start         ; top+1 > base -> use top+1
        mov   tmp1,tmp0                     ; Start = base
_sams.pool.sync.start:
        li    tmp1,sams.pool.last           ; >100 (one past >ff)
        c     tmp1,tmp0
        jlt   _sams.pool.sync.empty         ; start >= last -> exhausted
        s     tmp0,tmp1                     ; tmp1 = last - start = free len
        b     @_sams.pool.sync.store
_sams.pool.sync.empty:
        clr   tmp1                          ; Len 0 - pool full
_sams.pool.sync.store:
        mov   tmp1,@sams.pool.free.cnt
        mov   tmp0,@sams.pool.runs          ; runs[0].start
        mov   tmp1,@sams.pool.runs+2        ; runs[0].len
        li    tmp1,1
        mov   tmp1,@sams.pool.runcnt
        .popregs 2
***************************************************************
* sams.pool.alloc
* Allocate N pool pages, first fit (M0: single run)
***************************************************************
*  bl  @sams.pool.alloc         (called via rom.farjump: bank 6, slot 26)
*--------------------------------------------------------------
* INPUT
* @parm1    = Number of pages to allocate
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Start page of the allocation, or 0 when the pool
*            cannot satisfy the request
*--------------------------------------------------------------
* Remarks
* Side effect: on success @edb.sams.hipage advances to the
* allocated page (allocating a page grows the editor buffer -
* see the module header). A partial allocation splits the free
* run; consuming the whole run leaves a zero-length run that the
* next sync rebuilds.
********|*****|*********************|**************************
sams.pool.alloc:
        .pushregs 3
        bl    @_sams.pool.sync
        mov   @parm1,tmp0                   ; Count
        jeq   sams.pool.alloc.none          ; Count 0 -> nothing to do
        mov   @sams.pool.runs,tmp1          ; Start = runs[0].start
        mov   @sams.pool.runs+2,tmp2        ; Len = runs[0].len
        c     tmp2,tmp0                     ; Len vs count
        jlt   sams.pool.alloc.none          ; No fit
        mov   tmp1,@outparm1                ; Result = start
        mov   tmp1,@edb.sams.hipage         ; Buffer top = allocated page
        c     tmp2,tmp0                     ; Len vs count (flags refreshed)
        jeq   sams.pool.alloc.consume       ; Full consumption
        ;------------------------------------------------------
        ; Partial: run = (start + count, len - count)
        ;------------------------------------------------------
        mov   tmp0,tmp3
        a     tmp3,tmp1                     ; tmp1 = start + count
        mov   tmp1,@sams.pool.runs
        s     tmp0,tmp2                     ; tmp2 = len - count
        mov   tmp2,@sams.pool.runs+2
        ; freecnt -= count
        mov   @sams.pool.free.cnt,tmp3
        s     tmp0,tmp3
        mov   tmp3,@sams.pool.free.cnt
        b     @sams.pool.alloc.exit
sams.pool.alloc.consume:
        ;------------------------------------------------------
        ; Whole run taken: keep the list shape (start = last,
        ; len = 0); the next sync rebuilds from the new buffer top
        ;------------------------------------------------------
        li    tmp1,sams.pool.last
        mov   tmp1,@sams.pool.runs
        clr   tmp1
        mov   tmp1,@sams.pool.runs+2
        mov   tmp1,@sams.pool.free.cnt
sams.pool.alloc.exit:
        .popregs 3
sams.pool.alloc.none:
        clr   @outparm1
        .popregs 3
***************************************************************
* sams.pool.free
* Return pool pages to the pool (M0: base-prefix coalesce)
***************************************************************
*  bl  @sams.pool.free          (called via rom.farjump: bank 6, slot 27)
*--------------------------------------------------------------
* INPUT
* @parm1    = Start page of the range being freed
* @parm2    = Number of pages
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Remarks
* M0 invariant: the freed range is the editor buffer's allocated
* prefix - it starts at sams.pool.base and ends exactly where
* the free run starts (@parm1 + @parm2 == runs[0].start). The
* merge then extends the free run down over the prefix. Anything
* else (gap, overlap, wrong base) violates the single-run model
* and crashes instead of mis-managing pages. M1 replaces this
* with the general coalesce walk.
*
* The caller resets the buffer top after freeing (edb.clear.sams
* does: lopage..hipage are cleared and the buffer restarts at
* its base page).
********|*****|*********************|**************************
sams.pool.free:
        .pushregs 3
        bl    @_sams.pool.sync
        mov   @parm2,tmp0                   ; flen
        jeq   sams.pool.free.exit           ; Count 0 -> nothing to free
        mov   @parm1,tmp1                   ; fstart
        ;------------------------------------------------------
        ; Invariant 1: fstart == sams.pool.base
        ;------------------------------------------------------
        li    tmp2,sams.pool.base
        c     tmp2,tmp1
        jne   sams.pool.free.crash
        ;------------------------------------------------------
        ; Invariant 2: fstart + flen == runs[0].start (adjacent)
        ;------------------------------------------------------
        mov   tmp1,tmp2
        a     tmp0,tmp2                     ; tmp2 = fstart + flen
        mov   @sams.pool.runs,tmp3          ; rstart
        c     tmp2,tmp3
        jne   sams.pool.free.crash
        ;------------------------------------------------------
        ; Merge: run = (fstart, flen + rlen)
        ;------------------------------------------------------
        mov   @sams.pool.runs+2,tmp3        ; rlen
        a     tmp0,tmp3                     ; tmp3 = flen + rlen
        mov   tmp1,@sams.pool.runs          ; runs[0].start = fstart
        mov   tmp3,@sams.pool.runs+2        ; runs[0].len = flen + rlen
        ; freecnt += flen
        mov   @sams.pool.free.cnt,tmp1
        a     tmp0,tmp1
        mov   tmp1,@sams.pool.free.cnt
sams.pool.free.exit:
        .popregs 3
sams.pool.free.crash:
        mov   r11,@>ffce                    ; \ Save caller address
        bl    @cpu.crash                    ; / Crash and halt system
***************************************************************
* sams.pool.freecnt
* Free page count (for the "SAMS: N free" display)
***************************************************************
*  bl  @sams.pool.freecnt       (called via rom.farjump: bank 6, slot 28)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Free pages in the pool
*--------------------------------------------------------------
* Remarks
* Resyncs first, so the value is always fresh - callers (M2
* switcher dialog, tests) never need to know which path grew the
* buffer last.
********|*****|*********************|**************************
sams.pool.freecnt:
        .pushregs 0
        bl    @_sams.pool.sync
        mov   @sams.pool.free.cnt,tmp0
        mov   tmp0,@outparm1
        .popregs 0