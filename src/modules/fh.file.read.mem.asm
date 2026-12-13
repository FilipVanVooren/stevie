* FILE......: fh.file.read.mem.asm
* Purpose...: Read any kind of file into memory

***************************************************************
* fh.file.read.mem
* Read any kind of file into memory
***************************************************************
*  bl   @fh.file.read.mem
*--------------------------------------------------------------
* INPUT
* parm1 = Pointer to length-prefixed filename descriptor
* parm2 = Pointer to callback function "Before Open file"
* parm3 = Pointer to callback function "Read line from file"
* parm4 = Pointer to callback function "Close file"
* parm5 = Pointer to callback function "File I/O error"
* parm6 = Pointer to callback function "Memory full"
* parm7 = Destination RAM address
* parm8 = PAB template header address
* parm9 = File type/mode (in LSB), becomes PAB byte 1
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
* File content processing expected to be handled in callback.
* It is possible to stop further processing file by setting the 
* circuit-breaker flag "fh.circbreaker" from within the callback 
* in @parm3
*
* Might replace "fh.file.read.edb" someday, with SAMS and editor
* buffer handling purely done in callback code.
********|*****|*********************|**************************
fh.file.read.mem:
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
                                    ; Going to read a file
        mov   tmp0,@fh.fopmode      ; Set file operations mode

        mov   @parm1,@fh.fname.ptr  ; Pointer to file descriptor
        mov   @parm2,@fh.callback1  ; Callback function "Before open file"
        mov   @parm3,@fh.callback2  ; Callback function "Read line from file"
        mov   @parm4,@fh.callback3  ; Callback function "Close file"
        mov   @parm5,@fh.callback4  ; Callback function "File I/O error"
        mov   @parm6,@fh.callback5  ; Callback function "Memory full error"
        mov   @parm7,@fh.ram.ptr    ; Set pointer to RAM destination
        mov   @parm8,@fh.pabtpl.ptr ; Set pointer to PAB template in ROM/RAM
        mov   @parm9,@fh.filetype   ; File type/mode (in LSB), PAB byte 1
        seto  @fh.reclen.pref       ; Store records length-prefixed
        ;------------------------------------------------------
        ; Loading file in destination memory
        ;------------------------------------------------------
fh.file.read.mem.newfile:
        seto  @fh.temp1             ; Set "load file" flag
        clr   @fh.circbreaker       ; Reset "circuit breaker" flag
        ;------------------------------------------------------
        ; Asserts: the callback pointers must be sane
        ;------------------------------------------------------
        bl    @fh.cbs.assert        ; Validate @fh.callback1..5
        ;------------------------------------------------------
        ; Callback "Before Open file"
        ;------------------------------------------------------
fh.file.read.mem.load1:        
        mov   @fh.callback1,tmp0
        jeq   fh.file.read.mem.open
                                    ; Skip callback
        bl    *tmp0                 ; Run callback function
        ;------------------------------------------------------
        ; Setup VDP memory same as after TI monitor start
        ;------------------------------------------------------        
        bl    @file.vmem            ; Setup VDP memory ranges
        ;------------------------------------------------------
        ; Open file: PAB template + descriptor + open + status
        ;------------------------------------------------------
fh.file.read.mem.open:        
        bl    @fh.file.open         ; \ i  @fh.pabtpl.ptr, @fh.fname.ptr,
                                    ; |    @fh.ftype.init
                                    ; / o  @outparm1, @fh.pabstat, @fh.ioresult
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   fh.file.read.mem.record
                                    ; Open succeeded, read records
        ;------------------------------------------------------
        ; File error
        ;------------------------------------------------------
        b     @fh.file.read.mem.error  
                                    ; IO error occured                                   
        ;------------------------------------------------------
        ; Step 2: Read file record
        ;------------------------------------------------------
fh.file.read.mem.record:        
        inc   @fh.records           ; Update counter        
        clr   @fh.reclen            ; Reset record length
        ;------------------------------------------------------
        bl    @fh.file.read.rec     ; \ i  @fh.ram.ptr, @fh.reclen.pref
                                    ; |    o  @outparm1, @fh.pabstat,
                                    ; |      @fh.ioresult, @fh.reclen
                                    ; /    the record lands in RAM at
                                    ;      @fh.ram.ptr, length-prefixed
        mov   @outparm1,tmp0
        ci    tmp0,0
        jne   fh.file.read.mem.error
                                    ; End-of-file or I/O error: handle it
        ;------------------------------------------------------
        ; 3: Process record/line - the copy into RAM (the old
        ;    steps 3a/3b) happened inside fh.file.read.rec
        ;------------------------------------------------------
        ;------------------------------------------------------
        ; Step 5: Callback "Read line from file"
        ;------------------------------------------------------
fh.file.read.mem.display:
        mov   @fh.callback2,tmp0    ; Get pointer to callback
        jeq   fh.file.read.mem.next ; Skip callback        
        bl    *tmp0                 ; Run callback function                                    
        ;------------------------------------------------------
        ; 5a: Prepare for next record
        ;------------------------------------------------------
fh.file.read.mem.next:
        mov   @fh.circbreaker,tmp0  ; Get circuit-breaker flag
        jne   fh.file.read.mem.eof  ; Treat EOF if circuit-breaker set
        ;------------------------------------------------------
        ; 5b: Next record
        ;------------------------------------------------------
        inc   @fh.line              ; lines/records++
        b     @fh.file.read.mem.record
                                    ; Next record
        ;------------------------------------------------------
        ; Error handler
        ;------------------------------------------------------     
fh.file.read.mem.error:        
        mov   @fh.pabstat,tmp0      ; Get the status code of the DSR
        ci    tmp0,io.err.eof       ; EOF reached ?
        jeq   fh.file.read.mem.eof  ; All good. File closed by DSRLNK
        ;------------------------------------------------------
        ; File error occured
        ;------------------------------------------------------ 
        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage
        ;------------------------------------------------------
        ; Callback "File I/O error"
        ;------------------------------------------------------
        mov   @fh.callback4,tmp0      ; Get pointer to Callback "File I/O error"
        jeq   fh.file.read.mem.prexit ; Skip callback
        bl    *tmp0                   ; Run callback function  
        jmp   fh.file.read.mem.prexit
        ;------------------------------------------------------
        ; End-Of-File reached
        ;------------------------------------------------------     
fh.file.read.mem.eof:
        bl    @fh.file.close        ; Close file, clear fopmode and
                                    ; the DSR scratchpad garbage
        ;------------------------------------------------------
        ; Callback "Close file"
        ;------------------------------------------------------
fh.file.read.mem.eof.callback:
        mov   @fh.callback3,tmp0      ; Get pointer to Callback "Close file"
        jeq   fh.file.read.mem.prexit ; Skip callback
        bl    *tmp0                   ; Run callback function                                    
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------
fh.file.read.mem.prexit:
        ; fopmode and the DSR scratchpad garbage are cleared by
        ; fh.file.close on every exit path
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------
fh.file.read.mem.exit:
        .popregs 3                  ; Pop registers and return to caller                
