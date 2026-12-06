* FILE......: cfg.load.asm
* Purpose...: Load Stevie options from the settings file

***************************************************************
* cfg.load - Read DSK1.STEVCFG and apply the options
***************************************************************
* bl  @cfg.load
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >0000 settings applied, >ffff file not available
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Remarks
* Called once at startup, after tv.init and tv.reset: an option
* whose variable those routines clear has to be applied after
* them. A missing settings file is not an error: the default
* options are kept and Stevie boots normally.
*
* AUTOLOCK is an ordinary flag: it stores the choice in
* @edb.autolock (off by default), and fm.loadfile locks or
* leaves the buffer editable when it loads a file. Nothing is
* locked at boot, so no message is shown before the first load.
********|*****|*********************|**************************
cfg.load:
        .pushregs 1                 ; Push return address and registers on stack

        clr   @outparm1             ; Assume the settings are loaded
        ;------------------------------------------------------
        ; Open settings file for input
        ;------------------------------------------------------
        li    tmp0,fh.fopmode.readfile
        mov   tmp0,@fh.fopmode      ; We are going to read a file

        bl    @file.vmem            ; Setup VDP memory ranges
                                    ; \ i  none (same setup as after boot)

        li    tmp0,io.seq.inp.dis.var
        mov   tmp0,@parm1           ; Input mode for DIS/VAR 80

*--------------------------------------------------------------
* The default history file name, so a settings file without a
* HISTFILE option still has somewhere to write to.
*--------------------------------------------------------------
        bl    @cfg.hist.init        ; Install DSK1.STEVHIST as the target
                                    ; \ i  none
                                    ; / o  @cfg.hist.fname = Default name

        bl    @cfg.file.open        ; Open DSK1.STEVCFG for input
                                    ; \ i  @parm1 = File type/mode
                                    ; / o  @outparm1 = Result of open operation

        mov   @outparm1,tmp0        ; Get result of the open operation
        ci    tmp0,0                ; Could the file be opened?
        jeq   cfg.load.read         ; Yes, read the settings
        jmp   cfg.load.exit         ; No, keep the default options
        ;------------------------------------------------------
        ; Read the file line by line
        ;------------------------------------------------------
cfg.load.read:
        bl    @cfg.line.read        ; Read next line of the settings file
        mov   @outparm1,tmp0        ; Get result of the read operation
        ci    tmp0,0                ; Is there a line to process?
        jne   cfg.load.close        ; No, end-of-file or I/O error reached

        bl    @cfg.line.parse       ; Apply the option in the work line
        jmp   cfg.load.read         ; Continue with the next line
        ;------------------------------------------------------
        ; All lines processed
        ;------------------------------------------------------
cfg.load.close:
        bl    @cfg.file.close       ; Close the settings file
        ;------------------------------------------------------
        ; Dump the selected font to the VDP
        ;------------------------------------------------------
        mov   @tv.fontidx,tmp0      ; Get current font (base 1)
        dec   tmp0                  ; Internally work with base 0
        mov   tmp0,@parm1           ; Pass index of the font

        bl    @tv.set.font          ; Set current font (dumps font to VDP)
                                    ; \ i  @parm1 = Font index (0-5)
                                    ; / o  @tv.font.ptr = Pointer to font
        ;------------------------------------------------------
        ; Read the file history into RAM
        ;------------------------------------------------------
* Only now: HISTORY and HISTFILE are options like any other, so the
* settings file has to be parsed before we know whether history is
* tracked and which file holds it.
        bl    @cfg.hist.load        ; Read the history file into RAM
                                    ; \ i  none
                                    ; / o  @cfg.hist.count = Entries read
cfg.load.exit:
        clr   @fh.fopmode           ; Set FOP mode to idle operation
        ;------------------------------------------------------
        ; Clear garbage left-over by the DSR call
        ;------------------------------------------------------
        bl    @film
              data >83a0,>00,96     ; Clear scratchpad memory
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.load.exit.rtn:
        .popregs 1                  ; Pop registers and return to caller

