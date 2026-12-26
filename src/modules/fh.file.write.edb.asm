* FILE......: fh.write.edb.asm
* Purpose...: File write module

***************************************************************
* fh.file.write.edb
* Write editor buffer to file
***************************************************************
*  bl   @fh.file.write.edb
*--------------------------------------------------------------
* INPUT
* parm1 = Pointer to length-prefixed file descriptor
* parm2 = Pointer to callback function "Before Open file"
* parm3 = Pointer to callback function "Write line to file"
* parm4 = Pointer to callback function "Close file"
* parm5 = Pointer to callback function "File I/O error"
* parm6 = First line to save (base 0)
* parm7 = Last line to save  (base 0)
* parm8 = Work mode
*--------------------------------------------------------------
* OUTPUT
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
fh.file.write.edb:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Initialisation
        ;------------------------------------------------------   
        clr   @fh.counter           ; Clear internal counter
        clr   @fh.kilobytes         ; \ Clear kilobytes processed
        clr   @fh.kilobytes.prev    ; /
        clr   @fh.pabstat           ; Clear copy of VDP PAB status byte
        clr   @fh.ioresult          ; Clear status register contents
        ;------------------------------------------------------
        ; Save parameters / callback functions
        ;------------------------------------------------------
        li    tmp0,fh.fopmode.writefile
                                    ; We are going to write to a file
        mov   tmp0,@fh.fopmode      ; Set file operations mode

        mov   @parm1,@fh.fname.ptr  ; Pointer to file descriptor
        mov   @parm2,@fh.callback1  ; Callback function "Open file"
        mov   @parm3,@fh.callback2  ; Callback function "Write line to file"
        mov   @parm4,@fh.callback3  ; Callback function "Close" file"
        mov   @parm5,@fh.callback4  ; Callback function "File I/O error"
        mov   @parm6,@fh.records    ; Set records counter
        mov   @parm8,@fh.workmode   ; Work mode (used in callbacks)
        li    tmp0,fh.file.pab.header
        mov   tmp0,@fh.pabtpl.ptr   ; PAB template for DIS/VAR 80
        li    tmp0,io.seq.out.dis.var
        mov   tmp0,@fh.filetype     ; File type/mode (becomes PAB byte 1)
        clr   @fh.callback5         ; Writing uses four callbacks only

        clr   @fh.temp1             ; Not used
        clr   @fh.temp2             ; Not used
        clr   @fh.temp3             ; Not used
        ;------------------------------------------------------
        ; Assert: the callback pointers must be sane
        ;------------------------------------------------------
        bl    @fh.cbs.assert        ; Validate @fh.callback1..5
        ;------------------------------------------------------
        ; Callback "Before Open file"
        ;------------------------------------------------------
fh.file.write.edb.save1:        
        mov   @fh.callback1,tmp0
        bl    *tmp0                 ; Run callback function                                       
        ;------------------------------------------------------
        ;------------------------------------------------------
        ; Open file: PAB template + descriptor + open + status
        ;------------------------------------------------------
fh.file.write.edb.open:
        bl    @fh.file.open         ; \ i  @fh.pabtpl.ptr, @fh.fname.ptr,
                                    ; |    @fh.filetype
                                    ; / o  @outparm1, @fh.pabstat, @fh.ioresult
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   fh.file.write.edb.record
                                    ; No error, continue with step 1
        ;------------------------------------------------------
        ; File error
        ;------------------------------------------------------
        b     @fh.file.write.edb.error  
                                    ; IO error occured
        ;------------------------------------------------------
        ; Step 1: Write file record
        ;------------------------------------------------------
fh.file.write.edb.record:        
        c     @fh.records,@parm7
        jeq   fh.file.write.edb.done 
                                    ; Exit when all records processed
        ;------------------------------------------------------
        ; 1a: Unpack current line to framebuffer
        ;------------------------------------------------------
        mov   @fh.records,@parm1    ; Line to unpack
        clr   @parm2                ; 1st row in frame buffer
        clr   @parm3                ; Column Offset must be 0 for proper save

        bl    @edb.line.unpack      ; Unpack line
                                    ; \ i  parm1    = Line to unpack
                                    ; | i  parm2    = Target row in frame buffer
                                    ; | i  parm3    = Column offset
                                    ; / o  outparm1 = Length of line
        ;------------------------------------------------------
        ; 1b: Add line termination character (if mode on)
        ;------------------------------------------------------
        mov  @edb.lineterm,tmp0     ; \ Check if line term mode is on
        srl  tmp0,8                 ; / 
        jeq  fh.file.write.edb.unpack

        mov  @outparm1,tmp0         ; Skip further check if empty line
        jeq  fh.file.write.edb.lineterm
        ;------------------------------------------------------
        ; 1b: Skip if it's already a line termination character
        ;------------------------------------------------------
        li   tmp0,fb.top            ; \
        a    @outparm1,tmp0         ; | Goto last character in line
        dec  tmp0                   ; / 

        cb   @edb.lineterm+1,*tmp0  ; Is it a line termination character?
        jeq  fh.file.write.edb.unpack
        ;------------------------------------------------------
        ; 1b: Write line termination character - but only while it
        ;     fits the record. A terminator on an already full line
        ;     makes it longer than the DIS/VAR 80 record declared in
        ;     the PAB, and a DSR rejects such a write. The line keeps
        ;     its last character instead of losing it to a CR.
        ;------------------------------------------------------
