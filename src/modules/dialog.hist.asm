* FILE......: dialog.hist.asm
* Purpose...: Dialog "Recent files" - pick a file that was loaded or saved
* (UI-renamed from "File history" per user directive; the symbols, vector
* slots and the HISTORY/STEVEHIST file names keep the old naming.)

* The list itself is owned by cfg.hist (bank 5); this module only shows it.
* One path per row, most recent first, in a single column because a path on a
* device with subdirectories ("HDIR.SUBDIR.SOURCE") easily reaches 40
* characters and would not fit the three columns of the catalog browser.
*
* The selected path is copied into the command line - which is never
* drawn: like the Favorites picker, this one shows no input prompt field
* at all (owner directive), so ENTER can be the regular "load the file
* named in the command line" action and nothing more. Unbound keys are
* swallowed whole; the type-over workflow is retired.
*
* The dialog "Favorites" (dialog.fav.asm) reuses this code: its routines
* dispatch on @cmdb.dialog and work on the favorites list (cfg.fav) when
* that dialog is active, through dialog.list.count and dialog.list.base.
* The entries of both lists have the same size (cfg.hist.entry.size).

*---------------------------------------------------------------
* Rows of the history pane (the area above the command buffer)
*---------------------------------------------------------------
* Placement follows the golden File Buffers geometry (dialog.list.head/
* first in equ.asm): two rows of margin, header, rule, first entry -
* the picker family used to start at the very top (owner-reported bug).
dialog.hist.head   equ  dialog.list.head   ; Column header (File Buffers geometry)
dialog.hist.first  equ  dialog.list.first  ; First path of the list
dialog.hist.width  equ  76          ; Characters per row, for padding

***************************************************************
* dialog.hist
* Open Dialog "Recent files"
***************************************************************
* bl @dialog.hist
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
dialog.hist:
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
dialog.hist.setup:
        ;-------------------------------------------------------
        ; Set SAMS pages that have dialog data
        ;-------------------------------------------------------
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)
        ;-------------------------------------------------------
        ; Setup dialog
        ;-------------------------------------------------------
        li    tmp0,id.dialog.hist
        mov   tmp0,@cmdb.dialog     ; Set dialog ID

        li    tmp0,txt.head.hist
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        clr   @cmdb.paninfo         ; No info message, do input prompt

        li    tmp0,txt.hint.hist
        mov   tmp0,@cmdb.panhint    ; Hint in bottom line

        clr   @cmdb.panhint2        ; No extra hint to display

        clr   @cmdb.panmarkers      ; No key markers

        li    tmp0,txt.keys.hist
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.hist
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers
        ;-------------------------------------------------------
        ; Show the list with the most recent file selected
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
        ; cosmetic detail. Identical to dialog.fav's setup; the
        ; quit confirm (dialog.unsaved, bank 3) hides its cursor
        ; through the stub.
        ;-------------------------------------------------------
        bl    @clslot
              data 2                ; Terminate task.vdp.cursor
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
dialog.hist.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* dialog.hist.prev
* Select the more recent file
***************************************************************
* b   @dialog.hist.prev      (keyboard action, via vector)
********|*****|*********************|**************************
dialog.hist.prev:
        clr   @parm1                ; Move up in the list
        jmp   dialog.hist.pick      ; Shared code

***************************************************************
* dialog.hist.next
* Select the less recent file
***************************************************************
* b   @dialog.hist.next      (keyboard action, via vector)
********|*****|*********************|**************************
dialog.hist.next:
        seto  @parm1                ; Move down in the list
        jmp   dialog.hist.pick      ; Shared code