***************************************************************
* cfg.line.read - Read a line from the settings file
***************************************************************
* bl  @cfg.line.read
*--------------------------------------------------------------
* INPUT
* none (file must be open); @cfg.keepcase = >ffff keeps the case
*--------------------------------------------------------------
* OUTPUT
* @cfg.line    = Line, uppercased
* @cfg.linelen = Number of characters in the line
* @outparm1    = >0000 line read, >ffff end-of-file or I/O error
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.line.read:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Read next record of the file
        ;------------------------------------------------------
        bl    @file.record.read     ; Read file record
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM
                                    ; | o  tmp0 = Status byte of VDP PAB
                                    ; | o  tmp1 = Number of bytes read
                                    ; / o  tmp2 = Status register contents

        srl   tmp0,8                ; Right align VDP PAB status byte
        mov   tmp0,@fh.pabstat      ; Save copy of VDP PAB status byte
        mov   tmp1,@fh.reclen       ; Save number of bytes read
        mov   tmp2,@fh.ioresult     ; Save status register contents
        ;------------------------------------------------------
        ; Check for end-of-file or an I/O error
        ;------------------------------------------------------
        li    tmp0,>ffff            ; Flag no more records
        coc   @wbit2,tmp2           ; Condition bit set? (spectra2: no DSR error)
        jeq   cfg.line.read.done    ; No, the file is read completely

        clr   tmp0                  ; Yes, a record was read
        mov   tmp0,@outparm1        ; Return result of the operation
        mov   tmp1,@cfg.linelen     ; Length of the work line
        ci    tmp1,0                ; Empty record?
        jeq   cfg.line.read.exit    ; Yes, there is nothing to copy
        ;------------------------------------------------------
        ; Copy record from VDP memory to the work line
        ;------------------------------------------------------
        li    tmp2,cfg.line.max     ; Maximum length of a line
        c     @fh.reclen,tmp2       ; Record longer than 80 characters?
        jle   cfg.line.read.copy    ; No, copy the whole record
        mov   tmp2,@fh.reclen       ; Yes, truncate the record
cfg.line.read.copy:
        mov   @fh.reclen,tmp2       ; Number of characters to copy
        mov   tmp2,@cfg.linelen     ; Length of the work line (truncated)

        li    tmp0,fh.vrecbuf       ; VDP source address
        li    tmp1,cfg.line         ; CPU destination
        mov   @fh.reclen,tmp2       ; Number of bytes to copy

        bl    @xpyv2m               ; Copy VDP memory to CPU memory
                                    ; \ i  tmp0 = VDP source address
                                    ; | i  tmp1 = RAM target address
                                    ; / i  tmp2 = Number of bytes to copy
        ;------------------------------------------------------
        ; Uppercase the line so keys can be matched case-insensitive
        ;------------------------------------------------------
        mov   @cfg.keepcase,tmp0    ; Keep the record as it was written?
        ci    tmp0,0                ; History file paths do, settings keys don't
        jne   cfg.line.read.exit    ; Yes, the line is ready

        li    tmp1,cfg.line         ; First character of the line
        mov   @cfg.linelen,tmp2     ; Number of characters
cfg.line.read.upper:
        ci    tmp2,0                ; All characters processed?
        jeq   cfg.line.read.exit    ; Yes, the line is ready
        clr   tmp0                  ; Only the MSB holds the character
        movb  *tmp1,tmp0            ; Get character
        ci    tmp0,>6100            ; Lower case 'a' or above?
        jlt   cfg.line.read.next    ; No, leave the character as-is
        ci    tmp0,>7a00            ; Lower case 'z' or below?
        jgt   cfg.line.read.next    ; No, leave the character as-is
        ai    tmp0,->2000           ; Make the character upper case
        movb  tmp0,*tmp1            ; Store the character
cfg.line.read.next:
        inc   tmp1                  ; Next character
        dec   tmp2                  ; One character less to process
        jmp   cfg.line.read.upper   ; Continue with next character
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.line.read.done:
        mov   tmp0,@outparm1        ; Return result of the operation
cfg.line.read.exit:
        .popregs 2                  ; Pop registers and return to caller
