* FILE......: cfg.fav.asm
* Purpose...: Keep a list of favorite files and directories
*
* The list lives in RAM (cfg.fav.struct) and is mirrored in a DIS/VAR 80 file
* with one device and filename per record, by default DSK1.STEVFAVS. Menu
* "Options → Save settings" writes FAVORITES (that file) to the settings
* file; cfg.load reads it back at startup.
*
* The list is user-curated: a path is flagged from the file picker (^K in the
* dialog "Open file") and unflagged from the dialog "Favorites" (F1 there).
* Unlike the history nothing happens automatically - with no file loaded or
* saved the list stays as it is.
*
* The list manipulations need the same string helpers the history uses
* (cfg.hist.* and cfg.line.puts, bank 5), but they cannot call them:
* a cross-bank call runs through rom.farjump, which overwrites TMP0-TMP2
* with its own parameters before it jumps to the target - the tmp registers
* carry the caller's values only on the way back. The helpers also read the
* string they store, and a bank-6 ROM address (the default name, the remarks
* on top of the file) reads as bank-5 bytes once the bank is switched.
* cfg.fav.* therefore keeps local copies of the five routines it needs -
* see "Bank-local copies of the history string helpers" below - and calls
* bank 5 only for the file and work-line operations that take their input
* in the parm block: cfg.line.read, cfg.line.clear, cfg.file.open,
* cfg.file.close and cfg.save.record.

