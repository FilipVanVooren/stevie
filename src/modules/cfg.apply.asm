* FILE......: cfg.apply.asm
* Purpose...: Parse a line of the settings file and apply the option

*--------------------------------------------------------------
* Early exit of cfg.line.parse, which follows below. A relative
* branch reaches about 256 bytes, so the checks at the start of
* that routine need an exit point right above it.
********|*****|*********************|**************************
cfg.line.parse.exit.early:
        .popregs 4                  ; Pop registers and return to caller

***************************************************************
* cfg.line.parse - Apply one line of the settings file
***************************************************************
* bl  @cfg.line.parse
*--------------------------------------------------------------
* INPUT
* @cfg.line    = Line read from the settings file (uppercased)
* @cfg.linelen = Number of characters in the line
*--------------------------------------------------------------
* OUTPUT
* none; the value is stored in the variable of the table entry
*--------------------------------------------------------------
* Register usage
* none; tmp0-tmp4 are saved on the stack
*--------------------------------------------------------------
* Remarks
* Format of a line is "KEY = VALUE" where a hash sign starts a
* remark. Blank lines, unknown keys and invalid values are
* silently ignored so a hand-edited file never blocks the editor.
*
* The cfg.apply.* routines are part of this routine (they return
* the stack frame allocated here) and they follow it directly:
* the dispatch below reaches them with a relative branch.
********|*****|*********************|**************************
cfg.line.parse:
        .pushregs 4                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Drop everything from the first hash sign onwards
        ;------------------------------------------------------
        li    tmp1,cfg.line         ; Scan pointer
        mov   tmp1,tmp0             ; \ End of the line
        a     @cfg.linelen,tmp0     ; /
cfg.line.parse.rem:
        c     tmp1,tmp0             ; End of line reached?
        jhe   cfg.line.parse.trim   ; No hash sign on this line
        clr   tmp2                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp2            ; Get character
        ci    tmp2,cfg.ch.hash      ; Hash sign?
        jeq   cfg.line.parse.cut    ; Yes, drop the remainder of the line
        inc   tmp1                  ; Next character
        jmp   cfg.line.parse.rem    ; Continue scanning
cfg.line.parse.cut:
        bl    @cfg.line.setlen      ; Truncate the line at the scan pointer
        ;------------------------------------------------------
        ; Trim the trailing blanks of the line
        ;------------------------------------------------------
cfg.line.parse.trim:
        mov   @cfg.linelen,tmp2     ; Number of characters in the line
        li    tmp1,cfg.line         ; \ Pointer to the last character
        a     tmp2,tmp1             ; /
        ai    tmp1,-1               ;
cfg.line.parse.trim.loop:
        ci    tmp2,0                ; Empty line?
        jeq   cfg.line.parse.exit.early
                                    ; Yes, nothing to parse
        clr   tmp3                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp3            ; Get last character
        ci    tmp3,cfg.ch.space     ; Blank?
        jne   cfg.line.parse.split  ; No, the line is trimmed
        dec   tmp2                  ; Drop the blank
        mov   tmp2,@cfg.linelen     ; Save new length of the line
        ai    tmp1,-1               ; Previous character
        jmp   cfg.line.parse.trim.loop
        ;------------------------------------------------------
        ; Look for the separator between key and value
        ;------------------------------------------------------
cfg.line.parse.split:
        li    tmp1,cfg.line         ; Scan pointer
        mov   tmp1,tmp0             ; \ End of the line
        a     @cfg.linelen,tmp0     ; /
cfg.line.parse.scan:
        c     tmp1,tmp0             ; End of line reached?
        jhe   cfg.line.parse.exit.early
                                    ; Yes, no separator on this line
        clr   tmp2                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp2            ; Get character
        ci    tmp2,cfg.ch.equal     ; Separator?
        jeq   cfg.line.parse.key    ; Yes, split the line here
        inc   tmp1                  ; Next character
        jmp   cfg.line.parse.scan   ; Continue scanning
        ;------------------------------------------------------
        ; The key is everything before the separator
        ;------------------------------------------------------
cfg.line.parse.key:
        mov   tmp1,@cfg.sep.ptr     ; Remember the position of the separator

        li    tmp0,cfg.line         ; Pointer to the start of the line
