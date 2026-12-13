* FILE......: fh.file.common.asm
* Purpose...: The single file I/O protocol every high-level file
*             operation is built on
*
* One implementation of the DSR protocol - PAB setup, open, record
* read, record write, close, status handling, callback validation -
* instead of the five hand-rolled copies it replaces (read.edb,
* write.edb, read.mem, delete, and the settings stack). The
* high-level operations keep their callback interfaces and their
* caller-specific logic (SAMS pages, editor index, line termination,
* FCTN-4, circbreaker); the plumbing below them is shared.
*
* Result convention (the spectra2/cfg one): @outparm1 = >0000 success,
* >ffff failure; the DSR status lives in @fh.pabstat (io.err.*) and
* @fh.ioresult holds the DSRLNK status register.

***************************************************************
* fh.cbs.assert
* Validate the callback pointers @fh.callback1..5 (contiguous
* slots). >0000 means "no callback" and is skipped; anything
* outside >6000..>7fff is an insane address and crashes - the same
* rule the hand-rolled chains applied, now in one place.
***************************************************************
* bl  @fh.cbs.assert
*--------------------------------------------------------------
* INPUT
* @fh.callback1..5
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
***************************************************************
fh.cbs.assert:
        .pushregs 2                 ; Push return address and registers on stack
        li    tmp0,fh.callback1     ; The five slots are contiguous
        li    tmp1,5                ; Number of callbacks to check
fh.cbs.assert.loop:
        mov   *tmp0,tmp2            ; Next callback pointer
                                    ; (MOV sets the flags from the value -
                                    ;  the JEQ below must come before the AI)
        jeq   fh.cbs.assert.advance ; No callback, skip the check
        ci    tmp2,>6000            ; Insane address ?
        jlt   fh.cbs.assert.crash   ; Yes, crash!
        ci    tmp2,>7fff            ; Insane address ?
        jgt   fh.cbs.assert.crash   ; Yes, crash!
fh.cbs.assert.advance:
        ai    tmp0,2                ; Next slot
        dec   tmp1                  ; One callback less to check
        jne   fh.cbs.assert.loop    ; Continue with the next slot
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fh.cbs.assert.exit:
        .popregs 2                  ; Pop registers and return to caller

        ;------------------------------------------------------
        ; Check failed, crash CPU!
        ;------------------------------------------------------
fh.cbs.assert.crash:
        mov   r11,@>ffce            ; \ Save caller address
        bl    @cpu.crash            ; / Crash and halt system

***************************************************************
* fh.file.pab
* Copy the PAB template and append the file descriptor to the
* VDP PAB. No file operation is started - the caller follows up
* with fh.file.open or file.delete.
***************************************************************
* bl  @fh.file.pab
*--------------------------------------------------------------
* INPUT
* @fh.pabtpl.ptr = Pointer to the 9-byte PAB template; >0000 uses
*                  the default DIS/VAR 80 template (fh.file.pab.header) -
*                  the settings and history files live in other banks
*                  and cannot reference the template's address
* @fh.fname.ptr  = Pointer to length-prefixed file descriptor
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
***************************************************************
fh.file.pab:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Copy PAB template to VDP memory
        ;------------------------------------------------------
        li    tmp0,fh.vpab          ; VDP destination
        mov   @fh.pabtpl.ptr,tmp1   ; PAB template source address
        ci    tmp1,0                ; No template given?
        jne   fh.file.pab.go
        li    tmp1,fh.file.pab.header ; Yes, the default DIS/VAR 80 one
fh.file.pab.go:
        li    tmp2,9                ; 9 bytes to copy
        bl    @xpym2v               ; Copy CPU memory to VDP memory
                                    ; \ i  tmp0 = VDP destination
                                    ; | i  tmp1 = CPU source
                                    ; / i  tmp2 = Number of bytes to copy
        ;------------------------------------------------------
        ; Append file descriptor to PAB header in VDP
        ;------------------------------------------------------
        li    tmp0,fh.vpab + 9      ; VDP destination
        mov   @fh.fname.ptr,tmp1    ; Get pointer to file descriptor
        movb  *tmp1,tmp2            ; Get file descriptor length
        srl   tmp2,8                ; Right justify
        inc   tmp2                  ; Include length byte as well
        bl    @xpym2v               ; Copy CPU memory to VDP memory
                                    ; \ i  tmp0 = VDP destination
                                    ; | i  tmp1 = CPU source
                                    ; / i  tmp2 = Number of bytes to copy
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fh.file.pab.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* fh.file.open
* Open the file @fh.fname.ptr points at, for the operation the
* PAB template and @fh.ftype.init declare.
***************************************************************
* bl  @fh.file.open
*--------------------------------------------------------------
* INPUT
* @fh.pabtpl.ptr = Pointer to the 9-byte PAB template
* @fh.fname.ptr  = Pointer to length-prefixed file descriptor
* @fh.filetype   = File type/mode (in LSB), becomes PAB byte 1 -
*                  the caller stores the mode there; spectra2 keeps
*                  @fh.filetype as the PAB byte 1 value of every
*                  operation, so the mode survives to the records.
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >0000 success, >ffff I/O error
* @fh.pabstat  = status code the DSR reported (io.err.*)
* @fh.ioresult = DSRLNK status register after the operation
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
***************************************************************
fh.file.open:
        .pushregs 2                 ; Push return address and registers on stack
        bl    @fh.file.pab          ; Set up the PAB in VDP memory
                                    ; \ i  @fh.pabtpl.ptr, @fh.fname.ptr
        ;------------------------------------------------------
        ; Open file
        ;------------------------------------------------------
        li    r0,fh.vpab            ; Address of PAB in VRAM
        mov   @fh.filetype,r1       ; File type/mode (in LSB)
        bl    @xfile.open           ; Open file (register version)
                                    ; \ i  r0 = Address of PAB in VRAM
                                    ; | i  r1 = File type/mode (in LSB)
                                    ; / o  tmp0 = Status code of the DSR
                                    ; / o  tmp2 = Status register contents
        mov   tmp0,@fh.pabstat      ; Save status code of the DSR
        mov   tmp2,@fh.ioresult     ; Save status register contents
        ;------------------------------------------------------
        ; Evaluate result
        ;------------------------------------------------------
        li    tmp0,>ffff            ; Flag I/O error
        coc   @wbit2,tmp2           ; Condition bit set? (spectra2: no DSR error)
        jeq   fh.file.open.done     ; No, the file could not be opened
        clr   tmp0                  ; Yes, the file is open
