* FILE......: edk.fb.del.asm
* Purpose...: Delete related actions in frame buffer pane.

*---------------------------------------------------------------
* Delete character
*---------------------------------------------------------------
edk.act.del_char:
        .pushregs 0                 ; r11 frame: the action returns via
                                    ; .popregs, so the internal bl calls
                                    ; below can clobber r11 freely
        ;-------------------------------------------------------
        ; Skip if editor buffer is locked
        ;-------------------------------------------------------
        mov   @edb.locked,tmp0      ; Is editor buffer locked?
        jne   edk.act.del_char.exit
                                    ; Yes, exit
        ;-------------------------------------------------------
        ; Get current line in editor buffer
        ;-------------------------------------------------------       
        seto  @edb.dirty            ; Editor buffer dirty (text changed!)
        bl    @fb.calc.pointer      ; Calculate position in frame buffer
                                    ; \ i   @fb.top      = Address top row in FB
                                    ; | i   @fb.topline  = Top line in FB
                                    ; | i   @fb.row      = Current row in FB
                                    ; |                  (offset 0..@fb.scrrows)
                                    ; | i   @fb.column   = Current column in FB
                                    ; | i   @fb.colsline = Columns per line FB 
                                    ; | 
                                    ; / o   @fb.current  = Updated pointer
        ;-------------------------------------------------------
        ; Assert 1 - Empty line
        ;-------------------------------------------------------
edk.act.del_char.sanity1:        
        mov   @fb.row.length,tmp2   ; Get line length
        jeq   edk.act.del_char.exit
                                    ; Exit if empty line
        mov   @fb.current,tmp0      ; Get pointer                                    
        ;-------------------------------------------------------
        ; Assert 2 - Already at EOL
        ;-------------------------------------------------------
edk.act.del_char.sanity2:        
        mov   tmp2,tmp3             ; \
        dec   tmp3                  ; / tmp3 = line length - 1
        c     @fb.column,tmp3
        jlt   edk.act.del_char.sanity3
        ;------------------------------------------------------
        ; Append position - the cursor is one past the last
        ; character (where typing leaves it): step back onto the
        ; last character so the delete below removes it instead of
        ; writing past the end of the line, which changed nothing.
        ;------------------------------------------------------
        c     @fb.column,tmp2       ; At the append position?
        jne   edk.act.del_char.eol  ; No - on the last character
        dec   tmp0                  ; Yes - pointer to the last char
        dec   @fb.column            ; and the cursor with it
        ;-------------------------------------------------------
        ; The drawn cursor must step back with the state (fwdel
        ; corruption report): every other column-moving site keeps
        ; @wyx - the position vdp.cursor.tat.fb reads when it draws
        ; the cursor cell - in step (edk.act.left/right, fb.insert.char,
        ; fb.replace.char, the @xsetx movers). Without this the glyph
        ; freezes at the append column while repeated F1 presses keep
        ; deleting one column further left: the damage appears to spread
        ; left of an unmoving cursor. Mirror edk.act.left, drawing via
        ; the bank-8 vdp.cursor.tat stub rather than @task.vdp.cursor
        ; (that RAM-resident farjump carries a fixed bankid - see
        ; edk.fb.mov.word).
        ;-------------------------------------------------------
        dec   @wyx                  ; Column-- VDP cursor word
        dec   @fb.current           ; Derived pointer follows the column
        seto  @fb.status.dirty      ; Trigger refresh of status lines
        clr   @fb.curtoggle         ; \ Turn cursor on for the redraw
        dect  stack                 ; tmp0 does not survive the farjump
        mov   tmp0,*stack           ; \ Shield the pointer to the last
        bl    @vdp.cursor.tat       ; / character across the call
        mov   *stack+,tmp0          ; (store form family, as below)
edk.act.del_char.eol:
        ;------------------------------------------------------
        ; At EOL - clear current character
        ;------------------------------------------------------        
        clr   tmp1                  ; \ Overwrite with character >00
        movb  tmp1,*tmp0            ; /
        mov   @fb.column,@fb.row.length
                                    ; Row length - 1 
        seto  @fb.row.dirty         ; Current row needs to be crunched/packed
        dect  stack                   ; @parm* does not survive the farjump
        mov   @parm1,*stack           ; boundary (WIP §7): shield it across
        bl    @fb.markrow             ; the call - following code re-reads
        mov   *stack+,tmp0            ; @parm1; two-step via tmp0 (proven
        mov   tmp0,@parm1             ; store form family)
        jmp  edk.act.del_char.exit
        ;-------------------------------------------------------
        ; Assert 3 - Abort if row length > 80
        ;-------------------------------------------------------