cfg.line.parse.key.skip:
        c     tmp0,tmp1             ; Separator reached without a key?
        jhe   cfg.line.parse.exit.early
                                    ; Yes, a line like "= ON" has no key
        clr   tmp2                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp0,tmp2            ; Get character
        ci    tmp2,cfg.ch.space     ; Blank?
        jne   cfg.line.parse.key.len
                                    ; No, an indented key starts here
        inc   tmp0                  ; Next character
        jmp   cfg.line.parse.key.skip
cfg.line.parse.key.len:
        mov   tmp0,@cfg.key.ptr     ; Save pointer to the first character
        mov   tmp0,tmp2             ; \ Length of the key = separator - first
        neg   tmp2                  ; | (the work line keeps its full length,
        a     tmp1,tmp2             ; /  the value starts after the separator)

        ai    tmp1,-1               ; Pointer to the last character of the key
        mov   tmp1,tmp0             ; Trim trailing blanks from here
cfg.line.parse.key.trim:
        ci    tmp2,0                ; Empty key?
        jeq   cfg.line.parse.exit.early
                                    ; Yes, ignore the line
        clr   tmp3                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp0,tmp3            ; Get last character of the key
        ci    tmp3,cfg.ch.space     ; Blank?
        jne   cfg.line.parse.value  ; No, the key is trimmed
        dec   tmp2                  ; Drop the blank
        ai    tmp0,-1               ; Previous character
        jmp   cfg.line.parse.key.trim
        ;------------------------------------------------------
        ; The value is everything after the separator
        ;------------------------------------------------------
cfg.line.parse.value:
        mov   tmp2,@cfg.keylen      ; Save length of the trimmed key

        mov   @cfg.sep.ptr,tmp1     ; Pointer to the separator
        inc   tmp1                  ; First character after the separator
        li    tmp0,cfg.line         ; \ End of the line
        a     @cfg.linelen,tmp0     ; /
        neg   tmp1                  ; TMP1 = - start of the value
        a     tmp1,tmp0             ; TMP0 = number of characters in the value

        mov   @cfg.sep.ptr,tmp1     ; Pointer to the separator again
        inc   tmp1                  ; First character after the separator
        mov   tmp1,@cfg.val.ptr     ; Save pointer to the value
        mov   tmp0,@cfg.vallen      ; Save length of the value
        ;------------------------------------------------------
        ; Skip the leading blanks of the value
        ;------------------------------------------------------
        mov   @cfg.val.ptr,tmp1     ; Scan pointer
        mov   @cfg.vallen,tmp2      ; Number of characters
cfg.line.parse.value.skip:
        ci    tmp2,0                ; Empty value?
        jeq   cfg.line.parse.value.done
        clr   tmp3                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp3            ; Get character
        ci    tmp3,cfg.ch.space     ; Blank?
        jne   cfg.line.parse.value.done
        inc   tmp1                  ; Next character
        dec   tmp2                  ; One character less
        jmp   cfg.line.parse.value.skip
cfg.line.parse.value.done:
        mov   tmp1,@cfg.val.ptr     ; Save pointer to the trimmed value
        mov   tmp2,@cfg.vallen      ; Save length of the trimmed value
        ;------------------------------------------------------
        ; Look up the key in the settings table
        ;------------------------------------------------------
cfg.line.parse.match:
        li    tmp4,cfg.settings     ; Pointer to current entry
cfg.line.parse.next:
        mov   *tmp4,tmp3            ; Pointer to key name of the entry
        ci    tmp3,eol              ; End of table reached?
        jeq   cfg.line.parse.exit   ; Yes, unknown option - ignore the line

        mov   tmp4,@cfg.entry       ; Remember the entry being compared
        ai    tmp4,2                ; Skip pointer to key name

        mov   tmp3,tmp1             ; Pointer to key name
        movb  *tmp1+,tmp2           ; Length of the key name (MSB), MOVB steps
        srl   tmp2,8                ; by one so TMP1 holds the first character
        c     tmp2,@cfg.keylen      ; Same length as the key read?
        jne   cfg.line.parse.skip   ; No, compare the next entry

        mov   @cfg.key.ptr,tmp0     ; Pointer to the key that was read
