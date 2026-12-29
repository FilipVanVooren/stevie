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
        ; selected by TWO VERBATIM STAGED WORDS that cross the
        ; farjump boundary as parms instead of a second vector
        ; slot (a new bank-4 stub costs 12 measured bytes and
        ; bank 4 runs at 6-10 B spare - it does not fit; the
        ; parm-block crossing is the sanctioned pattern - WIP
        ; §7 L1 covers values surviving the RETURN, and a magic
        ; >5c5c relay measured zero corruption across the entry
        ; boundary):
        ;   @parm2 = @tv.linenum.visible verbatim (zero test =
        ;            gutter hidden/shown)
        ;   @parm3 = @tv.ruler.visible verbatim, staged only when
        ;            the gutter is shown (the composite base
        ;            shifts one row down with the ruler, exactly
        ;            like fb.linenum.dump's base)
        ; The tv.* reads stay NATIVE here (WIP §7 L7): bank 6
        ; never reads tv.* itself. fb.dumpdirty consumes both
        ; words, but stage fresh every call anyway: other modules
        ; leave live values in the parm block between calls.
        ; Byte budget: verbatim staging beats a computed mode
        ; word here (no accumulator, no second inc) AND keeps
        ; every zero test in the CI idiom - 'c reg,0' measured
        ; unreliable at these sites (js99er misreported the zero
        ; flag: both JEQ and JNE behaved as unequal); CI is the
        ; documented idiom (equ.asm struct note; cfg.apply /
        ; cfg.fav use it throughout).
        ;------------------------------------------------------
        dect  stack
        mov   @parm1,*stack         ; Shield the row count
        mov   @tv.linenum.visible,tmp0
        mov   tmp0,@parm2           ; Stage the gutter word verbatim
        ci    tmp0,0                ; Gutter hidden?
        jeq   fb.vdpdump.partial    ; Yes -> raw partial attempt
        mov   @tv.ruler.visible,tmp0
        mov   tmp0,@parm3           ; Stage the ruler word verbatim
fb.vdpdump.partial:
        bl    @fb.dumpdirty
        mov   *stack+,tmp1          ; Unshield (two-step via tmp1:
        mov   tmp1,@parm1           ; proven store-form family)
        mov   @outparm1,tmp0        ; Verdict
        ci    tmp0,0
        jne   fb.vdpdump.exit       ; >ffff: screen up to date
        ;------------------------------------------------------
        ; Full dump (>0000 verdict) - the fall-through saves 2 B
        ; versus the jeq/jmp pair it replaces and the shared
        ; dirty-clear below saves 4 more, but the staging block
        ; above adds more than that back: MEASURED net for this
        ; file is image +2 B (spare -2 B: 14->12 at 2480/3080,
        ; 10->8 at 4880/6080). Direction note for future readers:
        ; spare SHRANK, the bank4 image GREW by 2 B.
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
