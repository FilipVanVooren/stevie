***************************************************************
* FILE......: edb.file.bufinfo.asm
* Purpose...: Buffer-dialog information formatting
***************************************************************
* Information formatting for the buffer-list dialog: bufrow renders
* one row (slot tag, name, dirty star, line count - edb.lines+1 by
* convention), showfooter draws the dialog footer hint line, and
* name renders a slot's display name. Feeds dialog.bufs.asm.
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* edb.file.bufrow
* Format one buffer-list dialog row (M2.2)
***************************************************************
*  bl  @edb.file.bufrow        (farjump: bank 8, slot 19)
*--------------------------------------------------------------
* INPUT
* @parm2 = Slot index (0-based). The row buffer is the fixed
*          edb.diag.rowbuf (fb tail) - no pointer parameter.
*--------------------------------------------------------------
* OUTPUT
* edb.diag.rowbuf = [78][chars...]: a fixed-column row spanning the
* full 80-column screen (drawn at column 2). The length byte is
* always 78; fields are space-padded, and trailing spaces are
* invisible on screen - so the fixed layout needs no character
* counter and assembles field by field:
*   [1]     '#'
*   [2..3]  slot number, left-aligned ("1 " / "10")
*   [4]     ' '
*   [5..64] filename, truncated to edb.diag.namemax (60, for long paths)
*   [65..66]" *" when dirty, else "  "
*   [67..68]" L" when locked, else "  "
*   [69..73] spaces - separator before the count column
*   [74..78]line count (edb.lines + 1), right-aligned at the far
*            right; no " lines" suffix (the header labels the column)
* Free slots show "#N (free)" and leave the rest blank. An in-use
* slot with an empty name (an unsaved New file) shows "[New file]"
* in the name field - txt.newfile, the same string the top status
* line uses for it.
*--------------------------------------------------------------
* Register discipline
* tmp4 = &slot, recomputed after every call (the table helpers
* and film keep @parm but clobber tmp0-tmp3); @parm2 survives
* everything except the SAMS pool stubs, which this path never
* touches. tv.uint16.unpack takes the number in @parm1 (bufrow
* does not use it as input) and leaves [len][digits] in
* uint16.unpacked; the digits are copied right-aligned into
* [38..42] with a byte loop.
*--------------------------------------------------------------
* Remarks
* The name is copied while the table window is mapped - the
* FCB's inline filename dies with the window - and the line
* count rides the stack across the table exit. film clears the
* row to spaces first, so the buffer is reusable across rows.
********|*****|*********************|**************************
edb.file.bufrow:
        .pushregs 4
        bl      @_edb.table.enter
        ;------------------------------------------------------
        ; tmp4 = &slot
        ;------------------------------------------------------
        mov     @parm2,tmp4
        sla     tmp4,8
        li      tmp0,edb.table.win + edb.table.slot0
        a       tmp0,tmp4                  ; tmp4 = &slot
        ;------------------------------------------------------
        ; Clear the row to spaces (79 bytes: length + 78 chars)
        ;------------------------------------------------------
        bl      @film
              data edb.diag.rowbuf,>20,79
        ;------------------------------------------------------
        ; "#N " prefix - both paths need it, and it reads no
        ; slot fields, so it runs before the state branch.
        ;------------------------------------------------------
        mov     @parm2,tmp3
        inc     tmp3                       ; N = idx + 1 (1..10)
        li      tmp1,edb.diag.rowbuf+1
        li      tmp2,>2300                 ; '#'
        movb    tmp2,*tmp1
        inc     tmp1
        ci      tmp3,>000a
        jhe     edb.file.bufrow.twodigits
        sla     tmp3,8
        li      tmp2,>3000                 ; '0'
        a       tmp3,tmp2                  ; tmp2 <- '0' + N
        movb    tmp2,*tmp1
        inc     tmp1
        li      tmp2,>2000                 ; ' '
        movb    tmp2,*tmp1
        jmp     edb.file.bufrow.prefixdone
edb.file.bufrow.twodigits:
        li      tmp2,>3100                 ; '1' (N is 10)
        movb    tmp2,*tmp1
        inc     tmp1
        ai      tmp3,-10
        sla     tmp3,8
        li      tmp2,>3000
        a       tmp3,tmp2
        movb    tmp2,*tmp1
