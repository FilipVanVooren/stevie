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
        ; selected by a MARKER in @parm1 that crosses the farjump
        ; boundary instead of a second vector slot (a new bank-4
        ; stub costs 12 measured bytes and bank 4 runs at
        ; single-digit bytes spare - it does not fit; the parm-block
        ; crossing is the sanctioned pattern - WIP §7 L1 covers
        ; values surviving the RETURN):
        ;   @parm1 = the COMPOSITE MARKER (>0000), written by a
        ;            CLR on the gutter-SHOWN path only; the hidden
        ;            hot path branches straight past the staging
        ;            block into the call and
        ;            leaves @parm1 as the caller's row count,
        ;            which every fb.vdpdump caller stages as
        ;            @fb.scrrows - always a small positive count,
        ;            never zero, so the marker cannot alias it.
        ;            fb.dumpdirty's dispatch zero-tests it:
        ;            zero -> composite copier, nonzero -> raw.
        ;            The row count is shielded to *stack before the
        ;            marker write and restored on the way out, so
        ;            the full-dump path keeps it.
        ;   @parm3 = @tv.ruler.visible verbatim, staged only when
        ;            the gutter is shown (the composite base
        ;            shifts one row down with the ruler, exactly
        ;            like fb.linenum.dump's base)
        ; The tv.* reads stay NATIVE here (WIP §7 L7): bank 6
        ; never reads tv.* itself.
        ; Byte budget: the shown-path staging (ruler word + 4 B CLR
        ; marker) sits inline behind one jeq the hidden path takes;
        ; the pre-call region matches the pre-gutter-aware byte count
        ; exactly, and no bank-4 stub is needed. Zero-test idiom: every
        ; zero test in this file stays in the CI idiom. The C form was
        ; tried on the hot path (vdpdump-fix lane probe grid) and
        ; measurably misroutes at these sites - a hidden-case dump ran
        ; the composite copier and landed line-number gutters the user
        ; never asked for; history note in fb.dumpdirty.asm. The mode
        ; dispatch inside fb.dumpdirty zero-tests the @parm1 marker in
        ; CI, and the composite-only ruler base test keeps its CI form.
        ;------------------------------------------------------
        dect  stack
        mov   @parm1,*stack         ; Shield the row count
        mov   @tv.linenum.visible,tmp0
        ci    tmp0,0                ; Gutter hidden? CI - the C form
                                    ; measurably misroutes at these hot
                                    ; sites (js99er zero-flag reports;
                                    ; see the scan-loop history note in
                                    ; fb.dumpdirty)
        jeq   fb.vdpdump.partial    ; Hidden -> jump straight into the
                                    ; call: the pre-gutter-aware
                                    ; devbase instruction shape
                                    ; (load/test/branch/call), no
                                    ; per-call store on this path
        mov   @tv.ruler.visible,tmp0
        mov   tmp0,@parm3           ; Shown: stage the ruler word
                                    ; verbatim (the composite base
                                    ; shifts one row down with the
                                    ; ruler, exactly like
                                    ; fb.linenum.dump's base)...
        clr   @parm1                ; ...and write the COMPOSITE
                                    ; MARKER (>0000): fb.dumpdirty
                                    ; zero-tests @parm1 at its
                                    ; dispatch. Row counts come from
                                    ; @fb.scrrows (never zero), so the
                                    ; marker cannot alias the hidden
                                    ; case; the shielded *stack copy
                                    ; keeps the clean count for the
                                    ; full-dump path.
fb.vdpdump.partial:
        ;------------------------------------------------------
        ; Split mirror staging (stage 3b): hand fb.dumpdirty the SIT
        ; dst-row offset (@tv.split.dstoff = imgoff * colrow, zero when
        ; off or lens A) VERBATIM through @parm2 — the §9.1 sanctioned
        ; crossing pattern (bank 6 does not read tv.* on the dump path,
        ; WIP-dirtyrow-redraw L7 discipline). Staged ahead of the
        ; linenum test so BOTH the hidden hot path and the shown
        ; composite path carry it; restaged fresh every call, never
        ; consumed here.
        ;------------------------------------------------------
        mov   @tv.split.dstoff,tmp0
        mov   tmp0,@parm2
        bl    @fb.dumpdirty
        mov   *stack+,tmp1          ; Unshield (two-step via tmp1:
        mov   tmp1,@parm1           ; proven store-form family)
        mov   @outparm1,tmp0        ; Verdict
        ci    tmp0,0                ; CI - same misroute history as the
                                    ; prologue test above
        jne   fb.vdpdump.exit       ; >ffff: screen up to date; the
                                    ; >0000 verdict falls through to
                                    ; the full dump below
        ;------------------------------------------------------
        ; Full dump (>0000 verdict)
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
        ;------------------------------------------------------
        ; Split gate (stage 3b): the FULL dump always repaints the WHOLE
        ; layout mirror from the image base. @fb.top.ptr carries the
        ; engine-staged lens shift, which would drag the active band up
        ; to single-view coordinates (and past the mirror end); fb.top
        ; is the unshifted origin the mirror is laid out against.
        ; Mode=0 keeps the pointer read byte-for-byte.
        ;------------------------------------------------------
        abs   @tv.split.mode
        jeq   fb.vdpdump.srcok
        li    tmp1,fb.top           ; Unshifted image base
fb.vdpdump.srcok:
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
