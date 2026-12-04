* FILE......: cfg.file.asm
* Purpose...: Open and close the settings file

***************************************************************
* cfg.file.open - Open the settings file on DSK1
***************************************************************
* bl  @cfg.file.open
*--------------------------------------------------------------
* INPUT
* @parm1       = File type/mode (becomes PAB byte 1)
* @cfg.fname.ptr = File descriptor to open, >0000 for the settings file
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >0000 success, >ffff I/O error
*             @fh.pabstat holds the status code of the DSR
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.file.open:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Copy PAB header to VDP memory
        ;------------------------------------------------------
        bl    @cpym2v
              data fh.vpab          ; \ i  p0 = VDP destination
              data cfg.pab.header   ; | i  p1 = CPU source
              data 9                ; / i  p2 = Number of bytes to copy
        ;------------------------------------------------------
        ; Append file descriptor to PAB header in VDP
        ;------------------------------------------------------
        li    tmp0,fh.vpab + 9      ; VDP destination
        mov   @cfg.fname.ptr,tmp1   ; Pointer to file descriptor
        ci    tmp1,0                ; Caller picked a file?
        jne   cfg.file.open.copy    ; Yes, open that one
        li    tmp1,cfg.fname        ; No, the settings file
cfg.file.open.copy:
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
        li    r0,fh.vpab            ; Address of PAB in VRAM
        mov   @parm1,r1             ; File type/mode (in LSB)

        bl    @xfile.open           ; Open file (register version)
                                    ; \ i  r0 = Address of PAB in VRAM
                                    ; | i  r1 = File type/mode (in LSB)
                                    ; / o  tmp2 LSB = Status register contents
        ;------------------------------------------------------
        ; Evaluate result
        ;------------------------------------------------------
        srl   tmp0,8                ; Right align VDP PAB status byte
        mov   tmp0,@fh.pabstat      ; Save copy of VDP PAB status byte
        mov   tmp2,@fh.ioresult     ; Save status register contents

        li    tmp0,>ffff            ; Flag I/O error
        coc   @wbit2,tmp2           ; Condition bit set? (spectra2: no DSR error)
        jeq   cfg.file.open.done    ; No, the file could not be opened
        clr   tmp0                  ; Yes, the file is open
cfg.file.open.done:
        mov   tmp0,@outparm1        ; Return result of the operation
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.file.open.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* cfg.file.close - Close the settings file
***************************************************************
* bl  @cfg.file.close
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
cfg.file.close:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Close file
        ;------------------------------------------------------
        bl    @file.close           ; Close file
              data fh.vpab          ; \ i  p0 = Address of PAB in VRAM
                                    ; /
        clr   @fh.fopmode           ; Set FOP mode to idle operation
        ;------------------------------------------------------
        ; Clear garbage left-over by DSR calls
        ;------------------------------------------------------
        bl    @film
              data >83a0,>00,96     ; Clear scratchpad memory
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.file.close.exit:
        .popregs 0                  ; Pop registers and return to caller
