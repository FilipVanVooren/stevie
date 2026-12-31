* FILE......: dialog.fav.asm
* Purpose...: Dialog "Favorites" - pick a flagged file or directory

* The list itself is owned by cfg.fav (bank 6); this module only opens
* the dialog. Drawing, selection and the command line are shared with
* the dialog "Recent files" (dialog.hist.asm): those routines dispatch
* on @cmdb.dialog and work on the favorites list when this dialog is
* active, so the favorites need no code of their own beyond the setup
* below - and the keymap reuses the history picker's actions for FE/X
* and F1.
*
* The selected path is copied into the command line - which is never
* drawn: the picker shows no input prompt field at all (user directive,
* "make sure there is no prompt field") - so ENTER can be the regular
* "load the file named in the command line" action, which also enters a
* directory whose path ends with a period. Unbound keys are swallowed
* whole: the picker is a pure selection interface, empty list or not.
*
* ENTER on a directory favorite reads the catalog and shows the
* browser, but the picker would keep the dialog ID, so FE/X and F1
* would still move the favorites list instead of browsing the
* directory. dialog.fav.to.open below switches the dialog over to
* the file dialog for that case (bank 2 calls it through a stub).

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
        ; Multi-file: the picker opens straight away, dirty buffer
        ; or not - edb.file.prepare flushes the uncommitted row and
        ; snapshots the outgoing buffer, and the picker's ENTER goes
        ; through fm.loadfile, so an already-open choice activates
        ; its slot instead of duplicating it (WIP §3.5/§11.16). The
        ; "Unsaved changes" dialog remains for the destructive
        ; operations (New, Run) only.
        ;-------------------------------------------------------
dialog.fav.setup:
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

        clr   @cmdb.paninfo         ; No info message (the picker shows none)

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

        ;-------------------------------------------------------
        ; Hide the cursor: no prompt line to carry it. Same effect
        ; as pane.cursor.hide (bank 6, terminates task.vdp.cursor
        ; slot 2) - inlined because bank 9 carries no stub for it
        ; and adding one would move the vector registry for a
        ; cosmetic detail. The quit confirm (dialog.unsaved) hides
        ; its cursor the same way.
        ;-------------------------------------------------------
        bl    @clslot
              data 2                ; Terminate task.vdp.cursor
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
dialog.fav.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* dialog.fav.to.open
* Hand a directory catalog over to the file dialog
***************************************************************
* bl  @dialog.fav.to.open       (bank 2 stub, called from
*                               fm.directory.browser)
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog = id.dialog.fav - the caller has checked this
*--------------------------------------------------------------
* OUTPUT
* @cmdb.dialog = id.dialog.open and the pane chrome is the file
* dialog's, so the catalog shown next is browsed with its keys
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Notes
* Only pointers are set: the dialog strings live on the SAMS pages
* that pane.cmdb.draw maps itself when it paints the pane. The
* result is the state ENTER on a directory path in the file dialog
* leaves behind - same dialog ID, same chrome, same keys.
********|*****|*********************|**************************
dialog.fav.to.open:
        .pushregs 0                 ; Push return address and registers on stack
        li    tmp0,id.dialog.open
        mov   tmp0,@cmdb.dialog     ; The file dialog owns the catalog
        li    tmp0,txt.head.open
        mov   tmp0,@cmdb.panhead    ; Header for dialog
        li    tmp0,txt.hint.open
        mov   tmp0,@cmdb.panhint    ; Hint line in dialog
        li    tmp0,txt.hint.open2
        mov   tmp0,@cmdb.panhint2   ; Extra hint
        clr   @cmdb.panmarkers      ; No key markers
        li    tmp0,txt.keys.open
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line
        li    tmp0,col.keys.open
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
dialog.fav.to.open.exit:
        .popregs 0                  ; Pop registers and return to caller