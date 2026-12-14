* FILE......: edb.find.replace.asm
* Purpose...: Replace search matches in the editor buffer

***************************************************************
* edb.find.replace
* Replace the match that @edb.srch.curmatch points to
***************************************************************
*  bl   @edb.find.replace
*--------------------------------------------------------------
* INPUT
* @edb.srch.curmatch = Match to replace (entry in search index)
* @edb.srch.strlen   = Length of search string
* @edb.rpl.str       = Replacement string (length byte prefix)
* @edb.rpl.strlen    = Length of replacement string
*--------------------------------------------------------------
* OUTPUT
* @outparm1          = >ffff when replaced, =0000 when not
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Memory usage
* Frame buffer row 0 = work buffer with the line unpacked from the
*                      editor buffer (same trick as edb.find.scan)
* Frame buffer row 1 = work buffer with the line after replacement
*--------------------------------------------------------------
* Notes
* The search index is not rescanned. Matches on the replaced line
* that follow the replaced one are shifted with the difference in
* line length; matches on other lines are unaffected. A line that
* does not fit in a row after replacement is left untouched.
********|*****|*********************|**************************
edb.find.replace:
        .pushregs 0                 ; Push return address and registers on stack
        bl    @edb.find.replace.prepare
                                    ; Validate the match and unpack the line
        mov   @outparm1,tmp0        ; Line can be replaced? A branch in the
        jeq   edb.find.replace.exit ; callee never carries over, so test the
                                    ; result instead of the condition codes

        bl    @edb.find.replace.compose
                                    ; Compose the line after replacement
        bl    @edb.find.replace.commit
                                    ; Store it and update the search index
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.find.replace.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* edb.find.replace.prepare
* Validate the current match and unpack its line in the work row
***************************************************************
*  bl   @edb.find.replace.prepare
*--------------------------------------------------------------
* INPUT
* (same as edb.find.replace)
*--------------------------------------------------------------
* OUTPUT
* @outparm1        = >ffff when the line can be replaced
* @edb.rpl.*       = Line, column and lengths of the replacement
* Frame buffer row 0 = Line with the match, unpacked
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
edb.find.replace.prepare:
        .pushregs 2                 ; Push return address and registers on stack
        clr   @outparm1             ; Default is nothing replaced
        ;------------------------------------------------------
        ; Assert that the match exists
        ;------------------------------------------------------
        abs   @edb.srch.matches     ; Any search matches?
        jeq   edb.find.replace.prepare.exit
        mov   @edb.srch.curmatch,tmp0
        c     tmp0,@edb.srch.matches ; Entry still in range?
        jhe   edb.find.replace.prepare.exit
        ;------------------------------------------------------
        ; Assert on an empty search string
        ;------------------------------------------------------
        abs   @edb.srch.strlen      ; Empty search string?
        jeq   edb.find.replace.prepare.exit
        ;------------------------------------------------------
        ; Line and column of the match
        ;------------------------------------------------------
        sla   tmp0,1                ; Word offset in rows index
        mov   @edb.srch.idx.rtop(tmp0),@edb.rpl.line
                                    ; Line with the match
        srl   tmp0,1                ; Entry number again
        movb  @edb.srch.idx.ctop(tmp0),tmp1
                                    ; \ Column of the match
        srl   tmp1,8                ; / (index stores LSB only)
        mov   tmp1,@edb.rpl.col
        ;------------------------------------------------------
        ; Unpack the line in the first frame buffer row. Like
        ; edb.find.scan we reuse the frame buffer as work buffer.
        ;------------------------------------------------------
        mov   @edb.rpl.line,@parm1  ; \ i  @parm1 = Line to unpack
        clr   @parm2                ; | i  @parm2 = Target row in frame buffer
        clr   @parm3                ; | i  @parm3 = No column offset
                                    ; / o  @outparm1 = Length of line

        bl    @edb.line.unpack      ; Unpack line from editor buffer

        mov   @outparm1,@edb.rpl.oldlen
        clr   @outparm1             ; The length is saved; a failed verify
                                    ; below must not pass it on as "replaced"
        ;------------------------------------------------------
        ; Assert that the frame buffer holds the complete line and
        ; that the match is inside it. Both are preconditions for
        ; rewriting the line from the frame buffer. Lines longer
        ; than a row never occur in the editor itself, but they can
        ; come from an imported file.
        ;------------------------------------------------------
        li    tmp1,colrow           ; \ Line longer than a row ?
        c     tmp1,@edb.rpl.oldlen  ; /
        jlt   edb.find.replace.prepare.exit

        mov   @edb.rpl.col,tmp0
        a     @edb.srch.strlen,tmp0 ; Column just past the match
        c     tmp0,@edb.rpl.oldlen  ; Beyond end of line ?
        jgt   edb.find.replace.prepare.exit
        ;------------------------------------------------------
        ; Assert that the text at the match is still the search
        ; string. The index is not rescanned while replacing, so an
        ; entry can point at text that a previous replacement (or a
        ; wrap around to an already replaced match) changed.
        ;------------------------------------------------------
        mov   @fb.top.ptr,tmp0      ; Unpacked line in the work row
        a     @edb.rpl.col,tmp0     ; First character of the match

        mov   @edb.srch.case,tmp1   ; Case-insensitive verify?
        jeq   edb.find.replace.prepare.verify.cs

        ; Fold the line characters and compare against the folded
        ; search string, one character at a time. The work row keeps
        ; its case - the composed line copies the text around the
        ; match from it.
        ; MOVB moves the high byte of a character and leaves the low
        ; byte of the destination alone, so both registers are zeroed
        ; first - the compare below runs on full words.
        dect  stack
        mov   r2,*stack             ; Push r2
        dect  stack
        mov   r1,*stack             ; Push r1
        clr   r1
        clr   r2
        li    tmp1,edb.srch.stru + 1 ; Folded search string
        mov   @edb.srch.strlen,tmp2 ; Characters to compare
