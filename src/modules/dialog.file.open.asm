* FILE......: dialog.file.open.asm
* Purpose...: Dialog "Open File"

***************************************************************
* dialog.open
* Dialog "Open file"
***************************************************************
* bl @dialog.open
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Notes
********|*****|*********************|**************************
dialog.open:
        .pushregs 1                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Set SAMS pages that have dialog data
        ;-------------------------------------------------------        
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)             
        ;-------------------------------------------------------
        ; Multi-file: opening from a dirty buffer switches without
        ; a prompt. edb.file.prepare flushes the uncommitted
        ; framebuffer row and snapshots the outgoing buffer into
        ; its slot, so the edits survive the switch (WIP
        ; §3.5/§11.15). The "Unsaved changes" dialog remains for
        ; the destructive operations (New, Run) only.
        ;-------------------------------------------------------
        ;-------------------------------------------------------
        ; Setup dialog
        ;-------------------------------------------------------
dialog.open.setup:
        bl    @fb.scan.fname        ; Get possible device/filename

        li    tmp0,id.dialog.open
        mov   tmp0,@cmdb.dialog     ; Set dialog ID

        li    tmp0,txt.head.open
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        clr   @cmdb.paninfo         ; No info message, do input prompt
        clr   @cmdb.panmarkers      ; No key markers

        li    tmp0,txt.hint.open
        mov   tmp0,@cmdb.panhint    ; Hint line in dialog

        li    tmp0,txt.hint.open2
        mov   tmp0,@cmdb.panhint2   ; Show extra hint
        ;-------------------------------------------------------
        ; Show dialog
        ;-------------------------------------------------------
dialog.open.keylist:
        li    tmp0,txt.keys.open
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.open
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers       
        ;-------------------------------------------------------
        ; Set filename (1) 
        ;-------------------------------------------------------
dialog.open.set.filename1:
        bl    @fm.browse.fname.set  ; Create string with device & filename
                                    ; \ i  @tv.devpath = Current device name
                                    ; | i  @cat.shortcut.idx = Index in catalog 
                                    ; |        filename pointerlist
                                    ; | 
                                    ; | o  @cat.fullfname = Combined string with
                                    ; /        device & filename

        li    tmp0,cat.fullfname
        mov   tmp0,@parm1           ; Get pointer to string
        bl    @cmdb.cmd.set         ; Set command value
                                    ; \ i  @parm1 = Pointer to string w. preset
                                    ; /
        jmp   dialog.open.cursor    ; Set cursor shape
        ;-------------------------------------------------------
        ; Set filename (2) 
        ;-------------------------------------------------------
dialog.open.set.filename2:
        li    tmp0,edb.filename     ; Set filename
        jeq   dialog.open.clearcmd  ; No filename to set

        mov   tmp0,@parm1           ; Get pointer to string
        bl    @cmdb.cmd.set         ; Set command value
                                    ; \ i  @parm1 = Pointer to string w. preset
                                    ; /
        jmp   dialog.open.cursor    ; Set cursor shape
        ;------------------------------------------------------
        ; Clear filename
        ;------------------------------------------------------
dialog.open.clearcmd:        
        clr   @cmdb.cmdlen          ; Reset length 
        bl    @film                 ; Clear command
              data  cmdb.cmd,>00,80
        ;-------------------------------------------------------
        ; Set cursor shape
        ;-------------------------------------------------------
dialog.open.cursor:
        bl    @pane.cursor.blink    ; Show cursor
        ;-------------------------------------------------------
        ; Show file browser
        ;-------------------------------------------------------
        bl    @pane.filebrowser     ; Show file browser
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
dialog.open.prexit        
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)     
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
dialog.open.exit:
        .popregs 1                  ; Pop registers and return to caller
