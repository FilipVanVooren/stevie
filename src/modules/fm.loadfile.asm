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
