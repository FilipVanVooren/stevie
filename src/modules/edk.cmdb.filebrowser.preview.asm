* FILE......: edk.cmdb.filebrowser.preview.asm
* Purpose...: Toggle file preview mode in filebrowser

edk.act.filebrowser.preview:
        .pushregs 0                 ; Push return address and registers on stack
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
        ; Redraw with the new layout (hilight and command line
        ; are restored by pane.filebrowser)
        ;------------------------------------------------------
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
        .popregs 0                  ; Pop registers and return to caller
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