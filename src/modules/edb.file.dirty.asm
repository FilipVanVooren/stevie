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
        ; [SPECULATIVE HARDENING - mechanism unproven, WIP §38]: mirror
        ; edb.file.name.inuse's clamp so a garbage length-byte read from
        ; a stale snapshot can never inflate the measurement past the
        ; 76-char tier threshold on its own. Restored correct FORM choice
        ; (the old 'tier anomaly' was the broken epilogue masquerading as
        ; one - see WIP §38); stays as belt-and-braces either way.
        ci      tmp0,>0050                ; longer than any legal name?
        jle     p1loop.clamped
        li      tmp0,>0050                ; clamp to 80 max
p1loop.clamped:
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
        ; Quit-confirm prompt mode (user fix round 2026-12-29, Item B):
        ; the gate sets dialog.quitmode around the buffer-dialog call,
        ; so a non-zero flag means the consumer wants the NUMBERS-ONLY
        ; sentence ('Unsaved changes in slot #1, #2, ...') instead of
        ; either name-bearing form. Dedicated writer below; the shared
        ; forms are untouched for every other caller.
        ;------------------------------------------------------
        mov     @dialog.quitmode,tmp0
        ci      tmp0,0
        jeq     edb.file.dirty.qtier.norm
        li      tmp0,edb.file.dirty.qstart ; register-indirect: plain jmp
        b       *tmp0                      ; is range-limited like jne
edb.file.dirty.qtier.norm:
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
        bl      @_edb.dirty.numhdr           ; sep-if-needed + '#' + N (§35)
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
        mov   *stack+,tmp4                  ; pop C (tmp4: xpym2m below
                                            ; OVERWRITES tmp3 - the
                                            ; tv.pad.string.asm contract)
        ;---- verb + tail sentence: one template copy per form (WIP
        ; §35 compaction - the hand-written char triples collapsed to
        ; a single xpym2m each; output bytes identical by construction)
        dect    stack
        mov     tmp2,*stack                  ; [wp] across the copy call
        ci      tmp4,1
        jne     wdone.plur
        li      tmp0,txt.dirty.has + 1         ; chars past the len byte
        li      tmp2,20
        b       @wdone.copy
wdone.plur:
        li      tmp0,txt.dirty.have + 1        ; chars past the len byte
        li      tmp2,21
wdone.copy:
        mov     *stack,tmp1                  ; dst = wp (peek)
        bl      @xpym2m                      ; clobbers tmp0-tmp3!
        mov     *stack+,tmp2                 ; wp back
        mov     tmp4,tmp3                    ; C back for the count store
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


***************************************************************
* edb.file.dirty.qstart (private - quit-confirm prompt writer)
***************************************************************
* Entered from edb.file.dirty.list with @dialog.quitmode != 0 and
* the table window already mapped; pass 1 left the dirty-slot count
* in tmp3. Composes, at the standard [len][chars] rambuf+32 contract:
* the fixed wrapper "Unsaved changes in slot " (24 chars) followed
* by "#N, #M, ..." numbers only - NEVER filenames (user spec Item B:
* new/unnamed buffers exist, so the dialog rows carry the identity
* work). No verb suffix: the sentence IS the prompt. Ends with the
* count in @outparm1 exactly like the shared forms.
* Bounds: NO write budget exists or is needed - qloop runs to slot
* exhaustion. The bound is STRUCTURAL: edb.table.max = 10 (equ.asm:630,
* limit clamped 1..10 at :681-687), so the worst case is 10 dirty
* slots -> "#1, #2, ..., #10" = 39 chars; wrapper + entries = 24 + 39
* = 63 chars, a 64-byte footprint with the len byte: NEVER clipping the
* 76-char info line and always inside the envelope AND the 136B
* tv.unsaved.msg reservation. Correction (review round 2, W3): an
* earlier banner here described a span-exceeds-47 budget the code never
* implemented; replaced with the implemented contract + real bound.
***************************************************************
*  Register plan: tmp3 = slot index i, tmp4 = write pointer,
*  tmp0-tmp2 scratch per iteration; the pass-1 count rides ONE
*  stack word across the walk and is popped in the epilogue. All
*  stores are byte stores (pair-copy idiom), so address parity
*  never matters.
***************************************************************
edb.file.dirty.qstart:
        dect  stack
        mov   tmp3,*stack                ; [dirty count]
        clr     tmp3                       ; i = 0
        li      tmp4,rambuf+33             ; wp: entries start AT the char
                                          ; base - the consumer (dialog.bufs)
                                          ; prepends the wrapper sentence from
                                          ; its own bank-3 template (bank-8 wall
                                          ; ruled out hosting text here).
qloop:
        mov     tmp3,tmp0
        c       @edb.table.limit,tmp0      ; slot exhausted? (w2loop idiom)
        jle     qepi
        ;---- &slot ----
        mov     tmp3,tmp0
        sla     tmp0,8                     ; tmp0 = i * 256
        li      tmp1,edb.table.win + edb.table.slot0
        a       tmp0,tmp1                  ; sum -> tmp1 = &slot
        ;---- state: >ffff = in use ----
        mov     tmp1,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     qloop.skip
        ;---- dirty: resident flag for active, snapshot for others ----
        mov     @edb.tbl.cur,tmp0
        c       tmp0,tmp3
        jeq     qloop.resident
        mov     tmp1,tmp0
        ai      tmp0,edb.fcb.edb + edb.dirty - edb.struct
        mov     *tmp0,tmp0
        jmp     qloop.test
