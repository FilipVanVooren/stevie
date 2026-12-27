* FILE......: fb.dumpdirty.asm
* Purpose...: Partial VDP dump - copy only the flagged frame buffer rows

***************************************************************
* fb.dumpdirty
* Attempt a partial frame buffer dump: copy exactly the rows
* whose flag byte is set to the VDP SIT, then clear the flag
* block. Public entry point (bank 6 vector): decides whether a
* partial dump is possible at all and tells the caller what to
* do next.
***************************************************************
* bl @fb.dumpdirty            (cross-bank: via stub from bank 4)
*--------------------------------------------------------------
* INPUT
* none - reads @fb.rowdirty, @fb.scrrows, @fb.top.ptr,
*         @vdp.fb.toprow.sit (the gutter check lives in the native
*         caller - see WIP §7 L7)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >ffff  Partial dump ran, screen is up to date,
*                   the caller may skip its own dump
*           = >0000  Caller must run its full dump (a structural
*                   change is pending, the gutter is visible, or
*                   no row is flagged). Pending flags are cleared
*                   on this path too: the full dump supersedes
*                   them.
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
* Memory usage
* rambuf+16 = Row being scanned          (survives the copies;
* rambuf+18 = Rows left                    fb.linenum.dump owns
* rambuf+20 = VDP target of current row    rambuf+8..+14, never
* rambuf+22 = FB source of current row     both run at once;
*                                          +8 rule per memory-map.md)
********|*****|*********************|**************************
fb.dumpdirty:
        .pushregs 3                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Decide: partial dump possible?
        ;   - @fb.dirty set    -> structural change, full dump
        ;   - gutter visible   -> composites per row, full dump
        ;   - no row flagged   -> nothing pending, full dump
        ;     (keeps the legacy contract of fb.vdpdump callers)
        ;------------------------------------------------------
        ; Decision order (WIP-dirtyrow-redraw §2.3 rev2):
        ; flags OVERRIDE @fb.dirty - the edit sites raise both,
        ; and the flagged rows fully describe the pixel change.
        ; A visible gutter still forces the full dump (it
        ; composites per row); with no flags at all the caller's
        ; full dump runs as before.
        ; NOTE: the gutter check lives in the NATIVE caller now -
        ; reads of workspace words from farjump context measurably
        ; disagree with native reads (WIP §7), so dumpdirty only
        ; touches its own flag block here.
        ;------------------------------------------------------
        ; Any flag set? Scan the 29 words covering rows 0..57.
        ; Word compares only - MOVB accesses into SAMS page #04
        ; silently drop (WIP-dirtyrow-redraw §7).
        ;------------------------------------------------------
        li    tmp0,fb.rowdirty
        li    tmp2,29
fb.dumpdirty.any:
        mov   *tmp0,tmp1            ; Load one flag word
        c     tmp1,0
        jne   fb.dumpdirty.partial  ; Flagged row found
        ai    tmp0,2
        dec   tmp2
        jne   fb.dumpdirty.any
        jmp   fb.dumpdirty.full     ; Nothing flagged
        ;------------------------------------------------------
        ; Partial: scan the visible rows, copy the flagged ones.
        ; Walking dst/src pointers advanced with AI (house
        ; idiom); the countdown uses dec/jeq like fb.linenum.dump.
        ; dst starts exactly where fb.vdpdump starts its own dump:
        ; vdp.fb.toprow.sit, with NO ruler adjustment - the ruler
        ; owns its own SIT row above the editor and is drawn by
        ; the ruler/gutter routines, not here (matching the full
        ; path keeps partial and full output identical).
        ; Flag tests use whole-word loads with a parity-selected
        ; half compare - never MOVB (see §7). Even rows live in
        ; the HIGH half of their word (block base >a3c6 even,
        ; big-endian memory).
        ;------------------------------------------------------
fb.dumpdirty.partial:
        clr   @rambuf+16            ; Row = 0
        mov   @fb.scrrows,@rambuf+18 ; Rows left
        li    tmp0,vdp.fb.toprow.sit
        mov   tmp0,@rambuf+20       ; VDP target of the current row
        mov   @fb.top.ptr,tmp0
        mov   tmp0,@rambuf+22       ; Frame buffer source of the row
