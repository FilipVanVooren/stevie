* FILE......: cfg.hist.asm
* Purpose...: Keep a history of the files that were loaded or saved
*
* The list lives in RAM (cfg.hist.struct) and is mirrored in a DIS/VAR 80 file
* with one device and filename per record, by default DSK1.STEVHIST. Menu
* "Options → Save settings" writes HISTORY (track or not) and HISTFILE (that
* file) to the settings file; cfg.load reads both back at startup.
*
* Only HISTORY decides whether anything happens: with the flag off no file is
* read, nothing is recorded and no file is written.

***************************************************************
* cfg.hist.init - Install the default history filename
***************************************************************
* bl  @cfg.hist.init
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* @cfg.hist.fname = Default device and filename of the history file
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* Called by cfg.load before the settings file is read, so a HISTFILE
* option in that file overwrites the default. RAM is cleared at boot,
* which leaves the list empty and history switched off.
********|*****|*********************|**************************
cfg.hist.init:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Default device and filename
        ;------------------------------------------------------
        li    tmp0,cfg.hist.fname   ; Destination of the default name
        li    tmp1,cfg.hist.default ; "DSK1.STEVHIST"
        bl    @cfg.hist.copy        ; Store it as a length-prefixed string
        ;------------------------------------------------------
        ; Empty list, records uppercased again
        ;------------------------------------------------------
        clr   @cfg.hist.count       ; No entries yet
        clr   @cfg.hist.pending     ; No deferred write pending
        clr   @cfg.keepcase         ; Settings file keys are uppercased
cfg.hist.init.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* cfg.hist.copy - Store a length-prefixed string as an entry
***************************************************************
* bl  @cfg.hist.copy
*--------------------------------------------------------------
* INPUT
* tmp0 = Destination (cfg.hist.entry.size bytes)
* tmp1 = Pointer to length-prefixed string
*--------------------------------------------------------------
* OUTPUT
* none; characters beyond cfg.hist.path.max are dropped
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.hist.copy:
        clr   tmp2                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp2            ; Length of the source string
        srl   tmp2,8                ; Right align the length
        inc   tmp1                  ; First character of the source
        jmp   cfg.hist.store        ; Store them (returns to our caller)

***************************************************************
* cfg.hist.store - Store characters as a length-prefixed string
***************************************************************
* bl  @cfg.hist.store      (also entered from cfg.hist.copy)
*--------------------------------------------------------------
* INPUT
* tmp0 = Destination (cfg.hist.entry.size bytes)
* tmp1 = Pointer to the characters
* tmp2 = Number of characters
*--------------------------------------------------------------
* OUTPUT
* none; characters beyond cfg.hist.path.max are dropped
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Calls nothing, so it returns through the R11 of its caller - see the
* rule about "b *r11" and BL.
********|*****|*********************|**************************
cfg.hist.store:
        clr   *tmp0                 ; Reset length prefix and first character
        ;------------------------------------------------------
        ; Number of characters that fit in an entry
        ;------------------------------------------------------
        ci    tmp2,cfg.hist.path.max; Longer than an entry can hold?
        jle   cfg.hist.store.keep   ; No, store all of them
        li    tmp2,cfg.hist.path.max; Yes, truncate the path
cfg.hist.store.keep:
        mov   tmp2,tmp3             ; Copy of the number of characters
        sla   tmp3,8                ; Length in the MSB of the prefix
        mov   tmp3,*tmp0            ; Store the length prefix
        inc   tmp0                  ; Characters start after the prefix
        ;------------------------------------------------------
        ; Copy the characters
        ;------------------------------------------------------
cfg.hist.store.loop:
        ci    tmp2,0                ; All characters stored?
        jeq   cfg.hist.store.exit   ; Yes, the string is complete
        movb  *tmp1+,*tmp0          ; Copy character
        inc   tmp0                  ; Next destination
        dec   tmp2                  ; One character less to store
        jmp   cfg.hist.store.loop   ; Continue storing
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.hist.store.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.hist.equal - Compare two length-prefixed paths
***************************************************************
* bl  @cfg.hist.equal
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
* Letters are compared upper case, every other character as it is. The
* routine calls nothing and returns through the R11 of its caller.
********|*****|*********************|**************************
cfg.hist.equal:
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
        jne   cfg.hist.equal.fail   ; No, the paths differ
        ai    tmp0,1                ; First character of the first path
        ai    tmp1,1                ; First character of the second path
        ;------------------------------------------------------
        ; Compare the characters, letters upper case
        ;------------------------------------------------------
