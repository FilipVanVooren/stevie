* FILE......: cfg.file.asm
* Purpose...: Open and close the settings file
*
* Thin adapters onto the shared file protocol (fh.file.common.asm,
* bank 2): the settings and history files are DIS/VAR 80 files like
* every other file Stevie touches, so the DSR protocol lives there
* now - what stays here is the cfg-specific policy: which file to
* open (the settings name by default, or the file the caller picked).

***************************************************************
* cfg.file.open - Open the settings file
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
* tmp0,tmp1
********|*****|*********************|**************************
cfg.file.open:
        .pushregs 2                 ; Push return address and registers on stack
        mov   @parm1,@fh.filetype   ; File type/mode (becomes PAB byte 1)
        clr   @fh.pabtpl.ptr        ; The default DIS/VAR 80 template -
                                    ; the template lives in bank 2 and
                                    ; fh.file.pab resolves >0000 to it
        mov   @cfg.fname.ptr,tmp1   ; Caller picked a file?
        ci    tmp1,0                ; >0000?
        jne   cfg.file.open.go      ; Yes - its descriptor is in RAM/VDP
        ;------------------------------------------------------
        ; No, the settings file. Its name lives in bank 5 ROM
        ; (cfg.fname), but fh.file.pab runs in bank 2 and must not
        ; read a bank 5 address - copy it to the RAM buffer first,
        ; the same pattern as cfg.hist.init installing the history
        ; default. cfg.hist.copy stores [length, characters].
        ;------------------------------------------------------
        li    tmp0,fh.name.buf      ; RAM destination
        li    tmp1,cfg.fname        ; bank 5 ROM source
        bl    @cfg.hist.copy        ; Copy as a length-prefixed string
        li    tmp1,fh.name.buf      ; The RAM copy is the descriptor
cfg.file.open.go:
        mov   tmp1,@fh.fname.ptr    ; Pointer to the file descriptor
        bl    @fh.file.open         ; \ via stub, bank 2: PAB template +
                                    ; | descriptor + open + status
                                    ; / o  @outparm1, @fh.pabstat, @fh.ioresult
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
* none
********|*****|*********************|**************************
cfg.file.close:
        .pushregs 0                 ; Push return address on stack
        bl    @fh.file.close        ; \ via stub, bank 2: close the file,
                                    ; /  clear fopmode and the DSR scratchpad
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cfg.file.close.exit:
        .popregs 0                  ; Pop registers and return to caller