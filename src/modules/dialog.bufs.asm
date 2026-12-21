* FILE......: dialog.bufs.asm
* Purpose...: Dialog "Open buffers" - list the open editor buffers, switch between them

* The buffer-list switcher (WIP-multi-file-buffer.md §3.8/Q5/Q10). Ten
* rows, one per slot, so the slot numbers are a stable reference: free
* slots show "(free)". Rows come from edb.file.bufrow (bank 8), which
* formats one fixed-column row into edb.diag.rowbuf at a time.
*
* The dialog strings (header, columns, hint, keys) live on the SAMS
* dialog pages (>b000), so dialog.bufs maps the pages and the pane
* draw / header / rule read them. The rows then format through the
* FCB table window (edb.file.bufrow), and a table remap + shadow
* restore would clobber the dialog pages (edb.table.asm's contract) -
* so show turns the pages OFF before the rows run. Everything after
* that point works from RAM: the rows from edb.diag.rowbuf (their
* '(free)' / ' lines' suffixes are RAM strings in data.strings.asm,
* not dialog-page strings), the footer from rambuf+24 - with its
* 'SAMS free:' / 'pages' text likewise RAM strings - and the
* command line from edb.file.name's rambuf copy.
*
* rambuf[0..23] is reserved as scratch: tv.uint16.unpack hands
* rambuf to mknum as its digit buffer (pane.topline does the same,
* and fb.linenum documents "mknum formats its digits at rambuf+0"),
* so the footer string lives at rambuf+24 and the command-line
* copy at rambuf+32. edb.file.name copies the selected filename to
* rambuf+32 for the same reason.
*
* ENTER is the regular "load the file named in the command line"
* action: dialog.bufs.command keeps the selected buffer's filename in
* the command line, and fm.loadfile dedupes - an already-open choice
* activates its slot instead of duplicating it (M1). A free slot
* clears the command line, so ENTER on it does nothing.
*
* Digit keys 1-9 and 0 (= #10) jump straight to that slot (Q10):
* one dialog-scoped keymap action per digit, all dispatching on
* @keycode1 in dialog.bufs.key. F9 closes the dialog.

*---------------------------------------------------------------
* Rows of the buffer pane (the area above the command buffer)
*---------------------------------------------------------------
dialog.bufs.head    equ  0           ; Column header
dialog.bufs.first   equ  2           ; First slot row
dialog.bufs.rows    equ  10          ; Slots shown (Q10: all ten)
dialog.bufs.footer  equ  12          ; Footer row (first + rows)
dialog.bufs.width   equ  50          ; Rule / color bar width

***************************************************************
* dialog.bufs
* Open Dialog "Open buffers"
***************************************************************
* bl  @dialog.bufs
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
dialog.bufs:
        .pushregs 0
        ;------------------------------------------------------
        ; The dialog strings live on the SAMS dialog pages (the
        ; >b000 window), so they must be mapped while they are
        ; read - pane.cmdb.draw turns them off again, and
        ; dialog.bufs.show turns them back on for the header and
        ; then off again before the rows (which use the >b000
        ; table window - see show).
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)

        li    tmp0,id.dialog.bufs
        mov   tmp0,@cmdb.dialog     ; Set dialog ID

        li    tmp0,txt.head.bufs
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        clr   @cmdb.paninfo         ; No info message, do input prompt

        li    tmp0,txt.hint.bufs
        mov   tmp0,@cmdb.panhint    ; Hint in bottom line

        clr   @cmdb.panhint2        ; No extra hint to display

        clr   @cmdb.panmarkers      ; No key markers

        li    tmp0,txt.keys.bufs
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.bufs
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers
        ;------------------------------------------------------
        ; Show the list with the first buffer selected
        ;------------------------------------------------------
        clr   @cmdb.dialog.var      ; Base 0 index of the selected slot
        clr   @dialog.bufs.confirm  ; A stale confirm can only come from
                                    ; an ENTER bypass (edk.act.cmdb.load
                                    ; leaves the dialog without passing
                                    ; through the key action) - never
                                    ; carry one into a fresh session

        bl    @dialog.bufs.show     ; Header, rule, rows and footer
        bl    @dialog.bufs.mark     ; Color bar on the selected row
        bl    @dialog.bufs.command  ; Filename in the command line

        bl    @pane.cursor.blink    ; Show cursor
        ;------------------------------------------------------
        ; Exit - show left the dialog pages off (they are off
        ; before the rows run), so there is nothing to restore
        ;------------------------------------------------------
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.key
* Dialog key dispatch: FCTN E/X select, digits jump, F6 close,
* F9 back - and the close-confirm states (M2.4b)
***************************************************************
* b   @dialog.bufs.key      (keyboard action, via vector)
********|*****|*********************|**************************
* INPUT
* @keycode1 = the scanned key (plain byte)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Notes
* One action serves every dialog-scoped key: the dispatcher has no
* per-entry payload, so the action reads the key itself. ENTER still
* rides edk.act.cmdb.load (the command line carries the selected
* buffer's name); F6 and F9 ride here since M2.4b, because F6 raises
* the close-confirm and F9 has to cancel it.
*
* The confirm states (WIP M2.4): F6 on a dirty slot sets
* dialog.bufs.confirm and swaps the hint; while it is set, F6
* discards and F9 cancels, and every other key is swallowed - the
* hint names exactly those two keys, and moving or switching under a
* pending confirm would act on a slot the user is not looking at.
* ENTER bypasses this routine (edk.act.cmdb.load), so a stale flag
* is cleared on dialog open instead.
********|*****|*********************|**************************
dialog.bufs.key:
        .pushregs 2
        mov   @keycode1,tmp0
        ;------------------------------------------------------
        ; Confirm pending? F6 discards, F9 cancels, everything
        ; else is swallowed.
        ;------------------------------------------------------
        mov   @dialog.bufs.confirm,tmp1
        ci    tmp1,0
        jeq   dialog.bufs.key.normal
        ci    tmp0,key.fctn.6
        jeq   dialog.bufs.key.confirm.discard
        ci    tmp0,key.fctn.9
        jeq   dialog.bufs.key.confirm.cancel
        jmp   dialog.bufs.key.exit
        ;------------------------------------------------------
        ; F6 confirmed the discard: close the selected slot, then fall
        ; into the shared redraw (the hint goes back to normal either way).
        ;------------------------------------------------------
dialog.bufs.key.confirm.discard:
        mov   @cmdb.dialog.var,tmp0
        mov   tmp0,@parm1           ; the selected slot
        bl    @edb.file.close       ; bank-3 stub: free runs + release
dialog.bufs.key.confirm.cancel:
        clr   @dialog.bufs.confirm  ; either outcome clears the flag
        li    tmp0,txt.hint.bufs
        mov   tmp0,@cmdb.panhint    ; the normal hint back
dialog.bufs.key.redraw:
        bl    @dialog.bufs.show     ; redraw the list with the hint
        mov   @cmdb.dialog.var,tmp0
        mov   tmp0,@parm2
        bl    @dialog.bufs.command  ; the selection may now be free
        jmp   dialog.bufs.key.exit
dialog.bufs.key.normal:
        ci    tmp0,key.fctn.e
        jeq   dialog.bufs.key.up
        ci    tmp0,key.fctn.x
        jeq   dialog.bufs.key.down
        ci    tmp0,key.fctn.6
        jeq   dialog.bufs.key.close
        ci    tmp0,key.fctn.9
        jeq   dialog.bufs.key.back
        ;------------------------------------------------------
        ; Digits '0'..'9': jump to slot #10 / #1..#9 (Q10)
        ;------------------------------------------------------
        ci    tmp0,>30
        jlt   dialog.bufs.key.exit
        ci    tmp0,>39
        jgt   dialog.bufs.key.exit
        ci    tmp0,>30
        jne   dialog.bufs.key.digit
        li    tmp0,9                ; '0' selects #10
        jmp   dialog.bufs.key.apply
dialog.bufs.key.digit:
        ai    tmp0,-49              ; '1'..'9' -> 0..8
dialog.bufs.key.apply:
        mov   tmp0,tmp1
        bl    @dialog.bufs.set      ; Select the row
        jmp   dialog.bufs.key.exit
dialog.bufs.key.up:
        clr   @parm1                ; Move up in the list
        bl    @dialog.bufs.move
        jmp   dialog.bufs.key.exit
dialog.bufs.key.down:
        seto  @parm1                ; Move down in the list
        bl    @dialog.bufs.move
        jmp   dialog.bufs.key.exit
        ;------------------------------------------------------
        ; F6: close the selected buffer (M2.4b / WIP §3.6). The
        ; slot's dirty flag lives in its FCB snapshot when it is
        ; not the active buffer, so the prompt asks the table
        ; (edb.file.slotsDirty), not the resident edb.dirty:
        ; free -> nothing to close; clean -> close straight
        ; away; dirty -> raise the confirm (hint swapped, list
        ; redrawn). Save-and-close is deferred - v1 offers
        ; discard/cancel only.
        ;------------------------------------------------------
dialog.bufs.key.close:
        mov   @cmdb.dialog.var,tmp0
        mov   tmp0,@parm2           ; slot -> edb.file.slotsDirty
        bl    @edb.file.slotsDirty  ; bank-3 stub
        mov   @outparm1,tmp0
        ci    tmp0,>fffe
        jeq   dialog.bufs.key.exit  ; free slot - nothing to close
        ci    tmp0,0
        jeq   dialog.bufs.key.close.clean
        ;---- dirty: raise the confirm, swap the hint, redraw ----
        seto  @dialog.bufs.confirm
        li    tmp0,txt.bufs.confirm
        mov   tmp0,@cmdb.panhint
        bl    @dialog.bufs.show     ; redraw with the confirm hint
        jmp   dialog.bufs.key.exit
dialog.bufs.key.close.clean:
        mov   @cmdb.dialog.var,tmp0
        mov   tmp0,@parm1           ; the selected slot
        bl    @edb.file.close       ; bank-3 stub: free runs + release
        jmp   dialog.bufs.key.redraw
        ;------------------------------------------------------
        ; F9: close the dialog (the confirm flag is 0 here - a
        ; pending confirm never reaches the normal dispatch).
        ;------------------------------------------------------
dialog.bufs.key.back:
        bl    @cmdb.dialog.close    ; bank-3 stub
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
dialog.bufs.key.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.move
* Select the previous or next buffer in the list
***************************************************************
* bl  @dialog.bufs.move
*--------------------------------------------------------------
* INPUT
* @parm1 = >0000 select the previous buffer, >ffff the next one
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Notes
* Wraps around at both ends, like dialog.hist.pick.
********|*****|*********************|**************************
dialog.bufs.move:
        .pushregs 3
        bl    @dialog.bufs.unmark   ; Normal colors again

        mov   @cmdb.dialog.var,tmp1 ; Current row
        mov   @parm1,tmp2           ; Direction of the move
        jne   dialog.bufs.move.down
        dec   tmp1                  ; One row up
        ci    tmp1,0                ; Above the top of the list?
        jlt   dialog.bufs.move.wrap ; Yes, wrap around
        jmp   dialog.bufs.move.mark
dialog.bufs.move.wrap:
        li    tmp1,dialog.bufs.rows-1 ; Continue at the last slot
        jmp   dialog.bufs.move.mark
dialog.bufs.move.down:
        inc   tmp1                  ; One row down
        ci    tmp1,dialog.bufs.rows ; Past the last slot?
        jlt   dialog.bufs.move.mark ; No, keep the new row
        clr   tmp1                  ; Yes, continue at the first slot
dialog.bufs.move.mark:
        mov   tmp1,@cmdb.dialog.var ; Selected row
        bl    @dialog.bufs.mark     ; Color bar on the new row
        bl    @dialog.bufs.command  ; Filename in the command line
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.set
* Select the buffer in tmp1
***************************************************************
* bl  @dialog.bufs.set
*--------------------------------------------------------------
* INPUT
* tmp1 = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Notes
* The row rides the stack: dialog.bufs.unmark destroys tmp1.
********|*****|*********************|**************************
dialog.bufs.set:
        .pushregs 0
        dect  stack
        mov   tmp1,*stack           ; [row]
        bl    @dialog.bufs.unmark   ; Normal colors again
        mov   *stack+,tmp1
        mov   tmp1,@cmdb.dialog.var ; Selected row
        bl    @dialog.bufs.mark     ; Color bar on the new row
        bl    @dialog.bufs.command  ; Filename in the command line
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.show
* Draw the header, the rule, the ten rows and the footer
***************************************************************
* bl  @dialog.bufs.show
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
dialog.bufs.show:
        .pushregs 4
        dect  stack
        mov   @wyx,*stack           ; Save the cursor position - drawing uses
                                    ; @wyx as scratch
        ;------------------------------------------------------
        ; Clear the area above the command buffer
        ;------------------------------------------------------
        bl    @filv
              data vdp.sit.base,32,vdp.sit.size - ((cmdb.rows + 1) * 80)
                                    ; Clear screen (up to CMDB)
        ;------------------------------------------------------
        ; Load colorscheme and turn on screen - this draws the cmdb
        ; pane: header, hint, keys and the input line
        ;------------------------------------------------------
        clr   @parm1                ; Screen on while reloading color scheme
        seto  @parm2                ; Skip colorizing marked lines
        clr   @parm3                ; Colorize all panes

        bl    @pane.colorscheme.load
                                    ; Reload color scheme
        ;------------------------------------------------------
        ; The draw above turned the dialog pages off - turn them
        ; back on for the header strings, then off again before
        ; the rows: the rows format through the >b000 table window,
        ; and a table remap + shadow restore would clobber the
        ; dialog pages (edb.table.asm's contract). Everything that
        ; reads a >b000 string happens before this point; the rows
        ; and the footer work from RAM (edb.diag.rowbuf / rambuf).
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.on  ; The draw above turned the pages
                                    ; off - reload them for the strings
        ;------------------------------------------------------
        ; Column header and rule
        ;------------------------------------------------------
        bl    @putat
              byte dialog.bufs.head,1
              data txt.bufs.columns
        bl    @hchar
              byte dialog.bufs.head+1,1,1,dialog.bufs.width
              data EOL              ; Horizontal line below the header
        bl    @mem.sams.dialogs.off ; The strings are read - free
                                    ; >b000 for the table window
        ;------------------------------------------------------
        ; The ten slots - one row per slot, so the slot numbers
        ; are a stable reference (Q10). Not putlst: each row is
        ; formatted on demand by edb.file.bufrow into the one
        ; shared row buffer. The slot index rides tmp4 across the
        ; formatting and the display calls - bufrow's pushregs
        ; frame saves it, and xutst0/putstr/yx2pnt/xpym2v only use
        ; tmp0-tmp3. The row suffixes ('(free)' / ' lines') are RAM
        ; strings (data.strings.asm), not dialog-page strings, so
        ; they survive the pages being off - only the header/rule
        ; above need the pages.
        ;------------------------------------------------------
        clr   tmp4                  ; Slot index (row)
dialog.bufs.show.loop:
        mov   tmp4,@parm2           ; Slot index -> edb.file.bufrow
        bl    @edb.file.bufrow      ; rowbuf = formatted row (films it first)
        mov   tmp4,tmp0             ; Screen row of the slot
        ai    tmp0,dialog.bufs.first
        sla   tmp0,8                ; Row in the MSB of the YX position
        ori   tmp0,2                ; One column inside the pane
        mov   tmp0,@wyx             ; Set cursor position
        li    tmp1,edb.diag.rowbuf
        bl    @xutst0               ; Display the row
        inc   tmp4                  ; Next slot
        ci    tmp4,dialog.bufs.rows
        jlt   dialog.bufs.show.loop
        ;------------------------------------------------------
        ; Footer: free SAMS pages (RAM strings, rambuf+24)
        ;------------------------------------------------------
        bl    @dialog.bufs.showfooter
        mov   *stack+,@wyx          ; Restore the caller's cursor position
        .popregs 4                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.showfooter
* Show the free SAMS page count
***************************************************************
* bl  @dialog.bufs.showfooter
*--------------------------------------------------------------
* INPUT
* none (reads sams.pool.free.cnt)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Fixed 21-char layout in rambuf, length byte constant: the count is
* right-aligned in a 4-char field, so no character counter is needed
* (the pool tops out at 1024 pages - SAMS4M/16M - four digits always
* suffice). Same trick as edb.file.bufrow's row.
********|*****|*********************|**************************
dialog.bufs.showfooter:
        .pushregs 3
        mov   @sams.pool.free.cnt,tmp0
        mov   tmp0,@parm1           ; tv.uint16.unpack takes the value
        bl    @tv.uint16.unpack     ; uint16.unpacked = [len][digits]
        ;------------------------------------------------------
        ; rambuf = [21]['SAMS free: '[11]][count 4 right-aligned][' pages']
        ;------------------------------------------------------
        ; rambuf+24 = the footer string (rambuf[0..23] is mknum's
        ; digit scratch - see the file header)
        bl    @film
              data rambuf+24,>20,22 ; spaces - the count's right-align
                                    ; pad must not be stale rambuf
        li    tmp1,rambuf+24
        li    tmp2,>1500            ; length 21 (>15 hex), MSB-aligned
        movb  tmp2,*tmp1
        li    tmp0,txt.bufs.fpre+1         ; skip the length byte
        li    tmp1,rambuf+25
        li    tmp2,11
        bl    @xpym2m               ; Prefix (clobbers tmp0-tmp2)
        ;---- count right-aligned in [36..39] ----
        li    tmp1,uint16.unpacked
        movb  *tmp1,tmp0
        srl   tmp0,8                ; digit count (1..4)
        li    tmp2,4
        s     tmp0,tmp2             ; 4 - len
        li    tmp1,rambuf+36
        a     tmp2,tmp1             ; dst = [36 + 4 - len]
        li    tmp2,uint16.unpacked
        inc   tmp2                  ; src = digits
dialog.bufs.showfooter.loop:
        movb  *tmp2+,tmp3
        movb  tmp3,*tmp1
        inc   tmp1
        dec   tmp0
        jne   dialog.bufs.showfooter.loop
        ;---- suffix ----
        li    tmp0,txt.bufs.fpost+1        ; skip the length byte
        li    tmp1,rambuf+40
        li    tmp2,6
        bl    @xpym2m
        ;---- show ----
        bl    @putat
              byte dialog.bufs.footer,2
              data rambuf+24
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.command
* Show the selected buffer's filename in the command line
***************************************************************
* bl  @dialog.bufs.command
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected slot (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Notes
* edb.file.name (bank 8) copies the full [len][filename] into rambuf
* while the table window is mapped - the row buffer only holds a
* 28-char truncation. A free slot clears the command line, so ENTER
* on it does nothing.
********|*****|*********************|**************************
dialog.bufs.command:
        .pushregs 1
        mov   @cmdb.dialog.var,tmp0
        mov   tmp0,@parm2           ; Slot -> edb.file.name
        bl    @edb.file.name        ; bank-8 stub: rambuf = [len][filename]
        mov   @outparm1,tmp0
        ci    tmp0,>ffff
        jeq   dialog.bufs.command.free
        li    tmp0,rambuf+32        ; not rambuf[0]: mknum scratch
        mov   tmp0,@parm1
        bl    @cmdb.cmd.set         ; Set command value
        bl    @cmdb.cmd.cursor_eol  ; Cursor at end of input
        jmp   dialog.bufs.command.exit
dialog.bufs.command.free:
        li    tmp0,txt.hist.none    ; Empty string
        mov   tmp0,@parm1
        bl    @cmdb.cmd.set         ; Clear the command line
        bl    @cmdb.cmd.cursor_eol  ; Cursor at the (empty) input
dialog.bufs.command.exit:
        ;------------------------------------------------------
        ; cmdb.cmd.set only writes the buffer - the frame loop's
        ; pane.vdpdump paints the command line when @cmdb.dirty
        ; is set (the dialog-show trampoline's trailing
        ; pane.cmdb.show did that with its 1timeonly flag; the
        ; key dispatch rides the plain return trampoline since
        ; M2.4b, so mark it here - the pane is already colorized,
        ; a plain redraw suffices).
        ;------------------------------------------------------
        seto  @cmdb.dirty           ; Repaint the pane (command line)
        .popregs 1                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.mark
* Color bar on the selected row
***************************************************************
* bl  @dialog.bufs.mark
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
dialog.bufs.mark:
        .pushregs 3
        dect  stack
        mov   @wyx,*stack           ; Save the caller's cursor position - rowxy
                                    ; below overwrites @wyx with the row
                                    ; position, and paint restores it again
        bl    @dialog.bufs.rowxy    ; Cursor position of the selected row

        mov   @tv.color,tmp3        ; Color combination (low byte is the bar)
        jmp   dialog.bufs.paint     ; Paint the row

***************************************************************
* dialog.bufs.unmark
* Remove the color bar from the selected row
***************************************************************
* bl  @dialog.bufs.unmark
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
dialog.bufs.unmark:
        .pushregs 3
        dect  stack
        mov   @wyx,*stack           ; Save the caller's cursor position

        bl    @dialog.bufs.rowxy    ; Cursor position of the selected row

        mov   @tv.color,tmp3        ; Color combination
        swpb  tmp3                  ; Swap to the colors of a normal row

***************************************************************
* dialog.bufs.paint
* Paint one row - entered from mark and unmark, which pushed the
* registers and the caller's cursor position that are popped below
***************************************************************
* @wyx = Position of the row, tmp3 = color combination
*--------------------------------------------------------------
dialog.bufs.paint:
        bl    @yx2pnt               ; Get VDP PNT address for current YX pos.
                                    ; \ i  @wyx = Cursor position
                                    ; / o  tmp0 = VDP target address

        ai    tmp0,vdp.tat.base     ; Position in the color table
        mov   tmp3,tmp1             ; Color combination (low byte is used)
        li    tmp2,dialog.bufs.width+1
                                    ; One row plus the column on the left

        bl    @xfilv                ; Fill colors
                                    ; i \  tmp0 = Start address in VDP memory
                                    ; i |  tmp1 = Byte to fill with
                                    ; i /  tmp2 = Number of bytes to fill

        mov   *stack+,@wyx          ; Restore the caller's cursor position
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.rowxy
* Screen position of the selected row
***************************************************************
* bl  @dialog.bufs.rowxy
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* @wyx = Position of that row
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
dialog.bufs.rowxy:
        mov   @cmdb.dialog.var,tmp0 ; Selected row
        ai    tmp0,dialog.bufs.first; Row on screen
        sla   tmp0,8                ; Row in the MSB of the YX position
        ori   tmp0,1                ; First column of the pane
        mov   tmp0,@wyx             ; Set cursor position
        b     *r11                  ; Return to caller
