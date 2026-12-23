* FILE......: edk.act.buf.jump.asm
* Purpose...: Buffer-access keyboard action - the Ctrl+digit chords
*            select the numbered buffer directly (WIP Q10: the
*            in-dialog digit jump was the only direct access path;
*            the global chords are the refinement §3.8 deferred).

***************************************************************
* edk.act.buf.jump
* Jump to the numbered buffer: activate an in-use slot, or
* yield a free one as a new file
***************************************************************
*  b   @edk.act.buf.jump        (via the generated bank 1 stub;
*                               the routine lives in bank 8 with
*                               the file machinery - the
*                               rebalancing playbook: bank 1 sits
*                               at the ceiling)
*--------------------------------------------------------------
* INPUT
* @keycode1 = the scanned key. The keymap carries no payload, so
*            the chord decides the target and the routine reads
*            the scancode itself - the same discipline as
*            dialog.bufs.key.
*--------------------------------------------------------------
* OUTPUT
* none - the resident editor state describes the selected buffer
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The target slot rides tmp4 across the
* table helpers and the pool calls - the helpers clobber tmp0-tmp3
* only, exactly like edb.file.prepare's convention - and the run
* values ride a stack frame where a call would lose them.
*--------------------------------------------------------------
* Remarks
* Chord mapping (equ.keys.asm): ^0..^7 produce >b0..>b7, while
* ^8/^9 produce >9e/>9f. Buffer #N lives in slot N-1, and ^0 means
* buffer #10, so the ten chords cover the whole numbering and the
* slot numbers stay stable references (Q10).
*
* The FILES cap bounds the addressing: buffers 1..limit exist
* (slots 0..limit-1). A chord above the configured cap names a
* buffer that cannot exist; it is ignored - the same silence as an
* unbound key, so nothing half-runs.
*
* An in-use slot activates through edb.file.activate (full switch,
* redraw included). A free slot yields a new file instead of a
* refusal: the outgoing buffer is flushed and snapshotted first
* (its edits are preserved - the multi-file promise, WIP §3.5),
* then the target claims a 1-page text run and a 1-page index run
* from the pool and becomes the active buffer. The sequence
* mirrors edb.file.prepare's newslot path minus the dedupe and the
* load: the FCB is the authority on the run records, and tv.reset
* re-initialises the resident editor against the freshly mapped
* windows.
********|*****|*********************|**************************
edk.act.buf.jump:
        .pushregs 4
        seto    @fb.status.dirty          ; Status lines redraw
        ;------------------------------------------------------
        ; Chord -> target slot. ^0 means buffer #10 (slot 9);
        ; ^1..^9 mean buffers #1..#9 (slots 0..8).
        ;------------------------------------------------------
        mov     @keycode1,tmp0
        ci      tmp0,>b0
        jne     edk.act.buf.jump.c1
        li      tmp4,9                  ; ^0 = buffer #10 = slot 9
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c1:
        ci      tmp0,>b1
        jne     edk.act.buf.jump.c2
        clr     tmp4                    ; ^1 = buffer #1 = slot 0
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c2:
        ci      tmp0,>b2
        jne     edk.act.buf.jump.c3
        li      tmp4,1                  ; ^2 = buffer #2 = slot 1
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c3:
        ci      tmp0,>b3
        jne     edk.act.buf.jump.c4
        li      tmp4,2                  ; ^3 = buffer #3 = slot 2
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c4:
        ci      tmp0,>b4
        jne     edk.act.buf.jump.c5
        li      tmp4,3                  ; ^4 = buffer #4 = slot 3
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c5:
        ci      tmp0,>b5
        jne     edk.act.buf.jump.c6
        li      tmp4,4                  ; ^5 = buffer #5 = slot 4
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c6:
        ci      tmp0,>b6
        jne     edk.act.buf.jump.c7
        li      tmp4,5                  ; ^6 = buffer #6 = slot 5
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c7:
        ci      tmp0,>b7
        jne     edk.act.buf.jump.c8
        li      tmp4,6                  ; ^7 = buffer #7 = slot 6
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c8:
        ci      tmp0,>9e
        jne     edk.act.buf.jump.c9
        li      tmp4,7                  ; ^8 = buffer #8 = slot 7
        jmp     edk.act.buf.jump.range
edk.act.buf.jump.c9:
        ci      tmp0,>9f
        jne     edk.act.buf.jump.exit  ; Not a chord this dispatch serves
        li      tmp4,8                  ; ^9 = buffer #9 = slot 8
