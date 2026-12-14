* FILE......: edk.cmdb.filebrowser.prevpage.asm
* Purpose...: Previous page in filebrowser

edk.act.filebrowser.prevpage:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Check page boundaries
        ;-------------------------------------------------------
        mov   @cat.currentpage,tmp0
        ci    tmp0,1                
        jne   edk.act.filebrowser.prevpage.page
        clr   @cat.fpicker.idx
        jmp   edk.act.filebrowser.prevpage.checkdialog
        ;-------------------------------------------------------
        ; Previous page
        ;-------------------------------------------------------
edk.act.filebrowser.prevpage.page:        
        s     @cat.nofilespage,@cat.fpicker.idx
                                    ; Calculate 1st filename on page

        mov   @cat.fpicker.idx,@cat.shortcut.idx
                                    ; Make it same for highlighter

        bl    @pane.filebrowser     ; Show filebrowser
        ;-------------------------------------------------------
        ; Check if on supported dialog for filename display
        ;-------------------------------------------------------
edk.act.filebrowser.prevpage.checkdialog:
        mov   @cmdb.dialog,tmp0     ; Get current dialog ID

        ci    tmp0,id.dialog.open   ; \ First supported dialog
        jlt   edk.act.filebrowser.prevpage.exit
                                    ; / Not in supported dialog range. Skip 

        ci    tmp0,id.dialog.run    ; \ Last supported dialog
        jgt   edk.act.filebrowser.prevpage.exit
                                    ; / Not in supported dialog range. Skip
        ;-------------------------------------------------------
        ; Display device and filename
        ;-------------------------------------------------------
edk.act.filebrowser.prevpage.page.display:
        bl    @fm.browse.fname.set  ; Create string with device & filename
                                    ; \ i  @tv.devpath = Current device name
                                    ; | i  @cat.shortcut.idx = Index in catalog 
                                    ; |        filename pointerlist
                                    ; | 
                                    ; | o  @cat.fullfname = Combined string with
                                    ; /        device & filename

        bl    @cpym2m
              data cat.fullfname,cmdb.cmdall,80
                                    ; Copy filename from command line to buffer

        bl    @cmdb.refresh_prompt  ; Refresh command line
        bl    @cmdb.cmd.cursor_eol  ; Cursor at end of input          
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
edk.act.filebrowser.prevpage.exit:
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
