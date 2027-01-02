* FILE......: tib.uncrunch.prep.asm
* Purpose...: Uncrunch TI Basic program to editor buffer


***************************************************************
* tib.uncrunch
* Uncrunch TI Basic program to editor buffer
***************************************************************
* bl   @tib.uncrunch
*--------------------------------------------------------------
* INPUT
* @parm1 = TI Basic session to uncrunch (1-5)
*
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
********|*****|*********************|**************************
tib.uncrunch:
        .pushregs 1                 ; Push return address and registers on stack
        dect  stack
        mov   @parm1,*stack         ; Push @parm1
        ;------------------------------------------------------
        ; Determine filename
        ;------------------------------------------------------
        mov   *stack,tmp0           ; Get TI Basic session
        sla   tmp0,1                ; Align to word boundary
        mov   @data.filename.ptr(tmp0),@edb.filename.ptr

        mov   @tv.busycolor,@parm1  ; Get busy color
        bl    @pane.colorscheme.botline
                                    ; Set colors for bottom line
                                    ; \ i  @parm1 = Color combination
                                    ; /

        mov   *stack+,@parm1        ; Pop @parm1

        bl    @hchar
              byte pane.botrow,0,32,55
              data eol              ; Remove shortcuts

        bl    @putat
              byte pane.botrow,0
              data txt.uncrunching  ; Show expansion message
        ;------------------------------------------------------
        ; Prepare for uncrunching
        ;------------------------------------------------------
        bl    @tib.uncrunch.prepare ; Prepare for uncrunching TI Basic program
                                    ; \ i  @parm1 = TI Basic session to uncrunch
                                    ; /
        ;------------------------------------------------------
        ; Uncrunch TI Basic program
        ;------------------------------------------------------
        bl    @tib.uncrunch.prg     ; Uncrunch TI Basic program
        ;------------------------------------------------------
        ; Prepare for exit
        ;------------------------------------------------------
        mov   @tv.sams.f000,tmp0    ; Get SAMS page number
        li    tmp1,>f000            ; Map SAMS page to >f000-ffff

        bl    @xsams.page.set       ; Set SAMS page
                                    ; \ i  tmp0  = SAMS page number
                                    ; / i  tmp1  = Memory map address
        ;------------------------------------------------------
        ; Close dialog and refresh frame buffer
        ;------------------------------------------------------
        bl    @cmdb.dialog.close    ; Close dialog

        ; Split auto-collapse (WIP S1 stage 4d/PKG-3, §16.9.3): a TI
        ; BASIC program arriving mid-split collapses the layout FIRST —
        ; special files own the full window (§6/§7; G3 refuses engagement
        ; under one). Hook placement is MEASURED, not the §16.8-recommended
        ; SET site itself: at tib.uncrunch.prg.done the dialog is still
        ; mapped (§3.2 forbids activate-class work beneath it), but this
        ; routine is the SET site's only caller path and the flow converges
        ; here — dialog closed, editor active — and the fb.refresh below
        ; then rebuilds the window CLASSIC (single view) through the
        ; unstaged geometry. Same bindirect call+return shape as the
        ; dialog.close stub two lines up.
        abs   @tv.split.mode
        jeq   tib.uncrunch.nocollapse
        bl    @split.collapse          ; bank-9 stub (registry slot 21)
tib.uncrunch.nocollapse:

        clr   @parm1                ; Goto line 1

        bl    @fb.refresh           ; Refresh frame buffer
                                    ; \ i  @parm1 = Line to start with
                                    ; /             (becomes @fb.topline)

        clr   @fb.row               ; Frame buffer line 0
        clr   @fb.column            ; Frame buffer column 0
        clr   @wyx                  ; Position VDP cursor

        bl    @fb.calc.pointer      ; Calculate position in frame buffer
                                    ; \ i   @fb.top      = Address top row in FB
                                    ; | i   @fb.topline  = Top line in FB
                                    ; | i   @fb.row      = Current row in FB
                                    ; |                  (offset 0..@fb.scrrows)
                                    ; | i   @fb.column   = Current column in FB
                                    ; | i   @fb.colsline = Columns per line FB 
                                    ; | 
                                    ; / o   @fb.current  = Updated pointer

        bl    @edb.line.getlength2  ; \ Get length current line
                                    ; | i  @fb.row        = Row in frame buffer
                                    ; / o  @fb.row.length = Length of row
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
tib.uncrunch.exit:
        .popregs 1                  ; Pop registers and return to caller


data.filename.ptr:
        data  txt.newfile,txt.tib1,txt.tib2,txt.tib3
