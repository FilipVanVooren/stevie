***************************************************************
* FILE......: edb.file.close.asm
* Purpose...: Buffer close + the pre-snapshot row flush helper
***************************************************************
* edb.file.close releases a buffer slot in three cases (inactive /
* active with others remaining / last slot into a New file), freeing
* the UNION text extent [txstart, max(txend, txstart+txlen-1)] plus
* the index run (WIP §32). _edb.file.flushrow packs the dirty
* framebuffer row into the SAMS text run before any FCB snapshot -
* the §11.15 edit-preservation fix - and is shared by the open,
* switch and close flows.
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* edb.file.close
* Close a buffer slot (M2.4): free its SAMS runs, release it, and
* keep the editor showing something - the next open buffer, or a
* New file when it was the last.
***************************************************************
*  bl  @edb.file.close            (farjump: bank 8, slot 21)
*--------------------------------------------------------------
* INPUT
* @parm1 = Slot index (0-based)
*--------------------------------------------------------------
* Remarks
* Three cases (WIP M2.4 / §3.6):
*   A. the slot is not active   -> free its runs, release it; the
*      active buffer is untouched (no switch at all).
*   B. active, others remain    -> activate the next in-use slot
*      FIRST (edb.table.save has no >ffff guard, so the active slot
*      must not be released before the next one is in), then free
*      the closed slot's runs and release it.
*   C. active and the last slot -> a New file: edb.clear.sams frees
*      the runs and reseeds the FCB, tv.reset re-initialises; the
*      slot stays as the clean New-file buffer.
* The case flags ride the stack across the table exit and the pool
* calls (which clobber tmp0-tmp3 and @parm1/2); the run values are
* read fresh in the frees - the text free spans the union of the used
* extent and the carve-time allocation (WIP §32: either alone strands
* pages - the grown ones, or the corridor reservation). tmp4 (the
* slot) survives everything; the stack is popped balanced on every
* path.
********|*****|*********************|**************************
edb.file.close:
        .pushregs 4
        mov     @parm1,tmp4                  ; tmp4 = slot to close
        ;=== phase 1: read state + case flags (mapped) ===
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     edb.file.close.free_slot     ; in use -> proceed
        bl      @_edb.table.exit             ; free slot: nothing to do
        b       @edb.file.close.exit         ; (b @ - the routine outgrew
                                            ;  the short jmp range)
edb.file.close.free_slot:
        ;---- case flags: tmp1 = was_active, tmp2 = is_last ----
        mov     @edb.tbl.cur,tmp0
        c       tmp0,@parm1                  ; Z=1 when the slot is active
        jne     edb.file.close.flag_zero     ; not active -> both 0
        seto    tmp1                         ; was_active = >ffff
        mov     @edb.tbl.count,tmp0
        ci      tmp0,1
        jgt     edb.file.close.flag_notlast  ; others remain -> is_last = 0
        seto    tmp2                         ; is_last = >ffff (the last slot)
        jmp     edb.file.close.flag_push
edb.file.close.flag_notlast:
        clr     tmp2
        jmp     edb.file.close.flag_push
edb.file.close.flag_zero:
        clr     tmp1
        clr     tmp2
edb.file.close.flag_push:
        ;---- push the case flags. Stack (bottom->top):
        ;     [was_active][is_last] - pop order: is_last, was_active.
        ;     The run values are NOT pushed: the frees read them fresh
        ;     from the FCB, after the case-B activate has refreshed
        ;     txend (see the frees). tmp4 (the slot) survives.----
        dect    stack
        mov     tmp1,*stack                  ; [was_active]
        dect    stack
        mov     tmp2,*stack                  ; [is_last] (top)
        bl      @_edb.table.exit
        ;=== phase 2: act on the case ===
        mov     *stack+,tmp1                 ; is_last
        ci      tmp1,0
        jne     edb.file.close.newfile       ; case C: New file
        mov     *stack+,tmp1                 ; was_active
        ci      tmp1,0
        jeq     edb.file.close.frees         ; case A: inactive -> free directly
        ;=== case B: active - activate the next in-use slot FIRST ===
        ; edb.table.save has no >ffff guard, so the active slot must not be
        ; released before the next one is in; and activate's flushrow/save
        ; still touch this slot's runs, so they must not be freed yet either.
        dect    stack
        mov     tmp4,*stack                  ; [closed slot] across the scan
        bl      @_edb.table.enter
        li      tmp1,0                       ; i = 0
edb.file.close.scan:
        mov     tmp1,tmp0
        sla     tmp0,8                       ; tmp0 = i*256
        li      tmp3,edb.table.win + edb.table.slot0
        a       tmp0,tmp3                    ; sum -> tmp3 = &slot i
        ai      tmp3,edb.fcb.state
        mov     *tmp3,tmp3
        ci      tmp3,>ffff
        jne     edb.file.close.scan.next     ; free slot, keep looking
        mov     *stack,tmp0                 ; closed slot (peek)
        c       tmp1,tmp0
        jeq     edb.file.close.scan.next     ; it is the closed slot, skip
        ;---- found the next slot: activate it. The target rides
        ; @parm1 - activate's documented input (it reads @parm1 into
        ; tmp4 on entry; the old "target rides tmp4" note was wrong and
        ; made activate self-activate the closed slot). table.enter/exit
        ; clobber only tmp0-tmp3, so @parm1 survives the exit. ----
        mov     tmp1,@parm1                  ; @parm1 = target slot
        bl      @_edb.table.exit
        bl      @edb.file.activate
        mov     *stack+,tmp4                 ; tmp4 = closed slot (restore)
        jmp     edb.file.close.frees
