***************************************************************
* FILE......: edb.file.runs.asm
* Purpose...: SAMS run machinery - index-run lifecycle + bitmap rebuild
***************************************************************
* The SAMS run machinery under the lifecycle routines. Index side:
* ixensure keeps the active file's index run growing (extend, or
* relocate through an allocg-guarded block on failure - WIP §23),
* ixmove copies pages wholesale (>b000 src / >c000 dst ping-pong),
* ixfree returns a run to its base page. Bitmap side:
* _edb.file.rebuild re-derives the pool bitmap, free.cnt and
* edb.block.end from the FCB run records (the bitmap is a derived
* cache, §12.7 4B addendum); mark / markresv write the two mark
* tiers - hard (>0100, committed) and soft (>0200, the WIP §32
* growth-corridor reservation).
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* edb.file.ixensure
* Grow the active slot's index run to cover a line's page
***************************************************************
*  bl  @edb.file.ixensure      (called via rom.farjump: bank 8, slot 8)
*--------------------------------------------------------------
* INPUT
* @parm1 = Line number whose index slot is about to be written
*         (the loader calls it at every 2048-line boundary)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = 1 - the run covers the line's page (+ margin)
*             0 - the pool is exhausted (caller: "Index full.")
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 (.pushregs 3 - the table-driver convention). The
* bank-6 extend stub preserves tmp0-tmp3 for the caller. The
* needed count and the ixlen field address ride the stack: the
* table remap clobbers tmp0-tmp3.
*--------------------------------------------------------------
* Remarks
* The index resolves page = lopage + line/2048, so the run must
* be contiguous and cover every page the line count reaches.
* Needed pages = line/2048 + 2: the page holding the line, the
* pages below it, and one margin page - the reorg drivers shift
* one slot past the last line and can thereby touch the page
* above the last used one when the line count is an exact
* multiple of 2048 (sams.idx.clear's +1 margin, per file). The
* growth is sams.pool.extend (contiguous: the page above the run
* end, if free) page by page, and ixlen is committed to the FCB
* slot - the run record stays the authority the rebuild marks
* from. cur = >ffff (no active slot) fails: there is no run to
* grow.
********|*****|*********************|**************************
edb.file.ixensure:
        .pushregs 3
        ;------------------------------------------------------
        ; needed = line/2048 + 2 - computed BEFORE the table
        ; remap: _edb.table.enter clobbers tmp0-tmp3, and the
        ; DIV pattern needs tmp0-tmp2 (same registers as
        ; _idx.samspage.get: the quotient lands in tmp1).
        ;------------------------------------------------------
        mov     @parm1,tmp2                 ; line number (LSW)
        clr     tmp1                        ; MSW = 0
        li      tmp0,2048
        div     tmp0,tmp1                   ; tmp1 = line/2048
        inc     tmp1                        ; + the page holding the line
        inc     tmp1                        ; + reorg margin page
        dect    stack
        mov     tmp1,*stack                 ; [needed] across the remap
        ;------------------------------------------------------
        ; The active slot's index run.
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp0
        ci      tmp0,>ffff
        jeq     _edb.file.ixensure.fail     ; No active slot ([needed] only)
        ; Addressing: AI-idiom (the find/bufrow pattern) - the OLD
        ; 'li tmp3,win+slot0; a tmp3,tmp2' left the bare base in tmp3
        ; (A's sum lands in the SECOND operand, §11.12), so every slot
        ; but 0 read slot 0's run and grew THE WRONG FILE'S index (and
        ; on a full pool reported "Index full." for this file) -
        ; WIP §22.1/§23.
        mov     tmp0,tmp3
        sla     tmp3,8                      ; cur * 256
        ai      tmp3,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp3,tmp0                  ; tmp0 = ixstart
        ai      tmp3,2                      ; -> ixlen field
        mov     *stack,tmp1                 ; tmp1 = needed (peek)
        dect    stack
        mov     tmp3,*stack                 ; [&ixlen] across the loop
        mov     *tmp3,tmp2                  ; tmp2 = ixlen
_edb.file.ixensure.loop:
        c       tmp2,tmp1                   ; ixlen vs needed
        jhe     _edb.file.ixensure.done     ; Covered -> commit
        mov     tmp0,@parm1                 ; Run start
        mov     tmp2,@parm2                 ; Run length
        bl      @sams.pool.extend           ; @outparm1 = 1 taken / 0 none
        mov     @outparm1,tmp3
        ci      tmp3,0
        jne     _edb.file.ixensure.extok    ; Page taken
        ;------------------------------------------------------
        ; Extend failed - the page above the run is taken or past
        ; the pool edge (the allocix top-pack guarantees this for
        ; fresh slots). RELOCATE (§23): a bigger guarded block
        ; elsewhere, pages copied wholesale, FCB + resident state
        ; committed. ixreloc leaves the table UNMAPPED and its own
        ; stack frame balanced; on success coverage is satisfied
        ; (want >= needed), so straight to the report.
        ;------------------------------------------------------
        bl      @_edb.file.ixreloc          ; tmp0=old tmp1=needed tmp2=ixlen
        mov     @outparm1,tmp3
        ci      tmp3,0
        jeq     _edb.file.ixensure.fail2    ; No guarded block fits
        ai      stack,4                     ; Pop [&ixlen] + [needed]
        li      tmp1,1
        mov     tmp1,@outparm1
        .popregs 3
_edb.file.ixensure.extok:
        inc     tmp2                        ; The run grew by one page
        b       @_edb.file.ixensure.loop
_edb.file.ixensure.done:
        mov     *stack,tmp3                 ; &ixlen (peek)
        mov     tmp2,*tmp3                  ; Commit ixlen (mapped)
        bl      @_edb.table.exit
        ai      stack,4                     ; Pop [&ixlen] + [needed]
        li      tmp1,1
        mov     tmp1,@outparm1
        .popregs 3
_edb.file.ixensure.fail:                    ; cur = >ffff: [needed] only
        bl      @_edb.table.exit
        ai      stack,2
        clr     @outparm1
        .popregs 3
_edb.file.ixensure.fail2:                   ; extend/relocate failed: [needed][&ixlen]
        bl      @_edb.table.exit            ; (ixreloc already exited - idempotent)
        ai      stack,4
        clr     @outparm1
        .popregs 3

***************************************************************
* _edb.file.ixreloc
* Relocate the active slot's index run when it cannot grow
***************************************************************
*  bl  @_edb.file.ixreloc       (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = current ixstart of the active slot's index run
* tmp1 = pages needed (the caller's needed count)
* tmp2 = current ixlen (pages to copy)
* The table is MAPPED (the caller's invariant from
* _edb.table.enter).
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = 1 - run relocated: FCB (ixstart/ixlen/idxhi), the
*             resident idx.sams.*, tv.sams.b000 and idx.run.end
*             are committed; the table is left UNMAPPED and
*             shadow-consistent (>b000 shows the run's new
*             current page)
*            0 - no guarded block fits; nothing changed
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 only (the table-driver convention); temporaries ride
* the working stack and are popped before returning. The caller's
* [needed]/[&ixlen] slots are untouched.
*--------------------------------------------------------------
* Remarks
* Why relocate (WIP §23): sams.pool.allocix packs index runs down
* from the pool TOP and runs grow UPWARD through extend - the page
* above an allocix run is out-of-pool (>f3) or another file's run,
* so a fresh-slot run is capped at one page and a file crossing
* 2048 lines died with "Index full." (before the operand fix it
* grew SLOT 0's run instead of its own). The fix: on extend
* failure take a fresh contiguous block of max(needed, 2*ixlen)
* pages - doubling amortises repeat moves - through
* sams.pool.allocg, which additionally requires the page BELOW the
* block to be free, so a relocated run never lands directly above
* anyone's run top and caps its growth (the §11.12 adjacency
* pathology). Then: copy the pages wholesale (>b000 source /
* >c000 destination ping-pong, text window borrowed and restored
* from the shadow), free the old run, shift idx.sams.* /
* tv.sams.b000 / idx.run.end by the delta, and commit the FCB.
* idxhi commits as the run end (new+want-1): over-marking the
* unused tail is harmless (the run is allocated whole anyway) and
* edb.table.save re-establishes the true used top at the next
* snapshot. edb.block.end is NOT refreshed here - loaddone runs a
* full rebuild once the load lands.
* Failure is honest: no guarded block of the requested size fits
* (exhaustion or fragmentation) -> 0, and the caller shows
* "Index full."; compaction is B3/GC territory.
********|*****|*********************|**************************
_edb.file.ixreloc:
        ; r11 rides the frame: the allocg/free calls below leave
        ; the pool module's return point in r11 (the far-stub
        ; convention), so the exits must restore it from the stack -
        ; the bare 'b *r11' form jumped back into the middle of the
        ; allocg continuation and spun there (WIP §23).
        .pushregs 3
        ;---- want = max(needed, 2*ixlen) ----
        mov     tmp2,tmp3
        sla     tmp3,1                      ; 2 * ixlen
        c       tmp1,tmp3                   ; needed vs 2x (flags: needed-2x)
        jlt     _edb.file.ixreloc.want      ; needed < 2x -> want = 2x
        mov     tmp1,tmp3                   ; want = needed
_edb.file.ixreloc.want:
        dect    stack
        mov     tmp3,*stack                 ; [want] across everything below
        bl      @_edb.table.exit            ; Free >b000 for the move (shadow-consistent)
        mov     tmp3,@parm1
        bl      @sams.pool.allocg           ; @outparm1 = start / 0
        mov     @outparm1,tmp1              ; tmp1 = newstart
        ci      tmp1,0
        jeq     _edb.file.ixreloc.fail      ; No guarded block fits
        ;---- Copy the pages, then free the old run. The three
        ; values spill across ixmove (which clobbers tmp0-tmp3);
        ; the pops are LIFO: pages/new/old.
        dect    stack
        mov     tmp0,*stack                 ; [old]
        dect    stack
        mov     tmp1,*stack                 ; [new]
        dect    stack
        mov     tmp2,*stack                 ; [pages]
        bl      @_edb.file.ixmove           ; tmp0=old tmp1=new tmp2=pages
        mov     *stack+,tmp2                ; pages
        mov     *stack+,tmp1                ; new
        mov     *stack+,tmp0                ; old
        ;---- The old run goes back to the pool (marked pages only
        ; count - it was marked when carved).
        mov     tmp0,@parm1
        mov     tmp2,@parm2
        bl      @sams.pool.free             ; Preserves tmp0-tmp2
        ;---- Shift the resident index state + shadow by
        ; delta = new - old (signed word arithmetic; pages fit).
        mov     tmp1,tmp3
        s       tmp0,tmp3                   ; tmp3 = delta (dst-src, dst=op2)
        mov     @idx.sams.lopage,tmp0
        a       tmp3,tmp0                   ; lopage + delta (sum -> op2)
        mov     tmp0,@idx.sams.lopage
        mov     @idx.sams.hipage,tmp0
        a       tmp3,tmp0
        mov     tmp0,@idx.sams.hipage
        mov     @idx.sams.page,tmp0
        a       tmp3,tmp0
        mov     tmp0,@idx.sams.page         ; New current index page
        mov     tmp0,@tv.sams.b000          ; Shadow follows the resident
        ;---- idx.run.end = new + want (exclusive end, the
        ; pool.init/sams.idx.clear semantics).
        mov     *stack,tmp0                ; want (peek; [want] is top)
        a       tmp1,tmp0                   ; tmp0 = new + want (sum -> op2)
        mov     tmp0,@idx.run.end
        ;---- Commit the FCB: ixstart=new, ixlen=want,
        ; idxhi=end-1. [new] spills across table.enter (which
        ; clobbers tmp0-tmp3); [want] stays under it.
        dect    stack
        mov     tmp1,*stack                 ; [new] above [want]
        bl      @_edb.table.enter           ; Map >1f
        mov     *stack+,tmp1                ; new (top=[want])
        mov     *stack,tmp0                ; want (peek)
        mov     @edb.tbl.cur,tmp2
        sla     tmp2,8                      ; cur * 256
        ai      tmp2,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     tmp1,*tmp2                  ; ixstart = new
        ai      tmp2,2                      ; -> ixlen field
        mov     tmp0,*tmp2                  ; ixlen = want
        ai      tmp2,-18                    ; -> idxhi field (offset 228)
        mov     tmp1,tmp3
        a       tmp0,tmp3                   ; tmp3 = new + want
        dec     tmp3
        mov     tmp3,*tmp2                  ; idxhi = run end - 1 (inclusive)
        bl      @_edb.table.exit            ; >b000 <- shadow = new current page
        ai      stack,2                     ; Pop [want]
        li      tmp1,1
        mov     tmp1,@outparm1
        .popregs 3
_edb.file.ixreloc.fail:
        ai      stack,2                     ; Pop [want]
        clr     @outparm1
        .popregs 3

***************************************************************
* _edb.file.ixmove
* Copy whole SAMS pages from one run to another (window ping-pong)
***************************************************************
*  bl  @_edb.file.ixmove        (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = source run start page
* tmp1 = destination run start page
* tmp2 = number of pages to copy (>= 1)
*--------------------------------------------------------------
* OUTPUT
* none - each destination page holds a byte-exact copy of its
* source counterpart
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 only (the caller's frame is .pushregs 3); one stack
* slot carries the paired running page numbers packed as
* (old<<8)|new. Both numbers stay <= >f2, so the per-iteration
* >0101 increment can never carry from the low byte into the high.
*--------------------------------------------------------------
* Remarks
* Per page: map the source into >b000 (idx.top) and the destination
* into >c000 - borrowing the TEXT window - and copy 4 KB word-wise.
* xsams.page.set takes its inputs in tmp0/tmp1 and preserves tmp2+
* (the reorg's mapwindow loop relies on exactly that), so the page
* counter survives the calls. The borrow is invisible outside this
* routine: mapping calls never update the shadow table, and >c000
* is reloaded from tv.sams.c000 before returning (the same
* discipline as mem.sams.dialogs.on/off and the reorg window). The
* caller must guarantee nothing touches the text window between the
* call and the restore - true on the only path (the loader's
* ixensure): the line's record already sits in the text page and the
* next text access happens after ixensure returns. >b000 is left on
* the last source page; the caller re-points it through the shadow
* (ixreloc's table.exit).
********|*****|*********************|**************************
_edb.file.ixmove:
        dect    stack
        mov     r11,*stack                 ; [r11] - the xsams.page.set BLs
                                           ; below are plain calls into the
                                           ; RAM library (>25d6): each one
                                           ; overwrites r11 with its own
                                           ; return point, so the real
                                           ; return address must ride the
                                           ; stack (WIP §23)
        sla     tmp0,8
        a       tmp1,tmp0                   ; tmp0 = (old<<8)|new (sum -> op2)
        dect    stack
        mov     tmp0,*stack                 ; [packed]
_edb.file.ixmove.loop:
        ;---- Map the source page -> >b000 ----
        mov     *stack,tmp0
        srl     tmp0,8                      ; tmp0 = old page number
        li      tmp1,idx.top                ; >b000
        bl      @xsams.page.set
        ;---- Map the destination page -> >c000 (borrowed) ----
        mov     *stack,tmp0
        sla     tmp0,8                      ; Low byte -> high
        swpb    tmp0                        ; tmp0 = new page number
        li      tmp1,>c000
        bl      @xsams.page.set
        ;---- Copy 4 KB: >b000 -> >c000, 2048 words ----
        li      tmp0,idx.top
        li      tmp1,>c000
        li      tmp3,>800                   ; 2048 words
_edb.file.ixmove.cp:
        mov     *tmp0,*tmp1
        ai      tmp0,2
        ai      tmp1,2
        dec     tmp3
        jne     _edb.file.ixmove.cp
        ;---- Advance both page numbers; next page ----
        mov     *stack,tmp3
        ai      tmp3,>0101                  ; +1 to each byte (no cross-carry)
        mov     tmp3,*stack
        dec     tmp2
        jne     _edb.file.ixmove.loop
        ;---- Restore the borrowed text window from the shadow ----
        ai      stack,2                     ; Pop [packed]
        mov     @tv.sams.c000,tmp0
        li      tmp1,>c000
        bl      @xsams.page.set
        mov     *stack+,r11                 ; Real return address (the BL
                                            ; above left its own in r11)
        b       *r11

***************************************************************
* edb.file.ixfree
* Free the active slot's index run above its base page
***************************************************************
*  bl  @edb.file.ixfree        (called via rom.farjump: bank 8, slot 9)
*--------------------------------------------------------------
* INPUT
* none (acts on the active slot)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0-tmp3 (.pushregs 3 - the table-driver convention).
*--------------------------------------------------------------
* Remarks
* edb.clear.sams (^N / new file) calls this after returning the
* text run: the index run shrinks back to its base page (ixlen =
* 1 in the FCB), mirroring the boot seed so the rebuild
* reproduces it exactly. Pages [ixstart+1 .. ixstart+ixlen-1]
* go back to the pool (sams.pool.free counts marked pages, so
* the ledger stays exact even past pages the resident paths
* consumed unmarked). cur = >ffff -> nothing to do. The text run
* is NOT touched here (clear.sams frees it); the multi-file
* newfile Q4 / close paths reuse this for per-slot reclaim.
********|*****|*********************|**************************
edb.file.ixfree:
        .pushregs 3
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp0
        ci      tmp0,>ffff
        jeq     _edb.file.ixfree.exit       ; No active slot
        ; AI-idiom addressing - the old 'li/a' pair left the bare base
        ; in tmp3 (sum lands in op2), freeing SLOT 0's run however many
        ; slots were active: ^N on any buffer but #1 corrupted the boot
        ; buffer's record and leaked its pages (WIP §23).
        mov     tmp0,tmp3
        sla     tmp3,8                      ; cur * 256
        ai      tmp3,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp3,tmp0                  ; tmp0 = ixstart
        ai      tmp3,2                      ; -> ixlen field
        mov     *tmp3,tmp1                  ; tmp1 = ixlen
        ci      tmp1,1
        jhe     _edb.file.ixfree.free       ; ixlen >= 1 (count 0: no-op)
        li      tmp1,1                      ; ixlen = 0 (unreachable): -> 1
        b       @_edb.file.ixfree.reset
_edb.file.ixfree.free:
        dec     tmp1                        ; count = ixlen - 1 (>= 0)
        inc     tmp0                        ; start = ixstart + 1
        mov     tmp0,@parm1
        mov     tmp1,@parm2
        bl      @sams.pool.free             ; count 0 = harmless no-op
_edb.file.ixfree.reset:
        li      tmp2,1
        mov     tmp2,*tmp3                  ; ixlen = 1 (mapped)
_edb.file.ixfree.exit:
        bl      @_edb.table.exit
        .popregs 3

***************************************************************
* _edb.file.rebuild
* Rebuild the SAMS page pool bitmap from the FCB run table
***************************************************************
*  bl  @_edb.file.rebuild       (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* none (reads the FCB table through the >b000 window)
*--------------------------------------------------------------
* OUTPUT
* The bitmap marks exactly the pages the in-use slots own:
* each slot's text run [txstart, txstart+txlen-1] plus its used
* extent [txstart, txend], and its index run [ixstart,
* ixstart+ixlen-1] plus [ixstart, idxhi]. free.cnt is
* recomputed as count - marked. edb.block.end is recomputed as
* the first marked page above the active slot's txend (the
* resident bump's growth limit), or the pool end. After a
* rebuild the bitmap agrees with the run records by construction,
* so neither the resident bump nor _idx.samspage.get has to mark
* pages themselves (§12.7 4B addendum).
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The slot pointer lives on the stack
* across the _edb.file.mark calls, which clobber every tmp.
*--------------------------------------------------------------
* Remarks
* A slot is marked in-use by a non-zero state word (>ffff set
* by edb.table.alloc / the slot-0 seed). Free slots (state 0)
* are skipped, so their uninitialised run fields are never
* read. The used extents (txend, idxhi) are only meaningful
* once a slot has been saved or seeded; slot 0's seed sets
* them, and every other in-use slot has been through
* edb.table.save at least once before activate rebuilds.
***************************************************************
_edb.file.rebuild:
        .pushregs 4
        bl    @_edb.table.enter             ; Map table -> >b000
        ;------------------------------------------------------
        ; Clear the bitmap (every page free)
        ;------------------------------------------------------
        li    tmp0,sams.pool.count          ; 211 pool pages
        li    tmp1,sams.pool.bitmap
        clr   tmp2
_edb.file.rebuild.clear:
        movb  tmp2,*tmp1+                   ; Stored byte = high byte = 0
        dec   tmp0
        jne   _edb.file.rebuild.clear
        ;------------------------------------------------------
        ; Walk the ten slots, marking the runs of in-use slots.
        ; The slot pointer lives on the stack because
        ; _edb.file.mark clobbers tmp0-tmp4.
        ;------------------------------------------------------
        li    tmp0,edb.table.win + edb.table.slot0
        dect  stack
        mov   tmp0,*stack                   ; [&slot]
_edb.file.rebuild.slot:
        mov   *stack,tmp1                   ; tmp1 = &slot
        ; Past the last slot? (the walk covers every physical slot)
        ci    tmp1,edb.table.win + edb.table.slot0 + edb.table.size
        jhe   _edb.file.rebuild.block       ; Yes -> block end + free.cnt
        ; Is the slot in use? (state word: >ffff in use, 0 free)
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,0
        jeq   _edb.file.rebuild.next        ; Free slot -> skip
        ;---- Text reservation (txend, txstart+txlen-1] - SOFT
        ; (§32): the carve-time corridor beyond the used extent.
        ; markresv skips the inverted range itself when the run
        ; grew past its allocation (the loader extends without
        ; committing txlen); the used-extent mark below covers
        ; those pages as hard.
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.txlen
        mov   *tmp0,tmp2                    ; tmp2 = txlen
        ai    tmp1,edb.fcb.txstart
        mov   *tmp1,tmp1                    ; tmp1 = txstart
        a     tmp1,tmp2                     ; tmp2 = txstart+txlen (excl)
        dec   tmp2                          ; tmp2 = allocation top (incl)
        mov   *stack,tmp1
        ai    tmp1,edb.fcb.txend
        mov   *tmp1,tmp0                    ; tmp0 = txend
        inc   tmp0                          ; tmp0 = resv start = txend+1
        mov   tmp2,tmp1                     ; tmp1 = resv end = alloc top
        bl    @_edb.file.markresv
        ;---- Text used extent [txstart, txend] ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.txstart
        mov   *tmp0,tmp0                    ; tmp0 = txstart
        ai    tmp1,edb.fcb.txend
        mov   *tmp1,tmp1                    ; tmp1 = txend
        bl    @_edb.file.mark
        ;---- Index run [ixstart, ixstart+ixlen-1] ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.ixstart
        mov   *tmp0,tmp0                    ; tmp0 = ixstart
        ai    tmp1,edb.fcb.ixlen
        mov   *tmp1,tmp1                    ; tmp1 = ixlen
        dec   tmp1
        a     tmp0,tmp1                     ; tmp1 = ixstart+ixlen-1
        bl    @_edb.file.mark
        ;---- Index used extent [ixstart, idxhi] ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.ixstart
        mov   *tmp0,tmp0                    ; tmp0 = ixstart
        ai    tmp1,edb.fcb.idxhi
        mov   *tmp1,tmp1                    ; tmp1 = idxhi
        bl    @_edb.file.mark
_edb.file.rebuild.next:
        mov   *stack,tmp1
        ai    tmp1,edb.table.slotsize
        mov   tmp1,*stack                   ; &slot += slotsize
        b     @_edb.file.rebuild.slot
        ;------------------------------------------------------
        ; edb.block.end: the highest page the active file's
        ; resident bump may grow into (exclusive). The bump is
        ; bounded by the first pool page marked above the active
        ; slot's saved top OR reserved-corridor top (WIP §32,
        ; whichever is higher) - another open file's run - or
        ; the pool end when nothing is marked above. The pages
        ; the bump itself consumed stay unmarked (the 4A model);
        ; the next save+rebuild pair captures them (save
        ; refreshes txend to edb.sams.hipage), and every
        ; pool.alloc is preceded by exactly that pair (edb.file.
        ; prepare steps 1/1b), so an alloc can never hand out a
        ; bumped page. cur = >ffff (no active slot) -> the pool
        ; end, today's bound.
        ;------------------------------------------------------
_edb.file.rebuild.block:
        mov     @edb.tbl.cur,tmp1           ; Active slot (>ffff = none)
        ci      tmp1,>ffff
        jeq     _edb.file.rebuild.blocknone
        mov     tmp1,tmp0
        sla     tmp0,8                      ; slot * 256
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov     *tmp0,tmp4                  ; tmp4 = ACTIVE slot's txend
        ;---- WIP §32: start the scan above the WHOLE reserved
        ; allocation, corridor included. The slot's own soft marks
        ; sit between txend and the allocation top; starting at
        ; txend+1 would bound the bump at the saved top and every
        ; edit past it would crash into its own reservation.
        ; Candidate = max(txend+1, txstart+txlen); the extra reads
        ; happen inside the table window (tmp2/tmp3 survive the
        ; exit - only tmp0-1 are documented clobbers).
        mov     tmp1,tmp2
        sla     tmp2,8                      ; slot * 256
        ai      tmp2,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     *tmp2,tmp2                  ; tmp2 = txstart
        mov     tmp1,tmp3
        sla     tmp3,8
        ai      tmp3,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov     *tmp3,tmp3                  ; tmp3 = txlen
        a       tmp2,tmp3                   ; tmp3 = txstart+txlen (excl)
        inc     tmp4                        ; txend+1
        c       tmp4,tmp3                   ; candidates (flags tmp4-tmp3)
        jhe     _edb.file.rebuild.blockorg  ; txend+1 already higher
        mov     tmp3,tmp4                   ; candidate = allocation top
_edb.file.rebuild.blockorg:
        bl      @_edb.table.exit            ; (clobbers tmp0-1 only)
        ; &bitmap[index] = (txend+1) + (bitmap - base): the folded
        ; constant rides tmp1 and A's sum (op2) lands the POINTER back
        ; in tmp1 where the scan expects it. The old form put the sum
        ; in the wrong register twice over - the scan started at
        ; bitmap[0], immediately hit slot 0's always-marked index base,
        ; and set edb.block.end to >20 for EVERY active slot: below the
        ; text run itself, a latent crash-on-edit-growth via
        ; edb.hipage.alloc (WIP §22.1/§23).
        li      tmp1,sams.pool.bitmap - sams.pool.base
        a       tmp4,tmp1                   ; tmp1 = &bitmap[index] (sum -> op2)
        li      tmp0,sams.pool.bitmap + sams.pool.count
        s       tmp1,tmp0                   ; tmp0 = count - index = pages left
        ci      tmp0,0                      ; S's sign flags are unreliable - refresh
        jeq     _edb.file.rebuild.blocklast ; txend at the pool edge
_edb.file.rebuild.blockscan:
        movb    *tmp1,tmp2                  ; byte (high half)
        ci      tmp2,0
        jne     _edb.file.rebuild.blockfound
        inc     tmp1
        dec     tmp0
        jne     _edb.file.rebuild.blockscan
_edb.file.rebuild.blocklast:
        li      tmp1,sams.pool.last         ; nothing marked above
        b       @_edb.file.rebuild.blockend
_edb.file.rebuild.blockfound:
        li      tmp2,sams.pool.bitmap
        s       tmp2,tmp1                   ; index
        li      tmp2,sams.pool.base
        a       tmp2,tmp1                   ; page = base + index
_edb.file.rebuild.blockend:
        mov     tmp1,@edb.block.end
        b       @_edb.file.rebuild.count
_edb.file.rebuild.blocknone:
        bl      @_edb.table.exit
        li      tmp1,sams.pool.last
        mov     tmp1,@edb.block.end
        ;------------------------------------------------------
        ; free.cnt = count - marked pages
        ;------------------------------------------------------
_edb.file.rebuild.count:
        li    tmp0,sams.pool.count
        li    tmp1,sams.pool.bitmap
        clr   tmp2                          ; Marked count
        clr   tmp3                          ; Byte scratch (low byte 0)
_edb.file.rebuild.scan:
        movb  *tmp1,tmp3                    ; tmp3 high byte = bitmap byte
        ci    tmp3,0
        jeq   _edb.file.rebuild.scan.free
        inc   tmp2                          ; Marked -> count it
_edb.file.rebuild.scan.free:
        inc   tmp1
        dec   tmp0
        jne   _edb.file.rebuild.scan
        li    tmp1,sams.pool.count
        s     tmp2,tmp1                     ; tmp1 = count - marked
        mov   tmp1,@sams.pool.free.cnt
        ai    stack,2                       ; Pop [&slot]
        .popregs 4

***************************************************************
* _edb.file.mark
* Mark a range of pool pages allocated in the bitmap
***************************************************************
*  bl  @_edb.file.mark          (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = First page, tmp1 = Last page (both inclusive)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp4
*--------------------------------------------------------------
* Remarks
* Stores >0100 (a 1 in the HIGH byte - the MOVB convention of
* sams.pool.asm) over bitmap[start-base .. end-base]. An empty
* or inverted range (end < start, e.g. an uninitialised used
* extent of 0) is skipped, so callers may pass the used extent
* unconditionally. Marking is idempotent - overlapping ranges
* (a run and its used extent) are harmless.
***************************************************************
_edb.file.mark:
        c     tmp1,tmp0                     ; end - start
        jlt   _edb.file.mark.exit           ; end < start -> empty range
        mov   tmp1,tmp2
        s     tmp0,tmp2                     ; tmp2 = end - start
        inc   tmp2                          ; tmp2 = page count (>= 1)
        li    tmp3,sams.pool.base
        s     tmp3,tmp0                     ; tmp0 = start - base (index)
        li    tmp3,sams.pool.bitmap
        a     tmp3,tmp0                     ; tmp0 = &bitmap[index]
        li    tmp4,>0100                    ; Allocated mark (byte = 1)
_edb.file.mark.loop:
        movb  tmp4,*tmp0+
        dec   tmp2
        jne   _edb.file.mark.loop
_edb.file.mark.exit:
        b     *r11

***************************************************************
* _edb.file.markresv
* Soft-mark a reserved range in the pool bitmap (WIP §32)
***************************************************************
*  bl  @_edb.file.markresv     (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = Start page
* tmp1 = End page (inclusive)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp4 (leaf - no stack, no pushregs), like
* _edb.file.mark.
*--------------------------------------------------------------
* Remarks
* Identical to _edb.file.mark except the stored byte: >0200 (a 2
* in the HIGH byte) marks the range RESERVED-but-uncommitted -
* the carve-time text corridor beyond txend. Every allocator
* (alloc/allocix/allocg) treats any non-zero byte as taken, so
* the reservation holds; sams.pool.extend alone distinguishes the
* tiers (hard refuses, the run's own loader walks soft); and
* _edb.file.rebuild re-derives every mark from the run records
* each cycle, so a stray soft byte never outlives its record.
* Same empty/inverted-range skip and idempotence as mark.
***************************************************************
_edb.file.markresv:
        c     tmp1,tmp0                     ; end - start
        jlt   _edb.file.markresv.exit       ; end < start -> empty range
        mov   tmp1,tmp2
        s     tmp0,tmp2                     ; tmp2 = end - start
        inc   tmp2                          ; tmp2 = page count (>= 1)
        li    tmp3,sams.pool.base
        s     tmp3,tmp0                     ; tmp0 = start - base (index)
        li    tmp3,sams.pool.bitmap
        a     tmp3,tmp0                     ; tmp0 = &bitmap[index]
        li    tmp4,>0200                    ; Reserved mark (byte = 2)
_edb.file.markresv.loop:
        movb  tmp4,*tmp0+
        dec   tmp2
        jne   _edb.file.markresv.loop
_edb.file.markresv.exit:
        b     *r11
