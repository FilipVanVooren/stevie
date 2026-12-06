* FILE......: cfg.line.asm
* Purpose...: Work line used while reading/writing the settings file

***************************************************************
* cfg.line.clear - Reset the work line
***************************************************************
* bl  @cfg.line.clear
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @cfg.linelen = 0
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
cfg.line.clear:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Reset length of work line
        ;------------------------------------------------------
        clr   @cfg.linelen          ; The line is empty
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.line.clear.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.line.setlen - Truncate the work line at the scan pointer
***************************************************************
* bl  @cfg.line.setlen
*--------------------------------------------------------------
* INPUT
* tmp1 = Pointer to first character that must be dropped
*--------------------------------------------------------------
* OUTPUT
* @cfg.linelen = Number of characters kept
* tmp1         = Replaced by the length of the work line
*--------------------------------------------------------------
* Register usage
* tmp3
********|*****|*********************|**************************
cfg.line.setlen:
        ;------------------------------------------------------
        ; Calculate the number of characters to keep
        ;------------------------------------------------------
        li    tmp3,cfg.line         ; \ Calculate number of characters
        neg   tmp3                  ; | TMP3 = -cfg.line
        a     tmp3,tmp1             ; / TMP1 = length of the work line
        mov   tmp1,@cfg.linelen     ; Save length of the work line
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.line.setlen.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.line.pad - Pad the work line to the remark column
***************************************************************
* bl  @cfg.line.pad
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @cfg.linelen = at least cfg.rem.width characters
*--------------------------------------------------------------
* Register usage
* tmp1,tmp2; R11 is saved on the stack (cfg.line.put is called with BL)
*--------------------------------------------------------------
* Remarks
* A work line that already reaches the column keeps its length,
* so a long value pushes the remark to the right.
********|*****|*********************|**************************
cfg.line.pad:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Number of blanks needed to reach the column
        ;------------------------------------------------------
        mov   @cfg.linelen,tmp2     ; Characters in the work line
        ci    tmp2,cfg.rem.width    ; Does it reach the remark column?
        jhe   cfg.line.pad.exit     ; Yes, the remark starts right away

        neg   tmp2                  ; \ Blanks left to fill
        ai    tmp2,cfg.rem.width    ; /

        li    tmp1,cfg.text.pad     ; Padding blanks
        bl    @cfg.line.put         ; Append them to the work line
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.line.pad.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.line.put - Append characters to the work line
***************************************************************
* bl  @cfg.line.put
*--------------------------------------------------------------
* INPUT
* tmp1 = Pointer to characters (no length prefix)
* tmp2 = Number of characters to append
*--------------------------------------------------------------
* OUTPUT
* @cfg.linelen = New length of the work line
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Characters that don't fit in 80 columns are dropped.
********|*****|*********************|**************************
cfg.line.put:
        ;------------------------------------------------------
        ; Prepare for copying
        ;------------------------------------------------------
        li    tmp0,cfg.line         ; Start of work line
        a     @cfg.linelen,tmp0     ; Append here
        li    tmp3,cfg.line         ; \ Maximum destination address
        ai    tmp3,cfg.line.max     ; / (80 characters)
        ;------------------------------------------------------
        ; Copy characters until the work line is full
        ;------------------------------------------------------
cfg.line.put.loop:
        ci    tmp2,0                ; All characters copied?
        jeq   cfg.line.put.done     ; Yes, update the length
        c     tmp0,tmp3             ; Work line full?
        jhe   cfg.line.put.done     ; Yes, drop the remaining characters
        movb  *tmp1+,*tmp0          ; Copy character
        inc   tmp0                  ; Next destination
        dec   tmp2                  ; One character less to copy
        jmp   cfg.line.put.loop     ; Next character
        ;------------------------------------------------------
        ; Update length of work line
        ;------------------------------------------------------
cfg.line.put.done:
        li    tmp1,cfg.line         ; \ Calculate number of characters
        neg   tmp1                  ; | TMP1 = -cfg.line
        a     tmp1,tmp0             ; / TMP0 = length of work line
        mov   tmp0,@cfg.linelen     ; Save length
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.line.put.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.line.puts - Append a string to the work line
***************************************************************
* bl  @cfg.line.puts
*--------------------------------------------------------------
* INPUT
* tmp1 = Pointer to length-prefixed string (>0000 skips append)
*--------------------------------------------------------------
* OUTPUT
* @cfg.linelen = New length of the work line
*--------------------------------------------------------------
* Register usage
* none; R11 is saved on the stack (cfg.line.put is called with BL)
********|*****|*********************|**************************
cfg.line.puts:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Check string pointer
        ;------------------------------------------------------
        ci    tmp1,0                ; String provided?
        jeq   cfg.line.puts.exit    ; No, nothing to append
        ;------------------------------------------------------
        ; Append the characters of the string
        ;------------------------------------------------------
        movb  *tmp1+,tmp2           ; Get length of string (MSB); MOVB steps by one
        srl   tmp2,8                ; so TMP1 points at the first character
        bl    @cfg.line.put         ; Append the characters
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.line.puts.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.line.putnum - Append an unsigned number to the work line
***************************************************************
* bl  @cfg.line.putnum
*--------------------------------------------------------------
* INPUT
* @parm1 = 16 bit unsigned number to append
*--------------------------------------------------------------
* OUTPUT
* @cfg.linelen = New length of the work line
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2; R11 is saved on the stack (MKNUM is called with BL)
********|*****|*********************|**************************
cfg.line.putnum:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Convert number into a 5 character work buffer
        ;------------------------------------------------------
        andi  config,>7fff          ; Do not print the number
        bl    @mknum
              data parm1            ; \ i  p0 = Pointer to number
              data cfg.numbuf       ; | i  p1 = Work buffer (5 bytes)
              byte  48              ; | i  p2H= ASCII offset
              byte  32              ; / i  p2L= Fill character
        ;------------------------------------------------------
        ; Skip the leading fill characters
        ;------------------------------------------------------
        li    tmp1,cfg.numbuf       ; First character of work buffer
        li    tmp2,5                ; Maximum number of digits
cfg.line.putnum.scan:
        clr   tmp0                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp0            ; Get character
        ci    tmp0,cfg.ch.space     ; Fill character?
        jne   cfg.line.putnum.put   ; No, this is the first digit
        inc   tmp1                  ; Next character
        dec   tmp2                  ; One digit less
        jne   cfg.line.putnum.scan  ; Continue scanning
        ;------------------------------------------------------
        ; Append the digits
        ;------------------------------------------------------
cfg.line.putnum.put:
        bl    @cfg.line.put         ; Append the digits
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.line.putnum.exit:
        .popregs 0                  ; Pop registers and return to caller
