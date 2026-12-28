* FILE......: edb.line.pack.fb.asm
* Purpose...: Pack current line in framebuffer to editor buffer

***************************************************************
* edb.line.pack.fb
* Pack current line in framebuffer
***************************************************************
*  bl   @edb.line.pack.fb
*--------------------------------------------------------------
* INPUT
* @fb.top       = Address of top row in frame buffer
* @fb.row       = Current row in frame buffer
* @fb.column    = Current column in frame buffer
* @fb.colsline  = Columns per line in frame buffer
*--------------------------------------------------------------
* OUTPUT
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Memory usage
* rambuf   = Saved @fb.column
* rambuf+2 = Saved beginning of row
* rambuf+4 = Saved length of row
********|*****|*********************|**************************
edb.line.pack.fb:
        .pushregs 3                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Get values
        ;------------------------------------------------------
        mov   @fb.column,@rambuf    ; Save @fb.column
        clr   @fb.column

        bl    @fb.calc.pointer      ; Calculate position in frame buffer
                                    ; \ i   @fb.top      = Address top row in FB
                                    ; | i   @fb.topline  = Top line in FB
                                    ; | i   @fb.row      = Current row in FB
                                    ; |                  (offset 0..@fb.scrrows)
                                    ; | i   @fb.column   = Current column in FB
                                    ; | i   @fb.colsline = Columns per line FB 
                                    ; | 
                                    ; / o   @fb.current  = Updated pointer
        ;------------------------------------------------------
        ; Prepare scan
        ;------------------------------------------------------
        clr   tmp0                  ; Counter
        mov   @fb.current,tmp1      ; Get position
        mov   tmp1,@rambuf+2        ; Save beginning of row
        clr   tmp3                  ; Counter for whitespace
        ;------------------------------------------------------
        ; 1. Scan line for >00 byte termination
        ;------------------------------------------------------
edb.line.pack.fb.scan:
        movb  *tmp1+,tmp2           ; Get char
        srl   tmp2,8                ; Right justify
        jeq   edb.line.pack.fb.check_setpage
                                    ; Stop scan if >00 found
        inc   tmp0                  ; Increase string length
        ;------------------------------------------------------
        ; Not more than 80 characters
        ;------------------------------------------------------
edb.line.pack.fb.check80:
        ci    tmp0,colrow
        jeq   edb.line.pack.fb.check_setpage
                                    ; Stop scan if 80 characters processed
        jmp   edb.line.pack.fb.scan ; Next character
        ;------------------------------------------------------
        ; Check failed, crash CPU!
        ;------------------------------------------------------
edb.line.pack.fb.crash:
        mov   r11,@>ffce            ; \ Save caller address
        bl    @cpu.crash            ; / Crash and halt system
edb.line.pack.fb.check_setpage:
        ;------------------------------------------------------
        ; Check and increase highest SAMS page
        ;------------------------------------------------------
        mov   tmp0,@rambuf+4        ; Save full length of line
        ;------------------------------------------------------
        ; P1-a dispatch (WIP-hscroll-pack-data-loss.md): with the view
        ; window scrolled (@fb.vwco != 0) the frame-buffer row holds only
        ; the visible slice, so packing it verbatim destroys everything
        ; left of the window. Divert to the bank-6 merge helper, which
        ; rebuilds the record as hidden-prefix + window content and hands
        ; back src/len for the classic finishers below. The vwco == 0
        ; path stays byte-identical to the original flow.
        mov   @fb.vwco,tmp0
        c     tmp0,0
        jeq   edb.line.pack.fb.alloc
        bl    @edb.line.merge
        mov   @outparm1,tmp0
        jeq   edb.line.pack.fb.alloc        ; Helper deferred: classic path
        jmp   edb.line.pack.fb.prepare      ; Merged record ready
edb.line.pack.fb.alloc:
        bl    @edb.hipage.alloc     ; Check and increase highest SAMS page
                                    ; \ i  @edb.next_free.ptr = Pointer to next
                                    ; /                         free line
        ;------------------------------------------------------
        ; 2. Prepare for storing line
        ;------------------------------------------------------
edb.line.pack.fb.prepare:
        mov   @fb.topline,@parm1    ; \ parm1 = fb.topline + fb.row
        a     @fb.row,@parm1        ; /
        ;------------------------------------------------------
        ; 2a. Update index
        ;------------------------------------------------------