edb.find.replace.prepare.verify.ci:
        movb  *tmp0,r1              ; Line character
        ci    r1,>6100              ; Below 'a'?
        jlt   edb.find.replace.prepare.verify.ciline
        ci    r1,>7a00              ; Above 'z'?
        jgt   edb.find.replace.prepare.verify.ciline
        ai    r1,->2000             ; Fold the line character
edb.find.replace.prepare.verify.ciline:
        movb  *tmp1+,r2             ; Folded search character
        c     r1,r2                 ; Still the same character?
        jne   edb.find.replace.prepare.verify.cifail
        inc   tmp0                  ; Next line character
        dec   tmp2
        jne   edb.find.replace.prepare.verify.ci
        mov   *stack+,r1            ; Pop r1
        mov   *stack+,r2            ; Pop r2
        jmp   edb.find.replace.prepare.fits
edb.find.replace.prepare.verify.cifail:
        mov   *stack+,r1            ; Pop r1
        mov   *stack+,r2            ; Pop r2
        jmp   edb.find.replace.prepare.exit

edb.find.replace.prepare.verify.cs:
        li    tmp1,edb.srch.str + 1 ; Search string, skip length byte
        mov   @edb.srch.strlen,tmp2 ; Characters to compare
edb.find.replace.prepare.verify:
        cb    *tmp0+,*tmp1+         ; Still the same character?
        jne   edb.find.replace.prepare.exit

        dec   tmp2                  ; Last character of the search string?
        jne   edb.find.replace.prepare.verify
        ;------------------------------------------------------
        ; Assert that the line still fits in a row after replacement
        ;------------------------------------------------------
