* FILE......: cfg.save.asm
* Purpose...: Save Stevie options to the settings file

***************************************************************
* cfg.save - Write the settings file to DSK1
***************************************************************
* bl  @cfg.save
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >0000 success, >ffff I/O error
*             @fh.pabstat holds the status code of the DSR
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Remarks
* The file is written as DIS/VAR 80:
*
*   - remarks on top, then a blank line
*   - one option per line as "KEY = VALUE", padded with blanks
*     to cfg.rem.width so that every "#" starts in the same column
*   - an option whose value is a device or filename gets a blank
*     line and its remark on the line above its key, starting in
*     column 1, because the value alone can be 60 characters long
*
* A "#" starts a remark and blank lines are skipped, so what is
* written here is safe to edit by hand.
********|*****|*********************|**************************
cfg.save:
        .pushregs 1                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Open settings file for output
        ;------------------------------------------------------
        clr   @outparm1             ; Assume the settings are saved

        li    tmp0,fh.fopmode.writefile
        mov   tmp0,@fh.fopmode      ; We are going to write a file

        li    tmp0,io.seq.out.dis.var
        mov   tmp0,@parm1           ; Output mode for DIS/VAR 80

        bl    @cfg.file.open        ; Open DSK1.STEVCFG for output
                                    ; \ i  @parm1 = File type/mode
                                    ; / o  @outparm1 = Result of open operation

        mov   @outparm1,tmp0        ; Get result of the open operation
        ci    tmp0,0                ; Could the file be opened?
        jne   cfg.save.exit         ; No, report the I/O error
        ;------------------------------------------------------
        ; Write the remark lines on top of the file
        ;------------------------------------------------------
        li    tmp0,cfg.remarks      ; Pointer to list of remark strings
        mov   tmp0,@cfg.list.ptr    ; Start at the first remark
cfg.save.header:                    ; The remarks on top of the file (the remark
                                    ; of a single option is cfg.save.remark)
        mov   @cfg.list.ptr,tmp1    ; Pointer to current remark entry
        mov   *tmp1,tmp1            ; Pointer to next remark string
        ci    tmp1,eol              ; End of list reached?
        jeq   cfg.save.settings     ; Yes, write the options

        bl    @cfg.line.clear       ; Start with an empty work line
        bl    @cfg.line.puts        ; Append the remark to the work line
        bl    @cfg.save.record      ; Write the work line to the file
        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.save.close        ; No, close the file and report

        mov   @cfg.list.ptr,tmp0    ; Pointer to current remark entry
        ai    tmp0,2                ; Next remark in the list
        mov   tmp0,@cfg.list.ptr    ; Save pointer to the list
        jmp   cfg.save.header       ; Continue with next remark
        ;------------------------------------------------------
        ; Write "KEY = VALUE" for every option
        ;------------------------------------------------------
cfg.save.settings:
        bl    @cfg.line.clear       ; \ A blank line between the remarks on
        bl    @cfg.save.record      ; / top of the file and the first option
        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.save.close        ; No, close the file and report

        li    tmp0,cfg.settings     ; Pointer to settings table
        mov   tmp0,@cfg.entry       ; Start at the first option
cfg.save.next:
        mov   @cfg.entry,tmp1       ; Pointer to current entry
        mov   *tmp1,tmp1            ; Pointer to key name
        ci    tmp1,eol              ; End of table reached?
        jeq   cfg.save.close        ; Yes, the file is complete

        ;------------------------------------------------------
        ; Split the settings entry; the remark that may go above
        ; the option needs its kind and its remark string
        ;------------------------------------------------------
        mov   @cfg.entry,tmp0       ; Pointer to current entry
        ai    tmp0,2                ; Skip pointer to key name
        mov   *tmp0+,@cfg.var.ptr   ; Address of the option variable
        mov   *tmp0+,@cfg.kind      ; Kind of value
        mov   *tmp0+,@cfg.entry.max ; Maximum value (unused when writing)
        mov   *tmp0,@cfg.rem.ptr    ; Pointer to the remark

        bl    @cfg.save.remark      ; Remark on the line above a long value
        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.save.close        ; No, close the file and report

        bl    @cfg.save.line        ; Build "KEY = VALUE" plus its remark
        bl    @cfg.save.record      ; Write the work line to the file
        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.save.close        ; No, close the file and report

        mov   @cfg.entry,tmp0       ; Pointer to current entry
        ai    tmp0,cfg.entry.size   ; Next entry in the settings table
        mov   tmp0,@cfg.entry       ; Save pointer to the table
        jmp   cfg.save.next         ; Continue with next option
        ;------------------------------------------------------
        ; Close the settings file
        ;------------------------------------------------------
cfg.save.close:
        bl    @cfg.file.close       ; Close the settings file
