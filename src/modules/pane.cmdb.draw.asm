* FILE......: pane.cmdb.draw.asm
* Purpose...: Stevie Editor - Command Buffer pane

***************************************************************
* pane.cmdb.draw
* Draw content in command buffer pane
***************************************************************
* bl  @pane.cmdb.draw
*--------------------------------------------------------------
* INPUT
* @cmdb.panhead  = Pointer to string with dialog header
* @cmdb.paninfo  = Pointer to string with info message or >0000
*                  if input prompt required
* @cmdb.panhint  = Pointer to string with hint message
* @cmdb.pankeys  = Pointer to string with key shortcuts for dialog
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
pane.cmdb.draw:
        .pushregs 2                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Set SAMS pages that have dialog data
        ;-------------------------------------------------------        
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)
        ;------------------------------------------------------
        ; Command buffer header line
        ;------------------------------------------------------
        mov   @cmdb.panhead,@parm1  ; Get string to display
        li    tmp0,79
        mov   tmp0,@parm2           ; Set requested length
        li    tmp0,1
        mov   tmp0,@parm3           ; Set character to fill
        li    tmp0,rambuf
        mov   tmp0,@parm4           ; Set pointer to buffer for output string

        bl    @tv.pad.string        ; Pad string to specified length
                                    ; \ i  @parm1 = Pointer to string
                                    ; | i  @parm2 = Requested length
                                    ; | i  @parm3 = Fill character
                                    ; | i  @parm4 = Pointer to work buffer
                                    ; / o  @outparm1 = Pointer to padded string

        bl    @cpym2m               ; \
              data txt.stevie       ; |  Add Stevie banner as overlay
              data rambuf + 64      ; | 
              data 23               ; /
                                                                        
        mov   @cmdb.yxtop,@wyx      ; \
        mov   @outparm1,tmp1        ; | Display pane header (Stevie banner)
        bl    @xutst0               ; /

        bl    @vchar
              byte pane.botrow - cmdb.rows + 1 ; Y-position         \
              byte 0                           ; X-position         |   LEFT VERT BAR
              byte 6                           ; Vertical line char |
              byte cmdb.rows - 2               ; Y-repeat           /

              byte pane.botrow - cmdb.rows + 1 ; Y-position         \
              byte 1                           ; X-position         |   Clear left-over
              byte 32                          ; Vertical line char |   garbage
              byte cmdb.rows - 2               ; Y-repeat           /

              byte pane.botrow - cmdb.rows + 1 ; Y-position         \
              byte 78                          ; X-position         |   Clear left-over
              byte 32                          ; Vertical line char |   garbage
              byte cmdb.rows - 2               ; Y-repeat           /

              byte pane.botrow - cmdb.rows + 1 ; Y-position         \
              byte 79                          ; X-position         |   RIGHT VERT BAR
              byte 7                           ; Vertical line char |
              byte cmdb.rows - 2               ; Y-repeat           /
              data EOL

        bl    @hchar
              byte pane.botrow - cmdb.rows + 1,2,32,76 ; Clear header line
              byte pane.botrow-1,0,8,1                 ; Draw bottom left corner
              byte pane.botrow-1,1,10,78               ; Draw horizontal line
              byte pane.botrow-1,79,9,1                ; Draw bottom right corner
              data EOL              
        ;------------------------------------------------------
        ; Skip input prompt on menu dialogs
        ;------------------------------------------------------
        clr   @waux1                ; Default is show prompt
        mov   @cmdb.dialog,tmp0
        li    tmp1,id.dialog.fav    ; Both pickers are pure pickers -
        c     tmp0,tmp1             ; no prompt field, list empty or
        jeq   pane.cmdb.draw.noprompt ; not (owner directive)
        li    tmp1,id.dialog.hist
        c     tmp0,tmp1
        jeq   pane.cmdb.draw.noprompt
        ci    tmp0,99                  ; \ Hide prompt and no keyboard
        jle   pane.cmdb.draw.nomarkers ; | buffer input if dialog ID > 99
pane.cmdb.draw.noprompt:
        seto  @waux1                   ; /
        ;------------------------------------------------------
        ; Show menu entries (@cmdb.paninfo)
        ;------------------------------------------------------
        mov   @cmdb.paninfo,tmp1     ; Null pointer?
        jeq   pane.cmdb.draw.markers ; Yes, skip menu/info message

        mov   @cmdb.paninfo,@parm1  ; Get string to display
        li    tmp0,76
        mov   tmp0,@parm2           ; Set requested length
        li    tmp0,32
        mov   tmp0,@parm3           ; Set character to fill
        li    tmp0,rambuf
        mov   tmp0,@parm4           ; Set pointer to buffer for output string

        bl    @tv.pad.string        ; Pad string to specified length
                                    ; \ i  @parm1 = Pointer to string
                                    ; | i  @parm2 = Requested length
                                    ; | i  @parm3 = Fill character
                                    ; | i  @parm4 = Pointer to work buffer
                                    ; / o  @outparm1 = Pointer to padded string

        bl    @at
              byte pane.botrow-cmdb.rows+2,2  ; Position cursor
                                    
        mov   @outparm1,tmp1        ; \ Display menu row
        bl    @xutst0               ; /                                                                               
        ;------------------------------------------------------
        ; Show menu key markers ?
        ;------------------------------------------------------
