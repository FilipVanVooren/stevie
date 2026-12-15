* FILE......: dialog.fav.asm
* Purpose...: Dialog "Favorites" - pick a flagged file or directory

* The list itself is owned by cfg.fav (bank 6); this module only opens
* the dialog. Drawing, selection and the command line are shared with
* the dialog "File history" (dialog.hist.asm): those routines dispatch
* on @cmdb.dialog and work on the favorites list when this dialog is
* active, so the favorites need no code of their own beyond the setup
* below - and the keymap reuses the history picker's actions for FE/X
* and F1.
*
* The selected path is copied into the command line, so ENTER can be
* the regular "load the file named in the command line" action - which
* also enters a directory whose path ends with a period - and typing
* still replaces the selection with a path of your own.

***************************************************************
* dialog.fav
* Open Dialog "Favorites"
***************************************************************
* bl @dialog.fav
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
dialog.fav:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Set SAMS pages that have dialog data
        ;-------------------------------------------------------
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)
        ;-------------------------------------------------------
        ; Setup dialog
        ;-------------------------------------------------------
        li    tmp0,id.dialog.fav
        mov   tmp0,@cmdb.dialog     ; Set dialog ID

        li    tmp0,txt.head.fav
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        clr   @cmdb.paninfo         ; No info message, do input prompt

        li    tmp0,txt.hint.fav
        mov   tmp0,@cmdb.panhint    ; Hint in bottom line

        clr   @cmdb.panhint2        ; No extra hint to display

        clr   @cmdb.panmarkers      ; No key markers

        li    tmp0,txt.keys.fav
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.fav
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers
        ;-------------------------------------------------------
        ; Show the list with the first file selected
        ;-------------------------------------------------------
        clr   @cmdb.dialog.var      ; Base 0 index of the selected entry

        bl    @dialog.hist.show     ; Header, rule and paths
        bl    @dialog.hist.mark     ; Color bar on the selected path
        bl    @dialog.hist.command  ; Path in the command line

        bl    @pane.cursor.blink    ; Show cursor
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
dialog.fav.exit:
        .popregs 0                  ; Pop registers and return to caller