edb.file.bufrow.prefixdone:
        li      tmp1,edb.diag.rowbuf+4
        li      tmp2,>2000                 ; ' '
        movb    tmp2,*tmp1
        ;------------------------------------------------------
        ; State: free slots show "#N (free)" and nothing else
        ;------------------------------------------------------
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.state
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jeq     edb.file.bufrow.inuse
        bl      @_edb.table.exit
        li      tmp0,txt.bufs.free+1       ; skip the length byte
        li      tmp1,edb.diag.rowbuf+5
        li      tmp2,6
        bl      @xpym2m
        jmp     edb.file.bufrow.done
        ;------------------------------------------------------
        ; In use: name + markers (mapped), line count on the
        ; stack across the table exit.
        ;------------------------------------------------------
edb.file.bufrow.inuse:
        ;---- filename -> [5..32], truncated ----
        mov     tmp4,tmp0
        ai      tmp0,edb.fcb.edb + edb.filename - edb.struct + 1 ; +1 skips the length
        mov     tmp4,tmp1
        ai      tmp1,edb.fcb.edb + edb.filename - edb.struct ; length byte
        movb    *tmp1,tmp1
        srl     tmp1,8                     ; name length
        ci      tmp1,edb.diag.namemax
        jhe     edb.file.bufrow.nameclamp
        jmp     edb.file.bufrow.namecopy
edb.file.bufrow.nameclamp:
        li      tmp1,edb.diag.namemax
edb.file.bufrow.namecopy:
        mov     tmp1,tmp2                  ; copy counter
        li      tmp1,edb.diag.rowbuf+5     ; dst (tmp1 held the length)
        ci      tmp2,0
        jne     edb.file.bufrow.namecopyloop ; named buffer: copy the name
        ;---- Empty name: an unsaved New file. Show the buffer's
        ; own name ('[New file]' - the resident string the top
        ; status line uses for it) instead of a blank field. ----
        li      tmp0,txt.newfile+1         ; source (skip the length byte)
        li      tmp2,txt.newfile           ; the length byte lives there
        movb    *tmp2,tmp2
        srl     tmp2,8                     ; name length
edb.file.bufrow.namecopyloop:
        movb    *tmp0+,tmp3                ; char (plain byte)
        movb    tmp3,*tmp1
        inc     tmp1
        dec     tmp2
        jne     edb.file.bufrow.namecopyloop
edb.file.bufrow.aftername:
        ;---- dirty -> " *" at [65..66] ----
        mov     tmp4,tmp0
        ai      tmp0,edb.dirty - edb.struct
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     edb.file.bufrow.notdirty
        li      tmp1,edb.diag.rowbuf+65
        li      tmp2,>2000
        movb    tmp2,*tmp1
        inc     tmp1
        li      tmp2,>2a00                 ; '*'
        movb    tmp2,*tmp1
edb.file.bufrow.notdirty:
        ;---- locked -> " L" at [67..68] ----
        mov     tmp4,tmp0
        ai      tmp0,edb.locked - edb.struct
        mov     *tmp0,tmp0
        ci      tmp0,>ffff
        jne     edb.file.bufrow.notlocked
        li      tmp1,edb.diag.rowbuf+67
        li      tmp2,>2000
        movb    tmp2,*tmp1
        inc     tmp1
        li      tmp2,>1D00                 ; 'L'
        movb    tmp2,*tmp1
edb.file.bufrow.notlocked:
        ;---- lines + 1 -> stack, then unmap ----
        mov     tmp4,tmp0
        ai      tmp0,edb.lines - edb.struct
        mov     *tmp0,tmp0
        inc     tmp0
        dect    stack
        mov     tmp0,*stack
        bl      @_edb.table.exit
        ;------------------------------------------------------
        ; Unmapped: line count (right-aligned at the far right),
        ; length byte. No " lines" suffix - the count is the column
        ; and the header labels it.
        ;------------------------------------------------------
        mov     *stack+,tmp0
        mov     tmp0,@parm1                ; tv.uint16.unpack input
        bl      @tv.uint16.unpack          ; uint16.unpacked = [len][digits]
        li      tmp1,uint16.unpacked
        movb    *tmp1,tmp0
        srl     tmp0,8                     ; digit count (1..5)
        li      tmp2,5
        s       tmp0,tmp2                  ; 5 - len
        li      tmp1,edb.diag.rowbuf+74
        a       tmp2,tmp1                  ; dst = [74 + 5 - len]
        li      tmp2,uint16.unpacked
        inc     tmp2                       ; src = digits
