* FILE......: fm.loadfile.asm
* Purpose...: File Manager - Load file into editor buffer

***************************************************************
* fm.loadfile
* Load file into editor buffer
***************************************************************
* bl  @fm.loadfile
*--------------------------------------------------------------
* INPUT
* parm1  = Pointer to length-prefixed string containing both 
*          device and filename
*--------------------------------------------------------------- 
* OUTPUT
* outparm1 = 0 on success; >FFFF if the file was already open
*            (its slot is activated, no load); >FFFE if the
*            table/pool is full (the message is shown by
*            edb.file.prepare). Callers treat all three as "done"
*            (none reads the flag - the dirty gates that used to
*            live here moved to edb.file.prepare's slot logic).
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* Whether the loaded file is protected against edits is the AUTOLOCK
* option of the settings file (@edb.autolock).
* Targeted variant: fm.loadfile.slot (end of file) loads into a
* SPECIFIC buffer - WIP-open-into-buffer.md §4/§7 stage 1.
********|*****|*********************|**************************
fm.loadfile:
        .pushregs 2                 ; Push return address and registers on stack
        .pushparms 8                ; Push parameters p1-p8 on stack
        ;-------------------------------------------------------
        ; Prepare the target slot (bank 8): dedupe (already open
        ; -> that slot is activated, skip the load), Q4 slot
        ; reuse, run alloc, fresh editor - the outgoing buffer's
        ; edits are preserved in its slot, so a dirty buffer no
        ; longer blocks the open. >fffe (table/pool full): the
        ; message is shown by prepare. >ffff: switched. Both exit
        ; without loading.
        ;-------------------------------------------------------
        ; prepare's target-slot contract (WIP §15): @parm2 = >ffff
        ; - no target, the normal open flow. fm.loadfile's callers
        ; leave @parm2 undefined, so set it explicitly.
        ;-------------------------------------------------------
        li    tmp0,>ffff
        mov   tmp0,@parm2
fm.loadfile.target
        ;------------------------------------------------------
        ; The shared body continues here: @parm2 carries the
        ; target request (>ffff = the normal flow). The
        ; fm.loadfile.slot entry branches in past the force
        ; above (Shape A, WIP-open-into-buffer.md §4).
        ;------------------------------------------------------
        bl    @edb.file.prepare
        mov   @outparm1,tmp1
        ci    tmp1,>fffe
        jhe   fm.loadfile.noLoad    ; Switched (>ffff) or failed (>fffe)
        ;-------------------------------------------------------
        ; Clear VDP screen buffer
        ;-------------------------------------------------------
        mov   @fb.scrrows.max,tmp1
        mpy   @fb.colsline,tmp1     ; columns per line * rows on screen
                                    ; 16 bit part is in tmp2!
        bl    @scroff               ; Turn off screen

        li    tmp0,vdp.fb.toprow.sit
                                    ; VDP target address (2nd row on screen!)
        li    tmp1,32               ; Character to fill
        bl    @xfilv                ; Fill VDP memory
                                    ; \ i  tmp0 = VDP target address
                                    ; | i  tmp1 = Byte to fill
                                    ; / i  tmp2 = Bytes to copy
        ;-------------------------------------------------------
        ; Reload colorscheme
        ;-------------------------------------------------------
        dect  stack
        mov   @parm1,*stack         ; Push @parm1
        dect  stack
        mov   @parm2,*stack         ; Push @parm2
        dect  stack
        mov   @parm3,*stack         ; Push @parm3

        seto  @parm1                ; \ Do not turn screen off while reloading
                                    ; / color scheme

        seto  @parm2                ; Skip marked lines colorization
        clr   @parm3                ; Colorize all panes

        clr   @tv.error.visible     ; No error message/pane

        bl    @pane.colorscheme.load
                                    ; Reload color scheme
                                    ; \ i  @parm1 = Skip screen off if >FFFF
                                    ; | i  @parm2 = Skip colorizing marked lines
                                    ; |             if >FFFF                                    
                                    ; | i  @parm3 = Only colorize CMDB pane 
                                    ; /             if >FFFF


        mov   *stack+,@parm3        ; Pop @parm3
        mov   *stack+,@parm2        ; Pop @parm2
        mov   *stack+,@parm1        ; Pop @parm1
        ;-------------------------------------------------------
        ; Change filename
        ;-------------------------------------------------------
        mov   @parm1,tmp0           ; Source address
        li    tmp1,edb.filename     ; Target address
        li    tmp2,80               ; Number of bytes to copy
        mov   tmp1,@edb.filename.ptr
                                    ; Set filename

        bl    @xpym2m               ; tmp0 = Memory source address
                                    ; tmp1 = Memory target address
                                    ; tmp2 = Number of bytes to copy        
        ;-------------------------------------------------------
        ; Read DV80 file and display
        ;-------------------------------------------------------
        li    tmp0,fm.loadsave.cb.indicator1
        mov   tmp0,@parm2           ; Register callback 1

        li    tmp0,fm.loadsave.cb.indicator2
        mov   tmp0,@parm3           ; Register callback 2

        li    tmp0,fm.loadsave.cb.indicator3
        mov   tmp0,@parm4           ; Register callback 3

        li    tmp0,fm.loadsave.cb.fioerr
        mov   tmp0,@parm5           ; Register callback 4

        li    tmp0,fm.load.cb.memfull
        mov   tmp0,@parm6           ; Register callback 5

        seto  @fh.line              ; Loading new file
        li    tmp0,id.file.loadfile
        mov   tmp0,@fh.workmode     ; Work mode 

        bl    @fh.file.read.edb     ; Read file into editor buffer
                                    ; \ i  @parm1 = Pointer to length prefixed 
                                    ; |             file descriptor
                                    ; | i  @parm2 = Pointer to callback
                                    ; |             "Before Open file"
                                    ; | i  @parm3 = Pointer to callback
                                    ; |             "Read line from file"
                                    ; | i  @parm4 = Pointer to callback
                                    ; |             "Close file"
                                    ; | i  @parm5 = Pointer to callback 
                                    ; |             "File I/O error"
                                    ; | i  @parm6 = Pointer to callback
                                    ; |             "Memory full error"
                                    ; | i  @fh.line = Line number to insert file at or >FFFF
                                    ; | i  @fh.workmode = Work mode (used in callbacks)
                                    ; /                         

        ;------------------------------------------------------
        ; Orphan rollback check (GC Phase 2): @fh.temp3 = >ffff
        ; means the loader released the prepared slot after a
        ; failed attempt - the resident buffer is now the
        ; SUCCESSOR, not a loaded file. The block below stamps
        ; the resident as the just-loaded file (dirty/locked/
        ; filetype), which would clobber live successor state;
        ; skip it entirely. The error message is already on
        ; screen (callback5 ran inside the loader).
        ;------------------------------------------------------
        mov   @fh.temp3,tmp0
        ci    tmp0,>ffff
        jne   fm.loadfile.loaded
        clr   @fh.temp3               ; consume the marker
        clr   @outparm1               ; keep the documented output
        b     @fm.loadfile.exit       ; failed + rolled back - done
fm.loadfile.loaded:
        clr   @edb.dirty            ; Editor buffer content replaced, not
                                    ; longer dirty.

        mov   @edb.autolock,tmp0    ; AUTOLOCK on? Then lock the new buffer
        ci    tmp0,0                ; to prevent accidental changes (CI tests
        jeq   fm.loadfile.nolock    ; it, MOV reports the old destination)
        seto  @edb.locked           ; Set editor locked flag
        jmp   fm.loadfile.autolock
fm.loadfile.nolock:
        clr   @edb.locked           ; Off, the loaded file stays editable
fm.loadfile.autolock:

        clr   @edb.autoinsert       ; Clear auto insert flag
                                    
        li    tmp0,txt.filetype.DV80                                     
        mov   tmp0,@edb.filetype.ptr
                                    ; Set filetype display string

        clr   @outparm1             ; Reset                                    
        b     @fm.loadfile.exit     ; Load complete - skip the noLoad block
*--------------------------------------------------------------
* noLoad: prepare returned >ffff (the file was already open and
* is now activated) or >fffe (table/pool full - prepare already
* reported it). The switched-in file still belongs at the front
* of the history, so record it; a failed open records nothing.
*--------------------------------------------------------------
fm.loadfile.noLoad:
        ci    tmp1,>ffff
        jne   fm.loadfile.exit      ; >fffe - failed, nothing to track
        bl    @cfg.hist.add         ; >ffff - @parm1 = filename descriptor
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------
fm.loadfile.exit:
        .popparms 8                 ; Pop parameters p8-p1 from stack
        .popregs 2                  ; Pop registers and return to caller                

***************************************************************
* fm.loadfile.slot
* Load a file into a SPECIFIC editor buffer (target-slot load)
***************************************************************
*  bl  @fm.loadfile.slot      (bank 2 local; stage-2 callers
*                             outside bank 2 reach it via a stub)
*--------------------------------------------------------------
* INPUT
* parm1 = Pointer to length-prefixed device+filename string
*         (exactly as fm.loadfile)
* parm7 = Target SLOT index (0..limit-1), or >ffff for none.
*         Canonicalised here: anything outside that range drops
*         to >ffff (the normal open flow). This entry is OPT-IN:
*         a caller that does not mean a target calls fm.loadfile
*         instead - parm7 is never consulted there, so no
*         existing caller's stale parm7 can leak in (prepare's
*         0z alone would accept any word < limit as a real slot).
*--------------------------------------------------------------
* OUTPUT
* As fm.loadfile (outparm1: 0 loaded / >ffff switched / >fffe failed).
*--------------------------------------------------------------
* Register usage
* The same frame as fm.loadfile; only tmp0 beyond it.
*--------------------------------------------------------------
* Remarks
* WIP-open-into-buffer.md §4/§7 stage 1 - DORMANT: no caller yet
* (the stage-2 prompt dialog is the first). Shape A discipline
* (WIP-multi-file-buffer.md §15): the TWO frame instructions are
* the only duplication - the body is shared by branch at
* fm.loadfile.target, so the load algorithm exists once. The cap
* compare copies the proven cfg.fav.drop idiom (§15.2 bug 2: the
* S/CI sign flags do not drive JLE reliably here). On the target
* path edb.file.prepare claims THIS slot instead of allocating
* the first free one; the carve tail is slot-agnostic and the
* shared body loads into it (the outgoing buffer is snapshotted
* first - the multi-file promise, WIP §3.5).
********|*****|*********************|**************************
fm.loadfile.slot:
        .pushregs 2                 ; Same frame as fm.loadfile -
        .pushparms 8                ; the shared body pops it
        mov   @parm7,tmp0           ; The target request
        ci    tmp0,>ffff
        jeq   fm.loadfile.slot.set  ; Explicit "none": keep >ffff
        c     @edb.table.limit,tmp0 ; Is the slot past the cap? (the
        jle   fm.loadfile.slot.none ; cfg.fav drop idiom: slot >= limit)
        b     @fm.loadfile.slot.set
fm.loadfile.slot.none:
        li    tmp0,>ffff            ; Out of range -> normal flow
fm.loadfile.slot.set:
        mov   tmp0,@parm2           ; prepare's target channel
        b     @fm.loadfile.target   ; Shared body (b @ - distance
                                    ; is not known to fit)