edb.find.replace.prepare.fits:
        mov   @edb.rpl.oldlen,tmp0
        s     @edb.srch.strlen,tmp0 ; Text around the match
        a     @edb.rpl.strlen,tmp0  ; Plus the replacement text
        li    tmp1,colrow           ; \ Longer than a row ?
        c     tmp1,tmp0             ; /
        jlt   edb.find.replace.prepare.exit

        mov   tmp0,@edb.rpl.newlen
        seto  @outparm1             ; Line can be replaced
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.find.replace.prepare.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* edb.find.replace.compose
* Compose the replaced line in the second row of the frame buffer
***************************************************************
*  bl   @edb.find.replace.compose
*--------------------------------------------------------------
* INPUT
* Frame buffer row 0 = Line with the match, unpacked
* @edb.rpl.*         = Line, column and lengths of the replacement
*--------------------------------------------------------------
* OUTPUT
* Frame buffer row 0 = Line after replacement
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Notes
* The block copy primitives destroy tmp0-tmp3, so both rows are
* addressed through @fb.top.ptr instead of keeping pointers alive
* across the calls.
********|*****|*********************|**************************
edb.find.replace.compose:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Compose [prefix][replacement][tail] in the next row
        ;------------------------------------------------------
        ; 1. Copy the text in front of the match
        ;------------------------------------------------------
        mov   @edb.rpl.col,tmp2     ; Length of prefix
        jeq   edb.find.replace.replacement

        mov   @fb.top.ptr,tmp0      ; Work row with the original line
        mov   @fb.top.ptr,tmp1
        a     @fb.colsline,tmp1     ; Work row for the new line

        bl    @xpym2m               ; Copy memory block
                                    ; \ i  tmp0 = Source address
                                    ; | i  tmp1 = Target address
                                    ; / i  tmp2 = Number of bytes to copy
        ;------------------------------------------------------
        ; 2. Paste the replacement text (empty deletes the match)
        ;------------------------------------------------------
edb.find.replace.replacement:
        mov   @edb.rpl.strlen,tmp2  ; Length of replacement
        jeq   edb.find.replace.tail

        li    tmp0,edb.rpl.str + 1  ; Skip length byte

        mov   @fb.top.ptr,tmp1
        a     @fb.colsline,tmp1     ; Work row for the new line
        a     @edb.rpl.col,tmp1     ; Paste on the column of the match

        bl    @xpym2m               ; Copy memory block
        ;------------------------------------------------------
        ; 3. Copy the text behind the match
        ;------------------------------------------------------
edb.find.replace.tail:
        mov   @edb.rpl.oldlen,tmp2  ; \ Bytes from end of match
        s     @edb.rpl.col,tmp2     ; | to end of line
        s     @edb.srch.strlen,tmp2 ; /
        jeq   edb.find.replace.terminate

        mov   @fb.top.ptr,tmp0
        a     @edb.rpl.col,tmp0
        a     @edb.srch.strlen,tmp0 ; Source is past the match

        mov   @fb.top.ptr,tmp1
        a     @fb.colsline,tmp1     ; Work row for the new line
        a     @edb.rpl.col,tmp1
        a     @edb.rpl.strlen,tmp1  ; Target is past the replacement

        bl    @xpym2m               ; Copy memory block
        ;------------------------------------------------------
        ; 4. Erase leftovers, so the row ends on >00
        ;------------------------------------------------------
edb.find.replace.terminate:
        li    tmp2,colrow           ; \ Columns left in the row
        s     @edb.rpl.newlen,tmp2  ; /
        jeq   edb.find.replace.pasteback
                                    ; Row is completely full

        mov   @fb.top.ptr,tmp0
        a     @fb.colsline,tmp0     ; Work row for the new line
        a     @edb.rpl.newlen,tmp0  ; First byte past the new line
        clr   tmp1                  ; Fill with >00

        bl    @xfilm                ; Fill CPU memory
                                    ; \ i  tmp0 = Target address
                                    ; | i  tmp1 = Byte to fill
                                    ; / i  tmp2 = Number of bytes to fill
        ;------------------------------------------------------
        ; 5. Move the new line back to the work row, ready to be
        ;    packed into the editor buffer by the caller
        ;------------------------------------------------------
