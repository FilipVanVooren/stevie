* FILE......: fh.file.read.edb.asm
* Purpose...: File reader module

***************************************************************
* fh.file.read.edb
* Read or insert file into editor buffer
***************************************************************
*  bl   @fh.file.read.edb
*--------------------------------------------------------------
* INPUT
* parm1 = Pointer to length-prefixed filename descriptor
* parm2 = Pointer to callback function "Before Open file"
* parm3 = Pointer to callback function "Read line from file"
* parm4 = Pointer to callback function "Close file"
* parm5 = Pointer to callback function "File I/O error"
* parm6 = Pointer to callback function "Memory full"
* @fh.line = Line number to insert file at or >FFFF if new file.
* @fh.workmode = Work mode (used in callbacks)
*
* Callbacks can be skipped by passing >0000 as pointer.
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Remarks
* @fh.temp1 =  >ffff if loading new file into editor buffer
*              >0000 if inserting file at line in editor buffer
********|*****|*********************|**************************
fh.file.read.edb:
        .pushregs 3                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Initialisation
        ;------------------------------------------------------  
        clr   @fh.records           ; Reset records counter
        clr   @fh.counter           ; Clear internal counter
        clr   @fh.pabstat           ; Clear copy of VDP PAB status byte
        clr   @fh.ioresult          ; Clear status register contents     
        ;------------------------------------------------------
        ; Save parameters / callback functions
        ;------------------------------------------------------
        li    tmp0,fh.fopmode.readfile
                                    ; We are going to read a file
        mov   tmp0,@fh.fopmode      ; Set file operations mode

        mov   @parm1,@fh.fname.ptr  ; Pointer to file descriptor
        mov   @parm2,@fh.callback1  ; Callback function "Open file"
        mov   @parm3,@fh.callback2  ; Callback function "Read line from file"
        mov   @parm4,@fh.callback3  ; Callback function "Close file"
        mov   @parm5,@fh.callback4  ; Callback function "File I/O error"
        mov   @parm6,@fh.callback5  ; Callback function "Memory full error"
        li    tmp0,fh.file.pab.header
        mov   tmp0,@fh.pabtpl.ptr   ; PAB template for DIS/VAR 80
        li    tmp0,io.seq.inp.dis.var
        mov   tmp0,@fh.filetype     ; File type/mode (becomes PAB byte 1)
        seto  @fh.reclen.pref       ; Store records length-prefixed
        ;------------------------------------------------------
        ; Asserts: the callback pointers must be sane
        ;------------------------------------------------------
        bl    @fh.cbs.assert        ; Validate @fh.callback1..5
        ;------------------------------------------------------
        ; Call callback "Before Open file"
        ;------------------------------------------------------
fh.file.read.edb.load1:   
        mov   @fh.callback1,tmp0
        jeq   fh.file.read.edb.open
                                    ; Skip callback
        bl    *tmp0                 ; Run callback function
        ;------------------------------------------------------
        ; Open file: PAB template + descriptor + open + status
        ;------------------------------------------------------
fh.file.read.edb.open:
        bl    @fh.file.open         ; \ i  @fh.pabtpl.ptr, @fh.fname.ptr,
                                    ; |    @fh.filetype
                                    ; / o  @outparm1, @fh.pabstat, @fh.ioresult
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   fh.file.read.edb.check_setpage
                                    ; No error, continue processing file (1a)
                                    ; No error, continue processing file (1a)
        ;------------------------------------------------------
        ; File error
        ;------------------------------------------------------
fh.file.read.edb.err:
        b     @fh.file.read.edb.error  
                                    ; IO error occured
        ;------------------------------------------------------
        ; 1a: Check if SAMS page needs to be increased
        ;------------------------------------------------------ 
fh.file.read.edb.check_setpage:
        mov   @edb.next_free.ptr,tmp0
                                    ;--------------------------
                                    ; Assert
                                    ;-------------------------- 
        ci    tmp0,edb.top + edb.size
                                    ; Insane address ?
        jgt   fh.file.read.crash    ; Yes, crash!
        jmp   fh.file.read.pagof    ; Keep the page, but check its mapping
        ;------------------------------------------------------
        ; Check failed, crash CPU! (the callback asserts live in
        ; fh.cbs.assert; this one guards the SAMS pointer)
        ;------------------------------------------------------