pane.cmdb.draw.markers:
        mov   @cmdb.panmarkers,tmp0    ; Show markers?
        jeq   pane.cmdb.draw.nomarkers ; no, skip
        ;------------------------------------------------------
        ; Prepare memory for menu key markers (including color)
        ;------------------------------------------------------
        bl    @film
              data rambuf,>00,80    ; Prepare space for markers 
                                    ; \ PNT max 80 chars (70 used)
                                    ; / 

        li    tmp0,rambuf + 80      ; Target address in RAM
        mov   @tv.cmdb.color,tmp1   ; Set color
        li    tmp2,80               ; Number of bytes to fill  

        bl    @xfilm                ; Set menu color for TAT
                                    ; \ i  tmp0 = Target address
                                    ; | i  tmp1 = Word to set
                                    ; / i  tmp2 = TAT max 80 chars (76 used)

        mov   @cmdb.panmarkers,tmp0 ; Get pointer to marker positions
        li    tmp2,>1c00            ; Set Marker char in MSB
        ;------------------------------------------------------
        ; Loop over markers
        ;------------------------------------------------------
pane.cmdb.draw.marker.loop:
        movb  *tmp0+,tmp1           ; Get X position
        srl   tmp1,8                ; Right align
        ci    tmp1,>00ff            ; End of list reached?
        jeq   pane.cmdb.draw.render ; Yes, exit loop
        inc  tmp1                   ; Base 1 because of length-byte prefix
                                   
        movb  tmp2,@rambuf(tmp1)    ; Set marker char
        jmp   pane.cmdb.draw.marker.loop
                                    ; Next iteration
        ;------------------------------------------------------
        ; Render menu item markers
        ;------------------------------------------------------
pane.cmdb.draw.render:
        li    tmp1,>4C00            ; \ Decimal 76 in MSB
        movb  tmp1,@rambuf          ; / Set length byte prefix for PNT string

        bl    @putat
              byte pane.botrow-cmdb.rows+3,2   
              data rambuf           ; Render markers
                                    ; \ i  p0 = YX position
                                    ; | i  p1 = Pointer to string with markers
                                    ; /

        .ifge cmdb.rows,9
        bl    @hchar
              byte pane.botrow-cmdb.rows+4,2,32,76
              byte pane.botrow-cmdb.rows+5,2,32,76
              byte pane.botrow-cmdb.rows+6,2,32,76
              byte pane.botrow-cmdb.rows+7,2,32,76
              byte pane.botrow-cmdb.rows+9,2,32,76
              data EOL              ; Clear empty space
        .endif
        jmp   pane.cmdb.draw.hint
        ;------------------------------------------------------
        ; Remove menu item markers and clear empty space
        ;------------------------------------------------------
pane.cmdb.draw.nomarkers:
        .ifge cmdb.rows,9
        bl    @hchar
              byte pane.botrow-cmdb.rows+3,2,32,76 
              byte pane.botrow-cmdb.rows+4,2,32,76
              byte pane.botrow-cmdb.rows+5,2,32,76
              byte pane.botrow-cmdb.rows+6,2,32,76
              byte pane.botrow-cmdb.rows+7,2,32,76
              byte pane.botrow-cmdb.rows+9,2,32,76
              data EOL              ; Remove menu item markers/clear empty space
        .else 
        bl    @hchar
              byte pane.botrow-cmdb.rows+3,2,32,76 
              data EOL              ; Remove menu item markers
        .endif
        ;------------------------------------------------------
        ; Display pane hint in command buffer (botrow-2)
        ;------------------------------------------------------
pane.cmdb.draw.hint:
        mov   @cmdb.panhint,@parm2  ; Pane hint to display
        jeq   pane.cmdb.draw.hint2  ; No pane hint to display

        li    tmp0,pane.botrow - 2  ; \
        sla   tmp0,8                ; | Y=bottom row - 2
        ori   tmp0,2                ; | X=2
        mov   tmp0,@parm1           ; / Set parameter

        li    tmp0,76               ; \ Set pad length
        mov   tmp0,@parm3           ; /         

        bl    @pane.show_hintx      ; Display pane hint
                                    ; \ i  parm1 = YX position
                                    ; | i  parm2 = Pointer to string with hint
                                    ; / i  parm3 = Pad length
        ;------------------------------------------------------
        ; Display 2nd pane hint in command buffer
        ;------------------------------------------------------
