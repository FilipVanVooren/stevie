***************************************************************
* FILE......: edb.file.lookup.asm
* Purpose...: FCB table filename lookup helpers
***************************************************************
* eqname compares two length-prefixed filenames case-insensitively;
* find scans the in-use FCB slots for a match and returns the slot
* (>ffff = none). Shared by the open flow's dedupe (edb.file.open.asm)
* and fm.delfile.guard.asm (decision Q3).
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* _edb.file.eqname
* Compare two length-prefixed filenames, case-insensitive
***************************************************************
*  bl  @_edb.file.eqname         (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = Pointer to the first length-prefixed filename
* tmp1 = Pointer to the second length-prefixed filename
*--------------------------------------------------------------
* OUTPUT
* tmp2 = >ffff when the names are the same, 0 when they differ
*--------------------------------------------------------------
* Register usage
* Clobbers tmp0-tmp4 (leaf - no stack, no pushregs)
*--------------------------------------------------------------
* Remarks
* Modelled on cfg.hist.equal. The first byte is the length; a
* MOVB'd byte lands in the register's HIGH half, so it is right
* aligned with SRL 8 before the compare. Characters are folded
* to upper case (subtract >20 in the high half = >2000 in the
* register) so DSK1.a and DSK1.A dedupe together.
***************************************************************
_edb.file.eqname:
        clr   tmp2                          ; Assume the names differ
        ;---- Both names must have the same length ----
        clr   tmp3
        movb  *tmp0,tmp3                    ; Length of the first name
        srl   tmp3,8                        ; Right align
        clr   tmp4
        movb  *tmp1,tmp4                    ; Length of the second name
        srl   tmp4,8
        c     tmp3,tmp4                     ; Same character count?
        jne   _edb.file.eqname.fail         ; No -> differ
        ai    tmp0,1                        ; First character of the first
        ai    tmp1,1                        ; First character of the second
_edb.file.eqname.loop:
        ci    tmp3,0                        ; All characters compared?
        jeq   _edb.file.eqname.same         ; Yes -> same
        clr   tmp2
        movb  *tmp0+,tmp2                   ; Character of the first
        ci    tmp2,>6100                    ; At or above lower 'a'?
        jlt   _edb.file.eqname.second       ; No -> compare as is
        ci    tmp2,>7a00                    ; At or below lower 'z'?
        jgt   _edb.file.eqname.second       ; No -> compare as is
        ai    tmp2,->2000                   ; Fold to upper case
_edb.file.eqname.second:
        clr   tmp4
        movb  *tmp1+,tmp4                   ; Character of the second
        ci    tmp4,>6100
        jlt   _edb.file.eqname.check
        ci    tmp4,>7a00
        jgt   _edb.file.eqname.check
        ai    tmp4,->2000
_edb.file.eqname.check:
        cb    tmp2,tmp4                     ; Same character?
        jne   _edb.file.eqname.fail         ; No -> differ
        dec   tmp3                          ; One character less
        jne   _edb.file.eqname.loop
_edb.file.eqname.same:
        seto  tmp2                          ; >ffff = same
        b     @_edb.file.eqname.exit
_edb.file.eqname.fail:
        clr   tmp2                          ; 0 = differ
_edb.file.eqname.exit:
        b     *r11

***************************************************************
* _edb.file.find
* Find an already-open file by name (dedupe on open)
***************************************************************
*  bl  @_edb.file.find           (private - bank 8 callers only)
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to the length-prefixed filename descriptor
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Slot index (0..limit-1) of the open file carrying
*            that name, or >ffff when the file is not open
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The slot index lives on the stack
* across _edb.file.eqname, which clobbers every tmp register;
* &slot itself lives in tmp3, rebuilt from the stack index at
* the head of each block (eqname destroys it).
*--------------------------------------------------------------
* Remarks
* Walks the in-use slots 0..edb.table.limit-1 and compares each
* one's filename - the copy inside its edb.struct snapshot at
* slot + edb.fcb.edb + (edb.filename - edb.struct) - against the
* target. The table is mapped by _edb.table.enter and restored
* by _edb.table.exit.
*
* ASSUMPTION: every in-use slot's edb image is valid when this
* runs. The open flow (edb.file.prepare) snapshots the resident
* into the current slot BEFORE deduping, so slot 0's boot image
* is never compared against uninitialized bytes.
***************************************************************
_edb.file.find:
        .pushregs 4
        bl    @_edb.table.enter             ; Map the table -> >b000
        clr   tmp0
        dect  stack
        mov   tmp0,*stack                   ; [i = 0]
_edb.file.find.loop:
        mov   *stack,tmp1                  ; tmp1 = i
        mov   @edb.table.limit,tmp0
        c     tmp1,tmp0                    ; i - limit
        jhe   _edb.file.find.notfound       ; i >= limit -> not open
        ;---- &slot = slot0 + i * slotsize (held in tmp3) ----
        ; A leaves its sum in the SECOND operand, so the offset rides
        ; tmp1 and the base accumulates into tmp3. An earlier draft had
        ; the operands the other way round, which left the bare base in
        ; the runner: every iteration compared against slot 0's name and
        ; the dedupe missed any file not living in slot 0 (caught by the
        ; M2.1 case: digit jump + ENTER duplicated the file into a fresh
        ; slot instead of activating it).
        sla   tmp1,8                        ; tmp1 = i * 256
        li    tmp3,edb.table.win + edb.table.slot0
        a       tmp1,tmp3                     ; tmp3 = &slot
        ;---- In use? (state word != 0) ----
        mov   tmp3,tmp1                     ; tmp1 = &slot
        ai    tmp1,edb.fcb.state
        mov   *tmp1,tmp1
        ci    tmp1,0
        jeq   _edb.file.find.next           ; Free slot -> skip
        ;---- eqname(target, slot.filename) ----
        mov   tmp3,tmp1                     ; tmp1 = &slot
        ai    tmp1,edb.fcb.edb + edb.filename - edb.struct
        mov   @parm1,tmp0                   ; tmp0 = target name
        bl    @_edb.file.eqname             ; tmp2 = >ffff same / 0 differ
        ci    tmp2,0
        jeq   _edb.file.find.next           ; Differ -> next slot
        ;---- Match: report the slot index ----
        mov   *stack,tmp1
        mov   tmp1,@outparm1
        b     @_edb.file.find.exit
_edb.file.find.next:
        mov   *stack,tmp1
        inc   tmp1
        mov   tmp1,*stack                   ; i++
        b     @_edb.file.find.loop
_edb.file.find.notfound:
        seto  tmp1
        mov   tmp1,@outparm1                ; >ffff = not open
_edb.file.find.exit:
        ai    stack,2                       ; Pop [i]
        bl    @_edb.table.exit              ; Restore >b000 from shadow
        .popregs 4

***************************************************************
* edb.file.name
* Copy a slot's full filename out of the FCB table (M2.2)
***************************************************************
*  bl  @edb.file.name         (farjump: bank 8, slot 20)
*--------------------------------------------------------------
* INPUT
* @parm2 = Slot index (0-based)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = 0      rambuf+32 holds the slot's [len][filename]
*            >ffff   the slot is free (rambuf untouched)
* (rambuf[0..23] is reserved: tv.uint16.unpack hands rambuf to
* mknum as its digit scratch buffer.)
*--------------------------------------------------------------
* Remarks
* The buffer-list dialog needs the full name (the row shows a
* 28-char truncation) for the command line, and the FCB's inline
* name is only readable through the table window. The name is
* copied while mapped; the window discipline is the same as
* edb.file.bufrow's (contract note in edb.table.asm).
********|*****|*********************|**************************
edb.file.name:
        .pushregs 2
        bl      @_edb.table.enter
        ;------------------------------------------------------
        ; tmp4 = &slot
        ;------------------------------------------------------
        mov     @parm2,tmp4
        sla     tmp4,8
        li      tmp0,edb.table.win + edb.table.slot0
        a       tmp0,tmp4
        ;------------------------------------------------------
        ; Free slot -> >ffff, nothing copied. state >ffff = in
        ; use (the edb.fcb.state convention, same test as
        ; edb.file.bufrow) - the first draft had jne here, which
        ; inverted the paths: an in-use slot reported >ffff and
        ; the buffer dialog's command line stayed empty.
        ;------------------------------------------------------
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jeq     edb.file.name.inuse
        seto    @outparm1
        bl      @_edb.table.exit
        jmp     edb.file.name.exit
        ;------------------------------------------------------
        ; Copy [len][chars] (len + 1 bytes, at most 81) to rambuf
        ;------------------------------------------------------
edb.file.name.inuse:
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.filename - edb.struct ; length byte
        movb    *tmp0,tmp0
        srl     tmp0,8                     ; name length
        ci      tmp0,80
        jle     edb.file.name.copy
        li      tmp0,80
edb.file.name.copy:
        inc     tmp0                       ; count the length byte too
        mov     tmp0,tmp3                  ; copy counter
        mov     tmp4,tmp1
        ai      tmp1,edb.fcb.edb + edb.filename - edb.struct
        li      tmp2,rambuf+32             ; not rambuf[0]: mknum scratch
edb.file.name.copyloop:
        movb    *tmp1+,tmp0                ; byte (plain)
        movb    tmp0,*tmp2
        inc     tmp2
        dec     tmp3
        jne     edb.file.name.copyloop
        clr     @outparm1
        bl      @_edb.table.exit
edb.file.name.exit:
        .popregs 2
        b       *r11