edb.file.bufrow.countloop:
        movb    *tmp2+,tmp3
        movb    tmp3,*tmp1
        inc     tmp1
        dec     tmp0
        jne     edb.file.bufrow.countloop
edb.file.bufrow.done:
        ;---- length byte = 78 (constant) ----
        li      tmp1,edb.diag.rowbuf
        li      tmp2,>4e00
        movb    tmp2,*tmp1
        .popregs 4

***************************************************************
* edb.file.showfooter
* Show the free SAMS page count at the foot of the buffer list
***************************************************************
*  bl  @edb.file.showfooter     (generated stub: bank 8, slot 27)
*--------------------------------------------------------------
* INPUT
* none (reads sams.pool.free.cnt)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3 (.pushregs 3 - the table-driver convention)
*--------------------------------------------------------------
* Remarks
* Moved here from dialog.bufs.asm (bank 3) under the rebalancing
* playbook: the footer is the last piece of the buffer-list dialog's
* fixed layout, and bank 3 sat at its bin limit (the digit-on-a-free-
* slot work of WIP §15 needed the room).
*
* Fixed 21-char layout in rambuf, length byte constant: the count is
* right-aligned in a 4-char field, so no character counter is needed
* (the pool tops out at 1024 pages - SAMS4M/16M - four digits always
* suffice). Same trick as edb.file.bufrow's row. rambuf[0..23] is
* mknum's digit scratch (see the file header of the callers), so the
* footer string lives at rambuf+24.
********|*****|*********************|**************************
edb.file.showfooter:
        .pushregs 3
        mov   @sams.pool.free.cnt,tmp0
        mov   tmp0,@parm1           ; tv.uint16.unpack takes the value
        bl    @tv.uint16.unpack     ; uint16.unpacked = [len][digits]
        ;------------------------------------------------------
        ; rambuf = [21]['SAMS free: '[11]][count 4 right-aligned][' pages']
        ;------------------------------------------------------
        ; rambuf+24 = the footer string (rambuf[0..23] is mknum's
        ; digit scratch)
        bl    @film
              data rambuf+24,>20,22 ; spaces - the count's right-align
                                    ; pad must not be stale rambuf
        li    tmp1,rambuf+24
        li    tmp2,>1500            ; length 21 (>15 hex), MSB-aligned
        movb  tmp2,*tmp1
        li    tmp0,txt.bufs.fpre+1         ; skip the length byte
        li    tmp1,rambuf+25
        li    tmp2,11
        bl    @xpym2m               ; Prefix (clobbers tmp0-tmp2)
        ;---- count right-aligned in [36..39] ----
        li    tmp1,uint16.unpacked
        movb  *tmp1,tmp0
        srl   tmp0,8                ; digit count (1..4)
        li    tmp2,4
        s     tmp0,tmp2             ; 4 - len
        li    tmp1,rambuf+36
        a     tmp2,tmp1             ; dst = [36 + 4 - len]
        li    tmp2,uint16.unpacked
        inc   tmp2                  ; src = digits
edb.file.showfooter.loop:
        movb  *tmp2+,tmp3
        movb  tmp3,*tmp1
        inc   tmp1
        dec   tmp0
        jne   edb.file.showfooter.loop
        ;---- suffix ----
        li    tmp0,txt.bufs.fpost+1        ; skip the length byte
        li    tmp1,rambuf+40
        li    tmp2,6
        bl    @xpym2m
        ;---- show ----
        bl    @putat
              byte edb.diag.footrow,2
              data rambuf+24
        .popregs 3                  ; Pop registers and return to caller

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