fh.file.read.crash:
        mov   r11,@>ffce            ; \ Save caller address
        bl    @cpu.crash            ; / Crash and halt system
fh.file.read.pagof:
                                    ;--------------------------
                                    ; Check for page overflow
                                    ;-------------------------- 
        andi  tmp0,>0fff            ; Get rid of highest nibble        
        ai    tmp0,fh.line.size     ; Room for the longest line: a record of
                                    ; fh.rec.length characters plus its length
                                    ; word. The compare below leaves another 16
                                    ; bytes for rounding the line up.
        ci    tmp0,>1000 - 16       ; 4K boundary reached?
        jlt   fh.file.read.edb.setpage
                                    ; Keep the page, but check its mapping
        ;------------------------------------------------------
        ; 1a2: Grow the text run by one page (bank 6,
        ; sams.pool.asm). The run grows contiguously from the
        ; buffer's base page: extend takes the page directly
        ; above the current top if it is free, so a full pool
        ; aborts the load gracefully via the "Memory full"
        ; callback instead of crashing. The base is the
        ; buffer's lowest page (edb.sams.lopage - >40 in the
        ; single-file model, the slot's txstart once multi-file
        ; loads run); the loader tracks the top itself
        ; (@fh.sams.hipage); the pool's resident bound
        ; @edb.block.end grows with the run.
        ;------------------------------------------------------
        mov   @fh.sams.hipage,tmp0
        mov   @edb.sams.lopage,tmp1     ; Run base = lowest buffer page
        dec   tmp1
        s     tmp1,tmp0             ; tmp0 = hipage - (base-1) = run length
        mov   tmp0,@parm2           ; parm2 = run length
        mov   @edb.sams.lopage,tmp0
        mov   tmp0,@parm1           ; parm1 = run start
        bl    @sams.pool.extend     ; \ i  @parm1 = run start
                                    ; /    i  @parm2 = run length
                                    ; /    o  @outparm1 = 1 taken, 0 = none
                                    ; The callee honours a status contract
                                    ; (WIP §26 fix 2): Z set <=> refused, so
                                    ; the bare JEQ below is sound even though
                                    ; MOV stores no flags - hardening it with
                                    ; a ci here does NOT fit (bank 2 sits at
                                    ; its ceiling), the contract lives in the
                                    ; pool module instead
        mov   @outparm1,tmp1
        jeq   fh.file.read.edb.memfull
                                    ; Pool exhausted - abort load
        inc   @fh.sams.hipage       ; Track the loader's top page
        inc   @edb.block.end        ; The text run grew by one page
        mov   @edb.top.ptr,@edb.next_free.ptr
                                    ; Start at top of SAMS page again
        ;------------------------------------------------------
        ; 1c: Switch to SAMS page
        ;------------------------------------------------------ 
fh.file.read.edb.setpage:
        c     @fh.sams.hipage,@tv.sams.c000
        jeq   fh.file.read.edb.record
                                    ; A display callback can map a different
                                    ; text page. Restore the file-write page
                                    ; before reading the next record.
        mov   @fh.sams.hipage,tmp0
        mov   @edb.top.ptr,tmp1
        bl    @xsams.page.set       ; Set SAMS page
                                    ; \ i  tmp0 = SAMS page number
                                    ; / i  tmp1 = Memory address

        mov   @fh.sams.hipage,@tv.sams.c000
                                    ; Sync SAMS window. Important!                                    
        ;------------------------------------------------------
        ; 1d: Fill new SAMS page with garbage (debug only)
        ;------------------------------------------------------ 
        ; bl  @film
        ;     data >c000,>99,4092
        ;------------------------------------------------------
        ; Step 2: Read file record
        ;------------------------------------------------------
