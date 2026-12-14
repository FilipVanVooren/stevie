* FILE......: fb.linenum.asm
* Purpose...: Dump framebuffer with line number gutter

***************************************************************
* fb.linenum.dump
* Dump framebuffer to VDP SIT, with line numbers in the gutter
***************************************************************
* bl @fb.linenum.dump
*--------------------------------------------------------------
* INPUT
* @parm1 = Number of lines to dump
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Memory usage
* rambuf+8  = VDP target of the row being dumped
* rambuf+10 = Frame buffer source of the row being dumped
* rambuf+12 = Line number of the row being dumped (base 1)
* rambuf+14 = Rows left to dump
*--------------------------------------------------------------
* Notes
* The gutter reserves the leftmost linenum.width columns for the
* line number, right aligned in five digits plus a separating
* blank. The text of a row starts at column linenum.width and is
* linenum.width columns narrower than a full row; the rest of a
* longer line is reached with the horizontal scroll keys, exactly
* like the columns past column 80 are today.
*
* The work buffer starts at rambuf+8 because mknum formats its
* digits at rambuf+0. Rows below the last line of the editor
* buffer get a blank gutter, so a short buffer never shows
* numbers over stale text.
********|*****|*********************|**************************
fb.linenum.dump:
        .pushregs 3                 ; Push return address and tmp0-tmp2
        ;------------------------------------------------------
        ; VDP target of the first dumped row, ruler included
        ;------------------------------------------------------
        li    tmp0,vdp.fb.toprow.sit
        mov   @tv.ruler.visible,tmp2
        jeq   fb.linenum.dump.base
        a     @fb.colsline,tmp0     ; The ruler occupies the row above
fb.linenum.dump.base:
        mov   tmp0,@rambuf+8        ; VDP target
        mov   @fb.top.ptr,tmp0
        mov   tmp0,@rambuf+10       ; Frame buffer source
        mov   @fb.topline,tmp0
        inc   tmp0                  ; First line number (base 1)
        mov   tmp0,@rambuf+12       ; Line number of the first row
        mov   @parm1,tmp0
        mov   tmp0,@rambuf+14       ; Rows left to dump
        ;------------------------------------------------------
        ; Loop over the rows
        ;------------------------------------------------------
fb.linenum.dump.loop:
        mov   @rambuf+14,tmp0       ; Rows left
        jeq   fb.linenum.dump.exit
        ;------------------------------------------------------
        ; Copy the row text to column linenum.width
        ;------------------------------------------------------
        mov   @rambuf+8,tmp0        ; \ VDP target
        ai    tmp0,linenum.width    ; | Text starts at column linenum.width
        mov   @rambuf+10,tmp1       ; | Frame buffer source
        li    tmp2,colrow-linenum.width ; / Bytes of text per row
        bl    @xpym2v
        ;------------------------------------------------------
        ; Draw the gutter: the line number when the row is
        ; inside the editor buffer, blanks below it
        ;------------------------------------------------------
        mov   @rambuf+12,tmp0       ; Line number of this row (base 1)
        dec   tmp0                  ; Index in the editor buffer (base 0)
        c     tmp0,@edb.lines       ; Row inside the buffer?
        jlt   fb.linenum.dump.number
        ;------------------------------------------------------
        ; Below the buffer: number only when text was typed into
        ; the row - the frame buffer holds it until it is packed,
        ; and the status line already counts it as a line.
        ;------------------------------------------------------
        mov   @rambuf+10,tmp1       ; Frame buffer source
        clr   tmp0
        movb  *tmp1,tmp0            ; First character of the row
        ci    tmp0,>0000            ; Empty row?
        jeq   fb.linenum.dump.blank
fb.linenum.dump.number:
        mov   @rambuf+12,tmp0       ; Line number (base 1)
        mov   tmp0,@parm1
        bl    @mknum                ; \ i p0  = Pointer to 16-bit number
              data parm1            ;   (right aligned, leading 0's
              data rambuf           ;    replaced by blanks)
              byte 48               ;   ASCII offset for digit 0
              byte 32               ;   Fill character
        li    tmp1,rambuf           ; Digits, column 0
        mov   @rambuf+8,tmp0        ; VDP target
        li    tmp2,5                ; Five digit columns
        bl    @xpym2v
        ;------------------------------------------------------
        ; Separating blank at column linenum.width-1
        ;------------------------------------------------------
        mov   @rambuf+8,tmp0
        ai    tmp0,linenum.width-1
        li    tmp1,linenum.blank
        clr   tmp2
        inc   tmp2                  ; One byte
        bl    @xpym2v
        jmp   fb.linenum.dump.advance
        ;------------------------------------------------------
        ; Row below the editor buffer: blank the whole gutter
        ;------------------------------------------------------
fb.linenum.dump.blank:
        mov   @rambuf+8,tmp0        ; VDP target, column 0
        li    tmp1,linenum.blanks
        li    tmp2,linenum.width
        bl    @xpym2v
        ;------------------------------------------------------
        ; Step the pointers to the next row
        ;------------------------------------------------------
fb.linenum.dump.advance:
        mov   @rambuf+8,tmp0
        ai    tmp0,colrow           ; Next VDP row
        mov   tmp0,@rambuf+8
        mov   @rambuf+10,tmp0
        a     @fb.colsline,tmp0     ; Next frame buffer row
        mov   tmp0,@rambuf+10
        inc   @rambuf+12            ; Next line number
        dec   @rambuf+14            ; One row less
        jmp   fb.linenum.dump.loop
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.linenum.dump.exit:
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* Gutter constants
***************************************************************
linenum.blank      byte  >20,>00    ; Separating blank (space)
                   even
linenum.blanks     byte  >20,>20    ; Blank gutter for rows below
                   byte  >20,>20    ; the last line of the buffer
                   byte  >20,>20
                   even