qloop.resident:
        mov     @edb.dirty,tmp0
qloop.test:
        ci      tmp0,>ffff
        jne     qloop.skip
        ;---- separator unless first entry ----
        ; (No write budget: bounds are structural - edb.table.max=10
        ; caps entries at 39 chars and the sentence at 63, so the
        ; drawer's 76-char clip is UNREACHABLE from this writer. See
        ; banner above for the cap-10 derivation.)
        li      tmp1,rambuf+33
        c       tmp1,tmp4
        jeq     qloop.hdr
        li      tmp0,>2c00                 ; ','
        movb    tmp0,*tmp4
        ai      tmp4,1
        li      tmp0,>2000                 ; ' '
        movb    tmp0,*tmp4
        ai      tmp4,1
qloop.hdr:
        li      tmp0,>2300                 ; '#'
        movb    tmp0,*tmp4
        ai      tmp4,1
        ;---- digits of N = i + 1 ----
        mov     tmp3,tmp2
        inc     tmp2
        ci      tmp2,>000a
        jhe     qloop.two
        sla     tmp2,8
        li      tmp1,>3000
        a       tmp2,tmp1                  ; ('0'+N)<<8 (accum: dst=tmp1)
        movb    tmp1,*tmp4
        ai      tmp4,1
        jmp     qloop.skip
qloop.two:
        li      tmp1,>3100                 ; '1'
        movb    tmp1,*tmp4
        ai      tmp4,1
        mov     tmp2,tmp1
        ai      tmp1,-10
        sla     tmp1,8
        li      tmp0,>3000
        a       tmp1,tmp0                  ; ('0'+N-10)<<8 (accum: dst=tmp0)
        movb    tmp0,*tmp4
        ai      tmp4,1
qloop.skip:
        inc     tmp3
        jmp     qloop
qepi:
        ;---- length byte = wp - (rambuf+33): wrapper + entries ----
        li      tmp1,rambuf+33
        s       tmp1,tmp4                  ; n = wp - base lands in tmp4
        sla     tmp4,8                     ; MSB-aligned
        li      tmp1,rambuf+32
        movb    tmp4,*tmp1
        ;---- count ----
        mov     *stack+,tmp0               ; dirty count back
        mov     tmp0,@outparm1
        bl      @_edb.table.exit           ; Restore >b000 from shadow
        .popregs 4                         ; macro returns to caller

***************************************************************
* _edb.dirty.numhdr
* Emit ", " (unless first entry) + '#' + decimal slot number
***************************************************************
*  bl  @_edb.dirty.numhdr     (private - edb.file.dirty.asm only)
*--------------------------------------------------------------
* INPUT
* tmp3 = slot index i (0-based; the message shows i+1)
* tmp2 = write pointer (advanced past what is emitted)
*--------------------------------------------------------------
* OUTPUT
* tmp2 advanced. Clobbers tmp0-tmp1; tmp3/tmp4 preserved.
*--------------------------------------------------------------
* Remarks
* Single emitter for the numbers-only form (WIP §35 compaction: the
* hand-rolled sep/'#'/digit dances collapse into one leaf sub; the
* with-names form keeps its inline copy until its loop frame is
* untangled). No budget logic here - callers pre-check the 76-char
* bound; the one/two-digit idiom is verbatim the original w2/write.
***************************************************************
_edb.dirty.numhdr:
        li      tmp0,rambuf+33               ; first entry? (wp == base)
        c       tmp0,tmp2
        jeq     _edb.dirty.numhdr.nosep
        li      tmp1,>2c00                   ; ','
        movb    tmp1,*tmp2
        inc     tmp2
        li      tmp1,>2000                   ; ' '
        movb    tmp1,*tmp2
        inc     tmp2
_edb.dirty.numhdr.nosep:
        li      tmp1,>2300                   ; '#'
        movb    tmp1,*tmp2
        inc     tmp2
        mov     tmp3,tmp0
        inc     tmp0                          ; N = i + 1
        ci      tmp0,>000a
        jhe     _edb.dirty.numhdr.d2
        sla     tmp0,8
        li      tmp1,>3000                    ; '0'
        a       tmp0,tmp1
        movb    tmp1,*tmp2
        inc     tmp2
        b       *r11
_edb.dirty.numhdr.d2:
        li      tmp1,>3100                    ; '1' (N is 10)
        movb    tmp1,*tmp2
        inc     tmp2
        ai      tmp0,-10
        sla     tmp0,8
        li      tmp1,>3000
        a       tmp0,tmp1
        movb    tmp1,*tmp2
        inc     tmp2
        b       *r11
***************************************************************
* Message templates for edb.file.dirty.list (WIP §35): the verb
* forms of "... unsaved changes", copied verbatim into rambuf+32.
***************************************************************
txt.dirty.has   stri ' has unsaved changes'
txt.dirty.have  stri ' have unsaved changes'

