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
        ; Initialize the file preview state: the >ff22 pool sits
        ; on SAMS page 7, which the boot clear of a000-eeef does
        ; not cover, so a stale pv.pending would fire the
        ; preview task on a garbage request. Zeroed here, before
        ; the options are parsed, a settings file without a
        ; PREVIEW row leaves the mode off.
        ;------------------------------------------------------
        clr   @pv.on
        clr   @pv.pending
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

        bl    @cfg.fav.init         ; Install DSK1.STEVFAVS as the target
                                    ; \ i  none
                                    ; / o  @cfg.fav.fname = Default name

        bl    @cfg.file.open        ; Open DSK1.STEVCFG for input
                                    ; \ i  @parm1 = File type/mode
                                    ; / o  @outparm1 = Result of open operation

        mov   @outparm1,tmp0        ; Get result of the open operation
        ci    tmp0,0                ; Could the file be opened?
        jeq   cfg.load.read         ; Yes, read the settings
        jmp   cfg.load.nolist       ; No, keep the default options and
                                    ; still read the two lists below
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
        ; No settings file: the defaults the inits installed stand
        ;------------------------------------------------------
* The font dump above belongs to the parsed settings; without a
* settings file the default font of tv.init stays. The two lists are
* read on both paths below - the open failed and jumped here, the
* settings were parsed and fall through.
cfg.load.nolist:
        ;------------------------------------------------------
        ; Read the file history into RAM
        ;------------------------------------------------------
* Only now: HISTORY and HISTFILE are options like any other, so a
* settings file has to be parsed before we know whether history is
* tracked and which file holds it. Without one the defaults stand:
* history is tracked (tv.init switched it on) and DSK1.STEVHIST is
* the file - the same list that was there at the last shutdown has
* to come back, and a list that is not read is a list the first
* recorded file would overwrite.
        bl    @cfg.hist.load        ; Read the history file into RAM
                                    ; \ i  none
                                    ; / o  @cfg.hist.count = Entries read
        ;------------------------------------------------------
        ; Read the favorites into RAM
        ;------------------------------------------------------
* Favorites are user-curated, so there is no flag that switches them on
* or off: the file is read whenever it exists, and the list starts
* empty when it does not. Reading it only when a settings file exists
* would contradict that - a FAVORITES option is a convenience, not a
* prerequisite - and it would lose the list the first time a path
* was flagged.
        bl    @cfg.fav.load         ; Read the favorites file into RAM
                                    ; \ i  none
                                    ; / o  @cfg.fav.count = Entries read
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
*--------------------------------------------------------------
* Remarks
* Thin adapter onto the shared protocol: fh.file.read.rec (bank
* 2, via stub) does the DSR read, the status check, the clamp to
* the record length and the copy into the work line. What stays
* here is the cfg-specific policy: the work line length and the
* uppercasing (settings keys match case-insensitive, history
* file paths keep their case via @cfg.keepcase).
********|*****|*********************|**************************
cfg.line.read:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Read next record of the file into the work line
        ;------------------------------------------------------
        li    tmp0,cfg.line         ; Work line is the destination
        mov   tmp0,@fh.ram.ptr
        clr   @fh.reclen.pref       ; Raw bytes, no length prefix
        bl    @fh.file.read.rec     ; \ via stub, bank 2: record read +
                                    ; | status + clamp + copy to RAM
                                    ; / o  @outparm1, @fh.pabstat, @fh.ioresult,
                                    ; /    @fh.reclen
        ;------------------------------------------------------
        ; End-of-file or I/O error: leave line and length alone
        ;------------------------------------------------------
        mov   @outparm1,tmp0
        ci    tmp0,0
        jne   cfg.line.read.exit
        ;------------------------------------------------------
        ; Length of the work line
        ;------------------------------------------------------
        mov   @fh.reclen,tmp0
        mov   tmp0,@cfg.linelen
        ci    tmp0,0                ; Empty record?
        jeq   cfg.line.read.exit    ; Yes, there is nothing to uppercase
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
cfg.line.read.exit:
        .popregs 2                  ; Pop registers and return to caller