***************************************************************
* dialog.hist.pick
* Select the previous or next file in the list
***************************************************************
* bl  @dialog.hist.pick
*--------------------------------------------------------------
* INPUT
* @parm1 = >0000 select a more recent file, >ffff a less recent one
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Notes
* The command buffer pane is redrawn by the caller, which is what shows
* the newly selected path in the input line.
********|*****|*********************|**************************
dialog.hist.pick:
        .pushregs 3                 ; Push return address and registers on stack
        bl    @dialog.list.count    ; Entries in the list (active dialog)
        jeq   dialog.hist.pick.exit ; Nothing to select
        ;------------------------------------------------------
        ; Remove the color bar from the current row
        ;------------------------------------------------------
        bl    @dialog.hist.unmark   ; Normal colors again (destroys tmp0-tmp3)

        bl    @dialog.list.count    ; Entries in the list (active dialog)
        dec   tmp0                  ; Last row of the list (DECT would step two)
        mov   @cmdb.dialog.var,tmp1 ; Current row
        ;------------------------------------------------------
        ; Move one row, wrapping around at both ends
        ;------------------------------------------------------
        mov   @parm1,tmp2           ; Direction of the move
        jne   dialog.hist.pick.down
        dec   tmp1                  ; One row up
        ci    tmp1,0                ; Above the top of the list?
        jlt   dialog.hist.pick.wrap ; Yes, wrap around
        jmp   dialog.hist.pick.mark
dialog.hist.pick.wrap:
        mov   tmp0,tmp1             ; Continue at the least recent file
        jmp   dialog.hist.pick.mark
dialog.hist.pick.down:
        inc   tmp1                  ; One row down
        c     tmp1,tmp0             ; Past the last entry?
        jle   dialog.hist.pick.mark ; No, keep the new row
        clr   tmp1                  ; Yes, continue at the most recent file
        ;------------------------------------------------------
        ; Highlight the selected file and show its path
        ;------------------------------------------------------
dialog.hist.pick.mark:
        mov   tmp1,@cmdb.dialog.var ; Selected row
        bl    @dialog.hist.mark     ; Color bar on the new row
        bl    @dialog.hist.command  ; Path in the command line
