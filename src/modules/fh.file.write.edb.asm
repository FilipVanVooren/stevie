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

        clr   @fh.temp1             ; Not used
        clr   @fh.temp2             ; Not used
        clr   @fh.temp3             ; Not used
        ;------------------------------------------------------
        ; Assert
        ;------------------------------------------------------
        mov   @fh.callback1,tmp0
        ci    tmp0,>6000            ; Insane address ?
        jlt   fh.file.write.crash   ; Yes, crash!

        ci    tmp0,>7fff            ; Insane address ?
        jgt   fh.file.write.crash   ; Yes, crash!

        mov   @fh.callback2,tmp0
        ci    tmp0,>6000            ; Insane address ?
        jlt   fh.file.write.crash   ; Yes, crash!

        ci    tmp0,>7fff            ; Insane address ?
        jgt   fh.file.write.crash   ; Yes, crash!

        mov   @fh.callback3,tmp0
        ci    tmp0,>6000            ; Insane address ?
        jlt   fh.file.write.crash   ; Yes, crash!

        ci    tmp0,>7fff            ; Insane address ?
        jgt   fh.file.write.crash   ; Yes, crash!

        c     @parm6,@edb.lines     ; First line to save beyond last line in EB?
        jgt   fh.file.write.crash   ; Yes, crash!

        c     @parm7,@edb.lines     ; Last line to save beyond last line in EB?
        jgt   fh.file.write.crash   ; Yes, crash!

        jmp   fh.file.write.edb.save1
                                    ; All checks passed, continue.
        ;------------------------------------------------------
        ; Check failed, crash CPU!
        ;------------------------------------------------------        
fh.file.write.crash:                                    
        mov   r11,@>ffce            ; \ Save caller address        
        bl    @cpu.crash            ; / Crash and halt system        
        ;------------------------------------------------------
        ; Callback "Before Open file"
        ;------------------------------------------------------
fh.file.write.edb.save1:        
        mov   @fh.callback1,tmp0
        bl    *tmp0                 ; Run callback function                                       
        ;------------------------------------------------------
        ; Copy PAB header to VDP
        ;------------------------------------------------------
fh.file.write.edb.pabheader:        
        bl    @cpym2v
              data fh.vpab,fh.file.pab.header,9
                                    ; Copy PAB header to VDP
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
        ; Open file
        ;------------------------------------------------------
        bl    @file.open            ; Open file
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM
              data io.seq.out.dis.var
                                    ; / i  p1 = File type/mode

        mov   tmp0,@fh.pabstat      ; Save status code of the DSR
        coc   @wbit2,tmp2           ; Equal bit set?
        jeq   fh.file.write.edb.error  
                                    ; Yes, IO error occured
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
        ; 1c: Copy unpacked line to VDP memory
        ;------------------------------------------------------
fh.file.write.edb.unpack:
        li    tmp0,fh.vrecbuf       ; VDP target address
        li    tmp1,fb.top           ; Top of frame buffer in CPU memory

        mov   @outparm1,tmp2        ; Length of line
        ci    tmp2,fh.rec.length    ; Longer than the record length in the PAB?
        jle   fh.file.write.edb.clamp
        li    tmp2,fh.rec.length    ; Yes, cut it short. The character count is
                                    ; handed to the DSR as it is and a count
                                    ; above the record length is an error.
        mov   tmp2,@outparm1        ; Keep the reported line length in step
fh.file.write.edb.clamp:
        mov   tmp2,@fh.reclen       ; Set record length
        jeq   !                     ; Skip VDP copy if empty line

        bl    @xpym2v               ; Copy CPU memory to VDP memory
                                    ; \ i  tmp0 = VDP target address
                                    ; | i  tmp1 = CPU source address
                                    ; / i  tmp2 = Number of bytes to copy  
        ;------------------------------------------------------        
        ; 1d: Write file record
        ;------------------------------------------------------
!       bl    @file.record.write    ; Write file record
              data fh.vpab          ; \ i  p0   = Address of PAB in VDP RAM 
                                    ; |           (without +9 offset!)
                                    ; | o  tmp0 = Status byte
                                    ; | o  tmp1 = ?????
                                    ; | o  tmp2 = Status register contents 
                                    ; /           upon DSRLNK return

        mov   tmp0,@fh.pabstat      ; Save VDP PAB status byte
        mov   tmp2,@fh.ioresult     ; Save status register contents
        ;------------------------------------------------------
        ; 1e: Calculate kilobytes processed
        ;------------------------------------------------------
        a     @fh.reclen,@fh.counter
                                    ; Add record length to counter
        mov   @fh.counter,tmp1      ;
        ci    tmp1,1024             ; 1 KB boundary reached ?
        jlt   fh.file.write.edb.check_fioerr
                                    ; Not yet, goto (1f)
        inc   @fh.kilobytes
        ai    tmp1,-1024            ; Remove KB portion, only keep bytes
        mov   tmp1,@fh.counter      ; Update counter        
        ;------------------------------------------------------
        ; 1f: Check if a file error occured
        ;------------------------------------------------------
fh.file.write.edb.check_fioerr:     
        mov   @fh.ioresult,tmp2   
        coc   @wbit2,tmp2           ; IO error occured?
        jne   fh.file.write.edb.display
                                    ; No, goto (2)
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

        bl    @file.close              ; Close file, it is not written further
              data fh.vpab             ; \ i  p0 = Address of PAB in VRAM
                                       ; /

        bl    @mem.sams.setup.stevie   ; Restore SAMS windows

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
        bl    @file.close           ; Close file
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM

        bl    @mem.sams.setup.stevie
                                    ; Restore SAMS windows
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
        bl    @file.close           ; Close file
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM

        bl    @mem.sams.setup.stevie
                                    ; Restore SAMS windows
        ;------------------------------------------------------
        ; Callback "Close file"
        ;------------------------------------------------------
        mov   @fh.callback3,tmp0    ; Get pointer to Callback "Close file"
        bl    *tmp0                 ; Run callback function
*--------------------------------------------------------------
* Prepare exit
*--------------------------------------------------------------
fh.file.write.edb.prexit:
        clr   @fh.fopmode           ; Set FOP mode to idle operation

        mov   @fh.sams.hipage,@edb.sams.hipage
                                    ; The SAMS setup on exit restarted the
                                    ; editor buffer at its first page; the
                                    ; highest page in use is the one the save
                                    ; started with - the buffer did not grow

        bl    @film
              data >83a0,>00,96     ; Clear any garbage left-over by DSR calls.
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------
fh.file.write.edb.exit:
        .popregs 2                  ; Pop registers and return to caller                