edb.file.close.scan.next:
        inc     tmp1
        c       @edb.table.limit,tmp1       ; i != limit -> keep looking.
        jne     edb.file.close.scan         ; NB: CI is literal-only - it
                                            ; would compare i against the
                                            ; ADDRESS >a6e4, not its value
                                            ; (WIP §13.5 runaway walk).
                                            ; i counts up from 0 by 1, so
                                            ; != is equivalent to <.
        ;---- defensive: no other slot (is_last was 0, so unreachable) ----
        bl      @_edb.table.exit
        mov     *stack+,tmp4
        jmp     edb.file.close.frees
edb.file.close.frees:
        ;---- Read the run record from the slot's FCB. It is current
        ; on both paths: case A (an inactive slot - nothing touched it
        ; since the save that deactivated it), case B (the activate
        ; above ran flushrow + save(cur), so txend is the resident
        ; top). The text free spans the UNION of the used extent
        ; [txstart, txend] and the carve-time allocation [txstart,
        ; txstart+txlen-1]: neither alone is safe - txlen stays the
        ; carve-time value because the loader grows the run through
        ; sams.pool.extend without committing it (bank 2 has no room
        ; for a table write), so freeing by txlen alone would strand
        ; the grown pages, and freeing by the used extent alone would
        ; strand the WIP §32 corridor reservation above it. The
        ; helpers clobber tmp0-tmp3, so the values ride the stack
        ; across the exit; tmp4 (the slot) survives.
        ;----------------------------------------------------------
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixlen
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [ixlen] (bottom)
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [ixstart]
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [txlen] (WIP §32: the
                                            ; allocated extent - the
                                            ; corridor rides with it)
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [txend]
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     *tmp0,tmp0
        dect    stack
        mov     tmp0,*stack                  ; [txstart] (top)
        bl      @_edb.table.exit
        mov     *stack+,tmp1                 ; txstart
        mov     *stack+,tmp2                 ; txend
        mov     *stack+,tmp3                 ; txlen (WIP §32)
        mov     *stack+,tmp0                 ; ixstart
        ;---- free the text run FIRST, over the UNION extent
        ; [txstart, max(txend, txstart+txlen-1)] - the used pages
        ; plus the carve-time corridor (WIP §32). Freeing the old
        ; used extent alone would strand the reservation: the pages
        ; stay marked forever and the pool shrinks by edb.text.resv
        ; per closed buffer.
        dec     tmp3                         ; txlen-1
        a       tmp1,tmp3                    ; tmp3 = txstart+txlen-1 = top
        c       tmp2,tmp3                    ; txend vs allocation top
        jhe     edb.file.close.frees.keep    ; txend already higher
        mov     tmp3,tmp2                    ; tmp2 = allocation top
edb.file.close.frees.keep:
        s       tmp1,tmp2                    ; tmp2 = extent end - txstart
        inc     tmp2                         ; +1 (the base page counts)
        mov     tmp1,@parm1
        mov     tmp2,@parm2
        bl      @sams.pool.free              ; Preserves tmp0-tmp4
        ;---- free the index run: sams.pool.free(ixstart, ixlen).
        ; ixlen is the deepest word - pop it into the dead txstart
        ; register; tmp0 (ixstart) and tmp4 (the slot) survive.
        mov     *stack+,tmp1                 ; ixlen
        mov     tmp0,@parm1
        mov     tmp1,@parm2
        bl      @sams.pool.free
edb.file.close.release:
        mov     tmp4,@parm1                  ; slot
        bl      @edb.table.free              ; clear state, count--, deactivate if cur
        jmp     edb.file.close.exit
edb.file.close.newfile:
        ;=== case C: the last slot - a New file ===
        ; Drop the remaining was_active word (is_last was popped; the run
        ; values never rode the stack). edb.clear.sams frees the runs from
        ; the resident state and reseeds the FCB, tv.reset re-initialises;
        ; the slot stays the clean New-file.
        ai      stack,2
        bl      @edb.clear.sams              ; free runs + reseed (bank 5 stub)
        bl      @tv.reset                    ; re-initialise the editor (bank 7 stub)
edb.file.close.exit:
        .popregs 4
        b       *r11

***************************************************************
* _edb.file.flushrow
* Pack the uncommitted framebuffer row into the SAMS text run
***************************************************************
*  bl  @_edb.file.flushrow       (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* none (reads fb.row.dirty and the live framebuffer view state)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Remarks
* fb.insert.char edits only the framebuffer and marks the row
* dirty (fb.row.dirty = >ffff); the row reaches the SAMS text run
* through edb.line.pack.fb when the cursor leaves it (or a
* save/print/find flow packs it first). A buffer switch must do
* the same before edb.table.save: the FCB snapshot carries the
* edb image, the index state and the view state - not the row -
* and the activated slot's fb.restore -> fb.refresh rebuilds the
* framebuffer from the target's text, overwriting the uncommitted
* row (the edit-preservation blocker, WIP §11.15).
*
* The pack runs against the outgoing buffer's live state: the
* windows still show its text/index pages (the open dialogs
* restore them from the shadow before fm.loadfile runs), and
* edb.hipage.alloc inside pack.fb is the same bounded resident
* bump any cursor-leave pack uses. pack.fb does not clear the
* flag - every caller does, and so does this helper.
********|*****|*********************|**************************
_edb.file.flushrow:
        dect  stack
        mov   r11,*stack                    ; Save return address
        c     @fb.row.dirty,@w$ffff         ; Uncommitted row?
        jne   _edb.file.flushrow.exit       ; No, nothing to flush
        bl    @edb.line.pack.fb             ; Pack row into the text run
        clr   @fb.row.dirty                 ; Row no longer dirty
_edb.file.flushrow.exit:
        mov   *stack+,r11                   ; Restore return address
        b     *r11                          ; Return to caller
