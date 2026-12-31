* FILE......: vdp.cursor.tat.fb.asm
* Purpose...: Set VDP cursor shape (character version)



***************************************************************
* vdp.cursor.tat.fb
* Set VDP cursor shape (character version)
***************************************************************
* bl @vdp.cursor.tat.fb
*--------------------------------------------------------------
* INPUT
* @wyx           = New Cursor position
* @fb.prevcursor = Old cursor position
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
vdp.cursor.tat.fb:
        .pushregs 2                 ; Push return address and registers on stack
        dect  stack
        mov   @wyx,*stack           ; Push cursor position
        ;------------------------------------------------------
        ; Get previous cursor position
        ;------------------------------------------------------
        mov   @fb.prevcursor,tmp0    ; Get previous cursor position
        ai    tmp0,>0100             ; Add topline
        mov   @fb.cursor.state,tmp1
        andi  tmp1,>02               ; Ruler visible when this cell was drawn?
        jeq   vdp.cursor.tat.fb.hide ; No, there is no ruler line to skip
        ai    tmp0,>0100             ; Add ruler line
        ;------------------------------------------------------
        ; Step 1: Hide cursor on previous position
        ; Split gate (stage 3b): add the mirror row offset (imgoff<<8,
        ; zero when off/split-A) so the TAT cell rides the ACTIVE pane's
        ; band. The add sits BEHIND the merge label: both the ruler-skip
        ; jump and the fall-through land here, one hunk covers both.
        ; Native tv.* read — this module already reads tv.linenum.visible/
        ; tv.ruler.visible/tv.curcolor natively (the L7 staging rule is
        ; dump-path-specific, WIP-dirtyrow-redraw §9.1).
        ;------------------------------------------------------
vdp.cursor.tat.fb.hide:
        a     @tv.split.wxyoff,tmp0
        dect  stack                 ; \ Push cursor position
        mov   @wyx,*stack           ; /
        mov   tmp0,@wyx             ; Set cursor position
        mov   @fb.cursor.state,tmp1
        andi  tmp1,>01               ; Gutter visible when this cell was drawn?
        jeq   vdp.cursor.tat.fb.hide.dump
        ;------------------------------------------------------
        ; Gutter: the cell of the old cursor position sits linenum.width
        ; columns to the right. A cursor that was in the hidden right
        ; part of a line never had a cell - skip the write.
        ;------------------------------------------------------
        mov   @wyx,tmp1
        ai    tmp1,linenum.width    ; Gutter: the cell sits right of the text
        mov   tmp1,@wyx
        andi  tmp1,>00ff            ; Screen column of the old cell
        ci    tmp1,colrow           ; Beyond the right screen edge?
        jhe   vdp.cursor.tat.fb.hide.nodump
vdp.cursor.tat.fb.hide.dump:
        bl    @yx2pnt               ; Calculate VDP address from @WYX
                                    ; \ i  @wyx = Cursor position
                                    ; / o  tmp0 = VDP address
        ai    tmp0,vdp.tat.base     ; Add TAT base
        ;------------------------------------------------------
        ; Determine background color of cursor
        ;------------------------------------------------------
        mov   @fb.prevcursor,tmp1   ; Get previous cursor position
        bl    @get_cursorcolor      ; Get cursor FG/BG color
                                    ; \ i  tmp1 = previous cursor position
                                    ; / o  outparm1 = cursor FG/BG color
        mov   @outparm1,tmp1        ; Get cursor color

        ;------------------------------------------------------
        ; Write to VDP TAT to hide cursor
        ;------------------------------------------------------
        bl    @xvputb               ; VDP put single byte
                                    ; \ i  tmp0 = VDP write address
                                    ; / i  tmp1 = Byte to write 
vdp.cursor.tat.fb.hide.nodump:
        mov   *stack+,@wyx          ; Pop cursor position
        mov   @wyx,@fb.prevcursor   ; Update cursor position
        ;------------------------------------------------------
        ; Step 2: Check if cursor needs to be shown
        ;------------------------------------------------------
        inv   @fb.curtoggle          ; Flip cursor shape flag
        jeq   vdp.cursor.tat.fb.show ; Show FB cursor
        jmp   vdp.cursor.tat.fb.exit ; Exit
        ;------------------------------------------------------
        ; Step 3: Show cursor
        ;------------------------------------------------------
vdp.cursor.tat.fb.show:
        ; Record the ruler/gutter state used for this draw. The next
        ; hide clears exactly this cell. Recomputing from the current
        ; state instead would clear the wrong cell after a gutter or
        ; ruler toggle, orphaning the old cell as a ghost cursor.
        clr   tmp1
        mov   @tv.linenum.visible,tmp0
        jeq   vdp.cursor.tat.fb.show.rec1
        inc   tmp1                   ; Bit 0: gutter was visible
vdp.cursor.tat.fb.show.rec1:
        mov   @tv.ruler.visible,tmp0
        jeq   vdp.cursor.tat.fb.show.rec2
        ai    tmp1,>02               ; Bit 1: ruler was visible
vdp.cursor.tat.fb.show.rec2:
        mov   tmp1,@fb.cursor.state
        mov   @tv.ruler.visible,tmp0
        jeq   vdp.cursor.tat.fb.show.noruler
        ;------------------------------------------------------
        ; Cursor position adjustment, ruler visible
        ;------------------------------------------------------
        mov   @wyx,tmp0             ; Get cursor YX
        ai    tmp0,>0200            ; Topline + ruler adjustment
        a     @tv.split.wxyoff,tmp0 ; + mirror row offset (stage 3b; 0 when off)
        mov   tmp0,@wyx             ; Save cursor YX
        jmp   vdp.cursor.tat.fb.show.gutter
        ;------------------------------------------------------
        ; Cursor position adjustment, ruler hidden
        ;------------------------------------------------------
