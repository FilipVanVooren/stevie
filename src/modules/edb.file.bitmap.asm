***************************************************************
* FILE......: edb.file.bitmap.asm
* Purpose...: Pool bitmap derivation + hard/soft mark tiers
***************************************************************
* Pool bitmap derivation: _edb.file.rebuild re-derives sams.pool.bitmap,
* free.cnt and edb.block.end from the FCB run records (the bitmap is a
* derived cache - §12.7 4B addendum); _edb.file.mark / _edb.file.markresv
* write the two mark tiers - hard (>0100, committed pages) and soft
* (>0200, the WIP §32 growth-corridor reservation).
*
* Extracted verbatim from edb.file.asm / edb.file.runs.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §35): pure move,
* no logic changes; routine banners kept as-is.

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
        ;---- Range clamp (§36): a stale FCB field can hand us a
        ; page outside the pool; the bitmap index would go negative
        ; and scribble the resident struct below it. Clamp into the
        ; pool instead of skipping, so live pages stay reserved. ----
        li    tmp3,sams.pool.base
        c     tmp3,tmp0                     ; base - start
        jgt   _edb.file.mark.ca             ; start below pool -> clamp up
        b     @_edb.file.mark.cb
_edb.file.mark.ca:
        mov   tmp3,tmp0
_edb.file.mark.cb:
        li    tmp3,sams.pool.last - 1
        c     tmp3,tmp1                     ; last-1 - end
        jlt   _edb.file.mark.cc             ; end above pool -> clamp down
        b     @_edb.file.mark.cd
_edb.file.mark.cc:
        mov   tmp3,tmp1
_edb.file.mark.cd:
        c     tmp1,tmp0                     ; clamp can invert an
        jlt   _edb.file.mark.exit           ; end-below-pool range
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
        ;---- Range clamp (§36), identical discipline to _edb.file.mark ----
        li    tmp3,sams.pool.base
        c     tmp3,tmp0
        jgt   _edb.file.markresv.ca
        b     @_edb.file.markresv.cb
_edb.file.markresv.ca:
        mov   tmp3,tmp0
_edb.file.markresv.cb:
        li    tmp3,sams.pool.last - 1
        c     tmp3,tmp1
        jlt   _edb.file.markresv.cc
        b     @_edb.file.markresv.cd
_edb.file.markresv.cc:
        mov   tmp3,tmp1
_edb.file.markresv.cd:
        c     tmp1,tmp0
        jlt   _edb.file.markresv.exit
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
