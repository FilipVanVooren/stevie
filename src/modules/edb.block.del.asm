* FILE......: edb.block.del.asm
* Purpose...: Delete code block

***************************************************************
* edb.block.delete
* Delete code block
***************************************************************
*  bl   @edb.block.delete
*--------------------------------------------------------------
* INPUT
* @edb.block.m1 = Marker M1 line
* @edb.block.m2 = Marker M2 line
*
* @parm1 = Message flag
*          (>0000 = Display message "Deleting block")
*          (>ffff = Skip message display)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = success (>ffff), no action (>0000)
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* For simplicity reasons we're assuming base 1 during copy
* (first line starts at 1 instead of 0). 
* Makes it easier when comparing values.
********|*****|*********************|**************************
edb.block.delete:
        .pushregs 2                 ; Push return address and registers on stack
        clr   @outparm1             ; No action (>0000)        
        ;------------------------------------------------------        
        ; Asserts
        ;------------------------------------------------------
        mov   @edb.block.m1,tmp0    ; \ 
        inc   tmp0                  ; | M1 unset?
        jeq   edb.block.delete.exit ; / Yes, exit early

        mov   @edb.block.m2,tmp1    ; \ 
        inc   tmp1                  ; | M2 unset?
        jeq   edb.block.delete.exit ; / Yes, exit early
        ;------------------------------------------------------
        ; Check message to display
        ;------------------------------------------------------
        mov   @parm1,tmp0           ; Message flag cleared?
        jne   edb.block.delete.prep ; No, skip message display
        ;------------------------------------------------------
        ; Display "Deleting...."
        ;------------------------------------------------------
        mov   @tv.busycolor,@parm1  ; Get busy color
        bl    @pane.colorscheme.botline
                                    ; Set colors for bottom line
                                    ; \ i  @parm1 = Color combination
                                    ; /         

        bl    @hchar
              byte pane.botrow,0,32,55
              data eol              ; Remove markers and block shortcuts

        bl    @putat
              byte pane.botrow,0
              data txt.block.del    ; Display "Deleting block...."     
        ;------------------------------------------------------
        ; Prepare for delete
        ;------------------------------------------------------
edb.block.delete.prep:        
        mov   @edb.block.m1,tmp0    ; Get M1
        dec   tmp0                  ; Base 0

        mov   @edb.block.m2,tmp1    ; Get M2
        dec   tmp1                  ; Base 0

        mov   tmp0,@parm1           ; Delete line on M1
        mov   @edb.lines,@parm2     ; Last line to reorganize         
        dec   @parm2                ; Base 0

        mov   tmp1,tmp2             ; \ 
        s     tmp0,tmp2             ; | Setup loop counter
        inc   tmp2                  ; /

        ; The index reorg may run in bank 6 and has to return here:
        ; pass this bank's write address along (see idx.delete.asm).
        li    tmp0,bankid
        mov   tmp0,@parm3
        ;------------------------------------------------------
        ; Delete block
        ;------------------------------------------------------
edb.block.delete.loop:          
        bl    @idx.entry.delete     ; Reorganize index
                                    ; \ i  @parm1 = Line in editor buffer
                                    ; / i  @parm2 = Last line for index reorg

        dec   @edb.lines            ; \ One line removed from editor buffer
        dec   @parm2                ; /

        dec   tmp2
        jgt   edb.block.delete.loop ; Next line    
        seto  @edb.dirty            ; Editor buffer dirty (text changed!)
        ;------------------------------------------------------
        ; Set topline for framebuffer refresh
        ;------------------------------------------------------
        c     @fb.topline,@edb.lines
                                    ; Beyond editor buffer?
        jgt   !                     ; Yes, goto line 1

        mov   @fb.topline,@parm1    ; Set line to start with
        jmp   edb.block.delete.fb.refresh
!       clr   @parm1                ; Set line to start with
        ;------------------------------------------------------
        ; Refresh framebuffer and reset block markers
        ;------------------------------------------------------
edb.block.delete.fb.refresh:        
        bl    @fb.refresh           ; \ Refresh frame buffer
                                    ; | i  @parm1 = Line to start with
                                    ; /             (becomes @fb.topline)

        bl    @edb.block.reset      ; Reset block markers M1/M2

        seto  @outparm1             ; Delete completed
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.block.delete.exit:
        .popregs 2                  ; Pop registers and return to caller        