fb.dumpdirty.loop:
        mov   @rambuf+18,tmp0       ; Rows left
        dec   tmp0                  ; Sets the flags
        jeq   fb.dumpdirty.done     ; None left (scrrows >= 1 always)
        mov   tmp0,@rambuf+18       ; Store back
        ;--- Row flagged? (word load + half compare) ---
        ; All flag-block refs go through *tmp0 - see fb.markrow
        ; and WIP §7 (*tmp1-indirect access drops into page #04).
        mov   @rambuf+16,tmp3       ; Row index (kept for parity)
        mov   tmp3,tmp0
        andi  tmp0,>fffe            ; Word-aligned offset
        li    tmp1,fb.rowdirty      ; Flag block base
        a     tmp0,tmp1             ; tmp1 = word address of the row
        mov   tmp1,tmp0             ; Address -> tmp0
        mov   *tmp0,tmp2            ; Load the word
        mov   tmp3,tmp1
        andi  tmp1,1                ; Parity
        jeq   fb.dumpdirty.testeven
        andi  tmp2,>00ff            ; Odd row: LOW half is the flag
        jmp   fb.dumpdirty.tested
fb.dumpdirty.testeven:
        andi  tmp2,>ff00            ; Even row: HIGH half is the flag
fb.dumpdirty.tested:
        c     tmp2,0
        jeq   fb.dumpdirty.next     ; Not flagged, next row
        ;--- Clear THIS row's flag before copying (lost-update race:
        ; a markrow landing mid-copy must survive into the next pass;
        ; clearing afterwards would swallow it). Word RMW, *tmp0 form.
        mov   *tmp0,tmp1            ; Fresh word (races included)
        mov   tmp3,tmp2             ; Row index -> parity source
        andi  tmp2,1
        jeq   fb.dumpdirty.ceven
        andi  tmp1,>ff00            ; Odd row:  flag = LOW half  -> zero it
        jmp   fb.dumpdirty.cstore
fb.dumpdirty.ceven:
        andi  tmp1,>00ff            ; Even row: flag = HIGH half -> zero it
fb.dumpdirty.cstore:
        mov   tmp1,*tmp0            ; Store back (plain *tmpR: house form)
        ;--- Copy the row: xpym2v(dst, src, width) ---
        ; Full 80-byte rows: a per-row length would need bookkeeping
        ; the scroll machinery does not keep for non-current rows,
        ; and copying the zero padding is still ~20x cheaper than a
        ; full-screen dump. Every supported mode is 80 columns and
        ; SIT rows are 80 bytes apart, so this is safe.
        mov   @rambuf+20,tmp0       ; VDP target
        mov   @rambuf+22,tmp1       ; Frame buffer source
        li    tmp2,80               ; Full SIT row width
        bl    @xpym2v
        ;--- Advance both pointers to the next row ---
fb.dumpdirty.next:
        inc   @rambuf+16
        mov   @rambuf+20,tmp0
        ai    tmp0,80
        mov   tmp0,@rambuf+20
        mov   @rambuf+22,tmp1
        ai    tmp1,80
        mov   tmp1,@rambuf+22
        jmp   fb.dumpdirty.loop
        ;------------------------------------------------------
        ; Done: every visible row was cleared before its copy,
        ; so no wholesale clear here - a flag set DURING the
        ; copy (live typing) must survive for the next pass.
        ;------------------------------------------------------
fb.dumpdirty.done:
        clr   @fb.dirty             ; Consume the trigger the partial
                                    ; dump just serviced (markrow and
                                    ; the edit sites raised it)
        li    tmp1,>ffff
        mov   tmp1,@outparm1        ; Screen up to date
        jmp   fb.dumpdirty.exit
        ;------------------------------------------------------
        ; Full dump requested: clear the flags (superseded by
        ; the caller's full dump) and let it run
        ;------------------------------------------------------
fb.dumpdirty.full:
        bl    @fb.rowdirty.clear    ; All 29 flag words
        clr   tmp1
        mov   tmp1,@outparm1        ; Caller: run your full dump
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.dumpdirty.exit:
        .popregs 3                  ; Pop registers and return to caller
