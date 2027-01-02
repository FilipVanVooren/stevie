* FILE......: pane.topline.asm
* Purpose...: Pane "status top line"

***************************************************************
* pane.topline
* Draw top line
***************************************************************
* bl  @pane.topline
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
pane.topline:
        .pushregs 0                 ; Push return address and registers on stack
        dect  stack        
        mov   @wyx,*stack           ; Push cursor position
        ;------------------------------------------------------
        ; Split gate (WIP-split-view S1 stage 3): while the stacked
        ; split is engaged AND no command overlay owns the screen, row
        ; 0 belongs to pane A's identity strip — hand the redraw to
        ; the bank-9 strip task instead of painting the single-view
        ; identity line over it. MEASURED need: an ungated top-line
        ; pass ran after engage's events and clobbered the strip's
        ; '(here)' zone. FRAME-WRAP per the stage-3 hop law (r11
        ; preserved across the jump). Mode=0 and dialog-up frames keep
        ; the original path byte-for-byte; the Find:-message role
        ; rides the strips' absence as interim (S2 scope, §16.3).
        ;------------------------------------------------------
        abs   @tv.split.mode
        jeq   pane.topline.normal
        abs   @cmdb.visible         ; overlay up? (>ffff yes / 0 no)
        jne   pane.topline.normal
        dect  stack
        mov   r11,*stack            ; Preserve r11 across the hop
        bl    @rom.farjump          ; Trampoline jump to bank 9
              data bank9.rom,vec.20,bankid  ; split.strip.task
        mov   *stack+,r11           ; Restore the frame value
        b     @pane.topline.exit    ; wyx restore + return like any path
        ; (B carries the distance — the exit sits past the conditional-
        ; branch range; panel "range relay" rule)
pane.topline.normal:
        ;------------------------------------------------------
        ; Any search matches
        ;------------------------------------------------------
        abs   @edb.srch.matches     ; Do we have any search matches?
        jeq   pane.topline.file     ; No search matches, show current file
        ;------------------------------------------------------
        ; Show search string
        ;------------------------------------------------------
        bl    @putat
              byte 0,0
              data txt.find         ; Show find message

        bl    @at
              byte 0,6              ; y=0, x=6

        li    tmp0,edb.srch.str     ; Get pointer to search string
        mov   tmp0,@parm1           ; Show search string
        li    tmp0,44               ; Set PAD length        
        jmp   pane.topline.padstr
        ;------------------------------------------------------
        ; Show current file
        ;------------------------------------------------------ 
pane.topline.file:
        ;------------------------------------------------------
        ; Slot tag "#N" in the leading 3-column field (M2.1,
        ; Q10): "#1 " / "#10" - the filename starts at column 3.
        ; The driver no-ops in search-message mode, so the file
        ; branch needs no mode branch of its own (bank 4 head-
        ; room; see edb.file.slottag.asm).
        ;------------------------------------------------------
        bl    @edb.file.slottag

        mov   @edb.filename.ptr,@parm1
                                    ; Get string to display
        bl    @at
              byte 0,3              ; y=0, x=3

        li    tmp0,49               ; Set PAD length - columns 3..51. It
                                    ; used to be 50 (reach col 52), which
                                    ; wrote over the FIRST character of
                                    ; every overlay message parked at the
                                    ; shared column 52 (completion banner,
                                    ; M1/M2 markers, lock notices) on the
                                    ; next status redraw - the "oad
                                    ; completed" artifact (WIP §26). The
                                    ; search branch below stops at col 49
                                    ; already; this restores parity.              
        ;------------------------------------------------------
        ; Show padded string
        ;------------------------------------------------------
pane.topline.padstr:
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
                                    ; |             output string        
                                    ; / o  @outparm1 = Padded string
      
        mov   @outparm1,tmp1        ; \ Display padded filename
        bl    @xutst0               ; /        
        ;------------------------------------------------------
        ; Check if M1/M2 markers need to be shown
        ;------------------------------------------------------