fh.file.read.edb.record:        
        inc   @fh.records           ; Update counter        
        ;------------------------------------------------------
        ; 2: Read file record - the shared protocol reads the
        ;    record into the next free slot of the editor buffer,
        ;    length-prefixed (the old steps 2 and 3a/3b)
        ;------------------------------------------------------
        mov   @edb.next_free.ptr,@fh.ram.ptr ; Record destination
        bl    @fh.file.read.rec     ; \ i  @fh.ram.ptr, @fh.reclen.pref
                                    ; /    o  @outparm1, @fh.pabstat,
                                    ;        @fh.ioresult, @fh.reclen
        mov   @outparm1,tmp0
        ci    tmp0,0
        jne   fh.file.read.edb.error
                                    ; End-of-file or I/O error: handle it
        ;------------------------------------------------------
        ; 2c: Calculate kilobytes processed
        ;------------------------------------------------------
        bl    @fh.counter.add       ; @fh.reclen bytes transferred
        ;------------------------------------------------------
        ; 2e: Check if we need to insert index entry
        ;------------------------------------------------------ 
        mov   @fh.temp1,tmp0        ; \ Is flag "new file" set?
        ci    tmp0,>ffff            ; /
        jeq   fh.file.read.edb.checkempty
                                    ; Flag is set, so just load file
        ;------------------------------------------------------
        ; 2f: Insert new index entry (index reorg)
        ;------------------------------------------------------ 
        mov   @fh.line,@parm1      
        mov   @edb.lines,@parm2

        ; The index reorg may run in bank 6 and has to return here:
        ; pass this bank's write address along (see idx.insert.asm).
        li    tmp0,bankid
        mov   tmp0,@parm3

        bl    @idx.entry.insert     ; Reorganize index
                                    ; \ i  parm1 = Line for insert
                                    ; / i  parm2 = Last line to reorg
        ;------------------------------------------------------
        ; 2d: Empty line? The record is otherwise in the buffer
        ;------------------------------------------------------
fh.file.read.edb.checkempty:
        ;------------------------------------------------------
        ; Index run growth (M1 step 4B): the record at line L
        ; writes an index slot on page L/2048 - at a page
        ; boundary, ensure the active slot's index run covers
        ; that page plus the reorg margin page (bank 8 helper:
        ; sams.pool.extend + ixlen maintenance in the FCB).
        ; Pool exhausted -> the "Index full." path below.
        ;------------------------------------------------------
        mov   @fh.line,tmp0
        andi  tmp0,>07ff
        jne   fh.file.read.edb.checkempty.cont
        mov   @fh.line,@parm1
        bl    @edb.file.ixensure     ; \ i  @parm1 = line number
                                    ; /    o  @outparm1 = 1 ok, 0 = pool full
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   fh.file.read.edb.memfull
fh.file.read.edb.checkempty.cont:
        mov   @edb.next_free.ptr,@parm2      ; Needed in step 4b (index update)
        mov   @fh.reclen,tmp2
        jeq   fh.file.read.edb.prepindex.emptyline
                                    ; Handle empty line
        ;------------------------------------------------------
        ; 3c: Align pointer for next line
        ;------------------------------------------------------ 
        inct  @edb.next_free.ptr    ; Keep pointer synced with the record
        a     tmp2,@edb.next_free.ptr  ; Add line length 
        mov   @edb.next_free.ptr,tmp0  ; \ Round up to next multiple of 16.
        neg   tmp0                  ; | tmp0 = tmp0 + (-tmp0 & 15)
        andi  tmp0,15               ; | Hacker's Delight 2nd Edition
        a     tmp0,@edb.next_free.ptr  ; / Chapter 2
        ;------------------------------------------------------
        ; Step 4: Update index
        ;------------------------------------------------------
fh.file.read.edb.prepindex:
        mov   @fh.line,@parm1       ; parm1 = Line number
                                    ; parm2 = Must allready be set!
        mov   @fh.sams.hipage,@parm3
                                    ; parm3 = SAMS page number
                                    
        jmp   fh.file.read.edb.updindex
                                    ; Update index
        ;------------------------------------------------------
        ; 4a: Special handling for empty line
        ;------------------------------------------------------
