* FILE......: dialog.unsaved.asm
* Purpose...: Dialog "Unsaved changes"

***************************************************************
* dialog.unsaved
* Dialog "Unsaved changes"
***************************************************************
* bl @dialog.unsaved
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Notes
********|*****|*********************|**************************
dialog.unsaved:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Dynamic pending-changes prompt (user directive): reuse
        ; the M2.5 composer - edb.file.dirty.list walks the FCB
        ; table and leaves "[len][chars]" at rambuf+32 plus the
        ; dirty count in @outparm1. It maps >b000 to the table
        ; page internally (_edb.table.enter; its exit restores
        ; the shadow), so it MUST run before the dialog pages
        ; claim >b000/>c000 below. rambuf is resident RAM and
        ; survives the page switches untouched; the count stays
        ; readable in @outparm1 until the overwrite at the tail.
        ; Count 0 keeps the static warning (defensive: every
        ; raiser checks dirtiness first).
        ;-------------------------------------------------------
        bl    @edb.file.dirty.list  ; cross-bank: bank 8 slot 24 via the bank3 stub
        ;-------------------------------------------------------
        ; Copy the composed list OUT of the shared compose area into
        ; dialog-owned stable storage (WIP §38): pane.cmdb.draw stages
        ; the padded info row through rambuf BASE while reading the
        ; paninfo string, so a paninfo pointing into rambuf+32 is eaten
        ; by its own renderer. Fixed-width 80-byte move - no length
        ; parse, no edge cases; the composer keeps its +32 contract for
        ; every other tenant untouched.
        ;-------------------------------------------------------
        li    tmp0,rambuf+32           ; source: composed [len][chars]
        li    tmp1,tv.unsaved.msg      ; destination: stable copy
        li    tmp2,80                  ; worst-tier width, fixed
        bl    @xpym2m                  ; clobbers tmp0-tmp2 (reload later)
        ;-------------------------------------------------------
        ; Set SAMS pages that have dialog data
        ;-------------------------------------------------------        
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)               
        ;-------------------------------------------------------
        ; Setup dialog
        ;-------------------------------------------------------
        li    tmp0,id.dialog.unsaved
        mov   tmp0,@cmdb.dialog     ; Set dialog ID

        li    tmp0,txt.head.unsaved
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        li    tmp0,txt.info.unsaved
        mov   tmp0,@cmdb.paninfo    ; Info message instead of input prompt
        clr   @cmdb.panmarkers      ; No key markers. Structurally required
                                    ; (WIP §38 review W3): the drawer enables
                                    ; its marker film path for ANY dialog id
                                    ; > 99 whenever panmarkers != 0, and that
                                    ; film overlaps tv.unsaved.msg[0..39].
                                    ; Every raiser enters here, so the clear
                                    ; covers all of them; never drop it.

        li    tmp0,txt.hint.unsaved
        mov   tmp0,@cmdb.panhint    ; Hint in bottom line
        li    tmp0,txt.hint2.unsav
        mov   tmp0,@cmdb.panhint2   ; Key-explainer line (user directive)

        li    tmp0,txt.keys.unsaved
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.unsaved
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers        

        bl    @hchar
              byte pane.botrow-4,2,32,70  
              data EOL              ; Remove markers

        bl    @pane.cursor.hide     ; Hide cursor
        ;------------------------------------------------------
        ; Overwrite the static warning with the composed pending
        ; list when the table reports dirty slots. @outparm1
        ; still carries the composer's count - nothing between
        ; the call at the top and here touches it.
        ;------------------------------------------------------
        mov   @outparm1,tmp0
        jeq   dialog.unsav.nolist
        ;-------------------------------------------------------
        ; Append the verb suffix IN PLACE (WIP §38 Variant B): the
        ; sentence is part of the dialog's prompt, not of the
        ; composer's enumeration, so it lands here where the dirty
        ; count is already in hand and the template (data.dialogs,
        ; SAMS pages #2/#3 mapped from mem.sams.dialogs.on above) is
        ; directly readable. Pair-copy loop: two chars per word load
        ; through the MOVB high-half convention, one byte per store
        ; with ai stepping. No xpym2m size semantics, no cross-call
        ; stack stash, no inferred transfer directions: five registers
        ; tmp0-tmp4 cover every phase, and the stored length is derived
        ; from the write pointer against the buffer base at exit, so no
        ; carry-prone length arithmetic sits mid-stream.
        ;-------------------------------------------------------
        ci    tmp0,1
        jne   dialog.unsav.plur
        li    tmp2,tpl.unsaved.has         ; source chars (raw, no len byte)
        li    tmp3,20                      ; suffix width
        b     @dialog.unsav.append
dialog.unsav.plur:
        li    tmp2,tpl.unsaved.have
        li    tmp3,21
dialog.unsav.append:
        ;---- dst cursor = base + 1 + entries length ----
        li    tmp0,tv.unsaved.msg
        movb  @tv.unsaved.msg,tmp1         ; entries length (MOVB high half)
        srl   tmp1,8                       ; plain length (UNSIGNED)
        ai    tmp0,1
        a     tmp1,tmp0                    ; tmp0 = dst
        ;---- append the verb suffix with the pair-copy loop ----
        ; (user fix round 2026-12-29, Item A: the SOURCE used to be the
        ;  stria label plus one, which on this branch landed on the
        ;  template's RAW LENGTH BYTE in practice - the rendered prompt
        ;  carried a control-character garbage glyph ahead of the verb
        ;  and dropped the final character, matching the field report.
        ;  The source is now tpl.unsaved.*: bank-local RAW characters,
        ;  no length prefix, never behind a SAMS window switch, so no
        ;  label-alignment or page-mapping assumption sits between the
        ;  sentence and the screen. The loop itself is the proven
        ;  pair-copy: two chars per word load through the MOVB high
        ;  half, one byte per store with ai stepping, odd remainder
        ;  handled at the tail.)
dialog.unsav.loop:
        ci    tmp3,2
        jl    dialog.unsav.tail
        mov   *tmp2,tmp4                ; two source chars per word
        movb  tmp4,*tmp0                ; char A (high half)
        ai    tmp0,1
        sla   tmp4,8                    ; char B into the high half
        movb  tmp4,*tmp0
        ai    tmp0,1
        ai    tmp2,2                    ; next source word
        ai    tmp3,-2                   ; two chars consumed
        b     @dialog.unsav.loop
dialog.unsav.tail:
        ci    tmp3,0
        jeq   dialog.unsav.done
        mov   *tmp2,tmp4                ; odd remainder: single char
        movb  tmp4,*tmp0
        ai    tmp0,1
dialog.unsav.done:
        ;---- stored length = dst_end - (base+1), MSB-aligned ----
        li    tmp1,tv.unsaved.msg
        ai    tmp1,1
        s     tmp1,tmp0                 ; tmp0 <- tmp0 - tmp1  (diff -> op2)
        sla   tmp0,8
        li    tmp1,tv.unsaved.msg
        movb  tmp0,*tmp1                ; length byte covers suffix now
        li    tmp0,tv.unsaved.msg       ; stable copy survives the render
        mov   tmp0,@cmdb.paninfo        ; info line shows the list
dialog.unsav.nolist:
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)             
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
dialog.unsaved.exit:
        .popregs 0                  ; Pop registers and return to caller
