***************************************************************
* FILE......: edb.file.saveall.asm
* Purpose...: Bulk-save core: every dirty named buffer to disk
***************************************************************
* The bulk-save core behind FCTN+M: walk the table and save every
* dirty NAMED buffer to its disk file; New files have no name yet
* and need the Save dialog, so they are skipped and reported. The
* key action and message build live in edk.act.save.all.asm.
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* edb.file.saveall
* Save every dirty, savable buffer - the Save All core (WIP §17)
***************************************************************
*  bl  @edb.file.saveall        (module-internal: edk.act.save.all
*                               and the quit dialog's ENTER reach
*                               it directly - no vector)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = number of buffers saved
* @outparm2 = number skipped - dirty but not savable silently:
*             a New file without a name (it needs the Save
*             dialog), or a special file (read-only / TI Basic -
*             a TI Basic buffer is uncrunched, never written
*             back as DV80)
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The walk index rides the stack for
* the whole iteration - every call below clobbers tmp0-tmp3 -
* and is reloaded after each one, the w2loop discipline.
*--------------------------------------------------------------
* Remarks
* One walk over the table, one verdict per slot. The active
* slot's truth is the resident state (dirty/special/name), an
* inactive slot's is its FCB snapshot - the dual source of
* edb.file.slotsDirty and edb.file.dirty.list. A savable slot
* is activated (the outgoing buffer is flushed and snapshotted
* first), its uncommitted framebuffer row packed (flushrow -
* a no-op for a freshly activated slot, essential for the
* already-active one), saved under its own descriptor
* (edb.filename, [len][device.name]), and the clean state
* snapshotted back (table.save refreshes dirty and txend).
*
* I/O errors: fm.savefile shows the fioerr message and clears
* edb.dirty unconditionally (pre-existing single-file
* semantics - a failed save reads clean afterwards), so a
* failed save counts as saved here. Skipped buffers stay
* dirty; the caller decides what they mean (the quit dialog
* re-scans and re-raises while any remain.
*
* The counters ride core1.free1 (>a04a, declared free) - NOT the
* outparm words: the save chain clobbers them (fh.file.common
* returns its result in @outparm1, and idx.pointer - the line
* access hot path every saved line runs through - returns the
* resolved SAMS page in @outparm2). The private words are copied
* to @outparm1/@outparm2 only after the walk ends, when nothing
* clobbers them any more.
********|*****|*********************|**************************
sa.cnt.saved  equ  core1.free1
sa.cnt.skip   equ  core1.free1 + 2
edb.file.saveall:
        .pushregs 4
        clr   @sa.cnt.saved             ; saved = 0
        clr   @sa.cnt.skip              ; skipped = 0
        clr   tmp1
        dect  stack
        mov   tmp1,*stack               ; [i]
sa.loop:
        mov   *stack,tmp1               ; i (peek)
        ;---- active slot: the resident state is the truth. The
        ; active index comes from the resident mirror edb.slot.num
        ; (= cur+1, refreshed by every table.load) - edb.tbl.cur
        ; itself is a table-header field behind the >b000 window
        ; and only readable while the table is mapped, which this
        ; verdict runs outside of ----
        mov   @edb.slot.num,tmp0
        dec   tmp0
        c     tmp0,tmp1
        jeq   sa.active
        ;---- inactive: one table map reads the verdict ----
        bl      @_edb.table.enter
        mov   *stack,tmp1               ; reload i (enter clobbers)
        mov   tmp1,tmp0
        sla   tmp0,8
        li    tmp4,edb.table.win + edb.table.slot0
        a     tmp0,tmp4                 ; tmp4 = &slot (sum -> op2)
        ;---- in use? (state >ffff = in use) ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,>ffff
        jne   sa.free
        ;---- dirty? (snapshot word >ffff - the slotsDirty
        ; source for an inactive slot) ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov   *tmp0,tmp0
        ci    tmp0,>ffff
        jne   sa.free
        ;---- special file? (0 normal / 2 read-only / 3 TI
        ; Basic - never savable silently) ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.special.file - edb.struct
        mov   *tmp0,tmp0
        ci    tmp0,0
        jne   sa.skipped
        ;---- named? (inline name length byte; 0 = New file) ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.filename - edb.struct
        movb  *tmp0,tmp0
        srl   tmp0,8
        ci    tmp0,0
        jeq   sa.skipped
        bl      @_edb.table.exit
        ;---- savable: switch to the slot (redraw included),
        ; then save ----
        mov   *stack,tmp1               ; reload i (exit clobbers)
        mov   tmp1,@parm1
        bl    @edb.file.activate
        jmp   sa.save
sa.free:
        bl      @_edb.table.exit
        jmp   sa.next
sa.skipped:
        bl      @_edb.table.exit
        inc   @sa.cnt.skip
        jmp   sa.next
sa.active:
        ;---- resident verdict: no map (the active slot is
        ; resident) ----
        mov   @edb.dirty,tmp0
        ci    tmp0,>ffff
        jne   sa.next                   ; clean
        mov   @edb.special.file,tmp0
        ci    tmp0,0
        jne   sa.skipped.r              ; special file
        li    tmp0,edb.filename
        movb  *tmp0,tmp0
        srl   tmp0,8
        ci    tmp0,0
        jeq   sa.skipped.r              ; New file without a name
        jmp   sa.save
sa.skipped.r:
        inc   @sa.cnt.skip
        jmp   sa.next
sa.save:
        ;---- pack the uncommitted framebuffer row (a no-op for
        ; a freshly activated slot; essential for the
        ; already-active one - typed text never reaches the SAMS
        ; run until the row packs, WIP §11.16), save under the
        ; slot's own descriptor, snapshot the clean state back ----
        bl    @_edb.file.flushrow
        li    tmp0,edb.filename
        mov   tmp0,@parm1               ; [len][device.name]
        clr   @parm2                    ; first line
        mov   @edb.lines,tmp0
        mov   tmp0,@parm3               ; last line
        li    tmp0,id.file.savefile
        mov   tmp0,@parm4
        bl    @fm.savefile              ; bank-2 stub
        inc   @sa.cnt.saved
        mov   *stack,tmp1               ; reload i (save clobbers)
        mov   tmp1,@parm1
        bl    @edb.table.save           ; dirty=0 + txend refreshed
sa.next:
        mov   *stack,tmp1               ; i
        inc   tmp1
        mov   tmp1,*stack               ; [i] in place
        mov   tmp1,tmp0
        c     @edb.table.limit,tmp0     ; i != limit -> next slot
        jne   sa.loop                   ; (the cfg.fav drop idiom;
                                        ; CI is literal-only)
        ;---- hand the counts over: the walk is done, nothing
        ; clobbers the outparm words any more ----
        mov   @sa.cnt.saved,tmp0
        mov   tmp0,@outparm1            ; saved
        mov   @sa.cnt.skip,tmp0
        mov   tmp0,@outparm2            ; skipped
        ai    stack,2                   ; pop [i] - balance
        .popregs 4