fh.file.read.edb.prepindex.emptyline:
        mov   @fh.line,@parm1       ; parm1 = Line number
        clr   @parm2                ; parm2 = Pointer to >0000
        seto  @parm3                ; parm3 = SAMS not used >FFFF
        ;------------------------------------------------------
        ; 4b: Do actual index update
        ;------------------------------------------------------                                    
fh.file.read.edb.updindex:                
        bl    @idx.entry.update     ; Update index 
                                    ; \ i  parm1    = Line num in editor buffer
                                    ; | i  parm2    = Pointer to line in EB
                                    ; | i  parm3    = SAMS page
                                    ; | o  outparm1 = Pointer to updated index
                                    ; /               entry     
        ;------------------------------------------------------
        ; Step 5: Callback "Read line from file"
        ;------------------------------------------------------
fh.file.read.edb.display:
        mov   @fh.callback2,tmp0    ; Get pointer to Callback
                                    ;   "Read line from file"
        jeq   fh.file.read.edb.next
                                    ; Skip callback        
        bl    *tmp0                 ; Run callback function                                    
        ;------------------------------------------------------
        ; 5a: Prepare for next record
        ;------------------------------------------------------
fh.file.read.edb.next:
        inc   @fh.line              ; lines++
        inc   @edb.lines            ; total lines++

        mov   @edb.lines,tmp0
        ci    tmp0,>fffe            ; Maximum line in index reached?
                                    ; 32 index pages x 2048 slots, minus
                                    ; the one slot the reorg may shift
                                    ; past the last line (65535).
        jle   fh.file.read.edb.check.interrupt
                                    ; Not yet, next record
        ;------------------------------------------------------
        ; 5b: Index or editor memory full. Close file and exit
        ;------------------------------------------------------
fh.file.read.edb.memfull:
        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage

        bl    @_fh.file.read.edb.abort
                                    ; Free the partial pages, restore
                                    ; SAMS windows
        ;------------------------------------------------------
        ; Callback "Memory full error"
        ;------------------------------------------------------
        mov   @fh.callback5,tmp0      ; Get pointer to Callback "File I/O error"
        jeq   fh.file.read.edb.prexit ; Skip callback
        bl    *tmp0                   ; Run callback function  
        jmp   fh.file.read.edb.prexit
        ;------------------------------------------------------
        ; 5c: Check for keyboard interrupt <FCTN-4>
        ;------------------------------------------------------
fh.file.read.edb.check.interrupt:
        bl    @>0020                ; Check keyboard. Destroys r12
        jne   !                     ; No FCTN-4 pressed
        ;------------------------------------------------------
        ; Interrupt occured
        ;------------------------------------------------------
        li    tmp0,id.file.interrupt  ; \ Set flag "keyboard interrupt" occured
        mov   tmp0,@fh.workmode       ; /

        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage

        bl    @_fh.file.read.edb.abort
                                    ; Free the partial pages, restore
                                    ; SAMS windows

        mov   @fh.callback4,tmp0      ; Get pointer to Callback "File I/O error"
        jeq   fh.file.read.edb.prexit ; Skip callback
        bl    *tmp0                   ; Run callback function  
        jmp   fh.file.read.edb.prexit
        ;------------------------------------------------------
        ; 5d: Next record
        ;------------------------------------------------------
!       b     @fh.file.read.edb.check_setpage
                                    ; Next record
        ;------------------------------------------------------
        ; Error handler
        ;------------------------------------------------------     
fh.file.read.edb.error:        
        mov   @fh.pabstat,tmp0      ; Get the status code of the DSR
        ci    tmp0,io.err.eof       ; EOF reached ?
        jeq   fh.file.read.edb.eof  ; All good. File closed by DSRLNK
        ;------------------------------------------------------
        ; File error occured
        ;------------------------------------------------------ 
        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage

        bl    @_fh.file.read.edb.abort
                                    ; Free the partial pages, restore
                                    ; SAMS windows
        ;------------------------------------------------------
        ; Callback "File I/O error"
        ;------------------------------------------------------
        mov   @fh.callback4,tmp0      ; Get pointer to Callback "File I/O error"
        jeq   fh.file.read.edb.prexit ; Skip callback
        bl    *tmp0                   ; Run callback function  
        jmp   fh.file.read.edb.prexit
        ;------------------------------------------------------
        ; End-Of-File reached
        ;------------------------------------------------------     
