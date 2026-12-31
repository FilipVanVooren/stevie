* FILE......: edk.cmdb.filebrowser.preview.asm
* Purpose...: Toggle file preview mode in filebrowser

edk.act.filebrowser.preview:
        .pushregs 3                 ; Push return address and tmp0-tmp3
        ;------------------------------------------------------
        ; Flip the preview mode flag
        ;------------------------------------------------------
        mov   @pv.on,tmp0
        jeq   edk.act.filebrowser.preview.on
                                    ; Off: turn on
        clr   @pv.on                ; On: turn off
        jmp   edk.act.filebrowser.preview.flip
edk.act.filebrowser.preview.on:
        seto  @pv.on
edk.act.filebrowser.preview.flip:
        ;------------------------------------------------------
        ; Redraw only when the catalog browser is open with a
        ; catalog loaded; otherwise the flag takes effect the
        ; next time the browser is drawn
        ;------------------------------------------------------
        mov   @cmdb.dialog,tmp0     ; Browser dialog?
        ci    tmp0,id.dialog.open
        jlt   edk.act.filebrowser.preview.exit
        ci    tmp0,id.dialog.run
        jgt   edk.act.filebrowser.preview.exit
        mov   @cat.filecount,tmp0   ; Catalog loaded?
        jeq   edk.act.filebrowser.preview.exit
        ;------------------------------------------------------
        ; The flip changes the page size under the preserved page
        ; anchor: a preview page holds one column, a three-column
        ; page holds three. Realign cat.fpicker.idx to the page of
        ; the layout about to be drawn that contains the SELECTED
        ; entry, so the window pane.filebrowser renders and the
        ; page arithmetic built on it (currentpage, the hilighter's
        ; row/column math, the column jumps) agree, and the window
        ; still holds the selection. Dividing the selection index
        ; rather than the old anchor covers both directions: the
        ; ON flip shrinks the window to one column, which would
        ; otherwise drop a selection sitting in column 2 or 3 out
        ; of sight and leave the hilighter drawing its marker on
        ; the wrapped offset - a wrong file in column 1; the OFF
        ; flip widens it, and a coherent selection always shares
        ; its page with the anchor, so realigning on either yields
        ; the same page start. Without the realign the window can
        ; start mid-page and the highlight walks a phantom column
        ; where no - or the wrong - files are drawn.
        ;------------------------------------------------------
        mov   @cat.norowscol,tmp2   ; Rows per column (same in both layouts)
        jeq   edk.act.filebrowser.preview.redraw
                                    ; No geometry yet: leave the anchor alone
        mov   tmp2,tmp1             ; Default page size: one column
        mov   @pv.on,tmp0
        jeq   edk.act.filebrowser.preview.align.three
        jmp   edk.act.filebrowser.preview.align.div
edk.act.filebrowser.preview.align.three:
        a     tmp2,tmp1             ; \ Preview off: page = three columns
        a     tmp2,tmp1             ; /
        ;------------------------------------------------------
        ; Stage the selection into the anchor, then cut it down to
        ; its page start: divide the 32-bit dividend (tmp2:tmp3)
        ; by the page size in tmp1; tmp2 gets the page number,
        ; tmp3 the offset. Subtracting the offset lands on the
        ; page start. (The subtraction targets the memory anchor,
        ; so the dividend must BE the anchor - hence staging the
        ; selection there first rather than dividing it elsewhere.)
        ;------------------------------------------------------
edk.act.filebrowser.preview.align.div:
        mov   @cat.shortcut.idx,@cat.fpicker.idx ; Window follows the selection
        mov   @cat.fpicker.idx,tmp3             ; Anchor to realign
        clr   tmp2                              ; Hi-word of the dividend
        div   tmp1,tmp2                         ; tmp3 = offset on the page
        s     tmp3,@cat.fpicker.idx             ; Anchor := start of its page
        ;------------------------------------------------------
        ; Redraw with the new layout (hilight and command line
        ; are restored by pane.filebrowser)
        ;------------------------------------------------------
edk.act.filebrowser.preview.redraw:
        bl    @pane.filebrowser     ; \ stub -> bank 4
                                    ; /
        ;------------------------------------------------------
        ; Arm (on) or drop (off) the preview request
        ;------------------------------------------------------
        mov   @pv.on,tmp0
        jeq   edk.act.filebrowser.preview.off
        bl    @fm.browse.fname.set  ; \ stub -> bank 2
                                    ; / arms the preview via its
                                    ;   exit hook
        jmp   edk.act.filebrowser.preview.exit
edk.act.filebrowser.preview.off:
        clr   @pv.pending           ; No stale request may render
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edk.act.filebrowser.preview.exit:
        .popregs 3                  ; Pop registers and return to caller
                                    ;
                                    ; The caller reached this action through
                                    ; the bank 6 trampoline, which saves a
                                    ; return address on the stack and pops it
                                    ; after the call. Returning lets it unwind.
                                    ; Branching to the keyboard hook exit
                                    ; instead skipped that and left the stack
                                    ; dirty, so the next key crashed on the
                                    ; hook's stack-clean assert.
                                    ; Back to editor main