edk.act.del_char.sanity3:        
        ci    tmp2,colrow
        jle   edk.act.del_char.prep
                                    ; Continue if row length <= 80
        ;-----------------------------------------------------------------------
        ; CPU crash
        ;-----------------------------------------------------------------------
        mov   r11,@>ffce            ; \ Save caller address        
        bl    @cpu.crash            ; / Crash and halt system   
        ;-------------------------------------------------------
        ; Calculate number of characters to move
        ;-------------------------------------------------------
edk.act.del_char.prep:
        mov   tmp2,tmp3             ; tmp3=line length        
        s     @fb.column,tmp3
        dec   tmp3                  ; Remove base 1 offset 
        a     tmp3,tmp0             ; tmp0=Pointer to last char in line
        mov   tmp0,tmp1
        inc   tmp1                  ; tmp1=tmp0+1
        s     @fb.column,tmp2       ; tmp2=amount of characters to move
        ;-------------------------------------------------------
        ; Setup pointers
        ;-------------------------------------------------------
        mov   @fb.current,tmp0      ; Get pointer
        mov   tmp0,tmp1             ; \ tmp0 = Current character
        inc   tmp1                  ; / tmp1 = Next character
        ;-------------------------------------------------------
        ; Loop from current character until end of line
        ;-------------------------------------------------------
edk.act.del_char.loop:
        movb  *tmp1+,*tmp0+         ; Overwrite current char with next char
        dec   tmp2
        jne   edk.act.del_char.loop
        ;-------------------------------------------------------
        ; Special treatment if line 80 characters long
        ;-------------------------------------------------------
        li    tmp2,colrow
        c     @fb.row.length,tmp2
        jne   edk.act.del_char.save
        dec   tmp0                  ; One time adjustment
        clr   tmp1
        movb  tmp1,*tmp0            ; Write >00 character
        ;-------------------------------------------------------
        ; Save variables
        ;-------------------------------------------------------
edk.act.del_char.save:        
        seto  @fb.row.dirty         ; Current row needs to be crunched/packed
        dect  stack                   ; @parm* does not survive the farjump
        mov   @parm1,*stack           ; boundary (WIP §7): shield it across
        bl    @fb.markrow             ; the call - following code re-reads
        mov   *stack+,tmp0            ; @parm1; two-step via tmp0 (proven
        mov   tmp0,@parm1             ; store form family)
        dec   @fb.row.length        ; @fb.row.length--
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
edk.act.del_char.exit:
        .popregs 0                  ; Return to the keymap dispatcher (r11 =
                                    ; hookok) or to a cross-bank caller


*---------------------------------------------------------------
* Delete until end of line
*---------------------------------------------------------------
edk.act.del_eol:
        .pushregs 0                 ; r11 frame (see del_char)
        ;-------------------------------------------------------
        ; Skip if editor buffer is locked
        ;-------------------------------------------------------
        mov   @edb.locked,tmp0      ; Is editor buffer locked?
        jne   edk.act.del_eol.exit
                                    ; Yes, exit
        ;-------------------------------------------------------
        ; Get current line in editor buffer
        ;-------------------------------------------------------  
        seto  @edb.dirty            ; Editor buffer dirty (text changed!)
        bl    @fb.calc.pointer      ; Calculate position in frame buffer
                                    ; \ i   @fb.top      = Address top row in FB
                                    ; | i   @fb.topline  = Top line in FB
                                    ; | i   @fb.row      = Current row in FB
                                    ; |                  (offset 0..@fb.scrrows)
                                    ; | i   @fb.column   = Current column in FB
                                    ; | i   @fb.colsline = Columns per line FB 
                                    ; | 
                                    ; / o   @fb.current  = Updated pointer

        mov   @fb.row.length,tmp2   ; Get line length
        jeq   edk.act.del_eol.exit
                                    ; Exit if empty line
        ;-------------------------------------------------------
        ; Prepare for erase operation
        ;-------------------------------------------------------
        mov   @fb.current,tmp0      ; Get pointer
        mov   @fb.colsline,tmp2
        s     @fb.column,tmp2
        clr   tmp1
        ;-------------------------------------------------------
        ; Loop until last column in frame buffer
        ;-------------------------------------------------------
