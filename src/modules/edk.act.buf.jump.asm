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
* Both slot states delegate to the shared machinery in
* edb.file.asm: an in-use slot activates through edb.file.activate
* (full switch, redraw included); a free slot yields as a New file
* through edb.file.prepare's target path (WIP §15, Shape A -
* @parm2 = the slot). prepare runs the IDENTICAL carve tail the
* open flow uses - flush the outgoing row, snapshot it, rebuild
* the bitmap, claim the slot, carve the 1-page runs, record them,
* map the windows, zero the runs, reset, snapshot - reached by
* label, so there is no second copy of the algorithm here that
* could diverge (the private transcription this module used to
* carry corrupted resident state on its first live run, §15.2).
* The outgoing buffer is always preserved before the target takes
* over (its edits ride the snapshot - the multi-file promise,
* WIP §3.5); the caller redraws with fb.restore on success, the
* activate idiom.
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
        c       @edb.table.limit,tmp4   ; Is the slot past the cap? (the
        jle     edk.act.buf.jump.exit   ; cfg.fav drop idiom: slot >= limit)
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
        dect    stack
        mov     tmp0,*stack              ; [state] - the exit clobbers tmp0-tmp3
        bl      @_edb.table.exit
        mov     *stack+,tmp0             ; the state word
        ci      tmp0,>ffff
        jeq     edk.act.buf.jump.active
        ;---- free slot: yield it as a New file through the
        ; shared machinery - edb.file.prepare's target path
        ; (§15): the outgoing buffer is flushed and snapshotted
        ; first, the target claimed, the identical carve tail
        ; runs. @parm1 is unused on the target path (no
        ; descriptor); prepare restores it at exit. ----
        mov     tmp4,@parm2                   ; target slot
        bl      @edb.file.prepare
        mov     @outparm1,tmp0
        ci      tmp0,>fffe
        jeq     edk.act.buf.jump.exit         ; failed: prepare reported
        ; The fresh buffer's cursor YX - NOT @wyx: prepare's tv.reset
        ; leaves @wyx at pane.botrow,0 (its closing hchar), and
        ; fb.restore writes @parm1 back to @wyx - the cursor would
        ; paint off-screen (see dialog.bufs.key.free for the full
        ; note). Invariant: @wyx = fb.row<<8 | fb.column.
        mov     @fb.row,tmp0
        sla     tmp0,8
        a       @fb.column,tmp0      ; A leaves the sum in op2
        mov     tmp0,@parm1          ; cursor YX
        bl      @fb.restore          ; redraw the new file
        b       @edk.act.buf.jump.exit
edk.act.buf.jump.active:
        ;---- in-use slot: switch to it (activate carries the
        ; redraw; the view state comes back from the slot's
        ; snapshot, @wyx carries over unchanged) ----
        mov     tmp4,@parm1
        bl      @edb.file.activate
edk.act.buf.jump.exit:
        .popregs 4