cfg.hist.equal.loop:
        ci    tmp3,0                ; All characters compared?
        jeq   cfg.hist.equal.same   ; Yes, the paths are the same

        clr   tmp2                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp0+,tmp2           ; Character of the first path
        ci    tmp2,>6100            ; Lower case 'a' or above?
        jlt   cfg.hist.equal.second ; No, compare it as it is
        ci    tmp2,>7a00            ; Lower case 'z' or below?
        jgt   cfg.hist.equal.second ; No, compare it as it is
        ai    tmp2,->2000           ; Compare it upper case
cfg.hist.equal.second:
        clr   tmp4                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1+,tmp4           ; Character of the second path
        ci    tmp4,>6100            ; Lower case 'a' or above?
        jlt   cfg.hist.equal.check  ; No, compare it as it is
        ci    tmp4,>7a00            ; Lower case 'z' or below?
        jgt   cfg.hist.equal.check  ; No, compare it as it is
        ai    tmp4,->2000           ; Compare it upper case
cfg.hist.equal.check:
        cb    tmp2,tmp4             ; Same character?
        jne   cfg.hist.equal.fail   ; No, the paths differ
        dec   tmp3                  ; One character less to compare
        jne   cfg.hist.equal.loop   ; Continue comparing
        ;------------------------------------------------------
        ; Result of the comparison. TMP2 holds a character while comparing,
        ; so both results are stored explicitly - never return with TMP2 left
        ; holding the last character compared.
        ;------------------------------------------------------
cfg.hist.equal.same:
        seto  tmp2                  ; Flag both paths are the same
        jmp   cfg.hist.equal.exit   ; Return to caller
cfg.hist.equal.fail:
        clr   tmp2                  ; Flag the paths differ
cfg.hist.equal.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.hist.entry - Pointer to an entry of the list
***************************************************************
* bl  @cfg.hist.entry
*--------------------------------------------------------------
* INPUT
* @cfg.hist.index = Entry number (base 0)
*--------------------------------------------------------------
* OUTPUT
* tmp0 = Pointer to that entry
*--------------------------------------------------------------
* Register usage
* tmp1
********|*****|*********************|**************************
cfg.hist.entry:
        li    tmp0,cfg.hist.list    ; First entry of the list
        mov   @cfg.hist.index,tmp1  ; Slots to walk
cfg.hist.entry.walk:
        ci    tmp1,0                ; At the requested entry?
        jeq   cfg.hist.entry.exit   ; Yes, the pointer is ready
        ai    tmp0,cfg.hist.entry.size
        dec   tmp1                  ; One slot less to walk
        jmp   cfg.hist.entry.walk
cfg.hist.entry.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.hist.move - Move bytes inside the history list
***************************************************************
* bl  @cfg.hist.move
*--------------------------------------------------------------
* INPUT
* tmp0 = Source pointer
* tmp1 = Destination pointer
* tmp2 = Number of bytes to move
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* Callers move one entry at a time, so source and destination never
* overlap. All three registers are consumed on the way - a caller that
* continues to move entries keeps its position in @cfg.hist.walk and
* reads it back after the call. Calls nothing, so it returns through
* the R11 of its caller.
********|*****|*********************|**************************
cfg.hist.move:
        ci    tmp2,0                ; All bytes moved?
        jeq   cfg.hist.move.exit    ; Yes, the entry is in place
        movb  *tmp0+,*tmp1          ; Move character
        inc   tmp1                  ; Next destination
        dec   tmp2                  ; One character less to move
        jmp   cfg.hist.move         ; Continue moving
cfg.hist.move.exit:
        b     *r11                  ; Return to caller

***************************************************************
* cfg.hist.find - Locate the new path in the list
***************************************************************
* bl  @cfg.hist.find
*--------------------------------------------------------------
* INPUT
* @cfg.hist.new = Path being added to the list
*--------------------------------------------------------------
* OUTPUT
* @cfg.hist.index = Entry holding the path, cfg.hist.max when the
*                   path is not in the list
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2 (cfg.hist.equal destroys tmp0-tmp4)
********|*****|*********************|**************************
cfg.hist.find:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Walk the list from the most recent entry
        ;------------------------------------------------------
        clr   @cfg.hist.index       ; Start at the first entry
        li    tmp0,cfg.hist.list    ; First entry of the list
        mov   tmp0,@cfg.hist.walk   ; Entry being compared