pane.cmdb.draw.hint2:
        mov   @cmdb.panhint2,@parm2 ; Extra pane hint to display
        jeq   pane.cmdb.draw.keys   ; No extra pane hint to display

     .ifge cmdb.rows,9
        li    tmp0,pane.botrow - 4
     .else
        li    tmp0,pane.botrow - 3
     .endif   

        sla   tmp0,8                ; \ Y=bottom row
        ori   tmp0,2                ; | X=2        
        mov   tmp0,@parm1           ; / Set parameter
        mov   @cmdb.panhint2,@parm2 ; Extra pane hint to display

        li    tmp0,76               ; \ Set pad length
        mov   tmp0,@parm3           ; / 

        bl    @pane.show_hintx      ; Display pane hint
                                    ; \ i  parm1 = YX position
                                    ; | i  parm2 = Pointer to string with hint
                                    ; / i  parm3 = Pad length
        ;------------------------------------------------------
        ; Display keys in bottom status line
        ;------------------------------------------------------
pane.cmdb.draw.keys:
        li    tmp0,pane.botrow      ; \
        sla   tmp0,8                ; / Y=bottom row, X=0
        mov   tmp0,@parm1           ; Set parameter
        mov   @cmdb.pankeys,@parm2  ; Pane hint to display

        li    tmp0,78               ; \ Set pad length
        mov   tmp0,@parm3           ; / 

        bl    @pane.show_hintx      ; Display pane hint
                                    ; \ i  parm1 = YX position
                                    ; | i  parm2 = Pointer to string with hint
                                    ; / i  parm3 = Pad length

        bl    @pane.botline.keycolor ; Colorize key markers using cmdb.keycolors                                    
        ;------------------------------------------------------
        ; Display time & date
        ;------------------------------------------------------
pane.cmdb.draw.timedate:
        mov   @tv.clock.state,tmp0  ; \ Is clock on?
        jeq   pane.cmdb.draw.alpha  ; / No, skip clock display

        li    tmp0,>994a            ; \ Set tri-state to "skip reading clock"
        mov   tmp0,@tv.clock.state  ; / Only display

        bl    @pane.clock.time      ; Display clock time & date
                                    ; \ i  tv.clock.state = Clock on/off flag
                                    ; /
        ;------------------------------------------------------
        ; ALPHA-Lock key down?
        ;------------------------------------------------------
pane.cmdb.draw.alpha:
        coc   @wbit10,config
        jeq   pane.cmdb.draw.alpha.down
        ;------------------------------------------------------
        ; AlPHA-Lock is up
        ;------------------------------------------------------
        bl    @putat
              byte   pane.botrow,78
              data   txt.ws2

        jmp   pane.cmdb.draw.promptcmd
        ;------------------------------------------------------
        ; AlPHA-Lock is down
        ;------------------------------------------------------
pane.cmdb.draw.alpha.down:
        bl    @putat
              byte   pane.botrow,78
              data   txt.alpha.down
        ;------------------------------------------------------
        ; Command line
        ;------------------------------------------------------
pane.cmdb.draw.promptcmd:
        mov   @waux1,tmp0           ; Flag set?
        jeq   pane.cmdb.draw.cmdline ; No - draw the command line
        ;-------------------------------------------------------
        ; Pickers: blank the suppressed prompt row instead of
        ; leaving it as it was. Opening a picker from the file menu
        ; used to paint over the menu's item row with the prompt;
        ; with the field gone the stale row would stay visible.
        ; Menus (ID > 99) keep the plain skip - untouched.
        ;-------------------------------------------------------
        mov   @cmdb.dialog,tmp0
        li    tmp1,id.dialog.fav
        c     tmp0,tmp1
        jeq   pane.cmdb.draw.blankprompt
        li    tmp1,id.dialog.hist
        c     tmp0,tmp1
        jeq   pane.cmdb.draw.blankprompt
        jmp   pane.cmdb.draw.exit
pane.cmdb.draw.blankprompt:
        ; Build a 76-space PNT row in rambuf - the marker-row film+prefix
        ; idiom above - and paint it over the row with xutst0, the header
        ; row's primitive. No SAMS-mapped label reads here: everything is
        ; CPU RAM and VDP, like the rest of this routine.
        bl    @film
              data rambuf,32,77     ; Prefix slot + 76 spaces
        li    tmp1,>4C00            ; \ Decimal 76 in MSB
        movb  tmp1,@rambuf          ; / Set length byte prefix for PNT string
        dect  stack
        mov   @wyx,*stack           ; Save - xutst0 rides @wyx
        mov   @cmdb.yxprompt,@wyx   ; The hidden prompt row
        li    tmp1,rambuf
        bl    @xutst0               ; Spaces over any leftover
        mov   *stack+,@wyx          ; Restore the caller's cursor position
        jmp   pane.cmdb.draw.exit
pane.cmdb.draw.cmdline:
        bl    @cmdb.refresh_prompt  ; Refresh command line
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)        
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
pane.cmdb.draw.exit:
        .popregs 2                  ; Pop registers and return to caller