fh.file.read.edb.eof:
        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage

        mov   @fh.sams.hipage,@edb.sams.hipage
                                    ; Finalize the top BEFORE the
                                    ; epilogue: loaddone's save
                                    ; snapshots txend from it
        mov   @fh.temp1,tmp0          ; Insert file or load file?
        ci    tmp0,>ffff
        jne   fh.file.read.edb.eof.adjust
                                      ; Insert file, skip the adjustment
        dec   @edb.lines              ; Load file, one-time adjustment -
                                      ; BEFORE loaddone's snapshot, so
                                      ; the FCB captures the adjusted
                                      ; count, not the loader's transient
                                      ; (initial 1 + records)
fh.file.read.edb.eof.adjust:
        bl    @edb.file.loaddone    ; Windows to the active slot's
                                    ; mapping + FCB snapshot (the
                                    ; per-file replacement for the
                                    ; boot-layout restore)
        ;------------------------------------------------------
        ; Callback "Close file"
        ;------------------------------------------------------
fh.file.read.edb.eof.callback:
        mov   @fh.callback3,tmp0      ; Get pointer to Callback "Close file"
        jeq   fh.file.read.edb.prexit ; Skip callback
        bl    *tmp0                   ; Run callback function                                    
***************************************************************
* Exit
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------
fh.file.read.edb.prexit:
        mov   @fh.sams.hipage,@edb.sams.hipage 
                                    ; Set highest SAMS page in use
        ; fopmode and the DSR scratchpad garbage are cleared by
        ; fh.file.close on every exit path
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------
fh.file.read.edb.exit:
        .popregs 3                  ; Pop registers and return to caller                                       
***************************************************************
* _fh.file.read.edb.abort  (private)
* Abort a partially completed load: return the pages the load
* consumed to the pool, then restore the SAMS windows.
***************************************************************
*  bl  @_fh.file.read.edb.abort
*--------------------------------------------------------------
* Remarks
* The load is aborted (memory full, FCTN-4 interrupt or I/O
* error) and edb.file.winrestore puts the windows back on the
* active slot's mapping - the buffer is (or becomes) empty, so
* every page above the base page is orphaned and goes back to
* the pool. The base is the buffer's lowest page
* (edb.sams.lopage). The successful EOF path does NOT use this:
* its pages stay allocated for the loaded file, and it runs
* edb.file.loaddone instead (winrestore + FCB snapshot). This
* helper lives at the end of the module so the EOF callback's
* fall-through reaches prexit untouched. It saves r11 on entry
* because the winrestore call below would otherwise overwrite
* the caller's return address (bl always reloads r11).
*
* ORPHAN ROLLBACK (GC Phase 2): on a failed LOAD-PHASE attempt
* the prepared slot goes back to its PRE-OPEN state - the carve
* banner's contract ("fail handlers release whatever was taken").
* The partial free below returns the pages grown above the base;
* the rollback then hands the abandoned slot to edb.file.close
* (case B: activate the successor FIRST, free the runs over the
* FCB union extents, release the slot). Gates and the @fh.temp3
* caller marker are documented at the site. Without the gates
* firing, today's behavior stands byte-for-byte.
********|*****|*********************|**************************
_fh.file.read.edb.abort:
        dect  stack
        mov   r11,*stack            ; Save the caller's return address
        mov   @fh.sams.hipage,tmp0
        mov   @edb.sams.lopage,tmp1 ; Base = lowest buffer page
        c     tmp0,tmp1             ; Anything above the base page?
        jle   _fh.file.read.edb.abort.nofree
                                    ; No - the load died on its first page
        inc   tmp1
        mov   tmp1,@parm1           ; Start = base+1
        mov   @fh.sams.hipage,tmp0
        dec   tmp1
        s     tmp1,tmp0             ; Count = hipage - base
        mov   tmp0,@parm2
        bl    @sams.pool.free       ; \ i  @parm1 = start page
                                    ; /    i  @parm2 = page count