edk.act.buf.jump.range:
        ;------------------------------------------------------
        ; FILES cap: buffers 1..limit exist (slots 0..limit-1).
        ; A chord above the cap names no buffer - ignore it.
        ;------------------------------------------------------
        mov     @edb.table.limit,tmp0
        s       tmp4,tmp0               ; tmp0 = limit - slot
        jle     edk.act.buf.jump.exit  ; slot >= limit: no such buffer
        ;------------------------------------------------------
        ; Slot state: >ffff = in use, 0 = free (the table's two
        ; values; anything else is treated as free, like the
        ; rebuild walk does).
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        sla     tmp0,8                   ; slot * 256
        li      tmp1,edb.table.win + edb.table.slot0
        a       tmp0,tmp1                ; &slot (sum -> op2)
        ai      tmp1,edb.fcb.state
        mov     *tmp1,tmp0              ; state word
        bl      @_edb.table.exit
        ci      tmp0,>ffff
        jeq     edk.act.buf.jump.active
        ;---- free slot: yield it as a new file ----
        b       @edk.act.buf.jump.create
edk.act.buf.jump.active:
        ;---- in-use slot: switch to it (activate carries the
        ; redraw; the view state comes back from the slot's
        ; snapshot, @wyx carries over unchanged) ----
        mov     tmp4,@parm1
        bl      @edb.file.activate
edk.act.buf.jump.exit:
        .popregs 4

