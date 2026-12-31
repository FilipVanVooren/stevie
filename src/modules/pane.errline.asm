* FILE......: pane.errline.asm
* Purpose...: Utilities for the message pane (error + info)
*
* The pane is the fixed 3-row region above the status line (@tv.error.rows).
* Row 1 (pane.botrow-3) carries a title-bar header drawn with the dialog
* chrome glyphs - the >01 single-line run plus the >04/>01/' Title ' prefix
* the dialog headers (txt.head.* in data.dialogs.asm) use; the message itself
* renders on row 2 (pane.botrow-2) padded to 160 cells, so rows 2-3 are fully
* painted and the frame buffer below never moves beyond the pane's usual
* fb.calc.scrrows shrink.
*
* Pane type (@tv.pane.type, armed by the error.display / info.display
* entries): 0 = error pane - hardcoded white on dark red (>00f6), as always;
* 1 = info pane - the theme's standard colour (@tv.cmdb.color, the same scheme
* variable the CMDB/dialog body renders with), so the pane follows the active
* color scheme. errpane.init (resident; boot + every pane.errline.hide) resets
* the type to the error default, and every dialog/block route that can follow
* an info render hides the pane first - a direct pane.errline.show caller
* therefore always sees the default unless an info.display call armed it.
* The renderer moved from ceiling-bound bank 4 to bank 6 with error.display
* (rebalancing playbook, docs/devs/function-bank-overview.md); bank 6 homes
* vdp.colors.line, so the colour pass stays local.

***************************************************************
* pane.errline.drawcolor
* Draw color on rows in error pane
***************************************************************
* bl @pane.errline.drawcolor
*--------------------------------------------------------------
* INPUT
* @tv.error.rows = Number of rows in error pane
* @parm1         = Color combination
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Notes
********|*****|*********************|**************************
pane.errline.drawcolor:
        .pushregs 2                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Determine 1st row in error pane
        ;-------------------------------------------------------
        li    tmp0,pane.botrow      ; Get rows on screen
        mov   tmp0,tmp1             ; \ Get first row in error pane
        s     @tv.error.rows,tmp1   ; /    
        ;-------------------------------------------------------
        ; Dump colors for row
        ;-------------------------------------------------------
pane.errline.drawcolor.loop:
        mov   tmp1,@parm2           ; Row on physical screen

        bl    @vdp.colors.line      ; Load color combination for line
                                    ; \ i  @parm1 = Color combination
                                    ; / i  @parm2 = Row on physical screen

        inc   tmp1                  ; Next row
        c     tmp1,tmp0             ; Last row reached?
        jlt   pane.errline.drawcolor.loop
                                    ; Not yet, next iteration
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
pane.errline.drawcolor.exit:
        .popregs 2                  ; Pop registers and return to caller        


***************************************************************
* pane.errline.show
* Show message pane (error or info per @tv.pane.type)
***************************************************************
* bl @pane.errline.show
*--------------------------------------------------------------
* INPUT
* @tv.error.msg = Error message to display
* @tv.pane.type = 0 error (red) / 1 info (theme colour)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Notes
********|*****|*********************|**************************
pane.errline.show:
        .pushregs 1                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Draw color on rows in the pane
        ;------------------------------------------------------
        mov   @tv.pane.type,tmp0    ; Info pane or error pane?
        jeq   pane.errline.show.red ; Error: the classic red
        mov   @tv.cmdb.color,tmp1   ; Info: theme standard colour
        jmp   pane.errline.show.color
pane.errline.show.red:
        li    tmp1,>00f6            ; White on dark red
pane.errline.show.color:
        mov   tmp1,@parm1

        bl    @pane.errline.drawcolor
                                    ; Draw color on rows in the pane
                                    ; \ i  @tv.error.rows = Number of rows
                                    ; / i  @parm1         = Color combination
        ;------------------------------------------------------
        ; Header row: paint the dialog-chrome single-line glyph (>01,
        ; patterns.box "single line") across the row, then overlay the
        ; type-specific title literal on top - the same fill-then-title
        ; mechanism the dialog title bars render with (the txt.head.*
        ; strings carry the >04 >01 ' Title ' prefix and the CMDB drawer
        ; pads its header with fill char >01). Decoration is symmetric by
        ; construction: corner + line glyphs lead, line-glyph run trails -
        ; no ASCII dashes anywhere (owner directive: the header must read
        ; as the normal horizontal line the dialogs use).
        ;------------------------------------------------------
        bl    @hchar
              byte pane.botrow-3,0,>01,80 ; Single-line glyph fill, cols 0..79
              data EOL
        mov   @tv.pane.type,tmp0
        jeq   pane.errline.show.hdr.error
        bl    @putat
              byte pane.botrow-3,0
              data txt.pane.header.info
        jmp   pane.errline.show.hdr.done
