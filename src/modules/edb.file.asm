***************************************************************
* FILE......: edb.file.asm
* Purpose...: Multi-file buffer management - file activation
***************************************************************
* M1 step 4B (WIP-multi-file-buffer.md §3.5): switching the
* editor between up to ten open files. Each open file owns an
* FCB slot (edb.table.asm) holding a snapshot of the resident
* editor state plus its text/index page runs. Activation swaps
* one file for another:
*
*   1. Snapshot the resident (active) file into its slot.
*   2. Restore the target slot into the resident state.
*   3. Rebuild the SAMS page pool bitmap from the FCB run table
*      (§12.7 4B addendum): the bitmap becomes a derived cache
*      of the run records, so the resident bump and
*      _idx.samspage.get never have to mark pages themselves.
*   4. Map the target's current text page at >c000 and its
*      current index page at >b000, keeping the tv.sams.*
*      shadows in sync (the next table access restores >b000
*      from the shadow, so it must name the new index page).
*   5. Redraw the framebuffer for the new file.
*
* The redraw (fb.restore) lives in bank 4; a bank-8 stub
* (rom.stubs.bank8.asm, registry @stubs bank8) trampolines to it
* through the shared bank-4 tail-jump helper, so activate stays
* self-contained. @parm1 carries the cursor position - RAM that
* survives the farjump.
*
* Activation walks the FCB table, so it is a flow-level
* operation (open/close/switch) - never per keystroke - and
* must not run while a SAMS dialog is mapped (§3.2: dialogs.on
* points >b000 at the dialog page without updating the shadow,
* which a table remap + shadow restore would clobber).
***************************************************************
***************************************************************
* edb.file.activate
* Switch the editor to another open file (FCB slot)
***************************************************************
*  bl  @edb.file.activate       (called via rom.farjump: bank 8, slot 6)
*--------------------------------------------------------------
* INPUT
* @parm1 = Target slot index (0-9)
*--------------------------------------------------------------
* OUTPUT
* Resident editor state, the >b000/>c000 windows, the pool
* bitmap and the framebuffer all describe the target file.
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The target slot is held in tmp4,
* which _edb.table.enter/exit and edb.table.save/load leave
* untouched (they only clobber tmp0-tmp3); the active slot
* index travels through @parm1 (RAM) across the enter/exit
* pair, since enter clobbers the tmp registers.
***************************************************************
edb.file.activate:
        .pushregs 4
        mov   @parm1,tmp4                   ; tmp4 = target slot (survives)
        ;------------------------------------------------------
        ; Read the active slot index from the table header.
        ; enter also lazily seeds slot 0 on first access.
        ;------------------------------------------------------
        bl    @_edb.table.enter
        mov   @edb.tbl.cur,@parm1           ; @parm1 = active slot (RAM)
        bl    @_edb.table.exit
        ;------------------------------------------------------
        ; 1. Snapshot the resident file into its own slot,
        ;    2. restore the target slot into the resident state.
        ;------------------------------------------------------
        bl    @edb.table.save               ; save(@parm1 = active slot)
        mov   tmp4,@parm1                   ; @parm1 = target slot
        bl    @edb.table.load               ; load(target)
        ;------------------------------------------------------
        ; 3. Rebuild the pool bitmap from the FCB run table so
        ;    it matches the runs every open file owns.
        ;------------------------------------------------------
        bl    @_edb.file.rebuild
        ;------------------------------------------------------
        ; 4. Map the target's windows. >b000 shows the current
        ;    index page, >c000 the current text page. The
        ;    shadows must follow or the next _edb.table.exit
        ;    would restore the previous file's index page.
        ;------------------------------------------------------
        mov   @idx.sams.page,tmp0
        mov   tmp0,@tv.sams.b000            ; Sync index window shadow
        li    tmp1,>b000
        bl    @xsams.page.set               ; \ i  tmp0 = SAMS page
                                    ; / i  tmp1 = Memory window
        mov   @edb.sams.page,tmp0
        mov   tmp0,@tv.sams.c000            ; Sync text window shadow
        li    tmp1,>c000
        bl    @xsams.page.set
        ;------------------------------------------------------
        ; 5. Redraw for the new file. fb.restore is bank 4 - the
        ;    bank-8 stub trampolines to it. @parm1 carries the
        ;    cursor YX (RAM survives the farjump); @wyx is global
        ;    in v1 (not part of the FCB snapshot) so it carries
        ;    over unchanged.
        ;------------------------------------------------------
        mov   @wyx,@parm1                   ; @parm1 = cursor YX
        bl    @fb.restore                   ; Redraw the framebuffer
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        .popregs 4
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
* recomputed as count - marked. After a rebuild the bitmap
* agrees with the run records by construction, so neither the
* resident bump nor _idx.samspage.get has to mark pages
* themselves (§12.7 4B addendum).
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
        ; Past the last slot? (slot0 + edb.table.size = +3840)
        ci    tmp1,edb.table.win + edb.table.slot0 + edb.table.size
        jhe   _edb.file.rebuild.count       ; Yes -> recompute free.cnt
        ; Is the slot in use? (state word: >ffff in use, 0 free)
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,0
        jeq   _edb.file.rebuild.next        ; Free slot -> skip
        ;---- Text run [txstart, txstart+txlen-1] ----
        mov   *stack,tmp1
        mov   tmp1,tmp0
        ai    tmp0,edb.fcb.txstart
        mov   *tmp0,tmp0                    ; tmp0 = txstart
        ai    tmp1,edb.fcb.txlen
        mov   *tmp1,tmp1                    ; tmp1 = txlen
        dec   tmp1
        a     tmp0,tmp1                     ; tmp1 = txstart+txlen-1
        bl    @_edb.file.mark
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
        ; free.cnt = count - marked pages
        ;------------------------------------------------------
_edb.file.rebuild.count:
        bl    @_edb.table.exit              ; Restore >b000 from shadow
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