cfg.hist.find.loop:
        mov   @cfg.hist.index,tmp1  ; Entries left to compare
        c     tmp1,@cfg.hist.count  ; End of the list reached?
        jhe   cfg.hist.find.none    ; Yes, the path is not listed

        mov   @cfg.hist.walk,tmp0   ; Entry to compare
        li    tmp1,cfg.hist.new     ; Path being added
        bl    @cfg.hist.equal       ; Same device and filename?

        ci    tmp2,0                ; Match found?
        jne   cfg.hist.find.exit    ; Yes, the index is the answer
        mov   @cfg.hist.walk,tmp0   ; Next entry - TMP0 walked the compared
        ai    tmp0,cfg.hist.entry.size ; strings and is unusable by now
        mov   tmp0,@cfg.hist.walk   ; Remember where we are
        inc   @cfg.hist.index       ; Next index
        jmp   cfg.hist.find.loop    ; Continue comparing
        ;------------------------------------------------------
        ; Result of the search
        ;------------------------------------------------------
cfg.hist.find.none:
        li    tmp0,cfg.hist.max     ; Marker: the path is not listed
        mov   tmp0,@cfg.hist.index
cfg.hist.find.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.hist.remove - Drop an entry from the list
***************************************************************
* bl  @cfg.hist.remove
*--------------------------------------------------------------
* INPUT
* @cfg.hist.index = Entry to drop (base 0)
*--------------------------------------------------------------
* OUTPUT
* @cfg.hist.count = One entry less
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2 (state lives in cfg.hist.walk and cfg.hist.steps)
********|*****|*********************|**************************
cfg.hist.remove:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Destination of the shift is the entry being dropped
        ;------------------------------------------------------
        bl    @cfg.hist.entry       ; Pointer to that entry
        mov   tmp0,@cfg.hist.walk   ; Entries above it move down here
        ;------------------------------------------------------
        ; Entries that move = count - index - 1
        ;------------------------------------------------------
        mov   @cfg.hist.count,tmp2  ; Entries in the list
        mov   @cfg.hist.index,tmp1  ; Index of the entry being dropped
        neg   tmp1                  ; \ TMP2 = count - index - 1
        a     tmp1,tmp2             ; /
        dec   tmp2                  ; The entry itself is gone
        jeq   cfg.hist.remove.done  ; It was the last entry, nothing to move
        mov   tmp2,@cfg.hist.steps  ; Entries left to move
        ;------------------------------------------------------
        ; Move the tail of the list one slot up
        ;------------------------------------------------------
cfg.hist.remove.loop:
        mov   @cfg.hist.walk,tmp1   ; Destination of this entry
        mov   tmp1,tmp0             ; \ Source is the entry below it
        ai    tmp0,cfg.hist.entry.size ; / (cfg.hist.move copies TMP0 to TMP1)
        li    tmp2,cfg.hist.entry.size ; Bytes per entry
        bl    @cfg.hist.move        ; Move one entry up (destroys tmp0-tmp2)

        mov   @cfg.hist.walk,tmp1   ; Next destination - TMP1 is gone by now
        ai    tmp1,cfg.hist.entry.size
        mov   tmp1,@cfg.hist.walk   ; Remember where we are
        dec   @cfg.hist.steps       ; One entry less to move
        jne   cfg.hist.remove.loop  ; Continue moving entries
        ;------------------------------------------------------
        ; The list holds one entry less
        ;------------------------------------------------------
cfg.hist.remove.done:
        dec   @cfg.hist.count       ; One entry less in the list
cfg.hist.remove.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.hist.drop - Drop the entry the picker has selected
***************************************************************
* bl  @cfg.hist.drop         (cross-bank: stub in bank 3)
*--------------------------------------------------------------
* INPUT
* @parm1 = Entry to drop (base 0)
*--------------------------------------------------------------
* OUTPUT
* @cfg.hist.count = One entry less, unless the index was out of range
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.hist.drop:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Is the index inside the list?
        ;------------------------------------------------------
        mov   @parm1,tmp0           ; Entry to drop
        ci    tmp0,0                ; Negative index?
        jlt   cfg.hist.drop.exit    ; Yes, ignore the request
        c     @cfg.hist.count,tmp0  ; Is the entry past the end of the list?
        jle   cfg.hist.drop.exit    ; Yes, ignore the request
        mov   tmp0,@cfg.hist.index  ; Entry to drop
        bl    @cfg.hist.remove      ; Drop it and shift the list up
        ;------------------------------------------------------
        ; Mirror the list in the history file - only while tracking
        ; is on, which is the only state the picker can show entries
        ;------------------------------------------------------
        mov   @cfg.hist.enabled,tmp0 ; Get the option
        ci    tmp0,0                ; Tracking switched off?
        jeq   cfg.hist.drop.exit    ; Yes, the RAM list is all there is
        bl    @cfg.hist.defer       ; Ask task.hist.save to write the file
