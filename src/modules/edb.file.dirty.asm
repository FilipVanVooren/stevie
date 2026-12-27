***************************************************************
* FILE......: edb.file.dirty.asm
* Purpose...: Dirty-slot accounting + unsaved-changes message builder
***************************************************************
* Dirty-buffer accounting and reporting. slotsDirty counts the
* buffers holding unsaved edits (the dialog's star column);
* dirty.list composes the "#N, #M have unsaved changes" info line
* for the quit-confirm gate, degrading to numbers-only when the
* names overflow the 76-char line. Both walk the FCB table with the
* resident-dirty dual source (an inactive slot's flag lives in its
* FCB snapshot, the active slot's in resident edb.dirty).
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* edb.file.slotsDirty
* Report a slot's state for the close prompt (M2.4)
***************************************************************
*  bl  @edb.file.slotsDirty       (farjump: bank 8, slot 22)
*--------------------------------------------------------------
* INPUT
* @parm2 = Slot index (0-based)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >ffff   in use and dirty
*            0        in use and clean
*            >fffe    free (nothing to close)
*--------------------------------------------------------------
* Remarks
* The close prompt is per-slot (WIP M2.4): an inactive slot's dirty
* flag lives in its FCB snapshot, not in the resident edb.dirty, so
* the prompt has to ask the table. state >ffff = in use (the
* edb.fcb.state convention, same test as edb.file.bufrow).
*
* The ACTIVE slot is the exception: its snapshot is only as fresh as
* the last save, so typing since then would read clean - the resident
* edb.dirty is its truth (M2.4b: the first live test caught this, the
* active dirty buffer closed straight away instead of confirming).
********|*****|*********************|**************************
edb.file.slotsDirty:
        .pushregs 2
        bl      @_edb.table.enter
        mov     @parm2,tmp4
        sla     tmp4,8
        li      tmp0,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; sum -> tmp4 = &slot
        ;---- state: >ffff = in use ----
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     edb.file.slotsDirty.free
        ;---- dirty: resident flag for the active slot (the snapshot
        ; would be stale), snapshot for an inactive one (edb image
        ; offset 6 = edb.dirty) ----
        mov     @edb.tbl.cur,tmp0
        c       tmp0,@parm2                ; Z=1 when the slot is active
        jeq     edb.file.slotsDirty.resident
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     edb.file.slotsDirty.test
edb.file.slotsDirty.resident:
        mov     @edb.dirty,tmp0
edb.file.slotsDirty.test:
        ci      tmp0,>ffff
        jeq     edb.file.slotsDirty.dirty
        clr     @outparm1                  ; in use, clean
        bl      @_edb.table.exit
        jmp     edb.file.slotsDirty.exit
edb.file.slotsDirty.dirty:
        seto    @outparm1                  ; in use, dirty
        bl      @_edb.table.exit
        jmp     edb.file.slotsDirty.exit
edb.file.slotsDirty.free:
        li      tmp0,>fffe
        mov     tmp0,@outparm1
        bl      @_edb.table.exit
edb.file.slotsDirty.exit:
        .popregs 2
        b       *r11

***************************************************************
* edb.file.dirty.list
* Compose the multi-buffer unsaved-changes message (M2.5)
***************************************************************
*  bl  @edb.file.dirty.list        (farjump: bank 8, slot 24)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* rambuf+32 = [len][chars] message listing every dirty buffer by
*            slot number, e.g.:
*              "#2 DSK1.A, #5 DSK1.B have unsaved changes"
* @outparm1 = number of dirty slots (0 = none)
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The walk index, the dirty count and
* the write pointer ride the stack across the copy calls, which
* clobber tmp0-tmp2; only tmp4 survives them by convention, and
* even that is re-derived each iteration.
*--------------------------------------------------------------
* Remarks
* Two passes over the table inside ONE mapped window (the spec's
* "one temporary map"): pass 1 counts the dirty slots and measures
* the message they would produce, which picks the form; pass 2
* writes it. An inactive slot's dirty flag lives in its FCB
* snapshot, the active slot's in the resident edb.dirty - the same
* dual source as edb.file.slotsDirty (M2.4b).
*
* Form 1 (default) lists every dirty slot with its name. When that
* would not fit the 76-char info line, the message degrades to
* numbers only ("#1, #2, #3 have unsaved changes"); if even that
* overflows (13+ dirty slots, which takes a raised FILES cap), the
* list simply stops at whatever fits - the buffer dialog remains
* the way to see the rest.
*
* The message is built in rambuf+32, the same [len][filename] copy
* area edb.file.name uses (rambuf[0..23] stays reserved as mknum
* scratch). The length byte goes in last, once the total is known.
********|*****|*********************|**************************
edb.file.dirty.list:
        .pushregs 4
        ;------------------------------------------------------
        ; Refresh the active slot's snapshot first (§11.21):
        ; while a slot is active its FCB snapshot is stale -
        ; the typed text and the dirty flag live in the resident
        ; structures, not in the table. flushrow packs the
        ; current row and table.save writes the FCB, so
        ; edb.file.bufrow's * marker - which reads the snapshot -
        ; is true for the active buffer too. The count walk
        ; below already reads the resident flag for the active
        ; slot, so this is purely to make the row display
        ; correct: the quit dialog is drawn right after this
        ; routine returns (the gate), and it lists the slots
        ; through bufrow.
        ;------------------------------------------------------
        bl      @edb.file.syncactive          ; §11.21 refresh - the lifted head
                                              ; (WIP §24): flushrow + save(cur)
        bl      @_edb.table.enter
        ;------------------------------------------------------
        ; Pass 1: count the dirty slots and measure the message
        ;------------------------------------------------------
        clr     tmp3                          ; tmp3 = dirty count
        clr     tmp2                          ; tmp2 = measured total
        clr     tmp1                          ; tmp1 = slot index i
p1loop:
        mov     tmp1,tmp0
        sla     tmp0,8                    ; tmp0 = i * 256
        li      tmp4,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; sum -> tmp4 = &slot
        ;---- state: >ffff = in use ----
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     p1loop.next
        ;---- dirty: resident flag for the active slot (the snapshot
        ; would be stale), snapshot bit for an inactive one - the
        ; same test as edb.file.slotsDirty ----
        mov     @edb.tbl.cur,tmp0
        c       tmp0,tmp1                  ; Z=1 when the slot is active
        jeq     p1loop.resident
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     p1loop.test
p1loop.resident:
        mov     @edb.dirty,tmp0
p1loop.test:
        ci      tmp0,>ffff
        jne     p1loop.next
        ;---- dirty: measure this entry ("#N NAME") ----
        inc     tmp3                          ; count++
        mov     tmp1,tmp0
        inc     tmp0                          ; N = i + 1
        ci      tmp0,>000a
        jhe     p1loop.2dig
        li      tmp2,3                     ; "#N " = 3 chars
        jmp     p1loop.sum
p1loop.2dig:
        li      tmp2,4                     ; "#NN " = 4 chars
p1loop.sum:
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.filename - edb.struct
        movb    *tmp0,tmp0
        srl     tmp0,8                    ; name length
        a       tmp0,tmp2                  ; tmp2 += namelen (sum -> op2)
p1loop.next:
        inc     tmp1
        mov     tmp1,tmp0
        c       @edb.table.limit,tmp0       ; i != limit -> next slot
        jne     p1loop                      ; (CI is literal-only; i
                                            ; counts up from 0 by 1)
        ;---- separators + suffix ----
        ; total += 2 * (C - 1) + suffix (20 singular / 21 plural)
        mov     tmp3,tmp0
        dec     tmp0                          ; C - 1
        sla     tmp0,1                     ; 2 * (C - 1)
        a       tmp0,tmp2                  ; tmp2 += separators
        mov     tmp3,tmp0
        ci      tmp0,1
        jne     p1loop.plur
        li      tmp0,20                      ; " has unsaved changes"
        jmp     p1loop.suf
p1loop.plur:
        li      tmp0,21                      ; " have unsaved changes"
p1loop.suf:
        a       tmp0,tmp2                  ; tmp2 = total message length
        ;------------------------------------------------------
        ; Tier decision: does the full form fit on the info line?
        ;------------------------------------------------------
        ci      tmp2,>004c                 ; 76 = info line width
        jle     p2.form1                   ; fits -> form 1 (with names)
        ;------------------------------------------------------
        ; Form 2: numbers only - the full form would overflow the
        ; 76-char info line. Entries "#N" joined by ", "; the
        ; budget cap is 55 so the worst-case suffix (" have
        ; unsaved changes", 21) always fits after it. When the
        ; entries themselves exhaust the cap, the list stops there
        ; (the buffer dialog remains the way to see the rest).
        ;------------------------------------------------------
p2.form2:
        ;---- frame: [C][i][wp] ----
        dect  stack
        mov   tmp3,*stack                  ; [C]
        clr   tmp1                          ; i = 0
        dect  stack
        mov   tmp1,*stack                  ; [i]
        li    tmp2,rambuf+33               ; wp = base
        dect  stack
        mov   tmp2,*stack                  ; [wp] (top)
w2loop:
        mov   *stack+,tmp2                 ; pop wp
        mov   *stack+,tmp3                ; pop i
        ;---- done? ----
        mov   tmp3,tmp0
        c     @edb.table.limit,tmp0        ; i >= limit -> done (the
        jle   w2.done                      ; cfg.fav drop idiom; CI is
                                           ; literal-only and would
                                           ; compare i against >a6e4)
        ;---- &slot ----
        mov   tmp3,tmp0
        sla   tmp0,8
        li    tmp4,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; tmp4 = &slot
        ;---- in use? ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,>ffff
        jne   w2.adv
        ;---- dirty? ----
        mov   @edb.tbl.cur,tmp0
        c       tmp0,tmp3                  ; Z=1 when the slot is active
        jeq     w2.resident
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     w2.test
w2.resident:
        mov   @edb.dirty,tmp0
w2.test:
        ci    tmp0,>ffff
        jne   w2.adv
        ;=== dirty: write "#N" ===
        ;---- budget: n = wp - base (tmp2 = wp survives) ----
        mov   tmp2,tmp0
        li    tmp1,rambuf+33
        s       tmp1,tmp0                  ; tmp0 = n (diff -> op2)
        ;---- the first entry always fits; later ones need room
        ; for the separator plus "#N" (2 or 3 chars) ----
        ci    tmp0,0
        jeq     w2.write
        mov   tmp3,tmp1
        inc   tmp1                          ; N = i + 1
        ci    tmp1,>000a
        jhe     w2.3dig
        ;---- entrylen = 2: fits while n <= 51 ----
        ci    tmp0,51
        jgt     w2.done
        jmp     w2.write
w2.3dig:
        ;---- entrylen = 3: fits while n <= 50 ----
        ci    tmp0,50
        jgt     w2.done
w2.write:
        ;---- separator? (wp != base -> not the first entry) ----
        li    tmp0,rambuf+33
        c       tmp0,tmp2
        jeq     w2.nosep
        li    tmp1,>2c00                  ; ','
        movb  tmp1,*tmp2
        inc   tmp2
        li    tmp1,>2000                  ; ' '
        movb  tmp1,*tmp2
        inc   tmp2
w2.nosep:
        ;---- "#N" ----
        li    tmp1,>2300                  ; '#'
        movb  tmp1,*tmp2
        inc   tmp2
        mov   tmp3,tmp0
        inc   tmp0                          ; N = i + 1
        ci    tmp0,>000a
        jhe     w2.2dig
        sla   tmp0,8
        li    tmp1,>3000                   ; '0'
        a       tmp0,tmp1                  ; tmp1 = '0' + N
        movb  tmp1,*tmp2
        inc   tmp2
        jmp     w2.adv
w2.2dig:
        li    tmp1,>3100                  ; '1' (N is 10)
        movb  tmp1,*tmp2
        inc   tmp2
        ai    tmp0,-10
        sla   tmp0,8
        li    tmp1,>3000
        a       tmp0,tmp1
        movb  tmp1,*tmp2
        inc   tmp2
w2.adv:
        inc   tmp3                          ; i++
        dect  stack
        mov   tmp3,*stack                  ; [i]
        dect  stack
        mov   tmp2,*stack                  ; [wp] (top)
        jmp   w2loop
w2.done:
        jmp   wdone
        ;------------------------------------------------------
        ; Form 1: every dirty slot with its name. Entries "#N NAME"
        ; joined by ", "; the name is copied with xpym2m, which
        ; clobbers tmp0-tmp2, so the updated [i][wp] rides the
        ; stack across the call.
        ;------------------------------------------------------
p2.form1:
        ;---- frame: [C][i][wp] ----
        dect  stack
        mov   tmp3,*stack                  ; [C]
        clr   tmp1                          ; i = 0
        dect  stack
        mov   tmp1,*stack                  ; [i]
        li    tmp2,rambuf+33               ; wp = base
        dect  stack
        mov   tmp2,*stack                  ; [wp] (top)
w1loop:
        mov   *stack+,tmp2                 ; pop wp
        mov   *stack+,tmp3                ; pop i
        ;---- done? ----
        mov   tmp3,tmp0
        c     @edb.table.limit,tmp0        ; i >= limit -> done (the
        jle   w1.done                      ; cfg.fav drop idiom; CI is
                                           ; literal-only and would
                                           ; compare i against >a6e4)
        ;---- &slot ----
        mov   tmp3,tmp0
        sla   tmp0,8
        li    tmp4,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; tmp4 = &slot
        ;---- in use? ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.state
        mov   *tmp0,tmp0
        ci    tmp0,>ffff
        jne   w1.skip
        ;---- dirty? ----
        mov   @edb.tbl.cur,tmp0
        c       tmp0,tmp3                  ; Z=1 when the slot is active
        jeq     w1.resident
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     w1.test
w1.resident:
        mov   @edb.dirty,tmp0
w1.test:
        ci    tmp0,>ffff
        jne   w1.skip
        ;=== dirty: write "#N NAME" ===
        ;---- separator? (wp != base -> not the first entry) ----
        li    tmp0,rambuf+33
        c       tmp0,tmp2
        jeq     w1.hdr
        li    tmp1,>2c00                  ; ','
        movb  tmp1,*tmp2
        inc   tmp2
        li    tmp1,>2000                  ; ' '
        movb  tmp1,*tmp2
        inc   tmp2
w1.hdr:
        ;---- "#N " ----
        inc   tmp3                          ; tmp3 = N = i + 1
        li    tmp1,>2300                  ; '#'
        movb  tmp1,*tmp2
        inc   tmp2
        mov   tmp3,tmp0
        ci    tmp0,>000a
        jhe     w1.2dig
        sla   tmp0,8
        li    tmp1,>3000                  ; '0'
        a       tmp0,tmp1                  ; tmp1 = '0' + N
        movb  tmp1,*tmp2
        inc   tmp2
        jmp     w1.sp
w1.2dig:
        li    tmp1,>3100                  ; '1' (N is 10)
        movb  tmp1,*tmp2
        inc   tmp2
        ai    tmp0,-10
        sla   tmp0,8
        li    tmp1,>3000
        a       tmp0,tmp1
        movb  tmp1,*tmp2
        inc   tmp2
w1.sp:
        li    tmp1,>2000                  ; ' '
        movb  tmp1,*tmp2
        inc   tmp2
        ;---- name: read the length byte, then copy the chars ----
        mov   tmp4,tmp0
        ai    tmp0,edb.fcb.edb + edb.filename - edb.struct
        movb  *tmp0,tmp0
        srl   tmp0,8                    ; tmp0 = namelen
        ;---- keep the name's start position for the copy call;
        ; wp' = wp + namelen is what the NEXT entry starts after
        mov   tmp2,tmp1                  ; tmp1 = wp (copy dst)
        a       tmp0,tmp2                  ; tmp2 = wp' (sum -> op2)
        ;---- stash [i'][wp'] before the copy call (it clobbers
        ; tmp0-tmp2) ----
        dect  stack
        mov   tmp3,*stack                  ; [i'] (= N = i + 1)
        dect  stack
        mov   tmp2,*stack                  ; [wp'] (top)
        ;---- rotate: tmp0 = src, tmp1 = dst, tmp2 = count ----
        mov   tmp0,tmp2                  ; count = namelen
        mov   tmp4,tmp0                  ; &slot -> tmp0
        ai    tmp0,edb.fcb.edb + edb.filename - edb.struct + 1
        ci    tmp2,0
        jeq     w1.after                  ; empty name (defensive)
        bl    @xpym2m                    ; copy the name into the message
w1.after:
        ;---- next slot (the head pops the stashed frame) ----
        jmp   w1loop
w1.skip:
        inc   tmp3                          ; i++
        dect  stack
        mov   tmp3,*stack                  ; [i]
        dect  stack
        mov   tmp2,*stack                  ; [wp] (top)
        jmp   w1loop
w1.done:
        jmp   wdone
        ;------------------------------------------------------
        ; Epilogue: verb suffix, length byte, count, window exit
        ;------------------------------------------------------
wdone:
        mov   *stack+,tmp3                  ; pop C
        ;---- verb: C == 1 -> "has", else -> "have" ----
        ci    tmp3,1
        jne   wdone.plur
        ; " has unsaved changes" (20 chars)
        li    tmp0,>2000                  ; ' '
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6800                  ; 'h'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6100                  ; 'a'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7300                  ; 's'
        movb  tmp0,*tmp2
        inc   tmp2
        jmp   wdone.mid
wdone.plur:
        ; " have unsaved changes" (21 chars)
        li    tmp0,>2000                  ; ' '
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6800                  ; 'h'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6100                  ; 'a'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7600                  ; 'v'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6500                  ; 'e'
        movb  tmp0,*tmp2
        inc   tmp2
wdone.mid:
        ; " unsaved changes" (15 chars, shared by both forms)
        li    tmp0,>2000                  ; ' '
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7500                  ; 'u'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6e00                  ; 'n'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7300                  ; 's'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6100                  ; 'a'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7600                  ; 'v'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6500                  ; 'e'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6400                  ; 'd'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>2000                  ; ' '
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6300                  ; 'c'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6800                  ; 'h'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6100                  ; 'a'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6e00                  ; 'n'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6700                  ; 'g'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>6500                  ; 'e'
        movb  tmp0,*tmp2
        inc   tmp2
        li    tmp0,>7300                  ; 's'
        movb  tmp0,*tmp2
        inc   tmp2
        ;---- length byte = n = wp - base ----
        mov   tmp2,tmp0
        li    tmp1,rambuf+33
        s       tmp1,tmp0                  ; tmp0 = n (diff -> op2)
        sla   tmp0,8                    ; MSB-aligned length word
        li    tmp1,rambuf+32
        movb  tmp0,*tmp1
        ;---- count ----
        mov   tmp3,@outparm1
        bl      @_edb.table.exit              ; Restore >b000 from shadow
        .popregs 4