edb.find.replace.pasteback:
        li    tmp2,colrow           ; Whole row, terminator included
        mov   @fb.top.ptr,tmp0
        a     @fb.colsline,tmp0     ; Work row with the new line
        mov   @fb.top.ptr,tmp1      ; Work row of the original line

        bl    @xpym2m               ; Copy memory block

edb.find.replace.compose.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* edb.find.replace.commit
* Store the replaced line in the editor buffer and shift the
* matches that follow it on the same line
***************************************************************
*  bl   @edb.find.replace.commit
*--------------------------------------------------------------
* INPUT
* Frame buffer row 0 = Line after replacement
* @edb.rpl.*         = Line, column and lengths of the replacement
*--------------------------------------------------------------
* OUTPUT
* @outparm1          = >ffff (the line is replaced)
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Memory usage
* stack    = Saved frame buffer window
********|*****|*********************|**************************
edb.find.replace.commit:
        .pushregs 1                 ; Push return address and registers on stack
        dect  stack
        mov   @fb.topline,*stack    ; Save frame buffer window
        dect  stack
        mov   @fb.row,*stack        ; Save current row in frame buffer
        ;------------------------------------------------------
        ; Store the work row as the new content of the line
        ;------------------------------------------------------
edb.find.replace.pack:
        mov   @edb.rpl.line,@fb.topline
                                    ; \ i  @fb.topline + @fb.row
        clr   @fb.row               ; /      = line to overwrite
        clr   @fb.column            ; Row starts at column 0

        bl    @edb.line.pack.fb     ; Copy row to editor buffer
                                    ; \ i  @fb.top      = Address top row in FB
                                    ; | i  @fb.row      = Current row in FB
                                    ; | i  @fb.column   = Current column in FB
                                    ; / i  @fb.colsline = Cols per line in FB

        clr   @fb.row.dirty         ; Frame buffer row is in sync again
        ;------------------------------------------------------
        ; Shift the columns of the matches that follow on this line
        ;------------------------------------------------------
        mov   @edb.rpl.strlen,tmp0
        s     @edb.srch.strlen,tmp0 ; Difference in line length
        mov   tmp0,@edb.rpl.delta
        jeq   edb.find.replace.done
        ;------------------------------------------------------
        ; Loop over the search results that follow the match
        ;------------------------------------------------------
        mov   @edb.srch.curmatch,@edb.rpl.entry
        inc   @edb.rpl.entry        ; First entry to inspect
edb.find.replace.shift:
        mov   @edb.rpl.entry,tmp0
        c     tmp0,@edb.srch.matches ; All entries inspected ?
        jhe   edb.find.replace.done

        sla   tmp0,1                ; Word offset in rows index
        c     @edb.srch.idx.rtop(tmp0),@edb.rpl.line
                                    ; Match on the replaced line ?
        jne   edb.find.replace.shift.next
        ;------------------------------------------------------
        ; Shift the column of the match
        ;------------------------------------------------------
        mov   @edb.rpl.entry,tmp0   ; Byte offset in columns index
        movb  @edb.srch.idx.ctop(tmp0),tmp1
                                    ; \ Column of the match
        srl   tmp1,8                ; /
        a     @edb.rpl.delta,tmp1   ; Shift with the difference in length
        mov   tmp1,@edb.rpl.col     ; Word to take the LSB from
        movb  @edb.rpl.col+1,@edb.srch.idx.ctop(tmp0)
                                    ; Save shifted column
        ;------------------------------------------------------
        ; Next entry
        ;------------------------------------------------------
edb.find.replace.shift.next:
        inc   @edb.rpl.entry
        jmp   edb.find.replace.shift
        ;------------------------------------------------------
        ; Line replaced
        ;------------------------------------------------------
edb.find.replace.done:
        inc   @edb.rpl.count        ; One replacement more
        seto  @edb.dirty            ; Editor buffer dirty (text changed!)
        seto  @fb.dirty             ; Trigger frame buffer refresh
        seto  @fb.status.dirty      ; Trigger refresh of status lines
        seto  @outparm1             ; Report success
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.find.replace.commit.exit:
        mov   *stack+,@fb.row       ; Restore frame buffer window
        mov   *stack+,@fb.topline
        .popregs 1                  ; Pop registers and return to caller