cfg.save.exit:
        clr   @fh.fopmode           ; Set FOP mode to idle operation

        bl    @film
              data >83a0,>00,96     ; Clear garbage left-over by DSR calls
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.save.exit.rtn:
        .popregs 1                  ; Pop registers and return to caller

***************************************************************
* cfg.save.remark - Remark on the line above an option with a long value
***************************************************************
* bl  @cfg.save.remark
*--------------------------------------------------------------
* INPUT
* @cfg.kind    = Kind of the value about to be written
* @cfg.rem.ptr = Remark of the entry, >0000 for none
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >0000 success (also when nothing had to be written),
*             >ffff I/O error
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
********|*****|*********************|**************************
cfg.save.remark:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; A short value carries its remark itself; only a device
        ; or filename can be too long to share the line with it
        ;------------------------------------------------------
        mov   @cfg.kind,tmp0        ; Kind of the value about to be written
        ci    tmp0,cfg.kind.string  ; Device or filename?
        jne   cfg.save.remark.none  ; No, the remark goes behind the value

        mov   @cfg.rem.ptr,tmp0     ; Remark available?
        ci    tmp0,0                ; Pointer to a remark string?
        jeq   cfg.save.remark.none  ; No, there is nothing to write
        ;------------------------------------------------------
        ; A blank line, then the remark on a line of its own,
        ; starting in column 1
        ;------------------------------------------------------
        bl    @cfg.save.record      ; Blank record above the remark
        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.save.remark.exit  ; No, report the I/O error

        bl    @cfg.line.clear       ; Start with an empty work line

        li    tmp1,cfg.text.hash    ; "# "
        bl    @cfg.line.puts        ; Append the remark separator

        mov   @cfg.rem.ptr,tmp1     ; Pointer to the remark
        bl    @cfg.line.puts        ; Append the remark

        bl    @cfg.save.record      ; Write the remark above the option
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.save.remark.exit:
        .popregs 0                  ; Pop registers and return to caller

cfg.save.remark.none:
        clr   @outparm1             ; Nothing to write is not an error
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.save.line - Build a line for the current settings entry
***************************************************************
* bl  @cfg.save.line
*--------------------------------------------------------------
* INPUT
* @cfg.entry    = Pointer to current entry in the settings table
* @cfg.var.ptr  = Address of the option variable (set by the caller)
* @cfg.kind     = Kind of value (set by the caller)
* @cfg.rem.ptr  = Remark of the entry, >0000 for none (set by the caller)
*--------------------------------------------------------------
* OUTPUT
* @cfg.linelen = Length of the work line
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.save.line:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Key name, padded to the key column
        ;------------------------------------------------------
        bl    @cfg.line.clear       ; Start with an empty work line

        mov   @cfg.entry,tmp1       ; Pointer to current entry
        mov   *tmp1,tmp1            ; Pointer to key name
        bl    @cfg.line.puts        ; Append the key name

        mov   @cfg.linelen,tmp2     ; Characters written so far
        neg   tmp2                  ; \ Number of spaces to pad with
        ai    tmp2,cfg.key.width    ; /
        jle   cfg.save.line.equal   ; No padding needed
        li    tmp1,cfg.text.pad     ; Padding characters (spaces)
        bl    @cfg.line.put         ; Append the padding
        ;------------------------------------------------------
        ; Separator between key and value
        ;------------------------------------------------------
cfg.save.line.equal:
        li    tmp1,cfg.text.equal   ; "= "
        bl    @cfg.line.puts        ; Append the separator
        ;------------------------------------------------------
        ; Value of the option
        ;------------------------------------------------------
        mov   @cfg.kind,tmp0        ; Get kind of value
        ci    tmp0,cfg.kind.flag
        jeq   cfg.save.line.flag    ; Flag with values ON/OFF
        ci    tmp0,cfg.kind.number
        jeq   cfg.save.line.number  ; Unsigned decimal number
        ci    tmp0,cfg.kind.string
        jeq   cfg.save.line.string  ; Device and filename
        jmp   cfg.save.line.lineterm
                                    ; Line termination mode + character
        ;------------------------------------------------------
        ; Flag is either ON or OFF
        ;------------------------------------------------------
cfg.save.line.flag:
        mov   @cfg.var.ptr,tmp0     ; Address of the flag
        mov   *tmp0,tmp0            ; Get current flag
        ci    tmp0,0                ; Flag is off?
        jeq   cfg.save.line.flag.off
        li    tmp1,cfg.txt.on       ; Flag is on
        jmp   cfg.save.line.flag.put
cfg.save.line.flag.off:
        li    tmp1,cfg.txt.off      ; Flag is off
cfg.save.line.flag.put:
        bl    @cfg.line.puts        ; Append the value
        jmp   cfg.save.line.remark  ; Continue with the remark
        ;------------------------------------------------------
        ; Unsigned number in decimal notation
        ;------------------------------------------------------
