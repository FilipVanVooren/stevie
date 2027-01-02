* FILE......: fb.cursor.bot.asm
* Purpose...: Move cursor to bottom of file


***************************************************************
* fb.cursor.bot
* Move cursor to bottom of file
***************************************************************
* bl @fb.cursor.bot
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
fb.cursor.bot:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;-------------------------------------------------------
        ; Crunch current row if dirty 
        ;-------------------------------------------------------
        c     @fb.row.dirty,@w$ffff
        jne   fb.cursor.bot.refresh

        bl    @edb.line.pack.fb     ; Copy line to editor buffer
                                    ; \ i   @fb.top      = Address top row in FB
                                    ; | i   @fb.row      = Current row in FB
                                    ; | i   @fb.column   = Current column in FB
                                    ; / i   @fb.colsline = Cols per line in FB

        clr   @fb.row.dirty         ; Current row no longer dirty
        ;-------------------------------------------------------
        ; Refresh page
        ;-------------------------------------------------------
fb.cursor.bot.refresh:        
        ; Stage-3c band clamp (WIP §16.8): page by the EFFECTIVE window
        ; height — the cached band budget while engaged. Pre-clamp the math
        ; used fb.scrrows throughout: at 6080-class geometries the
        ; whole-buffer-fits guard fired against a window taller than the
        ; band and skipped the jump outright; elsewhere the "last page"
        ; overshot the band's content. The gated bound is recomputed at the
        ; subtract (event-driven chord path; tmp0-only per the routine's
        ; register contract — no stack park needed for two event-path
        ; instruction pairs).
        mov   @fb.scrrows,tmp0
        abs   @tv.split.mode
        jeq   fb.cursor.bot.h1
        mov   @tv.split.budlim,tmp0
fb.cursor.bot.h1:
        c     @edb.lines,tmp0
        jle   fb.cursor.bot.exit    ; Skip if whole editor buffer on screen

        mov   @edb.lines,tmp0
        abs   @tv.split.mode
        jeq   fb.cursor.bot.h2
        s     @tv.split.budlim,tmp0
        jmp   fb.cursor.bot.h3
fb.cursor.bot.h2:
        s     @fb.scrrows,tmp0
fb.cursor.bot.h3:
        mov   tmp0,@parm1           ; Set to last page in editor buffer
        seto  @fb.colorize          ; Colorize M1/M2 marked lines (if present)        

        clr   @parm2                ; No row offset in frame buffer

        bl    @fb.goto.toprow       ; \ Position cursor and exit
                                    ; | i  @parm1 = Top line in editor buffer
                                    ; / i  @parm2 = Row offset in frame buffer

        bl    @fb.cursor.botscr     ; Position cursor at bottom of screen
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
fb.cursor.bot.exit:
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return        