fh.file.open.done:
        mov   tmp0,@outparm1        ; Return result of the operation
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fh.file.open.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* fh.file.read.rec
* Read one record from the open file into RAM.
***************************************************************
* bl  @fh.file.read.rec
*--------------------------------------------------------------
* INPUT
* @fh.ram.ptr     = RAM destination address
* @fh.reclen.pref = >ffff: store the record as a length-prefixed
*                   string (length word guard, length byte, data);
*                   >0000: copy the raw bytes
*--------------------------------------------------------------
* OUTPUT
* @outparm1   = >0000 record read, >ffff end-of-file or I/O error
* @fh.pabstat = status code the DSR reported (io.err.*)
* @fh.ioresult = DSRLNK status register after the operation
* @fh.reclen  = bytes read, clamped to fh.rec.length (stored even
*               on end-of-file/error, as the hand-rolled copies did)
*
* Remarks
* An empty record reads as success with @fh.reclen = 0 and no copy:
* the caller decides what an empty line means (the editor index
* handles it, the settings reader stops parsing). A record longer
* than the PAB declares is clamped - no DSR should hand that over,
* but a long record would run past the destination.
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
***************************************************************
fh.file.read.rec:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Read next record of the file
        ;------------------------------------------------------
        bl    @file.record.read     ; Read file record
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM
                                    ; | o  tmp0 = Status code of the DSR
                                    ; | o  tmp1 = Bytes read
                                    ; / o  tmp2 = Status register contents
        mov   tmp0,@fh.pabstat      ; Save status code of the DSR
        mov   tmp2,@fh.ioresult     ; Save status register contents
        ;------------------------------------------------------
        ; Clamp the record to the length declared in the PAB, and
        ; store the byte count - on end-of-file and error too, the
        ; way the hand-rolled copies did
        ;------------------------------------------------------
        ci    tmp1,fh.rec.length    ; More bytes than the record we opened for?
        jle   fh.file.read.rec.len  ; No, keep the length
        li    tmp1,fh.rec.length    ; Yes, cut it short
fh.file.read.rec.len:
        mov   tmp1,@fh.reclen       ; Save bytes read
        ;------------------------------------------------------
        ; Check for end-of-file or an I/O error
        ;------------------------------------------------------
        li    tmp0,>ffff            ; Flag no record
        coc   @wbit2,tmp2           ; Condition bit set? (spectra2: no DSR error)
        jeq   fh.file.read.rec.eof  ; No, end-of-file or I/O error reached
        clr   tmp0                  ; A record was read
        mov   tmp0,@outparm1        ; Return result of the operation
        ci    tmp1,0                ; Empty record?
        jeq   fh.file.read.rec.done ; Yes, nothing to copy
        ;------------------------------------------------------
        ; Length-prefixed or raw copy
        ;------------------------------------------------------
        c     @fh.reclen.pref,@w$ffff ; Store length-prefixed?
        jeq   fh.file.read.rec.prefix ; Yes
        mov   @fh.ram.ptr,tmp1      ; No, copy the raw bytes
        jmp   fh.file.read.rec.copy
fh.file.read.rec.prefix:
        mov   @fh.ram.ptr,tmp1      ; RAM destination
        clr   *tmp1                 ; Clear word before string
        inc   tmp1                  ; Adjust position for length byte string
        movb  @fh.reclen+1,*tmp1+   ; Put record length byte before string