***************************************************************
* cfg.fav.init - Install the default favorites filename
***************************************************************
* bl  @cfg.fav.init
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @cfg.fav.fname = Default device and filename of the favorites file
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Remarks
* Called by cfg.load before the settings file is read, so a FAVORITES
* option in that file overwrites the default. RAM is cleared at boot,
* which leaves the list empty.
********|*****|*********************|**************************
cfg.fav.init:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Default device and filename
        ;------------------------------------------------------
        li    tmp0,cfg.fav.fname    ; Destination of the default name
        li    tmp1,cfg.fav.default  ; "DSK1.STEVFAVS" (this bank's ROM)
        bl    @cfg.fav.copy         ; Store it as a length-prefixed string
        ;------------------------------------------------------
        ; Empty list, records uppercased again
        ;------------------------------------------------------
        clr   @cfg.fav.count        ; No entries yet
        clr   @cfg.fav.pending      ; No deferred write pending
        clr   @cfg.keepcase         ; Settings file keys are uppercased
cfg.fav.init.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* cfg.fav.entry - Pointer to an entry of the list
***************************************************************
* bl  @cfg.fav.entry
*--------------------------------------------------------------
* INPUT
* @cfg.fav.index = Entry number (base 0)
*--------------------------------------------------------------
* OUTPUT
* tmp0 = Pointer to that entry
*--------------------------------------------------------------
* Register usage
* tmp1
*--------------------------------------------------------------
* Remarks
* Calls nothing, so it returns through the R11 of its caller.
********|*****|*********************|**************************
cfg.fav.entry:
        li    tmp0,cfg.fav.list     ; First entry of the list
        mov   @cfg.fav.index,tmp1   ; Slots to walk
cfg.fav.entry.walk:
        ci    tmp1,0                ; At the requested entry?
        jeq   cfg.fav.entry.exit    ; Yes, the pointer is ready
        ai    tmp0,cfg.fav.entry.size
        dec   tmp1                  ; One slot less to walk
        jmp   cfg.fav.entry.walk
cfg.fav.entry.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.fav.find - Locate the new path in the list
***************************************************************
* bl  @cfg.fav.find
*--------------------------------------------------------------
* INPUT
* @parm1 = Path being searched for
*--------------------------------------------------------------
* OUTPUT
* @cfg.fav.index = Entry holding the path, cfg.fav.max when the
*                  path is not in the list
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2 (cfg.hist.equal destroys tmp0-tmp4)
********|*****|*********************|**************************
cfg.fav.find:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Walk the list from the first entry
        ;------------------------------------------------------
        clr   @cfg.fav.index        ; Start at the first entry
        li    tmp0,cfg.fav.list     ; First entry of the list
        mov   tmp0,@cfg.fav.walk    ; Entry being compared
cfg.fav.find.loop:
        mov   @cfg.fav.index,tmp1   ; Entries left to compare
        c     tmp1,@cfg.fav.count   ; End of the list reached?
        jhe   cfg.fav.find.none     ; Yes, the path is not listed

        mov   @cfg.fav.walk,tmp0    ; Entry to compare
        mov   @parm1,tmp1           ; Path being searched for
        bl    @cfg.fav.equal        ; Same device and filename?

        ci    tmp2,0                ; Match found?
        jne   cfg.fav.find.exit     ; Yes, the index is the answer
        mov   @cfg.fav.walk,tmp0    ; Next entry - TMP0 walked the compared
        ai    tmp0,cfg.fav.entry.size ; strings and is unusable by now
        mov   tmp0,@cfg.fav.walk    ; Remember where we are
        inc   @cfg.fav.index        ; Next index
        jmp   cfg.fav.find.loop     ; Continue comparing
        ;------------------------------------------------------
        ; Result of the search
        ;------------------------------------------------------
cfg.fav.find.none:
        li    tmp0,cfg.fav.max      ; Marker: the path is not listed
        mov   tmp0,@cfg.fav.index
cfg.fav.find.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.fav.remove - Drop an entry from the list
***************************************************************
* bl  @cfg.fav.remove
*--------------------------------------------------------------
* INPUT
* @cfg.fav.index = Entry to drop (base 0)
*--------------------------------------------------------------
* OUTPUT
* @cfg.fav.count = One entry less
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2 (state lives in cfg.fav.walk and cfg.fav.steps)
********|*****|*********************|**************************
cfg.fav.remove:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Destination of the shift is the entry being dropped
        ;------------------------------------------------------
        bl    @cfg.fav.entry        ; Pointer to that entry
        mov   tmp0,@cfg.fav.walk    ; Entries above it move down here
        ;------------------------------------------------------
        ; Entries that move = count - index - 1
        ;------------------------------------------------------
        mov   @cfg.fav.count,tmp2   ; Entries in the list
        mov   @cfg.fav.index,tmp1   ; Index of the entry being dropped
        neg   tmp1                  ; \ TMP2 = count - index - 1
        a     tmp1,tmp2             ; /
        dec   tmp2                  ; The entry itself is gone
        jeq   cfg.fav.remove.done   ; It was the last entry, nothing to move
        mov   tmp2,@cfg.fav.steps   ; Entries left to move
        ;------------------------------------------------------
        ; Move the tail of the list one slot up
        ;------------------------------------------------------
cfg.fav.remove.loop:
        mov   @cfg.fav.walk,tmp1    ; Destination of this entry
        mov   tmp1,tmp0             ; \ Source is the entry below it
        ai    tmp0,cfg.fav.entry.size ; / (cfg.fav.move copies TMP0 to TMP1)
        li    tmp2,cfg.fav.entry.size ; Bytes per entry
        bl    @cfg.fav.move         ; Move one entry up (destroys tmp0-tmp2)

        mov   @cfg.fav.walk,tmp1    ; Next destination - TMP1 is gone by now
        ai    tmp1,cfg.fav.entry.size
        mov   tmp1,@cfg.fav.walk    ; Remember where we are
        dec   @cfg.fav.steps        ; One entry less to move
        jne   cfg.fav.remove.loop   ; Continue moving entries
        ;------------------------------------------------------
        ; The list holds one entry less
        ;------------------------------------------------------
cfg.fav.remove.done:
        dec   @cfg.fav.count        ; One entry less in the list
cfg.fav.remove.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.fav.toggle - Flag or unflag a file or directory
***************************************************************
* bl  @cfg.fav.toggle       (cross-bank: stub in bank 1)
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to length-prefixed string with device and
*          filename; a directory ends with a period
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >0000 path added to the list, >0001 path dropped
*             from the list, >0002 list full - path not added
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Remarks
* Called by edk.act.cmdb.fav.toggle, the action behind ^K in the
* dialog "Open file". A path that is already flagged is dropped,
* every other path is flagged at the end of the list while there
* is room. A change defers the file write to task.fav.save - a
* synchronous write inside the key action blocked TMGR for the
* duration of the write, and a held key is re-delivered as a
* fresh press when TMGR resumes, toggling the list again (the F1
* double-fire). An I/O error leaves the RAM list correct - only
* the file stays behind.
********|*****|*********************|**************************
cfg.fav.toggle:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Is the path already flagged?
        ;------------------------------------------------------
        bl    @cfg.fav.find         ; Entry holding the path
        mov   @cfg.fav.index,tmp0   ; Entry that holds it
        ci    tmp0,cfg.fav.max      ; Not in the list?
        jeq   cfg.fav.toggle.add    ; Yes, flag it

        ;------------------------------------------------------
        ; Drop the entry and defer writing the favorites file
        ;------------------------------------------------------
        bl    @cfg.fav.remove       ; Drop it and shift the list up
        bl    @cfg.fav.defer        ; Ask task.fav.save to write the file
        li    tmp0,1                ; >0001 the path was dropped
        mov   tmp0,@outparm1
        jmp   cfg.fav.toggle.exit   ; Exit

        ;------------------------------------------------------
        ; Flag the path at the end of the list
        ;------------------------------------------------------
cfg.fav.toggle.add:
        mov   @cfg.fav.count,tmp0   ; Entries in the list
        ci    tmp0,cfg.fav.max      ; Is there room for one more?
        jhe   cfg.fav.toggle.full   ; No, leave the list alone

        mov   tmp0,@cfg.fav.index   ; Entry to fill
        bl    @cfg.fav.entry        ; Pointer to that entry
        mov   @parm1,tmp1           ; Path being flagged
        bl    @cfg.fav.copy         ; Store it as a length-prefixed path
        inc   @cfg.fav.count        ; One entry more
        bl    @cfg.fav.defer        ; Ask task.fav.save to write the file
        clr   @outparm1             ; >0000 the path was added
        jmp   cfg.fav.toggle.exit   ; Exit

        ;------------------------------------------------------
        ; The list is full - the path is not flagged
        ;------------------------------------------------------
cfg.fav.toggle.full:
        li    tmp0,2                ; >0002 the list is full
        mov   tmp0,@outparm1
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.fav.toggle.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.fav.drop - Drop the entry the picker has selected
***************************************************************
* bl  @cfg.fav.drop         (cross-bank: stub in bank 3)
*--------------------------------------------------------------
* INPUT
* @parm1 = Entry to drop (base 0)
*--------------------------------------------------------------
* OUTPUT
* @cfg.fav.count = One entry less, unless the index was out of range
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Remarks
* Called by dialog.fav.delete with F1. A drop defers the file write
* to task.fav.save (see cfg.fav.toggle for why), so the dropped
* path does not come back at the next startup.
********|*****|*********************|**************************
cfg.fav.drop:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Is the index inside the list?
        ;------------------------------------------------------
        mov   @parm1,tmp0           ; Entry to drop
        ci    tmp0,0                ; Negative index?
        jlt   cfg.fav.drop.exit     ; Yes, ignore the request
        c     @cfg.fav.count,tmp0   ; Is the entry past the end of the list?
        jle   cfg.fav.drop.exit     ; Yes, ignore the request
        mov   tmp0,@cfg.fav.index   ; Entry to drop
        bl    @cfg.fav.remove       ; Drop it and shift the list up
        bl    @cfg.fav.defer        ; Ask task.fav.save to write the file
cfg.fav.drop.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.fav.defer - Ask task.fav.save to write the list
***************************************************************
* bl  @cfg.fav.defer       (same bank)
*--------------------------------------------------------------
* OUTPUT
* @cfg.fav.pending = 1; slot 4 re-armed for the deferred write
*--------------------------------------------------------------
* Register usage
* none (tmp0-tmp2 preserved)
*--------------------------------------------------------------
* Remarks
* Replaces the synchronous cfg.fav.save the flag/unflag/drop
* actions used to do. A file write blocks TMGR for its duration
* (~30 frames), and the keyboard hook runs inside TMGR: a key
* still held when the block ends is re-delivered as a fresh
* press, toggling the list again - "Added to favorites" followed
* immediately by "Favorite removed". Deferring the write keeps
* the key action short; task.fav.save postpones the write while
* the key is still held, so one press toggles once.
********|*****|*********************|**************************
cfg.fav.defer:
        .pushregs 1                 ; Push return address and registers on stack
        li    tmp0,1                ; A change is pending
        mov   tmp0,@cfg.fav.pending
        bl    @rsslot               ; \ Re-arm the deferred-write slot
              data 4                ; / (writes ~0.1 s after the last change)
        .popregs 1                  ; Pop registers and return to caller

***************************************************************
* cfg.fav.save - Write the favorites list to its own file
***************************************************************
* bl  @cfg.fav.save
*--------------------------------------------------------------
* INPUT
* none (@cfg.fav.fname = device and filename)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Result of the last file operation
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.fav.save:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Open the favorites file for output
        ;------------------------------------------------------
        clr   @outparm1             ; Assume the favorites are saved

        li    tmp0,fh.fopmode.writefile
        mov   tmp0,@fh.fopmode      ; We are going to write a file

        bl    @file.vmem            ; Setup VDP memory ranges

        li    tmp0,io.seq.out.dis.var
        mov   tmp0,@parm1           ; Output mode for DIS/VAR 80

        li    tmp0,cfg.fav.fname    ; Device and filename of the favorites
        mov   tmp0,@cfg.fname.ptr   ; Open that file, not the settings file

        bl    @cfg.file.open        ; \ i  @parm1 = File type/mode
                                    ; / o  @outparm1 = Result of open operation
        clr   @cfg.fname.ptr        ; Back to the settings file from here on

        mov   @outparm1,tmp0        ; Get result of the open operation
        ci    tmp0,0                ; Could the file be opened?
        jne   cfg.fav.save.exit     ; No, keep the favorites in RAM only
        ;------------------------------------------------------
        ; Remarks on top of the file
        ;------------------------------------------------------
        li    tmp0,cfg.fav.remarks  ; Pointer to list of remark strings
        mov   tmp0,@cfg.list.ptr    ; Start at the first remark
cfg.fav.save.remark:
        mov   @cfg.list.ptr,tmp1    ; Pointer to current remark entry
        mov   *tmp1,tmp1            ; Pointer to next remark string
        ci    tmp1,eol              ; End of list reached?
        jeq   cfg.fav.save.entries  ; Yes, write the paths

        bl    @cfg.line.clear       ; Start with an empty work line (bank 5)
        bl    @cfg.fav.puts         ; Append the remark (this bank's ROM)
        bl    @cfg.save.record      ; Write the work line to the file

        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.fav.save.close    ; No, close the file and report

        mov   @cfg.list.ptr,tmp0    ; Pointer to current remark entry
        ai    tmp0,2                ; Next remark in the list
        mov   tmp0,@cfg.list.ptr    ; Save pointer to the list
        jmp   cfg.fav.save.remark   ; Continue with next remark
        ;------------------------------------------------------
        ; One path per record, in the order flagged
        ;------------------------------------------------------
cfg.fav.save.entries:
        clr   @cfg.fav.index        ; Start at the first entry
cfg.fav.save.loop:
        mov   @cfg.fav.index,tmp0   ; Entry to write
        c     tmp0,@cfg.fav.count   ; All entries written?
        jhe   cfg.fav.save.close    ; Yes, the file is complete

        bl    @cfg.line.clear       ; Start with an empty work line

        bl    @cfg.fav.entry        ; Pointer to that entry
        mov   tmp0,tmp1             ; Pass the path itself
        bl    @cfg.fav.puts         ; Append it to the work line
        bl    @cfg.save.record      ; Write the work line to the file

        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.fav.save.close    ; No, close the file and report
        inc   @cfg.fav.index        ; Next entry
        jmp   cfg.fav.save.loop     ; Continue with next entry
        ;------------------------------------------------------
        ; Close the favorites file
        ;------------------------------------------------------
cfg.fav.save.close:
        bl    @cfg.file.close       ; Close the favorites file
cfg.fav.save.exit:
        clr   @fh.fopmode           ; Set FOP mode to idle operation

        bl    @film
              data >83a0,>00,96     ; Clear garbage left-over by DSR calls
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.fav.save.exit.rtn:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.fav.load - Read the favorites file into RAM
***************************************************************
* bl  @cfg.fav.load
*--------------------------------------------------------------
* INPUT
* none (@cfg.fav.fname)
*--------------------------------------------------------------
* OUTPUT
* @cfg.fav.count = Number of entries read
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Called by cfg.load after the settings file is read. A missing
* favorites file is not an error: the list simply starts empty and
* the first file that is flagged creates it.
*
* Blank lines are ignored, a line that starts with a hash sign is a
* remark and the blanks around a path are dropped, so the file survives
* hand editing. The case of a path is kept as written (cfg.keepcase)
* because directories on network devices can be mixed case.
********|*****|*********************|**************************
cfg.fav.load:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Open the favorites file for input
        ;------------------------------------------------------
        clr   @cfg.fav.count        ; Start with an empty list

        li    tmp0,fh.fopmode.readfile
        mov   tmp0,@fh.fopmode      ; We are going to read a file

        bl    @file.vmem            ; Setup VDP memory ranges

        li    tmp0,io.seq.inp.dis.var
        mov   tmp0,@parm1           ; Input mode for DIS/VAR 80

        li    tmp0,cfg.fav.fname    ; Device and filename of the favorites
        mov   tmp0,@cfg.fname.ptr   ; Open that file, not the settings file

        seto  @cfg.keepcase         ; Keep the case of the paths

        bl    @cfg.file.open        ; \ i  @parm1 = File type/mode
                                    ; / o  @outparm1 = Result of open operation
        clr   @cfg.fname.ptr        ; Back to the settings file from here on

        mov   @outparm1,tmp0        ; Get result of the open operation
        ci    tmp0,0                ; Could the file be opened?
        jeq   cfg.fav.load.read     ; Yes, read the favorites
        clr   @cfg.keepcase         ; No, records are uppercased again
        jmp   cfg.fav.load.exit     ; Start with an empty list
        ;------------------------------------------------------
        ; Read the file line by line
        ;------------------------------------------------------
cfg.fav.load.read:
        bl    @cfg.line.read        ; Read next line of the favorites file

        mov   @outparm1,tmp0        ; Get result of the read operation
        ci    tmp0,0                ; Is there a line to process?
        jne   cfg.fav.load.close    ; No, end-of-file or I/O error reached
        ;------------------------------------------------------
        ; Skip the blanks in front of the path
        ;------------------------------------------------------
        li    tmp1,cfg.line         ; Scan pointer
        mov   @cfg.linelen,tmp2     ; Characters left
        ci    tmp2,0                ; Blank line?
        jeq   cfg.fav.load.read     ; Yes, continue with next line
cfg.fav.load.skip:
        clr   tmp3                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp3            ; Get character
        ci    tmp3,cfg.ch.space     ; Blank?
        jne   cfg.fav.load.remark   ; No, this is a path or a remark
        dec   tmp2                  ; Drop the blank
        jeq   cfg.fav.load.read     ; The line was blanks only
        inc   tmp1                  ; Next character
        jmp   cfg.fav.load.skip     ; Continue skipping
        ;------------------------------------------------------
        ; Skip remarks
        ;------------------------------------------------------
cfg.fav.load.remark:
        ci    tmp3,cfg.ch.hash      ; Hash sign?
        jeq   cfg.fav.load.read     ; Yes, the whole line is a remark
        ;------------------------------------------------------
        ; Drop the blanks behind the path
        ;------------------------------------------------------
        mov   tmp1,@cfg.fav.src     ; First character of the path
        mov   tmp2,@cfg.linelen     ; Number of characters so far
        ai    tmp1,-1               ; \ Pointer to the last character
        a     tmp2,tmp1             ; /
cfg.fav.load.trim:
        clr   tmp3                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp3            ; Get last character
        ci    tmp3,cfg.ch.space     ; Blank?
        jne   cfg.fav.load.store    ; No, the path is trimmed
        dec   @cfg.linelen          ; Drop the blank
        ai    tmp1,-1               ; Previous character
        jmp   cfg.fav.load.trim     ; Continue trimming
        ;------------------------------------------------------
        ; Store the path at the end of the list
        ;------------------------------------------------------
cfg.fav.load.store:
        mov   @cfg.fav.count,tmp0   ; Entries in the list
        ci    tmp0,cfg.fav.max      ; Is there room for one more?
        jhe   cfg.fav.load.close    ; No, the list is complete

        mov   tmp0,@cfg.fav.index   ; Entry to fill
        bl    @cfg.fav.entry        ; Pointer to that entry

        mov   @cfg.fav.src,tmp1     ; First character of the path
        mov   @cfg.linelen,tmp2     ; Number of characters in the path
        bl    @cfg.fav.store        ; Store them as a length-prefixed path
        inc   @cfg.fav.count        ; One entry more
        jmp   cfg.fav.load.read     ; Continue with next line
        ;------------------------------------------------------
        ; All lines processed
        ;------------------------------------------------------
cfg.fav.load.close:
        clr   @cfg.keepcase         ; Records are uppercased again
        bl    @cfg.file.close       ; Close the favorites file
cfg.fav.load.exit:
        clr   @fh.fopmode           ; Set FOP mode to idle operation

        bl    @film
              data >83a0,>00,96     ; Clear garbage left-over by DSR calls
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.fav.load.exit.rtn:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* Bank-local copies of the history string helpers
***************************************************************
* Local copies of cfg.hist.copy, cfg.hist.store, cfg.hist.equal,
* cfg.hist.move and cfg.line.puts/cfg.line.put (all bank 5), with the
* same contracts - see the module header for why they cannot be called
* across banks. Keep them in step with the history versions: the
* history and the favorites list share the entry size (cfg.fav.entry.size
* is cfg.hist.entry.size) and the comparison rules.

***************************************************************
* cfg.fav.copy - Store a length-prefixed string as an entry
***************************************************************
* bl  @cfg.fav.copy
*--------------------------------------------------------------
* INPUT
* tmp0 = Destination (cfg.fav.entry.size bytes)
* tmp1 = Pointer to the length-prefixed string; this bank's ROM
*        or RAM - never another bank's ROM address
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3 (cfg.fav.store destroys them)
*--------------------------------------------------------------
* Remarks
* Tail-jumps into cfg.fav.store, which returns to our caller.
********|*****|*********************|**************************
cfg.fav.copy:
        clr   tmp2                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp2            ; Length of the source string
        srl   tmp2,8                ; Right align the length
        inc   tmp1                  ; First character of the source
        jmp   cfg.fav.store         ; Store them (returns to our caller)

***************************************************************
* cfg.fav.store - Store characters as a length-prefixed string
***************************************************************
* bl  @cfg.fav.store
*--------------------------------------------------------------
* INPUT
* tmp0 = Destination (cfg.fav.entry.size bytes)
* tmp1 = Pointer to the characters
* tmp2 = Number of characters
*--------------------------------------------------------------
* OUTPUT
* none; characters beyond cfg.fav.path.max are dropped
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Calls nothing, so it returns through the R11 of its caller - see the
* rule about "b *r11" and BL.
********|*****|*********************|**************************
cfg.fav.store:
        clr   *tmp0                 ; Reset length prefix and first character
        ;------------------------------------------------------
        ; Number of characters that fit in an entry
        ;------------------------------------------------------
        ci    tmp2,cfg.fav.path.max ; Longer than an entry can hold?
        jle   cfg.fav.store.keep    ; No, store all of them
        li    tmp2,cfg.fav.path.max ; Yes, truncate the path
cfg.fav.store.keep:
        mov   tmp2,tmp3             ; Copy of the number of characters
        sla   tmp3,8                ; Length in the MSB of the prefix
        mov   tmp3,*tmp0            ; Store the length prefix
        inc   tmp0                  ; Characters start after the prefix
        ;------------------------------------------------------
        ; Copy the characters
        ;------------------------------------------------------
cfg.fav.store.loop:
        ci    tmp2,0                ; All characters stored?
        jeq   cfg.fav.store.exit    ; Yes, the string is complete
        movb  *tmp1+,*tmp0          ; Copy character
        inc   tmp0                  ; Next destination
        dec   tmp2                  ; One character less to store
        jmp   cfg.fav.store.loop    ; Continue storing
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.fav.store.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.fav.equal - Compare two length-prefixed paths
***************************************************************
* bl  @cfg.fav.equal
*--------------------------------------------------------------
* INPUT
* tmp0 = Pointer to the first path
* tmp1 = Pointer to the second path
*--------------------------------------------------------------
* OUTPUT
* tmp2 = >ffff both paths are the same, else >0000
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
*--------------------------------------------------------------
* Remarks
* Letters are compared upper case, every other character as it is.
* The routine calls nothing and returns through the R11 of its caller.
********|*****|*********************|**************************
cfg.fav.equal:
        clr   tmp2                  ; Assume the paths differ
        ;------------------------------------------------------
        ; Both paths must have the same length
        ;------------------------------------------------------
        clr   tmp3                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp0,tmp3            ; Length of the first path
        srl   tmp3,8                ; Right align the length

        clr   tmp4                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp4            ; Length of the second path
        srl   tmp4,8                ; Right align the length

        c     tmp3,tmp4             ; Same number of characters?
        jne   cfg.fav.equal.fail    ; No, the paths differ
        ai    tmp0,1                ; First character of the first path
        ai    tmp1,1                ; First character of the second path
        ;------------------------------------------------------
        ; Compare the characters, letters upper case
        ;------------------------------------------------------
cfg.fav.equal.loop:
        ci    tmp3,0                ; All characters compared?
        jeq   cfg.fav.equal.same    ; Yes, the paths are the same

        clr   tmp2                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp0+,tmp2           ; Character of the first path
        ci    tmp2,>6100            ; Lower case 'a' or above?
        jlt   cfg.fav.equal.second  ; No, compare it as it is
        ci    tmp2,>7a00            ; Lower case 'z' or below?
        jgt   cfg.fav.equal.second  ; No, compare it as it is
        ai    tmp2,->2000           ; Compare it upper case
cfg.fav.equal.second:
        clr   tmp4                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1+,tmp4           ; Character of the second path
        ci    tmp4,>6100            ; Lower case 'a' or above?
        jlt   cfg.fav.equal.check   ; No, compare it as it is
        ci    tmp4,>7a00            ; Lower case 'z' or below?
        jgt   cfg.fav.equal.check   ; No, compare it as it is
        ai    tmp4,->2000           ; Compare it upper case
cfg.fav.equal.check:
        cb    tmp2,tmp4             ; Same character?
        jne   cfg.fav.equal.fail    ; No, the paths differ
        dec   tmp3                  ; One character less to compare
        jne   cfg.fav.equal.loop    ; Continue comparing
        ;------------------------------------------------------
        ; Result of the comparison. TMP2 holds a character while comparing,
        ; so both results are stored explicitly - never return with TMP2
        ; left holding the last character compared.
        ;------------------------------------------------------
cfg.fav.equal.same:
        seto  tmp2                  ; Flag both paths are the same
        jmp   cfg.fav.equal.exit    ; Return to caller
cfg.fav.equal.fail:
        clr   tmp2                  ; Flag the paths differ
cfg.fav.equal.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.fav.move - Move bytes inside the list
***************************************************************
* bl  @cfg.fav.move
*--------------------------------------------------------------
* INPUT
* tmp0 = Pointer to the source bytes
* tmp1 = Pointer to the destination
* tmp2 = Number of bytes
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* Calls nothing, so it returns through the R11 of its caller.
********|*****|*********************|**************************
cfg.fav.move:
        ci    tmp2,0                ; All bytes moved?
        jeq   cfg.fav.move.exit     ; Yes, the entry is in place
        movb  *tmp0+,*tmp1          ; Move character
        inc   tmp1                  ; Next destination
        dec   tmp2                  ; One character less to move
        jmp   cfg.fav.move          ; Continue moving
cfg.fav.move.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.fav.puts - Append a string to the settings work line
***************************************************************
* bl  @cfg.fav.puts
*--------------------------------------------------------------
* INPUT
* tmp1 = Pointer to the length-prefixed string; this bank's ROM
*        or RAM - never another bank's ROM address
*--------------------------------------------------------------
* OUTPUT
* @cfg.linelen = Characters in the work line afterwards
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Local copy of cfg.line.puts and cfg.line.put (bank 5): the work line
* is RAM (cfg.line), so bank 6 can append to it directly. The routine
* calls nothing and returns through the R11 of its caller.
********|*****|*********************|**************************
cfg.fav.puts:
        ci    tmp1,0                ; String provided?
        jeq   cfg.fav.puts.exit     ; No, nothing to append
        movb  *tmp1+,tmp2           ; Get length of string (MSB); MOVB steps by one
        srl   tmp2,8                ; Right align the length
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
cfg.fav.puts.loop:
        ci    tmp2,0                ; All characters copied?
        jeq   cfg.fav.puts.done     ; Yes, update the length
        c     tmp0,tmp3             ; Work line full?
        jhe   cfg.fav.puts.done     ; Yes, drop the remaining characters
        movb  *tmp1+,*tmp0          ; Copy character
        inc   tmp0                  ; Next destination
        dec   tmp2                  ; One character less to copy
        jmp   cfg.fav.puts.loop     ; Next character
        ;------------------------------------------------------
        ; Update length of work line
        ;------------------------------------------------------
cfg.fav.puts.done:
        li    tmp1,cfg.line         ; \ Calculate number of characters
        neg   tmp1                  ; | TMP1 = -cfg.line
        a     tmp1,tmp0             ; / TMP0 = length of work line
        mov   tmp0,@cfg.linelen     ; Save length
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.fav.puts.exit:
        b     *r11                  ; Return to caller

***************************************************************
* Favorites file definitions
***************************************************************
* The default name of the favorites file and the remarks written
* on top of it. The settings table in data.cfg.asm (bank 5) holds
* the FAVORITES option; this module owns the file itself, which is
* why its name and remarks live here and not in data.cfg.asm.
********|*****|*********************|**************************
cfg.fav.default     stri  'DSK1.STEVFAVS'
                    even
cfg.fav.remarks:
        data  cfg.fav.header1
        data  cfg.fav.header2
        data  eol
cfg.fav.header1   stri  '# STEVIE FAVORITES - FILES AND DIRECTORIES FLAGGED BY THE USER'
                    even
cfg.fav.header2   stri  '# ONE PATH PER RECORD; A HASH SIGN STARTS A REMARK LINE'
                    even