cfg.hist.drop.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.hist.defer - Ask task.hist.save to write the list
***************************************************************
* bl  @cfg.hist.defer      (same bank)
*--------------------------------------------------------------
* OUTPUT
* @cfg.hist.pending = 1; slot 5 re-armed for the deferred write
*--------------------------------------------------------------
* Register usage
* none (tmp0-tmp2 preserved)
*--------------------------------------------------------------
* Remarks
* Replaces the synchronous cfg.hist.save the picker's drop used
* to do. A file write blocks TMGR for its duration (~30 frames),
* and the keyboard hook runs inside TMGR: a key still held when
* the block ends is re-delivered as a fresh press, dropping
* another entry (the same re-fire the favorites flag had). The
* record path (cfg.hist.add) still writes inline - it runs
* inside a file operation that blocks anyway, and holding its
* key reloads the same file, which is harmless.
********|*****|*********************|**************************
cfg.hist.defer:
        .pushregs 1                 ; Push return address and registers on stack
        li    tmp0,1                ; A change is pending
        mov   tmp0,@cfg.hist.pending
        bl    @rsslot               ; \ Re-arm the deferred-write slot
              data 5                ; / (writes ~0.1 s after the last change)
        .popregs 1                  ; Pop registers and return to caller

***************************************************************
* cfg.hist.insert - Make the new path the most recent entry
***************************************************************
* bl  @cfg.hist.insert
*--------------------------------------------------------------
* INPUT
* @cfg.hist.new = Path to store
*--------------------------------------------------------------
* OUTPUT
* @cfg.hist.count = Number of entries, never above cfg.hist.max
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2 (state lives in cfg.hist.steps)
********|*****|*********************|**************************
cfg.hist.insert:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Entries that move down one slot
        ;------------------------------------------------------
        mov   @cfg.hist.count,tmp2  ; Entries in the list
        ci    tmp2,cfg.hist.max-1   ; Is there room for one more entry?
        jle   cfg.hist.insert.walk  ; Yes, every entry moves down
        li    tmp2,cfg.hist.max-1   ; No, the least recent entry falls off
cfg.hist.insert.walk:
        mov   tmp2,@cfg.hist.steps  ; Entries left to move
        ci    tmp2,0                ; Nothing to move?
        jeq   cfg.hist.insert.head  ; Yes, store the new path right away
        ;------------------------------------------------------
        ; Source of the first move = list + (steps-1) slots
        ;------------------------------------------------------
        li    tmp0,cfg.hist.list    ; First entry of the list
        mov   @cfg.hist.steps,tmp1  ; Slots to walk
        ai    tmp1,-1               ; The last entry itself does not walk past
cfg.hist.insert.find:
        ci    tmp1,0                ; At the last entry that moves?
        jeq   cfg.hist.insert.at    ; Yes
        ai    tmp0,cfg.hist.entry.size
        dec   tmp1                  ; One slot less to walk
        jmp   cfg.hist.insert.find  ; Continue walking
cfg.hist.insert.at:
        mov   tmp0,@cfg.hist.walk   ; Source of the first entry to move
        ;------------------------------------------------------
        ; Move entries down one slot, starting at the bottom
        ;------------------------------------------------------
cfg.hist.insert.loop:
        mov   @cfg.hist.walk,tmp0   ; Source of this entry
        mov   tmp0,tmp1             ; \ Destination is one slot further down
        ai    tmp1,cfg.hist.entry.size ; /
        li    tmp2,cfg.hist.entry.size ; Bytes per entry
        bl    @cfg.hist.move        ; Move one entry down (destroys tmp0-tmp2)

        mov   @cfg.hist.walk,tmp0   ; Previous entry - TMP0 is gone by now
        ai    tmp0,-cfg.hist.entry.size
        mov   tmp0,@cfg.hist.walk   ; Remember where we are
        dec   @cfg.hist.steps       ; One entry less to move
        jne   cfg.hist.insert.loop  ; Continue moving entries
        ;------------------------------------------------------
        ; The new path becomes the most recent entry
        ;------------------------------------------------------