cfg.save.line.number:
        mov   @cfg.var.ptr,tmp0     ; Address of the number
        mov   *tmp0,@parm1          ; Pass the value on to MKNUM
        bl    @cfg.line.putnum      ; Append the number
        jmp   cfg.save.line.remark  ; Continue with the remark
        ;------------------------------------------------------
        ; Device and filename
        ;------------------------------------------------------
cfg.save.line.string:
        mov   @cfg.var.ptr,tmp1     ; Pointer to length-prefixed string
        bl    @cfg.line.puts        ; Append the string
        jmp   cfg.save.line.remark  ; Continue with the remark
        ;------------------------------------------------------
        ; Line termination mode and character
        ;------------------------------------------------------
cfg.save.line.lineterm:
        mov   @cfg.var.ptr,tmp0     ; Address of mode + character
        mov   *tmp0,tmp0            ; Get line termination mode + character
        srl   tmp0,8                ; Mode in LSB (>00 = off)
        jeq   cfg.save.line.lineterm.off
                                    ; Yes, line termination mode is off

        mov   @cfg.var.ptr,tmp0     ; Address of mode + character
        mov   *tmp0,tmp0            ; Get line termination mode + character
        andi  tmp0,>00ff            ; Only keep the ASCII code
        mov   tmp0,@parm1           ; Pass it on to MKNUM
        bl    @cfg.line.putnum      ; Append the number
        jmp   cfg.save.line.remark  ; Continue with the remark
cfg.save.line.lineterm.off:
        li    tmp1,cfg.txt.off      ; Line termination is off
        bl    @cfg.line.puts        ; Append the value
        ;------------------------------------------------------
        ; Trailing remark of the entry
        ;------------------------------------------------------
cfg.save.line.remark:
        mov   @cfg.rem.ptr,tmp0     ; Pointer to the remark
        ci    tmp0,0                ; Remark available?
        jeq   cfg.save.line.exit    ; No, the work line is complete

        mov   @cfg.kind,tmp0        ; A device or filename can be long; its
        ci    tmp0,cfg.kind.string  ; remark is written by cfg.save.remark
        jeq   cfg.save.line.exit    ; above the key of the entry

        bl    @cfg.line.pad         ; Pad "KEY = VALUE" to the remark column

        li    tmp1,cfg.text.hash    ; "# "
        bl    @cfg.line.puts        ; Append the remark separator

        mov   @cfg.rem.ptr,tmp1     ; Pointer to the remark
        bl    @cfg.line.puts        ; Append the remark
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.save.line.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.save.record - Write the work line as a record
***************************************************************
* bl  @cfg.save.record
*--------------------------------------------------------------
* INPUT
* @cfg.linelen = Number of characters in the work line
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >0000 success, >ffff I/O error
* @cfg.linelen reset for the next record
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.save.record:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Assume the record is written
        ;------------------------------------------------------
        clr   @outparm1             ; No I/O error so far

        mov   @cfg.linelen,tmp2     ; Number of characters in the line
        ci    tmp2,0                ; Empty work line?
        jeq   cfg.save.record.write ; Yes, write an empty record
        ;------------------------------------------------------
        ; Copy work line to the VDP record buffer
        ;------------------------------------------------------
        li    tmp0,fh.vrecbuf       ; VDP destination
        li    tmp1,cfg.line         ; CPU source
        mov   @cfg.linelen,tmp2     ; Number of characters

        bl    @xpym2v               ; Copy CPU memory to VDP memory
                                    ; \ i  tmp0 = VDP destination
                                    ; | i  tmp1 = CPU source
                                    ; / i  tmp2 = Number of bytes to copy
        ;------------------------------------------------------
        ; Write the record
        ;------------------------------------------------------
cfg.save.record.write:
        mov   @cfg.linelen,tmp2     ; Number of characters in the line
        mov   tmp2,@fh.reclen       ; Set length of record

        bl    @file.record.write    ; Write file record
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM
                                    ; / o  tmp2 LSB = Status register contents
        ;------------------------------------------------------
        ; Evaluate result
        ;------------------------------------------------------
        mov   tmp0,@fh.pabstat      ; Save status code of the DSR
        mov   tmp2,@fh.ioresult     ; Save status register contents

        li    tmp0,>ffff            ; Flag I/O error
        coc   @wbit2,tmp2           ; Condition bit set? (spectra2: no DSR error)
        jeq   cfg.save.record.done  ; No, an I/O error occured
        clr   tmp0                  ; Yes, the record is written
cfg.save.record.done:
        mov   tmp0,@outparm1        ; Return result of the operation
        ;------------------------------------------------------
        ; Reset work line for the next record
        ;------------------------------------------------------
        bl    @cfg.line.clear       ; The work line is empty again
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.save.record.exit:
        .popregs 2                  ; Pop registers and return to caller