pane.topline.showmarkers:        
        mov   @edb.block.m1,tmp0      ; \  
        ci    tmp0,>ffff              ; | Skip early if M1 unset (>ffff)
        jeq   pane.topline.searchhits ; /

        mov   @tv.task.oneshot,tmp0   ; \
        ci    tmp0,pane.topline.oneshot.clearmsg
                                      ; | Skip early if overlay message visible
        jeq   pane.topline.searchhits ; / 
        ;------------------------------------------------------
        ; Show M1 marker
        ;------------------------------------------------------
        bl    @putat
              byte 0,52
              data txt.m1           ; Show M1 marker message

        mov   @edb.block.m1,@parm1
        bl    @tv.uint16.unpack     ; Unpack 16 bit unsigned integer to string
                                    ; \ i @parm1           = uint16
                                    ; / o @uint16.unpacked = Output string

        li    tmp0,>0500
        movb  tmp0,@uint16.unpacked ; Set string length to 5 (padding)

        bl    @putat
              byte 0,55
              data uint16.unpacked  ; Show M1 value
        ;------------------------------------------------------
        ; Show M2 marker
        ;------------------------------------------------------
        mov   @edb.block.m2,tmp0      ; \  
        ci    tmp0,>ffff              ; | Skip early if M2 unset (>ffff)
        jeq   pane.topline.searchhits ; /

        bl    @putat
              byte 0,61
              data txt.m2           ; Show M2 marker message

        mov   @edb.block.m2,@parm1
        bl    @tv.uint16.unpack     ; Unpack 16 bit unsigned integer to string
                                    ; \ i @parm1           = uint16
                                    ; / o @uint16.unpacked = Output string

        li    tmp0,>0500
        movb  tmp0,@uint16.unpacked ; Set string length to 5 (padding)

        bl    @putat
              byte 0,64
              data uint16.unpacked  ; Show M2 value
        ;------------------------------------------------------
        ; Show search hits counter
        ;------------------------------------------------------
pane.topline.searchhits:
        abs   @edb.srch.matches     ; Any search hits?
        jeq   pane.topline.total    ; No, skip to next display element
        ;------------------------------------------------------
        ; Add current hit number
        ;------------------------------------------------------
        bl    @film                 
              data rambuf,>00,18    ; Clear ram buffer 

        mov   @edb.srch.curmatch,@waux1 
                                    ; \ Turn matches into base 1
        inc   @waux1                ; / 

        andi  config,>7fff          ; Do not print number
                                    ; (Reset bit 0 in config register)

        bl    @mknum                ; Convert unsigned number to string
              data waux1            ; \ i  p1    = Source
              data rambuf           ; | i  p2    = Destination
              byte 48               ; | i  p3MSB = ASCII offset
              byte 32               ; / i  p3LSB = Padding character 
        ;------------------------------------------------------
        ; Add total hits
        ;------------------------------------------------------
        bl    @mknum                ; Convert unsigned number to string
              data edb.srch.matches ; \ i  p1    = Source
              data rambuf + 12      ; | i  p2    = Destination
              byte 48               ; | i  p3MSB = ASCII offset
              byte 32               ; / i  p3LSB = Padding character

        bl    @trimnum              ; Trim number to the left
              data rambuf+12,rambuf+5,32

        li    tmp0,>2f00            ; \ MSB = ASCII 47 (hex 2f) slash character
        movb  tmp0,@rambuf + 5      ; | Overwrite length-byte prefix in 
                                    ; / trimmed number with slash              
        ;------------------------------------------------------
        ; Display current hit/total hits
        ;------------------------------------------------------
        li    tmp0,>0a00            ; \
        movb  tmp0,@rambuf          ; / Set length prefix byte

        bl    @putat
              byte 0,70
              data rambuf           ; Display string

        jmp   pane.topline.exit
        ;------------------------------------------------------
        ; Display total number of lines in file
        ;------------------------------------------------------
pane.topline.total:
        bl    @hchar
              byte 0,68,32,6
              data EOL              ; Remove any junk characters

        mov   @edb.lines,@waux1     ; Get total lines

        bl    @putnum
              byte 0,74             ; YX
              data waux1,rambuf     ; Display total lines
              byte 48
              byte 32        
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
pane.topline.exit:
        mov   *stack+,@wyx          ; Pop cursor position
        .popregs 0                  ; Pop registers and return to caller        

txt.find stri  'Find: '             ; Find message