dialog.hist.pick.exit:
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.hist.delete
* Drop the selected file from the history
***************************************************************
* b   @dialog.hist.delete    (keyboard action, via keymap)
********|*****|*********************|**************************
* INPUT
* @cmdb.dialog.var = Selected entry (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Notes
* cfg.hist.drop (bank 5) or cfg.fav.drop (bank 6) removes the entry and
* rewrites the list file, so the dropped path does not come back at the
* next startup. The list is redrawn afterwards and the selection
* moves up when the last row was dropped, so ENTER can not open
* the path that was just deleted.
********|*****|*********************|**************************
dialog.hist.delete:
        .pushregs 1                 ; Push return address and registers on stack
        bl    @dialog.list.count    ; Entries in the list (active dialog)
        jeq   dialog.hist.delete.exit ; Nothing to drop
        ;------------------------------------------------------
        ; Drop the selected entry from the list and the file
        ;------------------------------------------------------
        mov   @cmdb.dialog.var,tmp0 ; Selected row
        mov   tmp0,@parm1           ; Entry to drop
        mov   @cmdb.dialog,tmp1     ; Which dialog is active?
        ci    tmp1,id.dialog.fav    ; Dialog "Favorites"?
        jeq   dialog.hist.delete.fav
        bl    @cfg.hist.drop        ; Drop it (bank 5)
        jmp   dialog.hist.delete.dropped
dialog.hist.delete.fav:
        bl    @cfg.fav.drop         ; Drop it (bank 6)
dialog.hist.delete.dropped:
        ;------------------------------------------------------
        ; Keep the selection inside the shortened list
        ;------------------------------------------------------
        bl    @dialog.list.count    ; Entries in the list (active dialog)
        jeq   dialog.hist.delete.empty ; The list is empty now
        mov   @cmdb.dialog.var,tmp1 ; Selected row
        c     tmp1,tmp0             ; Still an entry in that row?
        jlt   dialog.hist.delete.show ; Yes, keep the selection
        dec   tmp0                  ; No, select the row above
        mov   tmp0,@cmdb.dialog.var
        ;------------------------------------------------------
        ; Show the shortened list with the new selection
        ;------------------------------------------------------
dialog.hist.delete.show:
        bl    @dialog.hist.show     ; Header, rule and paths
        bl    @dialog.hist.mark     ; Color bar on the selected path
        bl    @dialog.hist.command  ; Path in the command line
        bl    @mem.sams.dialogs.off ; show left the dialog pages on
        jmp   dialog.hist.delete.exit
        ;------------------------------------------------------
        ; The list is empty - say so and clear the command line,
        ; so ENTER can not load the path that was just dropped
        ;------------------------------------------------------
dialog.hist.delete.empty:
        bl    @dialog.hist.show     ; "Nothing recorded yet"
        li    tmp0,txt.hist.none    ; Empty string
        mov   tmp0,@parm1           ; Pass the pointer
        bl    @cmdb.cmd.set         ; Clear the command line
        bl    @cmdb.cmd.cursor_eol  ; Cursor at the (empty) input
        bl    @mem.sams.dialogs.off ; show left the dialog pages on
dialog.hist.delete.exit:
        .popregs 1                  ; Pop registers and return to caller

***************************************************************
* dialog.hist.show
* Draw the header, the rule and one path per row
***************************************************************
* bl  @dialog.hist.show
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
********|*****|*********************|**************************
dialog.hist.show:
        .pushregs 4                 ; Push return address and registers on stack
        dect  stack
        mov   @wyx,*stack           ; Save the cursor position - drawing uses
                                    ; @wyx as scratch, and the key action
                                    ; trampoline hands @wyx on to pane.cmdb.show,
                                    ; which reads it as the FB cursor position
        ;------------------------------------------------------
        ; Clear the area above the command buffer
        ;------------------------------------------------------
        bl    @filv
              data vdp.sit.base,32,vdp.sit.size - ((cmdb.rows + 1) * 80)
                                    ; Clear screen (up to CMDB)
        ;------------------------------------------------------
        ; Load colorscheme and turn on screen
        ;------------------------------------------------------
        clr   @parm1                ; Screen on while reloading color scheme
        seto  @parm2                ; Skip colorizing marked lines
        clr   @parm3                ; Colorize all panes

        bl    @pane.colorscheme.load
                                    ; Reload color scheme
                                    ; \ i  @parm1 = Skip screen off if >FFFF
                                    ; | i  @parm2 = Skip colorizing marked lines
                                    ; |             if >FFFF
                                    ; | i  @parm3 = Only colorize CMDB pane
                                    ; /             if >FFFF

        bl    @mem.sams.dialogs.on  ; Reload the dialog pages, drawing the
                                    ; command buffer pane turns them off
        ;------------------------------------------------------
        ; Column header and rule
        ;------------------------------------------------------
        mov   @cmdb.dialog,tmp0     ; Which dialog is active?
        ci    tmp0,id.dialog.fav    ; Dialog "Favorites"?
        jeq   dialog.hist.show.head.fav
        bl    @putat
              byte dialog.hist.head,1
              data txt.hist.columns
        jmp   dialog.hist.show.rule
dialog.hist.show.head.fav:
        bl    @putat
              byte dialog.hist.head,1
              data txt.fav.columns
dialog.hist.show.rule:
        bl    @hchar
              byte dialog.hist.head+1,1,1,dialog.hist.width
              data EOL              ; Horizontal line below the header
        ;------------------------------------------------------
        ; The paths, most recent first - one entry per row. Not putlst:
        ; that walks a list of packed strings, while the history keeps
        ; fixed-size slots so an entry can grow when it is recorded.
        ;------------------------------------------------------
        bl    @dialog.list.count    ; Entries in the list (active dialog)
        jeq   dialog.hist.show.empty

        bl    @dialog.list.base     ; Pointer to the first entry
        mov   tmp0,tmp3             ; of the active list
        clr   tmp4                  ; Row of the list being drawn
dialog.hist.show.loop:
        dect  stack
        mov   tmp3,*stack           ; \ The walk state is kept on the stack,
        dect  stack                 ; / because displaying uses tmp0-tmp4
        mov   tmp4,*stack           ; /

        mov   tmp4,tmp0             ; Row of the list
        ai    tmp0,dialog.hist.first; Row on screen
        sla   tmp0,8                ; Row in the MSB of the YX position
        ori   tmp0,2                ; One column inside the pane
        mov   tmp0,@wyx             ; Set cursor position

        mov   tmp3,tmp1             ; Path to display
        bl    @xutst0               ; Display the length-prefixed path
                                    ; \ i  tmp1 = Pointer to the path
                                    ; / i  @wyx = Cursor position

        mov   *stack+,tmp4          ; Pop the row
        mov   *stack+,tmp3          ; Pop the entry pointer

        ai    tmp3,cfg.hist.entry.size
                                    ; Next entry of the list
        inc   tmp4                  ; Next row
        bl    @dialog.list.count    ; Entries in the list - the list does
        c     tmp4,tmp0             ; not change while it is drawn, and TMP2
                                    ; held the last character displayed
        jlt   dialog.hist.show.loop ; No, continue with the next one
        jmp   dialog.hist.show.exit ; Ready
dialog.hist.show.empty:
        ;------------------------------------------------------
        ; Nothing recorded (or flagged) yet
        ;------------------------------------------------------
        mov   @cmdb.dialog,tmp0     ; Which dialog is active?
        ci    tmp0,id.dialog.fav    ; Dialog "Favorites"?
        jeq   dialog.hist.show.empty.fav
        bl    @putat
              byte dialog.hist.first,2
              data txt.hist.empty
        jmp   dialog.hist.show.exit
dialog.hist.show.empty.fav:
        bl    @putat
              byte dialog.hist.first,2
              data txt.fav.empty
        jmp   dialog.hist.show.exit
dialog.hist.show.exit:
        mov   *stack+,@wyx          ; Restore the caller's cursor position
        .popregs 4                  ; Pop registers and return to caller

***************************************************************
* dialog.hist.command
* Show the selected path in the command line
***************************************************************
* bl  @dialog.hist.command
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected entry (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
dialog.hist.command:
        .pushregs 2                 ; Push return address and registers on stack
        bl    @dialog.list.count    ; Entries in the list (active dialog)
        jeq   dialog.hist.command.empty ; Nothing to offer - clear the line
        bl    @dialog.list.base     ; \ Walk the list to the selected entry.
        clr   tmp1                  ; / cfg.hist.entry is not called because a
                                    ; trampoline jump brings no registers back.
dialog.hist.command.walk:
        c     tmp1,@cmdb.dialog.var ; At the selected entry?
        jeq   dialog.hist.command.set
        ai    tmp0,cfg.hist.entry.size
                                    ; Next entry of the list
        inc   tmp1                  ; One entry further
        jmp   dialog.hist.command.walk
dialog.hist.command.set:
        mov   tmp0,@parm1           ; Path of the selected file
        bl    @cmdb.cmd.set         ; Set command value
                                    ; \ i  @parm1 = Pointer to string
                                    ; /
        bl    @cmdb.cmd.cursor_eol  ; Cursor at end of input
        jmp   dialog.hist.command.exit
dialog.hist.command.empty:
        ;-------------------------------------------------------
        ; Empty list: nothing to offer. Clear the command line
        ; explicitly (txt.hist.none, the drop path's precedent) so
        ; ENTER cannot load a stale path: cfg.fav.remove and
        ; cfg.hist.remove shift the list down without zeroing the
        ; freed slots, so reading slot 0 with count 0 would copy
        ; leftover bytes into the command line - the garbage an
        ; empty picker used to show.
        ;-------------------------------------------------------
        li    tmp0,txt.hist.none    ; Empty string
        mov   tmp0,@parm1           ; Pass the pointer
        bl    @cmdb.cmd.set         ; Clear the command line
        bl    @cmdb.cmd.cursor_eol  ; Cursor at the (empty) input
dialog.hist.command.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* dialog.hist.mark
* Color bar on the selected row
***************************************************************
* bl  @dialog.hist.mark
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected entry (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
dialog.hist.mark:
        .pushregs 3                 ; Push return address and registers on stack
        dect  stack
        mov   @wyx,*stack           ; Save the caller's cursor position - rowxy
                                    ; below overwrites @wyx with the row
                                    ; position, and paint restores it again
        bl    @dialog.hist.rowxy    ; Cursor position of the selected row

        mov   @tv.color,tmp3        ; Color combination (low byte is the bar)
        jmp   dialog.hist.paint     ; Paint the row

***************************************************************
* dialog.hist.unmark
* Remove the color bar from the selected row
***************************************************************
* bl  @dialog.hist.unmark
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected entry (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
dialog.hist.unmark:
        .pushregs 3                 ; Push return address and registers on stack
        dect  stack
        mov   @wyx,*stack           ; Save the caller's cursor position - rowxy
                                    ; below overwrites @wyx with the row
                                    ; position, and paint restores it again
        bl    @dialog.hist.rowxy    ; Cursor position of the selected row

        mov   @tv.color,tmp3        ; Color combination
        swpb  tmp3                  ; Swap to the colors of a normal row

dialog.hist.paint:
        ;------------------------------------------------------
        ; Paint one row of the list - entered from mark and unmark,
        ; which pushed the registers and the caller's cursor
        ; position that are popped below
        ;------------------------------------------------------
        ; @wyx = Position of the row, tmp3 = color combination
        ;------------------------------------------------------
        bl    @yx2pnt               ; Get VDP PNT address for current YX pos.
                                    ; \ i  @wyx = Cursor position
                                    ; / o  tmp0 = VDP target address

        ai    tmp0,vdp.tat.base     ; Position in the color table
        mov   tmp3,tmp1             ; Color combination (low byte is used)
        li    tmp2,dialog.hist.width+1
                                    ; One row plus the column on the left

        bl    @xfilv                ; Fill colors
                                    ; i \  tmp0 = Start address in VDP memory
                                    ; i |  tmp1 = Byte to fill with
                                    ; i /  tmp2 = Number of bytes to fill

        mov   *stack+,@wyx          ; Restore the caller's cursor position
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.hist.rowxy
* Screen position of the selected row
***************************************************************
* bl  @dialog.hist.rowxy
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected entry (base 0)
*--------------------------------------------------------------
* OUTPUT
* @wyx = Position of that row
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
dialog.hist.rowxy:
        mov   @cmdb.dialog.var,tmp0 ; Selected entry
        ai    tmp0,dialog.hist.first; Row on screen
        sla   tmp0,8                ; Row in the MSB of the YX position
        ori   tmp0,1                ; First column of the pane
        mov   tmp0,@wyx             ; Set cursor position
        b     *r11                  ; Return to caller

***************************************************************
* dialog.list.count - Entries in the list of the active dialog
***************************************************************
* bl  @dialog.list.count
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog = Dialog "Recent files" or "Favorites"
*--------------------------------------------------------------
* OUTPUT
* tmp0 = Entries in the list
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Remarks
* The favorites list holds its entries in the same slots as the
* history entries, so only the address of the count differs between
* the two lists.
********|*****|*********************|**************************
dialog.list.count:
        li    tmp0,cfg.hist.count   ; Default: the history list
        mov   @cmdb.dialog,tmp1     ; Which dialog is active?
        ci    tmp1,id.dialog.fav    ; Dialog "Favorites"?
        jne   dialog.list.count.go  ; No, use the history list
        li    tmp0,cfg.fav.count    ; Yes, use the favorites list
dialog.list.count.go:
        mov   *tmp0,tmp0            ; Entries in the list
        b     *r11                  ; Return to caller

***************************************************************
* dialog.list.base - First entry of the list of the active dialog
***************************************************************
* bl  @dialog.list.base
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog = Dialog "Recent files" or "Favorites"
*--------------------------------------------------------------
* OUTPUT
* tmp0 = Pointer to the first entry
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
********|*****|*********************|**************************
dialog.list.base:
        li    tmp0,cfg.hist.list    ; Default: the history list
        mov   @cmdb.dialog,tmp1     ; Which dialog is active?
        ci    tmp1,id.dialog.fav    ; Dialog "Favorites"?
        jne   dialog.list.base.go   ; No, use the history list
        li    tmp0,cfg.fav.list     ; Yes, use the favorites list
dialog.list.base.go:
        b     *r11                  ; Return to caller