vdp.cursor.tat.fb.show.noruler:
        mov   @wyx,tmp0             ; Get cursor YX
        ai    tmp0,>0100            ; Topline adjustment
        a     @tv.split.wxyoff,tmp0 ; + mirror row offset (stage 3b; 0 when off)
        mov   tmp0,@wyx             ; Save cursor YX
vdp.cursor.tat.fb.show.gutter:
        mov   @tv.linenum.visible,tmp0
        jeq   vdp.cursor.tat.fb.dump
        ;------------------------------------------------------
        ; Gutter: the cell of the cursor sits linenum.width columns to
        ; the right. A cursor in the hidden right part of a line has
        ; no cell - skip the write.
        ;------------------------------------------------------
        mov   @wyx,tmp0
        ai    tmp0,linenum.width    ; Gutter: the cell sits right of the text
        mov   tmp0,@wyx
        andi  tmp0,>00ff            ; Screen column of the cell
        ci    tmp0,colrow           ; Beyond the right screen edge?
        jhe   vdp.cursor.tat.fb.exit ; Hidden, so there is no cell
        ;------------------------------------------------------
        ; Calculate VDP address
        ;------------------------------------------------------
vdp.cursor.tat.fb.dump:        
        bl    @yx2pnt               ; Calculate VDP address from @WYX
                                    ; \ i  @wyx = Cursor position
                                    ; / o  tmp0 = VDP address
        ai    tmp0,vdp.tat.base     ; Add TAT base
        ;------------------------------------------------------
        ; Determine background color of cursor
        ;------------------------------------------------------
        mov   @wyx,tmp1             ; Get cursor position
        bl    @get_cursorcolor      ; Get cursor FG/BG color
                                    ; \ i  tmp1 = Cursor position
                                    ; / o  outparm1 = Cursor FG/BG color
        mov   @outparm1,tmp1        ; Get cursor color
        mov   @tv.curcolor,tmp1     ; Get cursor color        
        ;------------------------------------------------------
        ; Write to VDP TAT to show cursor
        ;------------------------------------------------------        
        mov   tmp1,tmp2             ; \ 
        andi  tmp2,>000f            ; | LSB dup low nibble to high-nibble
        sla   tmp1,4                ; | Solid cursor FG/BG 
        soc   tmp2,tmp1             ; /

        bl    @xvputb               ; VDP put single byte
                                    ; \ i  tmp0 = VDP write address
                                    ; / i  tmp1 = Byte to write
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
vdp.cursor.tat.fb.exit:
        mov   *stack+,@wyx          ; Pop cursor position
        .popregs 2                  ; Pop registers and return to caller        


***************************************************************
* get_cursorcolor
* Determine cursor foreground/background color
***************************************************************
* bl @get_cursorcolor
*--------------------------------------------------------------
* INPUT
* tmp1 = Cursor position
*--------------------------------------------------------------
* OUTPUT
* outparm1 = Cursor foreground/background color
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
********|*****|*********************|**************************
get_cursorcolor:
        .pushregs 1                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Check if within block markers M1-M2
        ;------------------------------------------------------
        srl   tmp1,8                ; MSB to LSB
        mov   tmp1,@parm1           ; Set row to check
        
        bl    @edb.block.match      ; Check if line within block markers M1-M2
                                    ; \ i  parm1 = row to check
                                    ; | o  outparm1 = >0000 if outside block
                                    ; /               >ffff if within block

        mov   @outparm1,tmp1        ; Get result
        jeq   !                     ; Outside block, use normal bg color
        ;------------------------------------------------------
        ; Use FG/BG color of block marking
        ;------------------------------------------------------
        bl    @pane.colorscheme.index 
                                    ; Get colorscheme address
                                    ; \ i  @pane.colorscheme.index = Colorscheme
                                    ; | o  @outparm1 = Word 0 ABCD
                                    ; | o  @outparm2 = Word 1 EFGH
                                    ; | o  @outparm3 = Word 2 IJKL
                                    ; | o  @outparm4 = Word 3 MNOP
                                    ; / o  @outparm5 = Word 4 QRST

        mov   @outparm3,tmp1        ; Get word 2 IJKL
        andi  tmp1,>00ff            ; Isolate KL (FG/BG color)
        mov   tmp1,@outparm1        ; Return color in outparm1
        jmp   get_cursorcolor.exit  ; Exit
        ;------------------------------------------------------
        ; Use FG/BG color of framebuffer
        ;------------------------------------------------------        
!       bl    @pane.colorscheme.index 
                                    ; Get colorscheme address
                                    ; \ i  @pane.colorscheme.index = Colorscheme
                                    ; | o  @outparm1 = Word 0 ABCD
                                    ; | o  @outparm2 = Word 1 EFGH
                                    ; | o  @outparm3 = Word 2 IJKL
                                    ; | o  @outparm4 = Word 3 MNOP
                                    ; / o  @outparm5 = Word 4 QRST

        mov   @outparm1,tmp1        ; Get word 0 ABCD
        srl   tmp1,8                ; Isolate AB (framebuffer FG/BG color)
        mov   tmp1,@outparm1        ; Return color in outparm1
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
get_cursorcolor.exit:
        .popregs 1                  ; Pop registers and return to caller        
