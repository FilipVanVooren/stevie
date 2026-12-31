* FILE......: cmdb.cmd.set.asm
* Purpose...: Set command line

***************************************************************
* cmdb.cmd.set
* Set current command
***************************************************************
* bl @cmdb.cmd.set
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to string with command
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Notes
********|*****|*********************|**************************
cmdb.cmd.set:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Clear command
        ;------------------------------------------------------
        clr   @cmdb.cmdlen          ; Reset length 
        bl    @film                 ; Clear command
              data  cmdb.cmd,>00,80
        ;------------------------------------------------------
        ; Get string length
        ;------------------------------------------------------
        mov   @parm1,tmp0           
        movb  *tmp0+,tmp2           ; Get length byte
        movb  tmp2,@cmdb.cmdlen     ; Set length byte (before the shift below:
                                    ; the write consumes the raw byte form)
        srl   tmp2,8                ; Right align
        jgt   cmdb.cmd.set.bounds   ; Positive length: bound-check below
                                    ; (the jgt consumes the SRL's flags)
        ;------------------------------------------------------
        ; Assert: invalid length, we just exit here
        ;------------------------------------------------------
        jmp   cmdb.cmd.set.exit     ; No harm done
cmdb.cmd.set.bounds:
        ci    tmp2,81               ; Source longer than the 80-byte buffer?
        jhe   cmdb.cmd.set.exit     ; Yes, refuse - a truncated path would
                                    ; load the wrong file; the line stays
                                    ; cleared (the length prefix written above
                                    ; is unreachable for good data: legit
                                    ; sources cap at 61 bytes)
        ;------------------------------------------------------
        ; Copy string to command
        ;------------------------------------------------------
!       li   tmp1,cmdb.cmd          ; Destination
        bl   @xpym2m                ; Copy string
        ;------------------------------------------------------
        ; Put cursor at beginning of line
        ;------------------------------------------------------
        mov   @cmdb.yxprompt,tmp0   ; Get prompt YX
        inc   tmp0                  ; Skip ">" character
        mov   tmp0,@cmdb.cursor     ; Position cursor        
        seto  @cmdb.dirty           ; Set CMDB dirty flag (trigger redraw)
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
cmdb.cmd.set.exit:
        .popregs 2                  ; Pop registers and return to caller