***************************************************************
* edb.find.replace.dump
* Refresh the frame buffer and dump it to the VDP. Required while
* a dialog is on screen, because pane.vdpdump limits itself to the
* command buffer pane in that case.
***************************************************************
*  bl   @edb.find.replace.dump
*--------------------------------------------------------------
* INPUT
* @fb.topline = Line to start with
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Memory usage
* stack      = Saved number of rows in the frame buffer
*--------------------------------------------------------------
* Notes
* A dialog covers the bottom rows of the screen, so the dump stops
* right above it and the dialog is never drawn over. The scan that
* precedes replacing writes its progress report on the status lines
* and the keys line of the dialog; both are redrawn afterwards, the
* keys line by the dialog itself.
********|*****|*********************|**************************
edb.find.replace.dump:
        .pushregs 1                 ; Push return address and registers on stack
        dect  stack
        mov   @fb.scrrows,*stack    ; Save rows in frame buffer
        ;------------------------------------------------------
        ; Determine the rows that are not covered by a dialog
        ;------------------------------------------------------
        seto  @fb.dirty             ; Trigger frame buffer refresh

        bl    @fb.calc.scrrows      ; \ Rows of a full screen
                                    ; /
        mov   @cmdb.visible,tmp0    ; Dialog on screen?
        jeq   edb.find.replace.dump.refresh

        s     @cmdb.scrrows,@fb.scrrows
                                    ; Rows above the dialog
        ;------------------------------------------------------
        ; Refresh frame buffer and dump it to the VDP
        ;------------------------------------------------------
edb.find.replace.dump.refresh:
        mov   @fb.topline,@parm1    ; \ Refresh frame buffer
        bl    @fb.refresh           ; / i @parm1 = Line to start with

        mov   @fb.scrrows,@parm1    ; \ Dump frame buffer to VDP SIT
        bl    @fb.vdpdump           ; / i @parm1 = Number of rows
        ;------------------------------------------------------
        ; While a dialog is on screen, pane.vdpdump stops at the
        ; command buffer pane: it refreshes neither the status lines
        ; nor the cursor. Without a dialog that is all left to the
        ; main loop, which still has @fb.status.dirty set.
        ;------------------------------------------------------
        mov   @cmdb.visible,tmp0    ; Dialog on screen?
        jeq   edb.find.replace.dump.exit

        bl    @pane.topline         ; Draw top line
        clr   @fb.status.dirty      ; Status lines are in sync again

        bl    @pane.cursor.hide     ; Keep the cursor out of the dialog
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.find.replace.dump.exit:
        mov   *stack+,@fb.scrrows   ; Restore rows in frame buffer
        .popregs 1                  ; Pop registers and return to caller

***************************************************************
* edb.find.replace.start
* Scan for matches and position on the first one
***************************************************************
*  bl   @edb.find.replace.start
*--------------------------------------------------------------
* INPUT
* @edb.srch.str    = Search string (length byte prefix)
* @edb.rpl.str     = Replacement string (length byte prefix)
* @edb.rpl.strlen  = Length of replacement string
*--------------------------------------------------------------
* OUTPUT
* @outparm1        = >ffff when there is at least one match
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
edb.find.replace.start:
        .pushregs 0                 ; Push return address and registers on stack
        clr   @edb.rpl.count        ; No replacements yet
        clr   @outparm1             ; Default is nothing to replace
        ;------------------------------------------------------
        ; Refuse to change a locked editor buffer
        ;------------------------------------------------------
        mov   @edb.locked,tmp0      ; Is editor buffer locked?
        jne   edb.find.replace.start.locked
        ;------------------------------------------------------
        ; Assert on an empty search string
        ;------------------------------------------------------
        abs   @edb.srch.strlen      ; Empty search string ?
        jeq   edb.find.replace.start.exit
        ;------------------------------------------------------
        ; Scan for matches. The scan takes the search string from
        ; the command buffer, where it was restored before calling
        ; us, and honours block markers M1/M2 as search range.
        ;------------------------------------------------------
        bl    @edb.find.scan        ; Perform search operation
        ;------------------------------------------------------
        ; Assert on no matches found
        ;------------------------------------------------------
        abs   @edb.srch.matches     ; Any search matches found?
        jeq   edb.find.replace.start.nohits
        ;------------------------------------------------------
        ; Position on the first match, like Find does
        ;------------------------------------------------------
        mov   @edb.srch.matches,@edb.srch.curmatch
                                    ; \ Wrap around and goto 1st
        bl    @fb.goto.nextmatch    ; / match in file

        bl    @edb.find.replace.dump; Redraw the editor pane
        seto  @outparm1             ; There is something to replace
        jmp   edb.find.replace.start.exit
        ;------------------------------------------------------
        ; Nothing to replace. The scan leaves the length of its last
        ; unpacked line in @outparm1, which must not be read as
        ; "matches found".
        ;------------------------------------------------------