edk.act.del_eol_loop:
        movb  tmp1,*tmp0+           ; Overwrite current char with >00
        dec   tmp2
        jne   edk.act.del_eol_loop
        ;-------------------------------------------------------
        ; Save variables
        ;-------------------------------------------------------
        seto  @fb.row.dirty         ; Current row needs to be crunched/packed
        dect  stack                   ; @parm* does not survive the farjump
        mov   @parm1,*stack           ; boundary (WIP §7): shield it across
        bl    @fb.markrow             ; the call - following code re-reads
        mov   *stack+,tmp0            ; @parm1; two-step via tmp0 (proven
        mov   tmp0,@parm1             ; store form family)

        mov   @fb.column,@fb.row.length
                                    ; Set new row length
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
edk.act.del_eol.exit:
        .popregs 0                  ; Return (see del_char.exit)


*---------------------------------------------------------------
* Delete current line
*---------------------------------------------------------------
edk.act.del_line:
        .pushregs 0                 ; r11 frame (see del_char)
        ;-------------------------------------------------------
        ; Skip if editor buffer is locked
        ;-------------------------------------------------------
        mov   @edb.locked,tmp0      ; Is editor buffer locked?
        jne   edk.act.del_line.exit2
                                    ; Yes, exit
        ;-------------------------------------------------------
        ; Get current line in editor buffer
        ;-------------------------------------------------------
        bl    @fb.calc.pointer      ; Calculate position in frame buffer
                                    ; \ i   @fb.top      = Address top row in FB
                                    ; | i   @fb.topline  = Top line in FB
                                    ; | i   @fb.row      = Current row in FB
                                    ; |                  (offset 0..@fb.scrrows)
                                    ; | i   @fb.column   = Current column in FB
                                    ; | i   @fb.colsline = Columns per line FB 
                                    ; | 
                                    ; / o   @fb.current  = Updated pointer

        clr   @fb.row.dirty         ; Discard current line

        mov   @fb.topline,@parm1    ; \
        a     @fb.row,@parm1        ; | Line number to delete (base 1)
        inc   @parm1                ; / 

        ;-------------------------------------------------------
        ; Special handling if at BOT (no real line)
        ;-------------------------------------------------------
        c     @parm1,@edb.lines     ; At BOT in editor buffer?
        jle   edk.act.del_line.doit 
                                    ; No, is real line. Continue with delete.

        mov   @fb.topline,@parm1    ; Line to start with (becomes @fb.topline)
        bl    @fb.refresh           ; Refresh frame buffer with EB content
                                    ; \ i  @parm1 = Line to start with
                                    ; /
        bl    @edk.act.up           ; Move cursor one line up (cross-bank:
                                    ;  the stub returns, then we exit)
        jmp   edk.act.del_line.exit2
        ;-------------------------------------------------------
        ; Delete line in editor buffer
        ;-------------------------------------------------------
edk.act.del_line.doit:
        bl    @edb.line.del         ; Delete line in editor buffer
                                    ; \ i  @parm1 = Line number to delete
                                    ; /

        c     @parm1,@edb.lines     ; Now at BOT in editor buffer after delete?
        jeq   edk.act.del_line.refresh
                                    ; Yes, skip get length. No need for garbage.
        ;-------------------------------------------------------
        ; Get length of current row in frame buffer
        ;-------------------------------------------------------
        bl   @edb.line.getlength2   ; Get length of current row
                                    ; \ i  @fb.row        = Current row
                                    ; / o  @fb.row.length = Length of row
        ;-------------------------------------------------------
        ; Refresh frame buffer
        ;-------------------------------------------------------
edk.act.del_line.refresh:        
        mov   @fb.topline,@parm1    ; Line to start with (becomes @fb.topline)

        bl    @fb.refresh           ; Refresh frame buffer with EB content
                                    ; \ i  @parm1 = Line to start with
                                    ; /

        seto  @edb.dirty            ; Editor buffer dirty (text changed!)
        ;-------------------------------------------------------
        ; Special treatment if current line was last line
        ;-------------------------------------------------------
        mov   @fb.topline,tmp0
        a     @fb.row,tmp0

        c     tmp0,@edb.lines       ; Was last line?
        jlt   edk.act.del_line.exit

        bl    @edk.act.up           ; Move cursor one line up (cross-bank:
                                    ;  the stub returns; skip the home below)
        jmp   edk.act.del_line.exit2
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
edk.act.del_line.exit:
        bl    @edk.act.home         ; Move cursor to home, then exit (the
                                    ;  cross-bank stub returns here)
edk.act.del_line.exit2:
        .popregs 0                  ; Return (see del_char.exit)