_fh.file.read.edb.abort.nofree:
        ;------------------------------------------------------
        ; Orphan rollback: each exclusion below degrades to the
        ; historical leak, never to a wrong free:
        ;   @fh.temp1 == >ffff      new-file load only - insert/
        ;                           append must never release the
        ;                           host buffer's runs;
        ;   workmode loadfile       the memfull (producer-2 text
        ;                           wall / producer-3 ixensure) and
        ;                           I/O-error loads; the FCTN-4
        ;                           interrupt keeps today's exact
        ;                           behavior by scope ruling;
        ;   lopage != pool base     a Q4/boot-seed slot's pre-open
        ;                           state IS the boot runs - they
        ;                           are preserved (a fresh carve
        ;                           lands on the boot ix base only
        ;                           in a near-full pool, where
        ;                           preserving is the safe misread);
        ;   slot.num valid          the resident mirror is cur+1
        ;                           whenever a slot is active
        ;                           (edb.table.load keeps it); NB
        ;                           edb.tbl.cur itself is WINDOW-
        ;                           RELATIVE (edb.table.win+4) -
        ;                           reading it unmapped samples
        ;                           whatever page >b000 shows,
        ;                           and an unused index entry is
        ;                           exactly >ffff (measured: the
        ;                           guard misfired to the legacy
        ;                           path on a live index page).
        ;                           prepare activates before the
        ;                           load and nothing in the load
        ;                           deactivates, so the mirror is
        ;                           sound here.
        ; @fh.temp3 = >ffff marks the rollback for the caller:
        ; fm.loadfile's post-load block stamps the resident as the
        ; just-loaded file - after a rollback the resident belongs
        ; to the SUCCESSOR and must not be stamped.
        ;------------------------------------------------------
        mov   @fh.temp1,tmp0
        ci    tmp0,>ffff
        jne   _fh.file.read.edb.abort.name   ; insert/append: legacy path
        mov   @fh.workmode,tmp0
        ci    tmp0,id.file.loadfile
        jne   _fh.file.read.edb.abort.name   ; interrupt: legacy path
        mov   @idx.sams.lopage,tmp0
        ci    tmp0,sams.pool.base
        jeq   _fh.file.read.edb.abort.name   ; boot-seed slot: preserve
        mov   @edb.slot.num,tmp0
        dec   tmp0                         ; slot index = mirror - 1
        mov   tmp0,@parm1                   ; the abandoned slot
        seto  @fh.temp3                     ; caller marker: rolled back
        bl    @edb.file.close               ; i @parm1 = slot; case B frees
                                            ; the runs + releases the slot and
                                            ; activates the successor (its
                                            ; activate-step rebuild re-derives
                                            ; bitmap/free.cnt/block.end)
        mov   @edb.sams.hipage,tmp0
        mov   tmp0,@fh.sams.hipage          ; make prexit's hipage copy an
                                            ; identity on the successor
        b     @_fh.file.read.edb.abort.winrest
_fh.file.read.edb.abort.name:
        clr   @edb.filename         ; Undo the name fm.loadfile staged with
        li    tmp0,txt.newfile      ; "Change filename" before the load: the
        mov   tmp0,@edb.filename.ptr ; target was never read, so the buffer
                                    ; is a New file again. Left staged, the
                                    ; next open's save(cur) re-snapshots it
                                    ; and dedupe switches to this aborted
                                    ; slot instead of retrying the load.
_fh.file.read.edb.abort.winrest:
        bl    @edb.file.winrestore  ; Windows to the active slot's
                                    ; mapping (the per-file
                                    ; replacement for the boot-layout
                                    ; restore; no save - the aborted
                                    ; slot keeps its prepare-time FCB,
                                    ; unless the rollback released it)
        mov   *stack+,r11           ; Restore the caller's return address
        b     *r11                                       