cfg.hist.insert.head:
        li    tmp0,cfg.hist.list    ; Destination: first entry
        li    tmp1,cfg.hist.new     ; Source: path being added
        bl    @cfg.hist.copy        ; Store it in the list
        ;------------------------------------------------------
        ; One more entry, unless the oldest fell off
        ;------------------------------------------------------
        mov   @cfg.hist.count,tmp0  ; Entries in the list
        ci    tmp0,cfg.hist.max     ; Room for one more?
        jhe   cfg.hist.insert.exit  ; No, the least recent entry fell off
        inc   @cfg.hist.count       ; One entry more
cfg.hist.insert.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.hist.add - Record a file that was loaded or saved
***************************************************************
* bl  @cfg.hist.add      (cross-bank: stub in bank 2)
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to length-prefixed string with device and filename
*--------------------------------------------------------------
* OUTPUT
* none; the list is rewritten to its own file
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* Called by fm.loadsave.cb.indicator3, the callback that runs after a
* file was closed successfully. Nothing happens while HISTORY is off,
* and an I/O error leaves the RAM list correct - only the file stays
* behind. Opening the same file twice moves it to the front instead of
* listing it twice; when it is already the most recent entry the file
* is not rewritten at all.
********|*****|*********************|**************************
cfg.hist.add:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Is history tracking switched on?
        ;------------------------------------------------------
        mov   @cfg.hist.enabled,tmp0 ; Get the option
        ci    tmp0,0                ; Tracking switched off?
        jeq   cfg.hist.add.exit     ; Yes, leave everything alone
        ;------------------------------------------------------
        ; Copy the path into the work buffer
        ;------------------------------------------------------
        mov   @parm1,tmp1           ; Pointer to device and filename
        ci    tmp1,0                ; Path provided?
        jeq   cfg.hist.add.exit     ; No, nothing to record

        clr   tmp2                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp2            ; Length of the path
        srl   tmp2,8                ; Right align the length
        jeq   cfg.hist.add.exit     ; Empty path, nothing to record

        li    tmp0,cfg.hist.new     ; Destination of the copy
        bl    @cfg.hist.copy        ; Store it in the work buffer
        ;------------------------------------------------------
        ; Already the most recent file? Then nothing changes
        ;------------------------------------------------------
        li    tmp0,cfg.hist.list    ; Most recent entry
        li    tmp1,cfg.hist.new     ; Path being added
        bl    @cfg.hist.equal       ; Same file as the last operation?
        ci    tmp2,0                ; Same file?
        jne   cfg.hist.add.exit     ; Yes, the history file is already right
        ;------------------------------------------------------
        ; Move the file to the front of the list
        ;------------------------------------------------------
        bl    @cfg.hist.find        ; Is the file listed somewhere else?
        mov   @cfg.hist.index,tmp0  ; Entry that holds it
        ci    tmp0,cfg.hist.max     ; Not in the list?
        jeq   cfg.hist.add.insert   ; Correct, add it below
        bl    @cfg.hist.remove      ; Yes, drop it and add it again
cfg.hist.add.insert:
        bl    @cfg.hist.insert      ; Make the path the most recent entry
        ;------------------------------------------------------
        ; Mirror the list in the history file
        ;------------------------------------------------------
        bl    @cfg.hist.save        ; Write the history file
cfg.hist.add.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.hist.save - Write the history list to its own file
***************************************************************
* bl  @cfg.hist.save
*--------------------------------------------------------------
* INPUT
* none (@cfg.hist.fname = device and filename)
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = Result of the last file operation
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.hist.save:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Open the history file for output
        ;------------------------------------------------------
        clr   @outparm1             ; Assume the history is saved

        li    tmp0,fh.fopmode.writefile
        mov   tmp0,@fh.fopmode      ; We are going to write a file

        bl    @file.vmem            ; Setup VDP memory ranges

        li    tmp0,io.seq.out.dis.var
        mov   tmp0,@parm1           ; Output mode for DIS/VAR 80

        li    tmp0,cfg.hist.fname   ; Device and filename of the history
        mov   tmp0,@cfg.fname.ptr   ; Open that file, not the settings file

        bl    @cfg.file.open        ; \ i  @parm1 = File type/mode
                                    ; / o  @outparm1 = Result of open operation
        clr   @cfg.fname.ptr        ; Back to the settings file from here on

        mov   @outparm1,tmp0        ; Get result of the open operation
        ci    tmp0,0                ; Could the file be opened?
        jne   cfg.hist.save.exit    ; No, keep the history in RAM only
        ;------------------------------------------------------
        ; Remarks on top of the file
        ;------------------------------------------------------
        li    tmp0,cfg.hist.remarks ; Pointer to list of remark strings
        mov   tmp0,@cfg.list.ptr    ; Start at the first remark
