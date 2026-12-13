* FILE......: fh.file.delete.asm
* Purpose...: Delete file

***************************************************************
* fh.file.delete
* Delete a file
***************************************************************
*  bl   @fh.file.delete
*--------------------------------------------------------------
* INPUT
* parm1 = Pointer to length-prefixed filename descriptor
* parm2 = Pointer to callback function "Before deleting file"
* parm3 = Pointer to callback function "File deleted"
* parm4 = Pointer to callback function "File I/O error"
*
* OUTPUT
* outparm1 = >0000 delete success, >FFFF delete failed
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
* None
********|*****|*********************|**************************
fh.file.delete:
        .pushregs 3                 ; Push return address and registers on stack
        dect  stack
        mov   @parm1,*stack         ; Push @parm1
        dect  stack
        mov   @parm2,*stack         ; Push @parm2
        dect  stack
        mov   @parm3,*stack         ; Push @parm3
        dect  stack
        mov   @parm4,*stack         ; Push @parm4
        ;------------------------------------------------------
        ; Initialisation
        ;------------------------------------------------------  
        clr   @fh.pabstat           ; Clear copy of VDP PAB status byte
        clr   @fh.ioresult          ; Clear status register contents                           
        ;------------------------------------------------------
        ; Save parameters
        ;------------------------------------------------------
        li    tmp0,fh.fopmode.others ; Other file operation 
        mov   tmp0,@fh.fopmode       ; Set file operations mode

        mov   @parm1,@fh.fname.ptr   ; Pointer to file descriptor
        mov   @parm2,@fh.callback1   ; Callback function "Before deleting file"
        mov   @parm3,@fh.callback2   ; Callback function "File deleted"
        mov   @parm4,@fh.callback3   ; Callback function "File I/O error"

        li    tmp0,fh.file.pab.header.delete
        mov   tmp0,@fh.pabtpl.ptr    ; Set pointer to PAB template in ROM/RAM        
        clr   @fh.ftype.init         ; File type/mode (in LSB)        
        clr   @fh.callback4         ; Deleting uses three callbacks only
        clr   @fh.callback5
        ;------------------------------------------------------
        ;------------------------------------------------------
        ; Asserts: the callback pointers must be sane
        ;------------------------------------------------------
        bl    @fh.cbs.assert        ; Validate @fh.callback1..5
        ;------------------------------------------------------
        ; Callback "Before delete file"
        ;------------------------------------------------------
fh.file.delete.delete1:        
        mov   @fh.callback1,tmp0
        jeq   fh.file.delete.pabheader
                                    ; Skip callback
        bl    *tmp0                 ; Run callback function

        ;------------------------------------------------------
        ; PAB template + file descriptor into the VDP PAB
        ;------------------------------------------------------
fh.file.delete.pabheader:
        bl    @fh.file.pab          ; \ i  @fh.pabtpl.ptr, @fh.fname.ptr
        ;------------------------------------------------------
        ; Step 1: delete file
        ;------------------------------------------------------
        bl    @file.delete          ; Delete file
              data fh.vpab          ; \ i  p1 = Address of PAB in VRAM
                                    ; /
        ;------------------------------------------------------
        ; File error occured?
        ;------------------------------------------------------ 
        coc   @wbit2,tmp2            ; Condition bit set?
        jne   fh.file.delete.success ; No, condition bit clear, proceed
        ;------------------------------------------------------
        ; Yes, file error occured, process VDP PAB status byte
        ;------------------------------------------------------ 
        bl    @vgetb                ; Read PAB status byte from VDP
              data fh.vpab + 1      ; \ i p1   = Address PAB status byte in VRAM
                                    ; / o tmp0 = PAB status byte (LSB)
        ;------------------------------------------------------
        ; Get relevant bits from status byte
        ;------------------------------------------------------ 
        andi  tmp0,>00e0             ; Mask to LSB, only bits 5-7 relevant
        srl   tmp0,5                 ; Right justify bits
        mov   tmp0,@fh.pabstat       ; Save status code of the DSR
        ci    tmp0,io.err.bad_open_attribute 
        jeq   fh.file.delete.success ; Not considered an error, proceed
        jmp   fh.file.delete.error   ; Handle file I/O error
        ;------------------------------------------------------
        ; Step 3: Processing complete, call callback
        ;------------------------------------------------------ 
fh.file.delete.success:
        clr   @outparm1             ; Clear delete failed flag, can be trashed
        mov   @fh.callback2,tmp0    ; Get pointer to Callback "File deletee"
        jeq   fh.file.delete.prexit ; Skip callback
        bl    *tmp0                 ; Run callback function
        clr   @outparm1             ; Clear delete failed flag
        jmp   fh.file.delete.prexit ; Exit normally
        ;------------------------------------------------------
        ; Callback "File I/O error"
        ;------------------------------------------------------
fh.file.delete.error:
        li    tmp0,id.file.deletefile 
        mov   tmp0,@fh.workmode     ; Work mode (used in callbacks)

        seto  @outparm1             ; Set delete failed flag, can be trashed
        mov   @fh.callback3,tmp0    ; Get pointer to Callback "File I/O error"
        jeq   fh.file.delete.prexit ; Skip callback if not set

        bl    *tmp0                 ; Run callback function
        seto  @outparm1             ; Set delete failed flag
*--------------------------------------------------------------
* Prepare exit
*--------------------------------------------------------------
fh.file.delete.prexit:
        bl    @film
              data >83a0,>00,96     ; Clear any garbage left-over by DSR calls.
*--------------------------------------------------------------
* Exit
*--------------------------------------------------------------        
fh.file.delete.exit:
        mov   *stack+,@parm4        ; Pop @parm4
        mov   *stack+,@parm3        ; Pop @parm3
        mov   *stack+,@parm2        ; Pop @parm2
        mov   *stack+,@parm1        ; Pop @parm1
        .popregs 3                  ; Pop registers and return to caller
