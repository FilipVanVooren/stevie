* FILE......: edk.cmdb.file.delete.asm
* Purpose...: Delete file from file system

*---------------------------------------------------------------
* Delete file from file system
********|*****|*********************|**************************
edk.act.cmdb.file.delete:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Read directory if last character is '.'
        ;-------------------------------------------------------
        movb  @cmdb.cmdlen,tmp0     ; Get length-byte prefix of filename
        srl   tmp0,8                ; MSB to LSB
        ai    tmp0,cmdb.cmdall      ; Add pointer base address to offset   
        movb  *tmp0,tmp0            ; Get character into MSB
        srl   tmp0,8                ; MSB to LSB
        ci    tmp0,46               ; Is it a '.' ?
        jne   edk.act.cmdb.file.delete.checklen
                                    ; No, check filename length
        ;-------------------------------------------------------
        ; Read directory and exit
        ;-------------------------------------------------------
        li    tmp0,cmdb.cmdall      ; \ Pass filename as parm1
        mov   tmp0,@parm1           ; /

        clr   @parm3                ; Show filebrowser after reading directory

        bl    @fm.directory         ; Read device directory
                                    ; \ @parm1 = Pointer to length-prefixed 
                                    ; |          string containing device
                                    ; |          or >0000 if using parm2
                                    ; | @parm2 = Index in device list
                                    ; |          (ignored if parm1 set)
                                    ; / @parm3 = Skip filebrowser flag

        jmp   edk.act.cmdb.file.delete.exit
        ;-------------------------------------------------------
        ; Check filename length
        ;-------------------------------------------------------
edk.act.cmdb.file.delete.checklen:        
        bl    @cmdb.cmd.getlength             ; Get length of current command
        mov   @outparm1,tmp0                  ; Length == 0 ?
        jeq   edk.act.cmdb.file.delete.exit ; Yes, exit early
        ;-------------------------------------------------------
        ; Get filename
        ;-------------------------------------------------------
!       sla   tmp0,8                ; LSB to MSB 
        movb  tmp0,@cmdb.cmdlen     ; Set length-prefix of command line string

        bl    @cpym2m
              data cmdb.cmdlen,heap.top,80
                                    ; Copy filename from command line to buffer

        bl    @pane.cmdb.hide       ; Hide CMDB pane
        ;-------------------------------------------------------
        ; Delete file
        ;-------------------------------------------------------
edk.act.cmdb.file.delete.file:       
        li    tmp0,heap.top         ; Pass filename as parm1
        mov   tmp0,@parm1           ; (1st line in heap)

        bl    @fm.delfile.guard     ; Delete file - refused when the file is
                                    ; \ i  parm1 = Pointer to length-prefixed
                                    ; /            device/filename string
                                    ;     open in a buffer (Q3). The guard
                                    ;     (bank 8) checks the FCB table and
                                    ;     tail-calls fm.delfile when free.
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
edk.act.cmdb.file.delete.exit:
        mov   *stack+,tmp0          ; Pop tmp0
        mov   *stack+,r11           ; Pop R11    
        b     @edk.act.top     ; Goto 1st line in editor buffer    