cfg.hist.save.remark:
        mov   @cfg.list.ptr,tmp1    ; Pointer to current remark entry
        mov   *tmp1,tmp1            ; Pointer to next remark string
        ci    tmp1,eol              ; End of list reached?
        jeq   cfg.hist.save.entries ; Yes, write the paths

        bl    @cfg.line.clear       ; Start with an empty work line
        bl    @cfg.line.puts        ; Append the remark
        bl    @cfg.save.record      ; Write the work line to the file

        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.hist.save.close   ; No, close the file and report

        mov   @cfg.list.ptr,tmp0    ; Pointer to current remark entry
        ai    tmp0,2                ; Next remark in the list
        mov   tmp0,@cfg.list.ptr    ; Save pointer to the list
        jmp   cfg.hist.save.remark  ; Continue with next remark
        ;------------------------------------------------------
        ; One path per record, most recent first
        ;------------------------------------------------------
cfg.hist.save.entries:
        clr   @cfg.hist.index       ; Start at the most recent entry
cfg.hist.save.loop:
        mov   @cfg.hist.index,tmp0  ; Entry to write
        c     tmp0,@cfg.hist.count  ; All entries written?
        jhe   cfg.hist.save.close   ; Yes, the file is complete

        bl    @cfg.line.clear       ; Start with an empty work line

        bl    @cfg.hist.entry       ; Pointer to that entry
        mov   tmp0,tmp1             ; Pass the path itself
        bl    @cfg.line.puts        ; Append it to the work line
        bl    @cfg.save.record      ; Write the work line to the file

        mov   @outparm1,tmp0        ; Get result of the write operation
        ci    tmp0,0                ; Is the record written?
        jne   cfg.hist.save.close   ; No, close the file and report
        inc   @cfg.hist.index       ; Next entry
        jmp   cfg.hist.save.loop    ; Continue with next entry
        ;------------------------------------------------------
        ; Close the history file
        ;------------------------------------------------------
cfg.hist.save.close:
        bl    @cfg.file.close       ; Close the history file
cfg.hist.save.exit:
        clr   @fh.fopmode           ; Set FOP mode to idle operation

        bl    @film
              data >83a0,>00,96     ; Clear garbage left-over by DSR calls
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.hist.save.exit.rtn:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* cfg.hist.load - Read the history file into RAM
***************************************************************
* bl  @cfg.hist.load
*--------------------------------------------------------------
* INPUT
* none (@cfg.hist.enabled, @cfg.hist.fname)
*--------------------------------------------------------------
* OUTPUT
* @cfg.hist.count = Number of entries read
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* Called by cfg.load after the settings file is read. A missing history
* file is not an error: the list simply starts empty and the first file
* that is loaded or saved creates it.
*
* Blank lines are ignored, a line that starts with a hash sign is a
* remark and the blanks around a path are dropped, so the file survives
* hand editing. The case of a path is kept as written (cfg.keepcase)
* because directories on network devices can be mixed case.
********|*****|*********************|**************************
cfg.hist.load:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Is history tracking switched on?
        ;------------------------------------------------------
        mov   @cfg.hist.enabled,tmp0 ; Get the option
        ci    tmp0,0                ; Tracking switched off?
        jeq   cfg.hist.load.exit    ; Yes, there is nothing to read
        ;------------------------------------------------------
        ; Open the history file for input
        ;------------------------------------------------------
        clr   @cfg.hist.count       ; Start with an empty list

        li    tmp0,fh.fopmode.readfile
        mov   tmp0,@fh.fopmode      ; We are going to read a file

        bl    @file.vmem            ; Setup VDP memory ranges

        li    tmp0,io.seq.inp.dis.var
        mov   tmp0,@parm1           ; Input mode for DIS/VAR 80

        li    tmp0,cfg.hist.fname   ; Device and filename of the history
        mov   tmp0,@cfg.fname.ptr   ; Open that file, not the settings file

        seto  @cfg.keepcase         ; Keep the case of the paths

        bl    @cfg.file.open        ; \ i  @parm1 = File type/mode
                                    ; / o  @outparm1 = Result of open operation
        clr   @cfg.fname.ptr        ; Back to the settings file from here on

        mov   @outparm1,tmp0        ; Get result of the open operation
        ci    tmp0,0                ; Could the file be opened?
        jeq   cfg.hist.load.read    ; Yes, read the history
        clr   @cfg.keepcase         ; No, records are uppercased again
        jmp   cfg.hist.load.exit    ; Start with an empty list
        ;------------------------------------------------------
        ; Read the file line by line
        ;------------------------------------------------------
