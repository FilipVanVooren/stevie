***************************************************************
* FILE......: edb.file.ixreloc.asm
* Purpose...: Index-run relocation via guarded blocks (§23)
***************************************************************
* Index-run relocation (§23): when extend cannot grow a run upward, take
* a guarded contiguous block (allocg requires the page below to be free,
* so a moved run never caps another run's growth), copy it wholesale with
* ixmove, free the old run, shift idx.sams.* / shadows / idx.run.end by
* the delta and commit the FCB. Failure is honest: "Index full.".
*
* Extracted verbatim from edb.file.asm / edb.file.runs.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §35): pure move,
* no logic changes; routine banners kept as-is.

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

