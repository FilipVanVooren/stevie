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
        ; Partial-dump attempt first (WIP-dirtyrow-redraw,
        ; gutter-aware extension).
        ; fb.dumpdirty (bank 6) copies the flagged rows to the
        ; SIT when that covers the pending changes, reports via
        ; @outparm1 (>ffff = done, >0000 = run the full dump
        ; below). @parm1 is shielded across the call: the
        ; farjump boundary measurably clobbers the parm block
        ; (WIP §7) and the full path needs it as the row count.
        ;
        ; Gutter handling: the visible gutter used to force the
        ; FULL dump here because the raw partial copy would put
        ; text where fb.linenum.dump puts neither text nor
        ; numbers. fb.dumpdirty now carries a gutter-composite
        ; mode too (it mirrors fb.linenum.dump per flagged row:
        ; number + separator + text from column linenum.width),
        ; selected by a MODE WORD staged in @parm2:
        ;   >0000  raw 80-byte row copy
        ;   >0001  gutter composite, ruler hidden
        ;   >0002  gutter composite, ruler visible (one-row
        ;          shift, exactly like fb.linenum.dump's base)
        ; The word crosses as a parm instead of a second vector
        ; slot because a new bank-4 stub costs 12 measured bytes
        ; and bank 4 runs at 10 B spare - it does not fit. The
        ; tv.* reads stay NATIVE here (WIP §7 L7): bank 6 only
        ; ever sees the staged mode word, never tv.* itself.
        ; fb.dumpdirty consumes @parm2, but stage it fresh every
        ; call anyway: other modules leave live values in the
        ; parm block between calls.
        ; Bank-4 byte budget: the whole staging fits in a clr +
        ; two inc on a register accumulator plus one store (the
        ; memory-form clr/inc would cost 4 B each - measured).
        ;------------------------------------------------------
        dect  stack
        mov   @parm1,*stack         ; Shield the row count
        clr   tmp1                  ; Mode := raw row copy
        c     @tv.linenum.visible,tmp1 ; Gutter hidden? (tmp1 = 0:
        jeq   fb.vdpdump.partial    ; a zero test either way)
        inc   tmp1                  ; No -> gutter composite mode
        mov   @tv.ruler.visible,tmp0
        c     tmp0,0
        jeq   fb.vdpdump.partial    ; Ruler hidden -> mode stays 1
        inc   tmp1                  ; Ruler visible -> mode 2: the
                                    ; base shifts one row down,
                                    ; matching fb.linenum.dump
fb.vdpdump.partial:
        mov   tmp1,@parm2           ; Stage the mode word
        bl    @fb.dumpdirty
        mov   *stack+,tmp1          ; Unshield (two-step via tmp1:
        mov   tmp1,@parm1           ; proven store-form family)
        mov   @outparm1,tmp0        ; Verdict
        c     tmp0,0
        jne   fb.vdpdump.exit       ; >ffff: screen up to date
        ;------------------------------------------------------
        ; Full dump (>0000 verdict) - fall-through keeps the
        ; bank-4 image 2 B smaller than the jeq/jmp pair it
        ; replaces; the shared dirty-clear below saves 4 more.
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

        jmp   fb.vdpdump.clrdirty
        ;------------------------------------------------------
        ; Dump row by row, line numbers in the gutter
        ;------------------------------------------------------
fb.vdpdump.linenum:
        bl    @fb.linenum.dump      ; \ i @parm1 = Number of lines
                                    ; /
fb.vdpdump.clrdirty:
        clr   @fb.dirty             ; Reset frame buffer dirty flag
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.vdpdump.exit:
        .popregs 2                  ; Pop registers and return to caller                
