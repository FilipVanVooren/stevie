* FILE......: fb.vdpdump.asm
* Purpose...: Dump framebuffer to VDP


***************************************************************
* fb.vdpdump
* Dump framebuffer to VDP SIT
***************************************************************
* bl @fb.vdpdump
*--------------------------------------------------------------
* INPUT
* @parm1 = Number of lines to dump
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
fb.vdpdump:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Partial-dump attempt first (WIP-dirtyrow-redraw).
        ; fb.dumpdirty (bank 6) copies the flagged rows to the
        ; SIT when that covers the pending changes, reports via
        ; @outparm1 (>ffff = done, >0000 = run the full dump
        ; below). @parm1 is shielded across the call: the
        ; farjump boundary measurably clobbers the parm block
        ; (WIP §7) and the full path needs it as the row count.
        ;------------------------------------------------------
        dect  stack
        mov   @parm1,*stack         ; Shield the row count
        mov   @tv.linenum.visible,tmp0 ; Gutter visible -> the full dump
        c     tmp0,0                ; composites per row (fb.linenum.dump);
        jne   fb.vdpdump.nopt       ; a raw partial copy would desync the
        bl    @fb.dumpdirty         ; numbers from the text - skip it
        mov   *stack+,tmp1          ; Unshield (two-step via tmp1:
        mov   tmp1,@parm1           ; proven store-form family)
        mov   @outparm1,tmp0        ; Verdict
        c     tmp0,0
        jeq   fb.vdpdump.full       ; Full dump required
        jmp   fb.vdpdump.exit       ; Screen up to date
fb.vdpdump.nopt:
        mov   *stack+,tmp1          ; Unshield (gutter path)
        mov   tmp1,@parm1
        jmp   fb.vdpdump.full       ; Full dump required
        ;------------------------------------------------------
        ; Full dump
        ;------------------------------------------------------
fb.vdpdump.full:
        mov   @tv.linenum.visible,tmp0
        jne   fb.vdpdump.linenum    ; Line numbers visible? Then the
                                    ; dump runs row by row with the
                                    ; gutter, and needs neither the
                                    ; block copy setup below nor its
                                    ; registers
        mov   @parm1,tmp1
        ;------------------------------------------------------
        ; Setup start position in VDP memory
        ;------------------------------------------------------        
        li    tmp0,vdp.fb.toprow.sit 
                                    ; VDP target address (Xth line on screen!)
        mov   @tv.ruler.visible,tmp2
                                    ; Is ruler visible on screen?
        jeq   fb.vdpdump.calc       ; No, continue with calculation
        a     @fb.colsline,tmp0     ; Yes, add 2nd line offset
        ;------------------------------------------------------
        ; Refresh VDP content with framebuffer
        ;------------------------------------------------------   
fb.vdpdump.calc:
        mpy   @fb.colsline,tmp1     ; columns per line * number of rows in parm1
                                    ; 16 bit part is in tmp2!
        mov   @fb.top.ptr,tmp1      ; RAM Source address

        ci    tmp2,0                ; \ Exit early if nothing to copy
        jeq   fb.vdpdump.exit       ; /         

        bl    @xpym2v               ; Copy to VDP
                                    ; \ i  tmp0 = VDP target address
                                    ; | i  tmp1 = RAM source address
                                    ; / i  tmp2 = Bytes to copy

        clr   @fb.dirty             ; Reset frame buffer dirty flag
        jmp   fb.vdpdump.exit
        ;------------------------------------------------------
        ; Dump row by row, line numbers in the gutter
        ;------------------------------------------------------
fb.vdpdump.linenum:
        bl    @fb.linenum.dump      ; \ i @parm1 = Number of lines
                                    ; /
        clr   @fb.dirty             ; Reset frame buffer dirty flag
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.vdpdump.exit:
        .popregs 2                  ; Pop registers and return to caller                