cfg.line.parse.compare:
        ci    tmp2,0                ; All characters compared?
        jeq   cfg.line.parse.apply  ; Yes, this is the option to set
        movb  *tmp1+,tmp3           ; Character of the key name
        cb    tmp3,*tmp0            ; Same character as the one read?
        jne   cfg.line.parse.skip   ; No, compare the next entry
        inc   tmp0                  ; Next character
        dec   tmp2                  ; One character less to compare
        jmp   cfg.line.parse.compare
cfg.line.parse.skip:
        ai    tmp4,cfg.entry.size-2 ; Skip the remainder of the entry
        jmp   cfg.line.parse.next   ; Compare the next entry
        ;------------------------------------------------------
        ; Split the entry and apply the value
        ;------------------------------------------------------
cfg.line.parse.apply:
        mov   @cfg.entry,tmp0       ; Pointer to the matching entry
        ai    tmp0,2                ; Skip pointer to key name
        mov   *tmp0+,@cfg.var.ptr   ; Address of the option variable
        mov   *tmp0+,@cfg.kind      ; Kind of value
        mov   *tmp0,@cfg.entry.max  ; Maximum number (0 = no range check)

        mov   @cfg.kind,tmp1        ; Get kind of value
        ci    tmp1,cfg.kind.flag
        jeq   cfg.apply.flag        ; Flag with values ON/OFF
        ci    tmp1,cfg.kind.number
        jeq   cfg.apply.number      ; Unsigned decimal number
        ci    tmp1,cfg.kind.string
        jeq   cfg.apply.string      ; Device and filename
        jmp   cfg.apply.lineterm    ; Line termination mode + character
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.line.parse.exit:
        .popregs 4                  ; Pop registers and return to caller

***************************************************************
* cfg.apply.flag - Set a flag from ON, OFF, 1 or 0
***************************************************************
* jmp from cfg.line.parse (returns the frame of that routine)
*--------------------------------------------------------------
* INPUT
* @cfg.var.ptr = Address of the flag
* @cfg.val.ptr / @cfg.vallen = Value read from the file
*--------------------------------------------------------------
* OUTPUT
* none; unknown values keep the current setting
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
********|*****|*********************|**************************
cfg.apply.flag:
        ;------------------------------------------------------
        ; Check for "ON"
        ;------------------------------------------------------
        li    tmp1,cfg.txt.on       ; Expected value
        bl    @cfg.value.match      ; Compare the value read
        ci    tmp0,0                ; Matched?
        jeq   cfg.apply.flag.one    ; No, check for "1"
        seto  tmp2                  ; Turn the flag on
        jmp   cfg.apply.store       ; Store the new value
        ;------------------------------------------------------
        ; Check for "1"
        ;------------------------------------------------------
cfg.apply.flag.one:
        li    tmp1,cfg.txt.one      ; Expected value
        bl    @cfg.value.match      ; Compare the value read
        ci    tmp0,0                ; Matched?
        jeq   cfg.apply.flag.off    ; No, check for "OFF"
        seto  tmp2                  ; Turn the flag on
        jmp   cfg.apply.store       ; Store the new value
        ;------------------------------------------------------
        ; Check for "OFF"
        ;------------------------------------------------------
cfg.apply.flag.off:
        li    tmp1,cfg.txt.off      ; Expected value
        bl    @cfg.value.match      ; Compare the value read
        ci    tmp0,0                ; Matched?
        jeq   cfg.apply.flag.zero   ; No, check for "0"
        clr   tmp2                  ; Turn the flag off
        jmp   cfg.apply.store       ; Store the new value
        ;------------------------------------------------------
        ; Check for "0"
        ;------------------------------------------------------
cfg.apply.flag.zero:
        li    tmp1,cfg.txt.zero     ; Expected value
        bl    @cfg.value.match      ; Compare the value read
        ci    tmp0,0                ; Matched?
        jeq   cfg.apply.exit        ; No, keep the current setting
        clr   tmp2                  ; Turn the flag off
        jmp   cfg.apply.store       ; Store the new value

