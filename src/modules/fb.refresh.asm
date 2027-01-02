* FILE......: fb.refresh.asm
* Purpose...: Refresh frame buffer with editor buffer content

***************************************************************
* fb.refresh
* Refresh frame buffer with editor buffer content
***************************************************************
* bl @fb.refresh
*--------------------------------------------------------------
* INPUT
* @parm1 = Line to start with (becomes @fb.topline)
* @fb.scroll = Optional request (>ffff): the caller scrolls exactly one
*              row and the frame buffer still holds the window that starts
*              at the previous @fb.topline. Only the newly exposed row is
*              unpacked, the other rows are shifted in place. The request
*              is always consumed. Ignored when the delta is not exactly
*              one row, when a row edit is still uncommitted, or when the
*              row length is odd.
*--------------------------------------------------------------
* SPLIT MODE (stage 3b, WIP §16.6/§16.8): while tv.split.mode!=0 the
* render is BOUNDED to the active lens's band instead of the whole
* window — @fb.top.ptr carries the engine-staged lens shift (split.paint),
* parm2 seeds 0 band-relative, and the bound is @tv.split.budlim (the
* cached budget of the active pane). The one-row-scroll fast path is
* DISABLED under split (its in-place shift loops would drag the inactive
* pane's mirror rows): the request is still consumed, the render falls
* through to the bounded full rebuild. The classic path below is
* physically untouched for mode=0 (golden invariant).
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
fb.refresh:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Fast path for a one-row scroll. Rebuilding every row is
        ; the price of a jump anywhere else in the file; shifting
        ; rows costs a fraction of that when only the top or the
        ; bottom line entered or left the window.
        ;------------------------------------------------------
        mov   @fb.scroll,tmp0       ; Remember the request
        clr   @fb.scroll            ; It is always consumed, also on errors
        ;------------------------------------------------------
        ; Split gate (stage 3b): engaged -> bounded band render, scroll
        ; fast path skipped (request already consumed above — the
        ; "always consumed" contract holds).
        ;------------------------------------------------------
        abs   @tv.split.mode
        jeq   fb.refresh.classic    ; Off: the legacy path, byte-for-byte
        ;------------------------------------------------------
        ; Bounded split render: same loop shape as the classic full
        ; path, band-relative rows, @tv.split.budlim bound. The unpack
        ; destination rides @fb.top.ptr (engine-shifted) + parm2*pitch,
        ; so parm2=0 lands on the band's first image row automatically.
        ;------------------------------------------------------
        mov   @parm1,@fb.topline    ; New top line of the window
        clr   @parm2                ; Band-relative target row
        c     @parm1,@edb.lines     ; At EOF already? Erase the band tail
        jeq   fb.refresh.split.eob
fb.refresh.split.unpack:
        mov   @fb.vwco,@parm3       ; Column offset
        bl    @edb.line.unpack.fb   ; Unpack 1 row into the band
        inc   @parm1                ; Next line in editor buffer
        inc   @parm2                ; Next band row
        c     @parm1,@edb.lines     ; BOT reached? Erase to the band end
        jeq   fb.refresh.split.eob
        c     @parm2,@tv.split.budlim ; Band full?
        jlt   fb.refresh.split.unpack
        jmp   fb.refresh.split.pexit ; Local trampoline (PREXIT is out of
        ; conditional/unconditional short range from up here — the panel
        ; "range relay" rule bit the first draft of this hunk: measured
        ; "Out of range: FB.REFRESH.PREXIT +/- 0x93" at all three modes)
fb.refresh.split.eob:
        ; Erase from parm2 to budlim — the classic erase_eob sequence
        ; verbatim with @tv.split.budlim in place of @fb.scrrows (mpy
        ; convention: the 16-bit product lands in the NEXT register —
        ; read off the classic path's own comments).
        mov   @parm2,tmp0           ; Current band row
        mov   @tv.split.budlim,tmp1 ; Band rows
        s     tmp0,tmp1             ; tmp1 = band rows - current row
        mpy   @fb.colsline,tmp1     ; tmp2 = cols per row * tmp1
        mov   tmp2,tmp2             ; Band already erased?
        jeq   fb.refresh.split.pexit ; Yes, so exit (local trampoline)
        mpy   @fb.colsline,tmp0     ; cols per row * tmp0 (Result in tmp1!)
        a     @fb.top.ptr,tmp1      ; Add framebuffer base (shifted: band-local)
        mov   tmp1,tmp0             ; tmp0 = Memory start address
        clr   tmp1                  ; Clear with >00 character
        bl    @xfilm                ; Fill memory (same contract as classic)
        ;--- fall through to the local trampoline ---
fb.refresh.split.pexit:
        seto  @fb.dirty             ; Refresh screen (prexit mirror)
        b     @fb.refresh.exit      ; B carries the distance (range relay)
        ;------------------------------------------------------
        ; Classic path — mode=0 only, physically unchanged.
        ;------------------------------------------------------
fb.refresh.classic:
        ci    tmp0,>ffff            ; One-row scroll requested?
        jne   fb.refresh.full       ; No, rebuild every row

        c     @fb.row.dirty,@w$ffff ; Uncommitted edit on current row?
        jeq   fb.refresh.full       ; Yes, rebuild every row

        mov   @fb.colsline,tmp0     ; Row length
        andi  tmp0,1                ; The shift loops copy whole words
        jne   fb.refresh.full       ; Odd row length rebuilds every row

        mov   @parm1,tmp0           ; Requested top line
        s     @fb.topline,tmp0      ; Delta with the window in the frame buffer
        ci    tmp0,1                ; One line down?
        jeq   fb.refresh.rowup
        ci    tmp0,>ffff            ; One line up (-1)?
        jeq   fb.refresh.rowdown
        jmp   fb.refresh.full       ; Any other move rebuilds every row
        ;------------------------------------------------------
        ; Scroll 1 line down: rows move up one row in the frame
        ; buffer. The destination is below the source, so an
        ; ascending copy keeps the shifted rows intact.
        ;------------------------------------------------------
fb.refresh.rowup:
        mov   @fb.scrrows,@parm2    ; The exposed row is the last one
        dec   @parm2

        mov   @fb.scrrows,tmp0      ; \ Rows to shift, all but the new one
        dec   tmp0                  ; /
        mpy   @fb.colsline,tmp0     ; Bytes to shift (16 bit part in tmp1)

        mov   tmp1,tmp2             ; Byte count (fits 16 bits for all modes)
        ci    tmp2,0                ; Nothing to shift on a 1-row screen?
        jeq   fb.refresh.full

        mov   tmp2,tmp0             ; Words to shift
        srl   tmp0,1                ; The row length is even here
        mov   @fb.top.ptr,tmp1      ; Destination = first row
        mov   tmp1,tmp2             ; Source = second row
        a     @fb.colsline,tmp2
fb.refresh.rowup.loop:
        mov   *tmp2+,*tmp1+         ; Shift 1 word up
        dec   tmp0
        jne   fb.refresh.rowup.loop
        jmp   fb.refresh.rowload
        ;------------------------------------------------------
        ; Scroll 1 line up: rows move down one row in the frame
        ; buffer. The destination is above the source, so copy
        ; backwards to keep the shifted rows intact.
        ;------------------------------------------------------
fb.refresh.rowdown:
        clr   @parm2                ; The exposed row is the first one

        mov   @fb.scrrows,tmp0      ; \ Rows to shift, all but the new one
        dec   tmp0                  ; /
        mpy   @fb.colsline,tmp0     ; Bytes to shift (16 bit part in tmp1)

        mov   tmp1,tmp2             ; Byte count (fits 16 bits for all modes)
        ci    tmp2,0                ; Nothing to shift on a 1-row screen?
        jeq   fb.refresh.full

        mov   @fb.top.ptr,tmp0      ; Source end = first row + bytes
        a     tmp2,tmp0
        mov   @fb.top.ptr,tmp1      ; Destination end = second row + bytes
        a     @fb.colsline,tmp1
        a     tmp2,tmp1
        srl   tmp2,1                ; Words to shift, the length is even
fb.refresh.rowdown.loop:
        dect  tmp0                  ; Step back one word
        dect  tmp1
        mov   *tmp0,*tmp1
        dec   tmp2
        jne   fb.refresh.rowdown.loop
        ;------------------------------------------------------
        ; Unpack the single row that the scroll exposed. Rows that
        ; only moved keep their content. A line beyond the editor
        ; buffer unpacks as a blank row, so end-of-file needs no
        ; extra erase pass.
        ;------------------------------------------------------
fb.refresh.rowload:
        mov   @parm1,@fb.topline    ; New top line of the window
        a     @parm2,@parm1         ; Line that belongs to the exposed row
        mov   @fb.vwco,@parm3       ; Column offset

        bl    @edb.line.unpack.fb   ; Unpack 1 row
                                    ; \ i  @parm1 = Line to unpack
                                    ; | i  @parm2 = Target row in frame buffer
                                    ; | i  @parm3 = Column offset

        jmp   fb.refresh.prexit     ; Trigger a screen refresh and exit
        ;------------------------------------------------------        
        ; Setup starting position in index
        ;------------------------------------------------------
fb.refresh.full:
        mov   @parm1,@fb.topline   
        clr   @parm2                ; Target row in frame buffer
        ;------------------------------------------------------
        ; Check if already at EOF
        ;------------------------------------------------------
        c     @parm1,@edb.lines     ; EOF reached? 
        jeq   fb.refresh.erase_eob  ; Yes, no need to unpack
        ;------------------------------------------------------
        ; Unpack line to frame buffer
        ;------------------------------------------------------
fb.refresh.unpack_line:
        mov   @fb.vwco,@parm3       ; Set view window column offset

        bl    @edb.line.unpack.fb   ; Unpack line from editor buffer
                                    ; \ i  parm1    = Line to unpack
                                    ; | i  parm2    = Target row in frame buffer
                                    ; | i  parm3    = Column offset
                                    ; / o  outparm1 = Length of line

        inc   @parm1                ; Next line in editor buffer
        inc   @parm2                ; Next row in frame buffer
        ;------------------------------------------------------
        ; Last row in editor buffer reached ?
        ;------------------------------------------------------
        c     @parm1,@edb.lines     ; BOT reached?
        jeq   fb.refresh.erase_eob  ; yes, erase until end of frame buffer

        c     @parm2,@fb.scrrows 
        jlt   fb.refresh.unpack_line
                                    ; No, unpack next line
        jmp   fb.refresh.prexit     ; Yes, exit without erasing
        ;------------------------------------------------------
        ; Erase until end of frame buffer
        ;------------------------------------------------------
fb.refresh.erase_eob:
        mov   @parm2,tmp0           ; Current row
        mov   @fb.scrrows,tmp1      ; Rows framebuffer
        s     tmp0,tmp1             ; tmp1 = rows framebuffer - current row
        mpy   @fb.colsline,tmp1     ; tmp2 = cols per row * tmp1

        mov   tmp2,tmp2             ; Already at end of frame buffer?
        jeq   fb.refresh.prexit     ; Yes, so exit
        
        mpy   @fb.colsline,tmp0     ; cols per row * tmp0 (Result in tmp1!)
        a     @fb.top.ptr,tmp1      ; Add framebuffer base

        mov   tmp1,tmp0             ; tmp0 = Memory start address
        clr   tmp1                  ; Clear with >00 character

        bl    @xfilm                ; \ Fill memory
                                    ; | i  tmp0 = Memory start address
                                    ; | i  tmp1 = Byte to fill
                                    ; / i  tmp2 = Number of bytes to fill
        ;------------------------------------------------------
        ; Prepare exit
        ;------------------------------------------------------                                    
fb.refresh.prexit:
        seto  @fb.dirty             ; Refresh screen
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.refresh.exit:
        .popregs 2                  ; Pop registers and return to caller                
        
