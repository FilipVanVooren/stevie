***************************************************************
* FILE......: edb.file.carve.asm
* Purpose...: Shared slot-carve tail - corridor alloc, record, windows, fails
***************************************************************
* The shared carve tail every fresh slot enters (WIP-multi-file-buffer.md
* §12.5 step 4 onward): allocate the text run (1 page + the edb.text.resv
* growth corridor, degrading to the bare page under pool pressure), take
* the index run from the pool top, record both in the slot's FCB, point
* the >b000/>c000 windows at the runs, zero the index run, and report
* failures honestly ("Index full." / "Too many files."). edb.file.open.asm
* jumps here on success and on the digit-key target path; the fail
* handlers release whatever was taken and hand >fffe back to the caller.
*
* Extracted verbatim from edb.file.asm (via edb.file.open.asm) on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §35): pure move,
* no logic changes; routine banners kept as-is.
***************************************************************
_edb.file.prepare.newslot.ok:
        ;------------------------------------------------------
        ; 4. Carve the runs: text of 1 + edb.text.resv pages
        ;    (ascending first fit - the extra pages are the WIP
        ;    §32 growth corridor; under pool pressure degrade to
        ;    the bare 1 page and tight packing returns - honest),
        ;    then 1-page index (allocix - from the pool TOP, so
        ;    the index run never sits directly above the text
        ;    run's growth path; see sams.pool.allocix).
        ;------------------------------------------------------
        li      tmp0,1 + edb.text.resv
        mov     tmp0,@parm1                  ; N = 1 + corridor
        bl      @sams.pool.alloc             ; @outparm1 = start / 0
        mov     @outparm1,tmp1               ; tmp1 = txstart
        ci      tmp1,0
        jne     _edb.file.prepare.tx.full    ; Corridor fit - the
        ;---- degrade: retry the bare 1 page under pressure ----
        li      tmp0,1
        mov     tmp0,@parm1
        bl      @sams.pool.alloc
        mov     @outparm1,tmp1
        ci      tmp1,0
        jne     _edb.file.prepare.deg.ok     ; bare page got
        b       @_edb.file.prepare.fail.tx   ; pool exhausted (the
                                            ; fail handlers sit past
                                            ; the tail - b @ only)
_edb.file.prepare.deg.ok:
        li      tmp3,1                       ; allocated extent
        b       @_edb.file.prepare.tx.ok
_edb.file.prepare.tx.full:
        li      tmp3,1 + edb.text.resv       ; allocated extent
_edb.file.prepare.tx.ok:
        ;---- N rides the stack across allocix + table.enter ----
        dect    stack
        mov     tmp3,*stack                  ; [N] (deepest)
        bl      @sams.pool.allocix           ; @outparm1 = page / 0
        mov     @outparm1,tmp2               ; tmp2 = ixstart
        ci      tmp2,0
        jne     _edb.file.prepare.ix.ok      ; Return the text run
        b       @_edb.file.prepare.fail.ix
_edb.file.prepare.ix.ok:
        ;------------------------------------------------------
        ; Record the runs in the slot (slot i at win + 8 + i*256).
        ; table.enter clobbers tmp0-tmp3, so the run values ride
        ; the stack across it (tmp4 = the slot survives).
        ;------------------------------------------------------
        dect    stack
        mov     tmp2,*stack                  ; [ixstart]
        dect    stack
        mov     tmp1,*stack                  ; [txstart] (top)
        bl      @_edb.table.enter
        mov     *stack+,tmp1                 ; txstart
        mov     *stack+,tmp2                 ; ixstart
        mov     *stack+,tmp3                 ; N (WIP §32)
        mov     tmp4,tmp0
        sla     tmp0,8                       ; slot * 256
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     tmp1,*tmp0                   ; txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov     tmp3,*tmp0                   ; txlen = allocated extent
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov     tmp1,*tmp0                   ; txend = txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     tmp2,*tmp0                   ; ixstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixlen
        li      tmp3,1
        mov     tmp3,*tmp0                   ; ixlen = 1
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.idxhi
        mov     tmp2,*tmp0                   ; idxhi = ixstart
        bl      @_edb.table.exit
        ;------------------------------------------------------
        ; 5. Shared tail: window setup + zero the index run.
        ;    The tail reads the run record from the slot's FCB.
        ;------------------------------------------------------
        b       @_edb.file.prepare.windows
_edb.file.prepare.windows:
        ;------------------------------------------------------
        ; 5/6. Shared tail (tmp4 = slot): read the run record
        ;      from the slot's FCB image, point the resident at
        ;      the runs, then zero the index run. The FCB is the
        ;      authority (the reuse path's seed and the newslot
        ;      path's recording both land there), and tmp4 -
        ;      unlike tmp1/tmp2 - survives the table helpers.
        ;      The helpers clobber tmp0-tmp3, so the run values
        ;      ride a stack frame across the exit. The window
        ;      setup comes after: ixclear's film clobbers
        ;      tmp0-tmp3, and the shadows must name the new
        ;      pages before tv.reset anyway - idx.init derives
        ;      lopage from tv.sams.b000, and the skip-path
        ;      window restore re-points >b000 after ixclear
        ;      left it on the last cleared page.
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     *tmp0,tmp1                   ; tmp1 = txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp0,tmp2                   ; tmp2 = ixstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixlen
        mov     *tmp0,tmp3                   ; tmp3 = ixlen
        mov     tmp4,tmp0
        sla     tmp0,8                       ; slot * 256
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov     *tmp0,tmp0                   ; tmp0 = txlen
        dect    stack
        mov     tmp0,*stack                  ; [txlen] (deepest of the four)
        dect    stack
        mov     tmp3,*stack                  ; [ixlen]
        dect    stack
        mov     tmp2,*stack                  ; [ixstart]
        dect    stack
        mov     tmp1,*stack                  ; [txstart] (top)
        bl      @_edb.table.exit
        mov     *stack+,tmp1                 ; txstart
        mov     *stack+,tmp2                 ; ixstart
        mov     tmp2,@tv.sams.b000           ; Shadow: index window = ixstart
        mov     tmp1,@tv.sams.c000           ; Shadow: text window = txstart
        ; Map the windows. Each page is reloaded from its shadow
        ; right before the mapping, so a page.set that clobbers
        ; tmp0 cannot leak into the next mapping (the old
        ; `mov tmp1,tmp0` chained them through the wrong
        ; register and pointed >c000 at the index base / 0).
        mov     @tv.sams.b000,tmp0           ; tmp0 = ixstart
        li      tmp1,>b000
        bl      @xsams.page.set              ; >b000 <- index run base
        mov     @tv.sams.c000,tmp0           ; tmp0 = txstart
        mov     tmp0,@edb.sams.page          ; \ The resident buffer
        mov     tmp0,@edb.sams.lopage        ; |  bounds point at
        mov     tmp0,@edb.sams.hipage        ; /  the text run base
        li      tmp1,>c000
        bl      @xsams.page.set              ; >c000 <- text run base
        ;---- zero the index run ([ixlen] pages from ixstart) ----
        mov     *stack,tmp0                  ; [ixlen] peek
        ci      tmp0,0
        jeq     _edb.file.prepare.windows.noclear
        mov     @tv.sams.b000,tmp3           ; page runner = ixstart
        bl      @_edb.file.prepare.ixclear   ; pops [ixlen]
        b       @_edb.file.prepare.windows.txzero
_edb.file.prepare.windows.noclear:
        ai      stack,2                      ; pop [ixlen] (unreachable: >= 1)
_edb.file.prepare.windows.txzero:
        ;---- zero the text page through >c000 ----
        ; A freshly prepared slot starts empty. The open flow's
        ; DSR read overwrites the page anyway, but the carve flow
        ; (a digit/chord on a free slot, WIP §15) has no load: an
        ; unowned page can hold a previous tenant's tail, and a
        ; New file must start empty - the discipline the chord's
        ; private path carried (§14), now shared by every flow.
        ; txlen is 1 at record time in every flow (the record
        ; step writes 1; the reuse path only reaches an untouched
        ; boot slot), so one page suffices; the 0 guard mirrors
        ; ixclear's. film clobbers r11, but prepare's .popregs 4
        ; restores the link from its frame - the inline-film
        ; discipline the module already uses.
        mov     *stack,tmp0                  ; [txlen] peek
        ci      tmp0,0
        jeq     _edb.file.prepare.windows.txdone
        bl      @film
              data >c000,>00,idx.size
_edb.file.prepare.windows.txdone:
        ai      stack,2                      ; pop [txlen]
        ;------------------------------------------------------
        ; The one-shot skip: tv.reset's idx.init -> sams.idx.clear
        ; must not run its single-file range clear (it could wipe
        ; other open files' index runs); the run is already
        ; zeroed above.
        ;------------------------------------------------------
_edb.file.prepare.skipflag:
        seto    tmp0
        mov     tmp0,@idx.clear.skip
        ;------------------------------------------------------
        ; Fresh editor reset for the new slot (bank 7 stub).
        ; idx.init derives lopage from the shadow (= ixstart);
        ; edb.init's next_free.ptr = edb.top lands on the text
        ; run base mapped at >c000.
        ;------------------------------------------------------
        bl      @tv.reset
        ;------------------------------------------------------
        ; The fresh buffer is clean: edb.init leaves edb.dirty
        ; (and autoinsert) alone - its other callers gate them
        ; upstream, but prepare may run with the outgoing buffer
        ; dirty/inserting. The snapshot below must not carry
        ; that over.
        ;------------------------------------------------------
        clr     @edb.dirty
        clr     @edb.autoinsert
        ;------------------------------------------------------
        ; 7. Snapshot the fresh state into the slot, mark it
        ;    active, rebuild the pool bitmap from the run table.
        ;------------------------------------------------------
        mov     tmp4,@parm1
        bl      @edb.table.save              ; save(slot)
        mov     tmp4,@parm1
        bl      @edb.table.load              ; load(slot): cur, slot.num
        bl      @_edb.file.rebuild           ; Mark the new slot's runs
        ;------------------------------------------------------
        ; 8. Resync the loader's text-run top to the freshly
        ;    activated buffer. fh.file.read.edb sizes its grow
        ;    calls as fh.sams.hipage - edb.sams.lopage + 1, but
        ;    indicator1 copies edb.sams.hipage into
        ;    fh.sams.hipage BEFORE this switch runs - so without
        ;    this the first grow of a multi-file load asked for
        ;    (stale_top - new_base + 1) pages, found them taken,
        ;    and died with "Index full." two records in (WIP §23).
        ;------------------------------------------------------
        mov     @edb.sams.hipage,tmp0
        mov     tmp0,@fh.sams.hipage
        ;------------------------------------------------------
        ; Report: fresh slot prepared - the caller loads into it.
        ;------------------------------------------------------
        mov     tmp4,@outparm1
        clr     @outparm2
        mov     *stack+,@parm1               ; Restore the descriptor
        .popregs 4
_edb.file.prepare.fail.tx:
        ;------------------------------------------------------
        ; The pool could not provide a text run: release the
        ; slot and report failure.
        ;------------------------------------------------------
        mov     tmp4,@parm1
        bl      @edb.table.free
        b       @_edb.file.prepare.fail.out
_edb.file.prepare.fail.ix:
        ;------------------------------------------------------
        ; No room for the index run: return the text run - the
        ; FULL allocated extent, corridor included (WIP §32; [N]
        ; rides on top of the descriptor, so popping it here also
        ; restores the frame fail.out expects) - then the slot.
        ;------------------------------------------------------
        mov     *stack+,tmp0                 ; N = allocated extent
        mov     tmp1,@parm1                  ; start = txstart
        mov     tmp0,@parm2                  ; count = N
        bl      @sams.pool.free
        mov     tmp4,@parm1
        bl      @edb.table.free
_edb.file.prepare.fail.out:
        ;---- Pool exhausted (a text or index run could not be had):
        ;     the loader's "Index full." (txt.memfull.load).
        li      tmp1,txt.memfull.load
        b       @_edb.file.prepare.failmsg
_edb.file.prepare.fail.noslot:
        ;---- Open-file table full (edb.table.limit / STEVCFG FILES
        ;     reached): route into the "Load into buffer" slot dialog
        ;     instead of the dead-end 'Too many files.' pane (owner
        ;     decision, option A). The slot-8 farjump lands on the bank-9
        ;     machinery - the SAME hand-off edk.act.cmdb.load.pick uses,
        ;     so every flow that funnels here (Open-dialog bare ENTER,
        ;     Recent-files pick, Favorites pick - all stage the filename
        ;     in heap.top first) is covered by ONE central reroute. The
        ;     bank-9 entry discriminates on loadbuf.inflight: a FRESH
        ;     open gets the picker raised with the file staged; an
        ;     IN-SESSION auto attempt gets error-stay (the prompt
        ;     survives with an honest message - a bare re-raise would
        ;     loop silently). Either way prepare reports >fffe with
        ;     nothing allocated and the error display is skipped.
        ;     'Index full.' (fail.out above - SAMS-pool exhaustion) is a
        ;     DIFFERENT failure and keeps its own path untouched.
        bl      @rom.farjump
              data bank9.rom,vec.8,bankid
        b       @_edb.file.prepare.failmsg.quiet
_edb.file.prepare.failmsg:
        mov     tmp1,@parm1
        bl      @error.display
_edb.file.prepare.failmsg.quiet:
        li      tmp1,>fffe
        mov     tmp1,@outparm1
        clr     @outparm2
        mov     *stack+,@parm1               ; Restore the descriptor
        .popregs 4

***************************************************************
* _edb.file.prepare.ixclear
* Zero the pages of a fresh index run through >b000
***************************************************************
*  bl  @_edb.file.prepare.ixclear  (private - prepare only)
*--------------------------------------------------------------
* INPUT
* tmp3    = First page of the run
* [ixlen] = Page count, on the stack (top)
*--------------------------------------------------------------
* OUTPUT
* The run's pages are zeroed; [ixlen] is popped - the caller's
* frame ([descriptor]) is on top afterwards. >b000 is left
* mapped at the last cleared page; the caller's resident setup
* (and the idx.clear.skip window restore inside tv.reset)
* re-points it.
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp3 (film's contract) and the stack it pushes
* itself; tmp4 (the slot) survives film and belongs to the
* caller.
*--------------------------------------------------------------
* Remarks
* The per-file replacement for sams.idx.clear's single-file
* range: exactly the run's pages - no margin page (which could
* belong to another open file) and no full-clear fallback.
* The loop discipline mirrors sams.idx.clear's: the page runner
* is saved on the stack across film (which clobbers tmp0-tmp3),
* the count is peeked and stored back per iteration. ixlen is
* >= 1 at every call site (the seed and prepare write 1; save
* never touches it); a 0 count would loop forever, so the
* reuse path guards it. film also clobbers R11 - it reads its
* parameters through *r11+ and returns through the incremented
* register - so the return address is saved on entry and
* restored on exit exactly like sams.idx.clear does; without
* it the closing b *r11 would land mid-data-words and re-enter
* the loop with a corrupted stack. The entry pops the caller's
* [ixlen] and keeps its own [count] slot; the loop head is a
* separate label (xas99 allows label-only lines as long as two
* are not adjacent).
********|*****|*********************|**************************
_edb.file.prepare.ixclear:
        mov     *stack,tmp0                 ; tmp0 = ixlen (caller's slot)
        ai      stack,2                     ; pop [ixlen]
        dect    stack
        mov     r11,*stack                  ; Save the return address -
                                            ; bl @film clobbers R11
        dect    stack
        mov     tmp0,*stack                 ; [count]
_edb.file.prepare.ixclear.loop:
        mov     tmp3,tmp0                   ; Page to clear
        li      tmp1,>b000                  ; Index window
        bl      @xsams.page.set
        dect    stack
        mov     tmp3,*stack                 ; [page] across film
        bl      @film
              data >b000,>00,idx.size
        mov     *stack+,tmp3                ; Page
        inc     tmp3                        ; Next SAMS page
        mov     *stack,tmp0                 ; Page count (peek)
        dec     tmp0
        mov     tmp0,*stack                 ; Store back (same slot)
        jne     _edb.file.prepare.ixclear.loop
        ai      stack,2                     ; Pop [count]
        mov     *stack+,r11                 ; Restore the return address
        b       *r11