edb.find.replace.start.nohits:
        clr   @outparm1             ; Nothing to replace
        jmp   edb.find.replace.start.exit
        ;------------------------------------------------------
        ; Editor buffer is locked
        ;------------------------------------------------------
edb.find.replace.start.locked:
        bl    @tv.flash.screen      ; Flash screen for visual feedback
        bl    @edb.lock             ; Show 'Editor locked' again
        clr   @outparm1             ; The lock message destroys @outparm1
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.find.replace.start.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* edb.find.replace.one
* Replace the current match and goto the next one
***************************************************************
*  bl   @edb.find.replace.one
*--------------------------------------------------------------
* INPUT
* @edb.srch.curmatch = Match to replace
*--------------------------------------------------------------
* OUTPUT
* @outparm1          = >ffff when replaced, =0000 when not
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Notes
* The walk over the matches continues even when the current match
* could not be replaced, so that a stale index entry (or a line too
* long for a row) cannot block the remaining matches.
********|*****|*********************|**************************
edb.find.replace.one:
        .pushregs 0                 ; Push return address and registers on stack
        bl    @edb.find.replace     ; Replace the current match

        mov   @outparm1,tmp0        ; Replaced ?
        jne   edb.find.replace.one.next

        clr   @outparm1             ; Nothing replaced
edb.find.replace.one.next:
        bl    @fb.goto.nextmatch    ; Show next match (wraps around)

        bl    @edb.find.replace.dump; Redraw the editor pane
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.find.replace.one.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* edb.find.replace.skip
* Goto the next match without replacing the current one
***************************************************************
*  bl   @edb.find.replace.skip
*--------------------------------------------------------------
* INPUT
* @edb.srch.curmatch = Match to skip
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
edb.find.replace.skip:
        .pushregs 0                 ; Push return address and registers on stack
        bl    @fb.goto.nextmatch    ; Show next match (wraps around)

        bl    @edb.find.replace.dump; Redraw the editor pane

        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* edb.find.replace.all
* Replace the current match and every match that follows it
***************************************************************
*  bl   @edb.find.replace.all
*--------------------------------------------------------------
* INPUT
* @edb.srch.curmatch = First match to replace
*--------------------------------------------------------------
* OUTPUT
* @outparm1          = >ffff when at least one match is replaced
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Notes
* Interrupted with <FCTN-4>, just like a search operation. The
* matches before @edb.srch.curmatch are left as they are, which
* allows to skip matches first and then replace the remainder.
********|*****|*********************|**************************
edb.find.replace.all:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Refuse to change a locked editor buffer
        ;------------------------------------------------------
        mov   @edb.locked,tmp0      ; Is editor buffer locked?
        jne   edb.find.replace.all.locked
        ;------------------------------------------------------
        ; Assert that there are matches left to replace
        ;------------------------------------------------------
        c     @edb.srch.curmatch,@edb.srch.matches
        jhe   edb.find.replace.all.exit
                                    ; Nothing left to replace
        ;------------------------------------------------------
        ; Show busy indicator
        ;------------------------------------------------------
        bl    @pane.botline.busy.on ; \ Put busy indicator on
                                    ; /
        bl    @putat
              byte pane.botrow,0
              data txt.replacing    ; Show 'Replacing:'

        bl    @putat
              byte pane.botrow,17
              data txt.replace.of   ; Show 'of'
        ;------------------------------------------------------
        ; Loop over the remaining matches. The current match doubles
        ; as loop counter, so that no register has to survive the
        ; keyboard check.
        ;------------------------------------------------------