edb.line.pack.fb.update_index:
        mov   @edb.next_free.ptr,@parm2
                                    ; Pointer to new line
        mov   @edb.sams.hipage,@parm3
                                    ; SAMS page to use

        bl    @idx.entry.update     ; Update index
                                    ; \ i  parm1 = Line number in editor buffer
                                    ; | i  parm2 = pointer to line in
                                    ; |            editor buffer
                                    ; / i  parm3 = SAMS page
        ;------------------------------------------------------
        ; 2b. Count the row when it sits at or below the buffer
        ;------------------------------------------------------
        ; The cursor can rest on the row just past the last line:
        ; fb.cursor.down and fb.cursor.bot both stop there rather
        ; than clamping to the last line. Typing on it makes it a new
        ; line, but the crunch only appends data and repoints the
        ; index, so @edb.lines would stay where it was. A save walks
        ; lines 0..@edb.lines and never reaches the row, and the text
        ; typed there is lost even though it is on screen.
        ;
        ; edk.fb.goto clamps a line number to EOF and fb.cursor.down
        ; stops one row past the end, so the row is always exactly
        ; the first line below the buffer and no gap can open up.
        mov   @parm1,tmp0
        c     tmp0,@edb.lines
        jlt   edb.line.pack.fb.counted      ; Row is already counted
        inc   tmp0
        mov   tmp0,@edb.lines              ; One line more in the buffer
edb.line.pack.fb.counted:
        ;------------------------------------------------------
        ; 3. Set line prefix in editor buffer
        ;------------------------------------------------------
        mov   @rambuf+2,tmp0        ; Source for memory copy
        mov   @edb.next_free.ptr,tmp1
                                    ; Address of line in editor buffer

        inct  @edb.next_free.ptr    ; Adjust pointer

        mov   @rambuf+4,tmp2        ; Get line length
        mov   tmp2,*tmp1+           ; Set line length as line prefix
        jeq   edb.line.pack.fb.prepexit
                                    ; Nothing to copy if empty line
        ;------------------------------------------------------
        ; 4. Copy line from framebuffer to editor buffer
        ;------------------------------------------------------
edb.line.pack.fb.copyline:
        ci    tmp2,2
        jne   edb.line.pack.fb.copyline.checkbyte
        movb  *tmp0+,*tmp1+         ; \ Copy single word on possible
        movb  *tmp0+,*tmp1+         ; / uneven address
        jmp   edb.line.pack.fb.copyline.align16

edb.line.pack.fb.copyline.checkbyte:
        ci    tmp2,1
        jne   edb.line.pack.fb.copyline.block
        movb  *tmp0,*tmp1           ; Copy single byte
        jmp   edb.line.pack.fb.copyline.align16

edb.line.pack.fb.copyline.block:
        bl    @xpym2m               ; Copy memory block
                                    ; \ i  tmp0 = source
                                    ; | i  tmp1 = destination
                                    ; / i  tmp2 = bytes to copy
        ;------------------------------------------------------
        ; 5: Align pointer to multiple of 16 memory address
        ;------------------------------------------------------
edb.line.pack.fb.copyline.align16:
        a     @rambuf+4,@edb.next_free.ptr
                                       ; Add length of line

        mov   @edb.next_free.ptr,tmp0  ; \ Round up to next multiple of 16.
        neg   tmp0                     ; | tmp0 = tmp0 + (-tmp0 & 15)
        andi  tmp0,15                  ; | Hacker's Delight 2nd Edition
        a     tmp0,@edb.next_free.ptr  ; / Chapter 2
        ;------------------------------------------------------
        ; 6: Restore SAMS page and prepare for exit
        ;------------------------------------------------------
edb.line.pack.fb.prepexit:
        mov   @rambuf,@fb.column    ; Retrieve @fb.column

        c     @edb.sams.hipage,@edb.sams.page
        jeq   edb.line.pack.fb.exit ; Exit early if SAMS page already mapped

        mov   @edb.sams.page,tmp0
        mov   @edb.top.ptr,tmp1
        bl    @xsams.page.set       ; Set SAMS page
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.line.pack.fb.exit:
        .popregs 3                  ; Pop registers and return to caller        