***************************************************************
* edk.act.buf.jump.create (private - the free-slot path)
* Yield the target slot as a new file
***************************************************************
* Inputs : tmp4 = the (free) target slot; everything else
*          resident (the outgoing buffer rides its own slot)
* Outputs: the target slot is the active buffer, holding a clean
*          New file; the outgoing buffer stays open, preserved
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp3 freely (the helpers' convention); tmp4 and
* the run values survive - the values ride the stack frame where
* a call would lose them, exactly like edb.file.prepare.
********|*****|*********************|**************************
edk.act.buf.jump.create:
        ;------------------------------------------------------
        ; 1. Preserve the outgoing buffer: flush the uncommitted
        ;    row into its run, then snapshot (the FCB carries the
        ;    struct image, the index state and the view state -
        ;    not the row, WIP §11.15).
        ;------------------------------------------------------
        bl      @_edb.file.flushrow
        bl      @_edb.table.enter
        mov     @edb.tbl.cur,tmp0     ; outgoing slot
        bl      @_edb.table.exit
        ci      tmp0,>ffff
        jeq     edk.act.buf.jump.nosave ; no active slot (transient)
        mov     tmp0,@parm1
        bl      @edb.table.save       ; snapshot the outgoing buffer
edk.act.buf.jump.nosave:
        ;------------------------------------------------------
        ; 2. Claim the target slot: state => in use, count++
        ;    (the same words edb.table.alloc writes, aimed at the
        ;    chord's slot instead of the first free one).
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        sla     tmp0,8                 ; slot * 256
        li      tmp1,edb.table.win + edb.table.slot0
        a       tmp0,tmp1              ; &slot (sum -> op2)
        ai      tmp1,edb.fcb.state
        li      tmp0,>ffff
        mov     tmp0,*tmp1             ; state = in use
        mov     @edb.tbl.count,tmp0
        inc     tmp0
        mov     tmp0,@edb.tbl.count   ; count++
        bl      @_edb.table.exit
        ;------------------------------------------------------
        ; 3. Carve the runs: 1-page text (ascending first fit),
        ;    then the 1-page index (from the pool top, clear of
        ;    the text growth path) - the same carve prepare
        ;    performs for the first free slot.
        ;------------------------------------------------------
        li      tmp0,1
        mov     tmp0,@parm1           ; N = 1
        bl      @sams.pool.alloc     ; @outparm1 = start / 0
        mov     @outparm1,tmp1     ; tmp1 = txstart
        ci      tmp1,0
        jne     edk.act.buf.jump.txok
        b       @edk.act.buf.jump.failtx
edk.act.buf.jump.txok:
        bl      @sams.pool.allocix  ; @outparm1 = page / 0
        mov     @outparm1,tmp2     ; tmp2 = ixstart
        ci      tmp2,0
        jne     edk.act.buf.jump.ixok
        b       @edk.act.buf.jump.failix
edk.act.buf.jump.ixok:
        ;------------------------------------------------------
        ; 4. Record the runs in the slot FCB (slot i at
        ;    win + 8 + i*256; the values ride the stack across
        ;    the table helpers, tmp4 = the slot survives).
        ;------------------------------------------------------
        dect  stack
        mov   tmp2,*stack            ; [ixstart]
        dect  stack
        mov   tmp1,*stack            ; [txstart] (top)
        bl      @_edb.table.enter
        mov     *stack+,tmp1         ; txstart
        mov     *stack+,tmp2         ; ixstart
        mov     tmp4,tmp0
        sla     tmp0,8               ; slot * 256
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     tmp1,*tmp0           ; txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txlen
        li      tmp3,1
        mov     tmp3,*tmp0           ; txlen = 1
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txend
        mov     tmp1,*tmp0           ; txend = txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     tmp2,*tmp0           ; ixstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixlen
        li      tmp3,1
        mov     tmp3,*tmp0           ; ixlen = 1
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.idxhi
        mov     tmp2,*tmp0           ; idxhi = ixstart
        bl      @_edb.table.exit
        ;------------------------------------------------------
        ; 5. Windows: read the run record back (the FCB is the
        ;    authority), point the resident at the runs, then zero
        ;    the index run. The shadows must name the new pages
        ;    before tv.reset - idx.init derives lopage from the
        ;    tv.sams.b000 shadow.
        ;------------------------------------------------------
        bl      @_edb.table.enter
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.txstart
        mov     *tmp0,tmp1           ; tmp1 = txstart
        mov     tmp4,tmp0
        sla     tmp0,8
        ai      tmp0,edb.table.win + edb.table.slot0 + edb.fcb.ixstart
        mov     *tmp0,tmp2           ; tmp2 = ixstart
        bl      @_edb.table.exit
        mov     tmp2,@tv.sams.b000   ; Shadow: index window = ixstart
        mov     tmp1,@tv.sams.c000  ; Shadow: text window = txstart
        ; Map the windows. Each page is reloaded from its shadow
        ; right before the mapping, so a page.set that clobbers
        ; tmp0 cannot leak into the next mapping.
        mov     @tv.sams.b000,tmp0 ; tmp0 = ixstart
        li      tmp1,>b000
        bl      @xsams.page.set     ; >b000 <- index run base
        mov     @tv.sams.c000,tmp0 ; tmp0 = txstart
        mov     tmp0,@edb.sams.page ; \ The resident buffer
        mov     tmp0,@edb.sams.lopage ; |  bounds point at
        mov     tmp0,@edb.sams.hipage ; /  the text run base
        li      tmp1,>c000
        bl      @xsams.page.set     ; >c000 <- text run base
        ;---- zero the index run (one page through >b000) ----
        ; The fresh run owns its page outright; >b000 is re-pointed
        ; afterwards by the window restore inside tv.reset, which
        ; idx.init then honours through the skip flag below.
        li      tmp1,>b000
        bl      @film
              data >b000,>00,idx.size
        ;---- zero the text page too (one page through >c000) ----
        ; An unowned page can hold a previous tenant's tail, and the
        ; chord's create path has no load to overwrite it: the fresh
        ; file must start empty. The open flow gets this for free -
        ; the DSR read writes every row - so the zeroing discipline
        ; lives here instead, mirroring edb.clear.sams before it
        ; returns pages to the pool.
        bl      @film
              data >c000,>00,idx.size
        ;------------------------------------------------------
        ; 6. The one-shot skip: tv.reset's idx.init -> sams.idx.clear
        ;    must not run its single-file range clear (it could wipe
        ;    other open files' index runs); the run is already
        ;    zeroed above.
        ;------------------------------------------------------
        seto    tmp0
        mov     tmp0,@idx.clear.skip
        ;------------------------------------------------------
        ; 7. Fresh editor reset for the new slot. idx.init derives
        ;    lopage from the shadow (= ixstart); edb.init's
        ;    next_free.ptr = edb.top lands on the text run base
        ;    mapped at >c000.
        ;------------------------------------------------------
        bl      @tv.reset
        ;------------------------------------------------------
        ; The fresh buffer is clean: tv.reset's edb.init leaves
        ; edb.dirty (and autoinsert) alone - its other callers gate
        ; them upstream, but the chord may run with the outgoing
        ; buffer dirty/inserting. The snapshot below must not carry
        ; that over.
        ;------------------------------------------------------
        clr     @edb.dirty
        clr     @edb.autoinsert
        ;------------------------------------------------------
        ; 8. Snapshot the fresh state into the slot, mark it
        ;    active, rebuild the pool bitmap from the run table,
        ;    then redraw for the new file - the same tail the
        ;    activate path ends with.
        ;------------------------------------------------------
        mov     tmp4,@parm1
        bl      @edb.table.save       ; save(slot)
        mov     tmp4,@parm1
        bl      @edb.table.load       ; load(slot): cur, slot.num
        bl      @_edb.file.rebuild   ; Mark the new slot's runs
        bl      @fb.restore          ; Redraw the framebuffer
        b       @edk.act.buf.jump.exit
        ;------------------------------------------------------
        ; Failure exits (pool exhausted): release the claim and
        ; report, mirroring edb.file.prepare's fail handlers.
        ; Nothing was allocated on the text path; the index path
        ; returns the text page first.
        ;------------------------------------------------------
edk.act.buf.jump.failtx:
        mov     tmp4,@parm1
        bl      @edb.table.free      ; release the claim
        b       @edk.act.buf.jump.failmsg
edk.act.buf.jump.failix:
        mov     tmp1,@parm1          ; start = txstart
        li      tmp0,1
        mov     tmp0,@parm2          ; count = 1
        bl      @sams.pool.free
        mov     tmp4,@parm1
        bl      @edb.table.free      ; release the claim
edk.act.buf.jump.failmsg:
        ;---- The resource-full message (bank 4 stub): v1 reuses
        ;     the loader's "Index full." (txt.memfull.load) - no
        ;     dedicated string yet, as in prepare. ----
        li      tmp1,txt.memfull.load
        mov     tmp1,@parm1
        bl      @error.display
        b       @edk.act.buf.jump.exit