edb.find.replace.all.loop:
        c     @edb.srch.curmatch,@edb.srch.matches
                                    ; All entries processed ?
        jhe   edb.find.replace.all.busyoff

        bl    @edb.find.replace     ; Replace the current match
        inc   @edb.srch.curmatch    ; Next entry
        ;------------------------------------------------------
        ; Show counters
        ;------------------------------------------------------
        bl    @putnum
              byte pane.botrow,11   ; Replacements done so far
              data edb.rpl.count,rambuf,>3020

        bl    @putnum
              byte pane.botrow,20   ; Total number of matches
              data edb.srch.matches,rambuf,>3020
        ;------------------------------------------------------
        ; Check for keyboard interrupt <FCTN-4>
        ;------------------------------------------------------
        bl    @>0020                ; Check keyboard. Destroys r12
        jeq   edb.find.replace.all.busyoff
                                    ; FCTN-4 pressed, stop replacing
        jmp   edb.find.replace.all.loop
        ;------------------------------------------------------
        ; Busy indicator off
        ;------------------------------------------------------
edb.find.replace.all.busyoff:
        bl    @pane.botline.busy.off; \ Put busy line indicator off
                                    ; /
        ;------------------------------------------------------
        ; Refresh the frame buffer on the current window
        ;------------------------------------------------------
edb.find.replace.all.refresh:
        bl    @fb.calc.pointer      ; Recalculate position in frame buffer

        bl    @edb.find.replace.dump; Redraw the editor pane
        jmp   edb.find.replace.all.report
        ;------------------------------------------------------
        ; Editor buffer is locked
        ;------------------------------------------------------
edb.find.replace.all.locked:
        bl    @tv.flash.screen      ; Flash screen for visual feedback
        bl    @edb.lock             ; Show 'Editor locked' again
        ;------------------------------------------------------
        ; Report the number of replacements in the top line
        ;------------------------------------------------------
edb.find.replace.all.report:
        bl    @hchar
              byte 0,50,32,28
              data EOL              ; Erase any previous message

        bl    @putnum
              byte 0,50             ; Show number of replacements
              data edb.rpl.count,rambuf,>3020

        bl    @at
              byte 0,55             ; Position cursor

        li    tmp1,txt.replaced     ; Message to display

        bl    @xutst0               ; Display string
                                    ; \ i  tmp1 = Pointer to string
                                    ; / i  @wyx = Cursor position
        ;------------------------------------------------------
        ; Setup one shot task for removing overlay message
        ;------------------------------------------------------
        li    tmp0,pane.topline.oneshot.clearmsg
        mov   tmp0,@tv.task.oneshot

        bl    @rsslot               ; \ Reset loop counter slot 3
              data 3                ; / for getting consistent delay
        ;------------------------------------------------------
        ; Exit. The report above destroys @outparm1, so the result is
        ; derived from the number of replacements instead.
        ;------------------------------------------------------
edb.find.replace.all.exit:
        clr   @outparm1             ; Default is nothing replaced
        abs   @edb.rpl.count        ; At least one replacement?
        jeq   edb.find.replace.all.done
        seto  @outparm1             ; Report success
edb.find.replace.all.done:
        .popregs 0                  ; Pop registers and return to caller

txt.replacing      stri 'Replacing:'
                   even
txt.replace.of     stri 'of'
                   even
txt.replaced       stri 'matches replaced'
                   even