***************************************************************
* cfg.apply.number - Set an option to a decimal number
***************************************************************
* jmp from cfg.line.parse (returns the frame of that routine)
*--------------------------------------------------------------
* INPUT
* @cfg.var.ptr   = Address of the variable
* @cfg.entry.max = Maximum value (0 = no range check)
*--------------------------------------------------------------
* OUTPUT
* none; values out of range keep the current setting
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
********|*****|*********************|**************************
cfg.apply.number:
        bl    @cfg.parse.number     ; Convert the value into a number
        ci    tmp2,0                ; Valid decimal number?
        jeq   cfg.apply.exit        ; No, keep the current setting

        mov   tmp1,tmp2             ; Get the number
        mov   @cfg.entry.max,tmp3   ; Get the maximum value
        ci    tmp3,0                ; Range check requested?
        jeq   cfg.apply.store       ; No, accept the number

        ci    tmp2,1                ; Below one?
        jlt   cfg.apply.exit        ; Yes, keep the current setting
        c     tmp2,tmp3             ; Above the maximum?
        jgt   cfg.apply.exit        ; Yes, keep the current setting
        jmp   cfg.apply.store       ; Store the new value

***************************************************************
* cfg.apply.string - Set an option to a device and filename
***************************************************************
* jmp from cfg.line.parse (returns the frame of that routine)
*--------------------------------------------------------------
* INPUT
* @cfg.var.ptr = Address of the length-prefixed string
*--------------------------------------------------------------
* OUTPUT
* none; an empty value keeps the current setting
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
cfg.apply.string:
        ;------------------------------------------------------
        ; Determine length of the new string
        ;------------------------------------------------------
        mov   @cfg.vallen,tmp2      ; Number of characters in the value
        ci    tmp2,0                ; Empty value?
        jeq   cfg.apply.exit        ; Yes, keep the current setting

        ci    tmp2,cfg.string.max   ; Longer than 60 characters?
        jle   cfg.apply.string.copy ; No, accept all characters
        li    tmp2,cfg.string.max   ; Yes, truncate the string
        ;------------------------------------------------------
        ; Store length prefix and characters of the string
        ;------------------------------------------------------
cfg.apply.string.copy:
        mov   @cfg.var.ptr,tmp0     ; Destination of the string
        clr   *tmp0                 ; Reset length prefix and first character

        sla   tmp2,8                ; Length of the string in the MSB
        mov   tmp2,*tmp0            ; Save length prefix
        srl   tmp2,8                ; Right align the length again

        inc   tmp0                  ; Characters start after the length byte
        mov   @cfg.val.ptr,tmp1     ; Source of the characters
cfg.apply.string.loop:
        ci    tmp2,0                ; All characters copied?
        jeq   cfg.apply.exit        ; Yes, the option is set
        movb  *tmp1+,*tmp0          ; Copy character
        inc   tmp0                  ; Next destination
        dec   tmp2                  ; One character less to copy
        jmp   cfg.apply.string.loop ; Continue with next character

***************************************************************
* cfg.apply.lineterm - Set the default line termination
***************************************************************
* jmp from cfg.line.parse (returns the frame of that routine)
*--------------------------------------------------------------
* INPUT
* @cfg.var.ptr = Address of mode (MSB) and character (LSB)
*--------------------------------------------------------------
* OUTPUT
* none; an invalid value keeps the current setting
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
********|*****|*********************|**************************
cfg.apply.lineterm:
        ;------------------------------------------------------
        ; "OFF" disables line termination
        ;------------------------------------------------------
        li    tmp1,cfg.txt.off      ; Expected value
        bl    @cfg.value.match      ; Compare the value read
        ci    tmp0,0                ; Matched?
        jeq   cfg.apply.lineterm.code
                                    ; No, expect an ASCII code
        li    tmp2,>000d            ; Mode off, character 13 (CR)
        jmp   cfg.apply.store       ; Store the new value
        ;------------------------------------------------------
        ; An ASCII code enables line termination
        ;------------------------------------------------------
cfg.apply.lineterm.code:
        bl    @cfg.parse.number     ; Convert the value into a number
        ci    tmp2,0                ; Valid decimal number?
        jeq   cfg.apply.exit        ; No, keep the current setting

        ci    tmp1,255              ; Above one byte?
        jgt   cfg.apply.exit        ; Yes, keep the current setting

        ori   tmp1,>ff00            ; Mode on + ASCII code
        mov   tmp1,tmp2             ; New value for the option
        jmp   cfg.apply.store       ; Store the new value

