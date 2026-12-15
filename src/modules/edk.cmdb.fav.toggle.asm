* FILE......: edk.cmdb.fav.toggle.asm
* Purpose...: Action "Flag file or directory as favorite"

*---------------------------------------------------------------
* Flag or unflag the file or directory selected in the picker
*---------------------------------------------------------------
* Registered as action in keymap_actions.cmdb (dialog "Open file")
*--------------------------------------------------------------
* INPUT
* none; the picker selection is read from @cat.shortcut.idx
*--------------------------------------------------------------
* OUTPUT
* none; the favorites list and its file are updated
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*---------------------------------------------------------------
* Remarks
* The path of the selected entry is built by fm.browse.fname.set,
* which appends a period to a directory, so a directory is flagged
* as "DSK1.SUBDIR." and entered as such from the dialog "Favorites".
* cfg.fav.toggle (bank 6) drops a path that is already flagged and
* flags a new one while there is room; the result picks the message
* shown as an overlay on the top line, cleared by the one-shot task
* after a moment - the same pattern as the file operation messages.
*
* The action lives in bank 2 next to the picker routines it calls.
* The keymap reaches it through the bank 2 trampoline, which saves
* a return address on the stack: the action returns instead of
* branching to the keyboard hook exit, so the trampoline can unwind.
********|*****|*********************|**************************
edk.act.cmdb.fav.toggle:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Nothing selected when the catalog is empty
        ;------------------------------------------------------
        mov   @cat.filecount,tmp0   ; Entries in the catalog
        jeq   edk.act.cmdb.fav.toggle.exit
                                    ; Yes, there is nothing to flag
        ;------------------------------------------------------
        ; Build the path of the selected entry
        ;------------------------------------------------------
        bl    @fm.browse.fname.set  ; Device and filename of the selection
                                    ; \ i  @tv.devpath = Current device name
                                    ; | i  @cat.shortcut.idx = Index in catalog
                                    ; / o  @cat.fullfname = Combined string
        ;------------------------------------------------------
        ; Flag or unflag the path
        ;------------------------------------------------------
        li    tmp0,cat.fullfname    ; Device and filename of the selection
        mov   tmp0,@parm1           ; Pass it on to the favorites list

        bl    @cfg.fav.toggle       ; Flag or unflag it (bank 6, via stub)
                                    ; \ i  @parm1 = Pointer to length-prefixed
                                    ; |            string with device & filename
                                    ; / o  @outparm1 = >0000 added, >0001
                                    ; /             dropped, >0002 list full
        ;------------------------------------------------------
        ; Show what happened
        ;------------------------------------------------------
        bl    @hchar
              byte 0,50,32,20
              data EOL              ; Erase any previous message

        bl    @at
              byte 0,52             ; Position cursor

        ;------------------------------------------------------
        ; Pick the message - hchar and at overwrite TMP0 (hchar
        ; gets the VDP address into it via yx2pnt), so the choice
        ; is made after both calls, from @outparm1, which they do
        ; not touch.
        ;------------------------------------------------------
        mov   @outparm1,tmp0        ; Result of the toggle operation
        ci    tmp0,0                ; Path added to the list?
        jeq   edk.act.cmdb.fav.toggle.added
        ci    tmp0,1                ; Path dropped from the list?
        jeq   edk.act.cmdb.fav.toggle.dropped

        li    tmp0,txt.fav.full     ; The list is full
        jmp   edk.act.cmdb.fav.toggle.show
edk.act.cmdb.fav.toggle.added:
        li    tmp0,txt.fav.added    ; Path added to the list
        jmp   edk.act.cmdb.fav.toggle.show
edk.act.cmdb.fav.toggle.dropped:
        li    tmp0,txt.fav.removed  ; Path dropped from the list
edk.act.cmdb.fav.toggle.show:
        mov   tmp0,tmp1             ; Pointer to the message
        bl    @xutst0               ; Display the message
                                    ; \ i  tmp1 = Pointer to string
                                    ; / i  @wyx = Cursor position at
        ;------------------------------------------------------
        ; Setup one shot task for removing overlay message
        ;------------------------------------------------------
        li    tmp0,pane.topline.oneshot.clearmsg
        mov   tmp0,@tv.task.oneshot

        bl    @rsslot               ; \ Reset loop counter slot 3
              data 3                ; / for getting consistent delay
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edk.act.cmdb.fav.toggle.exit:
        .popregs 0                  ; Pop registers and return to caller

txt.fav.added   stri  'Added to favorites'
                even
txt.fav.removed stri  'Favorite removed'
                even
txt.fav.full    stri  'Favorite list full'
                even