fh.file.write.edb.lineterm
        mov  @outparm1,tmp0         ; Length of the line
        ci   tmp0,fh.rec.length     ; Room for one more character?
        jhe  fh.file.write.edb.unpack

        li   tmp0,fb.top            ; \
        a    @outparm1,tmp0         ; | Add line termination character
        movb @edb.lineterm+1,*tmp0  ; /    
        inc  @outparm1              ; Adjust line length
        ;------------------------------------------------------
        ; 1c/1d: Copy and write - the shared protocol clamps the
        ;    record to the PAB length, copies it to the VDP record
        ;    buffer and hands it to the DSR (the old 1c and 1d)
        ;------------------------------------------------------
fh.file.write.edb.unpack:
        mov   @outparm1,@fh.reclen  ; Length of the line
        li    tmp0,fb.top           ; \ The unpacked line sits in row 0
        mov   tmp0,@fh.wram.ptr     ; / of the frame buffer
        bl    @fh.file.write.rec    ; \ i  @fh.wram.ptr, @fh.reclen
                                    ; /    o  @outparm1, @fh.pabstat,
                                    ;        @fh.ioresult, @fh.reclen
        ;------------------------------------------------------
        ; 1e: Calculate kilobytes processed
        ;------------------------------------------------------
        bl    @fh.counter.add       ; @fh.reclen bytes transferred
        ;------------------------------------------------------
        ; 1f: Check if a file error occured
        ;------------------------------------------------------
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   fh.file.write.edb.display
                                    ; No error, goto (2)
        b     @fh.file.write.edb.error  
                                    ; Yes, so handle file error
        ;------------------------------------------------------
        ; Step 2: Callback "Write line to  file"
        ;------------------------------------------------------
fh.file.write.edb.display:
        mov   @fh.callback2,tmp0    ; Get pointer to "Saving indicator 2"
        bl    *tmp0                 ; Run callback function
        ;------------------------------------------------------
        ; Step 3a: Check for keyboard interrupt <FCTN-4>
        ;------------------------------------------------------
fh.file.write.edb.check.interrupt:
        bl    @>0020                ; Check keyboard. Destroys r12
        jne   fh.file.write.edb.nextrecord                     
                                    ; No FCTN-4 pressed
        ;------------------------------------------------------
        ; Interrupt occured
        ;------------------------------------------------------
        li    tmp0,id.file.interrupt   ; \ Set flag "keyboard interrupt" occured
        mov   tmp0,@fh.workmode        ; /

        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage

        bl    @edb.file.winrestore    ; Restore the ACTIVE FILE's windows - the
                                    ; boot layout would point >c000 at slot 0's
                                    ; base and reset edb.sams.* (WIP §17)

        mov   @fh.callback4,tmp0       ; Get pointer to Callback "File I/O error"
        jeq   fh.file.write.edb.prexit ; Skip callback
        bl    *tmp0                    ; Run callback function  
        jmp   fh.file.write.edb.prexit
        ;------------------------------------------------------
        ; Step 3b: Next record
        ;------------------------------------------------------
fh.file.write.edb.nextrecord:        
        inc   @fh.records           ; Update counter
        jmp   fh.file.write.edb.record
        ;------------------------------------------------------
        ; Error handler
        ;------------------------------------------------------     
fh.file.write.edb.error:        
        ;------------------------------------------------------
        ; File error occured. @fh.pabstat holds the status code the
        ; DSR left in VDP PAB byte 1, right aligned (io.err.<code>).
        ;------------------------------------------------------ 
        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage

        bl    @edb.file.winrestore  ; The active file's windows (WIP §17)
        ;------------------------------------------------------
        ; Callback "File I/O error"
        ;------------------------------------------------------
        mov   @fh.callback4,tmp0    ; Get pointer to Callback "File I/O error"
        bl    *tmp0                 ; Run callback function  
        jmp   fh.file.write.edb.prexit
        ;------------------------------------------------------
        ; All records written. Close file
        ;------------------------------------------------------     
fh.file.write.edb.done:
        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage

        bl    @edb.file.winrestore  ; The active file's windows (WIP §17)
        ;------------------------------------------------------
        ; Callback "Close file"
        ;------------------------------------------------------
        mov   @fh.callback3,tmp0    ; Get pointer to Callback "Close file"
        bl    *tmp0                 ; Run callback function
*--------------------------------------------------------------
* Prepare exit
*--------------------------------------------------------------
fh.file.write.edb.prexit:
        mov   @fh.sams.hipage,@edb.sams.hipage
                                    ; The SAMS setup on exit restarted the
                                    ; editor buffer at its first page; the
                                    ; highest page in use is the one the save
                                    ; started with - the buffer did not grow

        ; fopmode and the DSR scratchpad garbage are cleared by
        ; fh.file.close on every exit path
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------
fh.file.write.edb.exit:
        .popregs 2                  ; Pop registers and return to caller                