***************************************************************
* cfg.apply.store - Store the value in the option variable
***************************************************************
* jmp from cfg.line.parse (returns the frame of that routine)
*--------------------------------------------------------------
* INPUT
* tmp2 = Value to store
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
cfg.apply.store:
        mov   @cfg.var.ptr,tmp0     ; Address of the option variable
        mov   tmp2,*tmp0            ; Set the option
cfg.apply.exit:
        .popregs 4                  ; Pop registers and return to caller

***************************************************************
* cfg.value.match - Compare the value with an expected text
***************************************************************
* bl  @cfg.value.match
*--------------------------------------------------------------
* INPUT
* tmp1 = Pointer to length-prefixed text (>0000 never matches)
*--------------------------------------------------------------
* OUTPUT
* tmp0 = >ffff when the value matches, else >0000
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
********|*****|*********************|**************************
cfg.value.match:
        ;------------------------------------------------------
        ; Prepare for comparing
        ;------------------------------------------------------
        li    tmp0,>ffff            ; Assume the value matches
        ci    tmp1,0                ; Expected text provided?
        jeq   cfg.value.match.exit  ; No, nothing to compare with

        movb  *tmp1+,tmp2           ; Length of expected text (MSB), MOVB steps by
        srl   tmp2,8                ; one so TMP1 holds the first character
        c     tmp2,@cfg.vallen      ; Same length as the value read?
        jne   cfg.value.match.fail  ; No, the value does not match

        mov   @cfg.val.ptr,tmp3     ; Pointer to the value that was read
        ;------------------------------------------------------
        ; Compare the characters of the value
        ;------------------------------------------------------
cfg.value.match.loop:
        ci    tmp2,0                ; All characters compared?
        jeq   cfg.value.match.exit  ; Yes, the value matches
        movb  *tmp1+,tmp4           ; Character of the expected text
        cb    tmp4,*tmp3            ; Same character as the one read?
        jne   cfg.value.match.fail  ; No, the value does not match
        inc   tmp3                  ; Next character
        dec   tmp2                  ; One character less to compare
        jmp   cfg.value.match.loop  ; Continue with next character
        ;------------------------------------------------------
        ; Result of the comparison
        ;------------------------------------------------------
cfg.value.match.fail:
        clr   tmp0                  ; Flag no match
cfg.value.match.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.parse.number - Convert the value into an unsigned number
***************************************************************
* bl  @cfg.parse.number
*--------------------------------------------------------------
* INPUT
* @cfg.val.ptr / @cfg.vallen = Value read from the file
*--------------------------------------------------------------
* OUTPUT
* tmp1 = Number
* tmp2 = >ffff when the value is a valid decimal number, else >0000
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
********|*****|*********************|**************************
cfg.parse.number:
        ;------------------------------------------------------
        ; Prepare for converting
        ;------------------------------------------------------
        clr   tmp1                  ; Start with the number zero
        mov   @cfg.vallen,tmp4      ; Number of characters in the value
        ci    tmp4,0                ; Empty value?
        jeq   cfg.parse.number.fail ; Yes, that is not a number

        mov   @cfg.val.ptr,tmp3     ; Pointer to the digits
        ;------------------------------------------------------
        ; Convert the decimal digits
        ;------------------------------------------------------
cfg.parse.number.loop:
        clr   tmp0                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp3+,tmp0           ; Get character
        ci    tmp0,cfg.ch.zero      ; Below '0'?
        jlt   cfg.parse.number.fail ; Yes, that is not a number
        ci    tmp0,cfg.ch.nine      ; Above '9'?
        jgt   cfg.parse.number.fail ; Yes, that is not a number
        ai    tmp0,->3000           ; Remove the ASCII offset of '0'
        srl   tmp0,8                ; Right align the digit

        mpy   @const.10,tmp1        ; Multiply the accumulator by ten
        mov   tmp2,tmp1             ; Only the low word is of interest here
        a     tmp0,tmp1             ; Add the digit

        dec   tmp4                  ; One character less to convert
        jne   cfg.parse.number.loop ; Continue with next digit
        ;------------------------------------------------------
        ; Result of the conversion
        ;------------------------------------------------------
        li    tmp2,>ffff            ; Flag valid number
        jmp   cfg.parse.number.exit ; Return to caller
cfg.parse.number.fail:
        clr   tmp2                  ; Flag invalid number
cfg.parse.number.exit:
        b     *r11                  ; Return to caller