pane.errline.show.hdr.error:
        bl    @putat
              byte pane.botrow-3,0
              data txt.pane.header.error
pane.errline.show.hdr.done:
        ;------------------------------------------------------
        ; Pad the message up to 160 characters - rows 2-3 of the pane,
        ; directly under the header (was 240 over all three rows before
        ; the header row existed)
        ;------------------------------------------------------
        li    tmp0,tv.error.msg
        mov   tmp0,@parm1           ; Get pointer to string

        li    tmp0,160
        mov   tmp0,@parm2           ; Set requested length

        li    tmp0,32
        mov   tmp0,@parm3           ; Set character to fill

        li    tmp0,rambuf
        mov   tmp0,@parm4           ; Set pointer to buffer for output string

        bl    @tv.pad.string        ; Pad string to specified length
                                    ; \ i  @parm1 = Pointer to string
                                    ; | i  @parm2 = Requested length
                                    ; | i  @parm3 = Fill character
                                    ; | i  @parm4 = Pointer to buffer with
                                    ; /             output string
        ;------------------------------------------------------
        ; Show message
        ;------------------------------------------------------
        bl    @at
              byte pane.botrow-2,0  ; Set cursor (message row, under the header)

        mov   @outparm1,tmp1        ; \ Display message
        bl    @xutst0               ; /

        bl    @fb.calc.scrrows      ; Calculate number of rows
                                    ; \ i  @tv.ruler.visible = Ruler visible
                                    ; | i  @edb.special.file = Special file flag
                                    ; / i  @tv.error.visible = Error visible

        seto  @tv.error.visible     ; Message pane is visible
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
pane.errline.show.exit:
        .popregs 1                 ; Pop registers and return to caller

***************************************************************
* Message-pane header literals - the module's own data in the
* renderer's bank, in the dialog-header string format used by the
* txt.head.* family in data.dialogs.asm: a length byte counting
* the >04 (top-left corner) and >01 (single line) prefix glyphs,
* then ' Title ' with flanking spaces. The renderer's >01 glyph
* fill pads the row behind them; the drawer overlays nothing else.
***************************************************************
txt.pane.header.info   byte 16,4,1
                       text ' Info message '
                       even
txt.pane.header.error  byte 17,4,1
                       text ' Error message '
                       even

***************************************************************
* pane.errline.hide
* Hide error line
***************************************************************
* bl @pane.errline.hide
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
* Hiding the error line passes pane focus to frame buffer.
********|*****|*********************|**************************
pane.errline.hide:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Get color combination
        ;------------------------------------------------------
        bl    @errpane.init         ; Clear error line string in RAM        
        mov   @cmdb.visible,tmp0
        jeq   pane.errline.hide.fbcolor
        ;------------------------------------------------------
        ; CMDB pane color
        ;------------------------------------------------------
        mov   @tv.cmdb.hcolor,tmp0  ; Get colors of CMDB header line
        jmp   !
        ;------------------------------------------------------
        ; Frame buffer color
        ;------------------------------------------------------
pane.errline.hide.fbcolor:
        mov   @tv.color,tmp0        ; Get colors
        srl   tmp0,8                ; Get rid of status line colors
        ;------------------------------------------------------
        ; Dump colors
        ;------------------------------------------------------      
!       mov   tmp0,@parm1           ; set foreground/background color        

        bl    @pane.errline.drawcolor
                                    ; Draw color on rows in error pane
                                    ; \ i  @tv.error.rows = Number of rows
                                    ; / i  @parm1         = Color combination

        clr   @tv.error.visible     ; Error line no longer visible

        bl    @fb.calc.scrrows      ; Calculate number of rows 
                                    ; \ i  @tv.ruler.visible = Ruler visible
                                    ; | i  @edb.special.file = Special file flag
                                    ; / i  @tv.error.visible = Error visible
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
pane.errline.hide.exit:
        .popregs 0                  ; Pop registers and return to caller                