fh.file.read.rec.copy:
        li    tmp0,fh.vrecbuf       ; VDP source address
        mov   @fh.reclen,tmp2       ; Number of bytes to copy
        bl    @xpyv2m               ; Copy VDP memory to CPU memory
                                    ; \ i  tmp0 = VDP source address
                                    ; | i  tmp1 = RAM target address
                                    ; / i  tmp2 = Number of bytes to copy
        jmp   fh.file.read.rec.done
        ;------------------------------------------------------
        ; End-of-file or I/O error: the result must be reported -
        ; @outparm1 keeps the value of the previous record
        ; otherwise, and the caller would read one more record.
        ; The caller distinguishes the two via @fh.pabstat.
        ;------------------------------------------------------
fh.file.read.rec.eof:
        seto  @outparm1             ; >ffff: no record read
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fh.file.read.rec.done:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* fh.file.write.rec
* Write one record from RAM to the open file.
***************************************************************
* bl  @fh.file.write.rec
*--------------------------------------------------------------
* INPUT
* @fh.wram.ptr = RAM source address
* @fh.reclen   = Number of bytes to write
*--------------------------------------------------------------
* OUTPUT
* @outparm1   = >0000 record written, >ffff I/O error
* @fh.pabstat = status code the DSR reported (io.err.*)
* @fh.ioresult = DSRLNK status register after the operation
* @fh.reclen  = bytes written, clamped to fh.rec.length
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
***************************************************************
fh.file.write.rec:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Clamp the record to the length declared in the PAB:
        ; the character count is handed to the DSR as it is, and
        ; a count above the record length is an error.
        ;------------------------------------------------------
        mov   @fh.reclen,tmp2       ; Number of characters in the record
        ci    tmp2,fh.rec.length    ; Longer than the record length?
        jle   fh.file.write.rec.clamp ; No, use it as it is
        li    tmp2,fh.rec.length    ; Yes, cut it short
        mov   tmp2,@fh.reclen       ; Keep the reported length in step
fh.file.write.rec.clamp:
        ci    tmp2,0                ; Empty record?
        jeq   fh.file.write.rec.write ; Yes, skip the VDP copy
        ;------------------------------------------------------
        ; Copy record to the VDP record buffer
        ;------------------------------------------------------
        li    tmp0,fh.vrecbuf       ; VDP target address
        mov   @fh.wram.ptr,tmp1     ; CPU source address
        bl    @xpym2v               ; Copy CPU memory to VDP memory
                                    ; \ i  tmp0 = VDP target address
                                    ; | i  tmp1 = CPU source address
                                    ; / i  tmp2 = Number of bytes to copy
        ;------------------------------------------------------
        ; Write the record
        ;------------------------------------------------------
fh.file.write.rec.write:
        bl    @file.record.write    ; Write file record
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM
                                    ; / o  tmp0 = Status code of the DSR
                                    ; / o  tmp2 = Status register contents
        mov   tmp0,@fh.pabstat      ; Save status code of the DSR
        mov   tmp2,@fh.ioresult     ; Save status register contents
        ;------------------------------------------------------
        ; Evaluate result
        ;------------------------------------------------------
        li    tmp0,>ffff            ; Flag I/O error
        coc   @wbit2,tmp2           ; Condition bit set? (spectra2: no DSR error)
        jeq   fh.file.write.rec.done ; No, the record could not be written
        clr   tmp0                  ; Yes, the record is on disk
fh.file.write.rec.done:
        mov   tmp0,@outparm1        ; Return result of the operation
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fh.file.write.rec.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* fh.file.close
* Close the open file and clear up after the DSR calls.
***************************************************************
* bl  @fh.file.close
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*
* Remarks
* Callers that map SAMS windows for the file operation restore
* them themselves (the editor buffer does); the SAMS layout is
* none of the protocol's business.
*--------------------------------------------------------------
* Register usage
* none
***************************************************************
fh.file.close:
        .pushregs 0                 ; Push return address on stack
        ;------------------------------------------------------
        ; Close file
        ;------------------------------------------------------
        bl    @file.close           ; Close file
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM
        clr   @fh.fopmode           ; Set FOP mode to idle operation
        ;------------------------------------------------------
        ; Clear garbage left-over by DSR calls
        ;------------------------------------------------------
        bl    @film
              data >83a0,>00,96     ; Clear scratchpad memory
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fh.file.close.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* fh.counter.add
* Add the bytes of the record just transferred (@fh.reclen) to
* the progress counter; rolls @fh.kilobytes over at 1024 bytes.
* The display callbacks read @fh.kilobytes against
* @fh.kilobytes.prev to update their KB/line indicators.
***************************************************************
* bl  @fh.counter.add
*--------------------------------------------------------------
* INPUT
* @fh.reclen = Bytes transferred in the record just processed
*--------------------------------------------------------------
* Register usage
* tmp0
***************************************************************
fh.counter.add:
        .pushregs 0                 ; Push return address on stack
        a     @fh.reclen,@fh.counter ; Add record length to counter
        mov   @fh.counter,tmp0
        ci    tmp0,1024             ; 1 KB boundary reached ?
        jlt   fh.counter.add.exit   ; Not yet, done
        inc   @fh.kilobytes
        ai    tmp0,-1024            ; Remove KB portion, only keep bytes
        mov   tmp0,@fh.counter      ; Update counter
fh.counter.add.exit:
        .popregs 0                  ; Pop registers and return to caller