cfg.hist.load.read:
        bl    @cfg.line.read        ; Read next line of the history file

        mov   @outparm1,tmp0        ; Get result of the read operation
        ci    tmp0,0                ; Is there a line to process?
        jne   cfg.hist.load.close   ; No, end-of-file or I/O error reached
        ;------------------------------------------------------
        ; Skip the blanks in front of the path
        ;------------------------------------------------------
        li    tmp1,cfg.line         ; Scan pointer
        mov   @cfg.linelen,tmp2     ; Characters left
        ci    tmp2,0                ; Blank line?
        jeq   cfg.hist.load.read    ; Yes, continue with next line
cfg.hist.load.skip:
        clr   tmp3                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp3            ; Get character
        ci    tmp3,cfg.ch.space     ; Blank?
        jne   cfg.hist.load.remark  ; No, this is a path or a remark
        dec   tmp2                  ; Drop the blank
        jeq   cfg.hist.load.read    ; The line was blanks only
        inc   tmp1                  ; Next character
        jmp   cfg.hist.load.skip    ; Continue skipping
        ;------------------------------------------------------
        ; Skip remarks
        ;------------------------------------------------------
cfg.hist.load.remark:
        ci    tmp3,cfg.ch.hash      ; Hash sign?
        jeq   cfg.hist.load.read    ; Yes, the whole line is a remark
        ;------------------------------------------------------
        ; Drop the blanks behind the path
        ;------------------------------------------------------
        mov   tmp1,@cfg.hist.src    ; First character of the path
        mov   tmp2,@cfg.linelen     ; Number of characters so far
        ai    tmp1,-1               ; \ Pointer to the last character
        a     tmp2,tmp1             ; /
cfg.hist.load.trim:
        clr   tmp3                  ; MOVB leaves the LSB, so start from zero
        movb  *tmp1,tmp3            ; Get last character
        ci    tmp3,cfg.ch.space     ; Blank?
        jne   cfg.hist.load.store   ; No, the path is trimmed
        dec   @cfg.linelen          ; Drop the blank
        ai    tmp1,-1               ; Previous character
        jmp   cfg.hist.load.trim    ; Continue trimming
        ;------------------------------------------------------
        ; Store the path as the least recent entry
        ;------------------------------------------------------
cfg.hist.load.store:
        mov   @cfg.hist.count,tmp0  ; Entries in the list
        ci    tmp0,cfg.hist.max     ; Is there room for one more?
        jhe   cfg.hist.load.close   ; No, the list is complete

        mov   tmp0,@cfg.hist.index  ; Entry to fill
        bl    @cfg.hist.entry       ; Pointer to that entry

        mov   @cfg.hist.src,tmp1    ; First character of the path
        mov   @cfg.linelen,tmp2     ; Number of characters in the path
        bl    @cfg.hist.store       ; Store them as a length-prefixed path
        inc   @cfg.hist.count       ; One entry more
        jmp   cfg.hist.load.read    ; Continue with next line
        ;------------------------------------------------------
        ; All lines processed
        ;------------------------------------------------------
cfg.hist.load.close:
        clr   @cfg.keepcase         ; Records are uppercased again
        bl    @cfg.file.close       ; Close the history file
cfg.hist.load.exit:
        clr   @fh.fopmode           ; Set FOP mode to idle operation

        bl    @film
              data >83a0,>00,96     ; Clear garbage left-over by DSR calls
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.hist.load.exit.rtn:
        .popregs 0                  ; Pop registers and return to caller
