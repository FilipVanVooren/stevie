* FILE......: tv.reset.asm
* Purpose...: Reset editor (clear buffers)


***************************************************************
* tv.reset
* Reset editor (clear buffers)
***************************************************************
* bl @tv.reset
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* r11
*--------------------------------------------------------------
* Notes
********|*****|*********************|**************************
tv.reset:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Reset editor
        ;------------------------------------------------------
        bl    @cmdb.init            ; Initialize command buffer
        bl    @edb.init             ; Initialize editor buffer
        bl    @edb.find.init        ; Intitialize search buffer
        bl    @idx.init             ; Initialize index
        bl    @fb.init              ; Initialize framebuffer
        ;------------------------------------------------------
        ; Clear the per-row dirty flags (WIP-dirtyrow-redraw).
        ; Power-on RAM is garbage, and an unchecked flag byte
        ; would trigger phantom partial dumps from the first
        ; frame on (the pane gate scans the block every frame).
        ; Word stores only - see fb.rowdirty.asm and §7.
        ;------------------------------------------------------
        li    tmp0,fb.rowdirty      ; Flag block base (>a3c6)
        clr   tmp1                  ; Fill value >0000
        li    tmp2,29               ; 58 row bytes = 29 words
tv.reset.clearflags:
        mov   tmp1,*tmp0+           ; Clear one word
        dec   tmp2
        jne   tv.reset.clearflags
        bl    @errpane.init         ; Initialize error pane
        clr   @edb.locked           ; Clear editor locked flag
        ;------------------------------------------------------
        ; Seed the split-view state words (WIP-split-view §4).
        ; Same power-on-garbage rationale as the flag block above:
        ; mode must read 0 (byte-compatible single-pane behaviour)
        ; and the slot sentinels must read unbound on every reset,
        ; boot included (tv.reset also runs on the file-lifecycle
        ; paths — idempotent seeding, no consumer exists yet at S1
        ; stage 1, so mid-session resets cannot corrupt a split).
        ; Word stores only — the region is SAMS page #04 (MOVB drops).
        ;------------------------------------------------------
        clr   @tv.split.mode        ; Off: today's behaviour
        clr   @tv.split.active      ; Pane A owns focus when split engages
        li    tmp0,split.unbound    ; >ffff sentinel
        mov   tmp0,@tv.split.aslot
        mov   tmp0,@tv.split.bslot
        clr   @tv.split.posa        ; Budget written at engage time (§9)
        ; Stage-3b mirror words: every consumer treats 0 as "off" (the
        ; offset-adds in vdp.cursor.tat.fb / fb.dumpdirty add zero and the
        ; bounded refresh bound degrades to the full window when staged
        ; that way), so seeding 0 here + fb.init's image-base restore make
        ; resets self-heal the shift AND the staging words together.
        clr   @tv.split.wxyoff      ; Cursor-TAT row offset (imgoff << 8)
        clr   @tv.split.dstoff      ; Dumpdirty SIT dst offset (imgoff * colrow)
        clr   @tv.split.budlim      ; Active-band render bound
        ;------------------------------------------------------
        ; Remove markers and shortcuts
        ;------------------------------------------------------
        bl    @hchar
              byte 0,50,32,20       ; Remove markers
              byte pane.botrow,0,32,51
              data eol              ; Remove block shortcuts
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
tv.reset.exit:
        mov   *stack+,r11           ; Pop R11
        b     *r11                  ; Return to caller
