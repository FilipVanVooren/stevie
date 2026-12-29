* FILE......: edk.cmdb.updir.asm
* Purpose...: Go up one directory level

*---------------------------------------------------------------
* Go up one directory level
*---------------------------------------------------------------
* b   @edk.act.cmdb.updir
*--------------------------------------------------------------- 
* INPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
edk.act.cmdb.updir:
        dect  stack
        mov   tmp0,*stack           ; Push tmp0
        ;------------------------------------------------------
        ; Go up one directory level
        ;------------------------------------------------------
        bl    @fm.browse.updir      ; Go up one directory level
                                    ; \ i @tv.devpath = Current device name/path
                                    ; | o @outparm1   = >0000 if dir unchanged
                                    ; /                 >ffff if dir changed

        mov   @outparm1,tmp0        ; Get functional call result
        jeq   edk.act.cmdb.updir.exit
        ;-------------------------------------------------------
        ; Catalog drive/directory
        ;-------------------------------------------------------
        li    tmp0,tv.devpath       ; \
        mov   tmp0,@parm1           ; / Set device name/path
        clr   @parm2

        clr   @parm3                ; Show filebrowser after reading directory
        bl    @fm.directory         ; Read device directory
                                    ; \ @parm1 = Pointer to length-prefixed 
                                    ; |          string containing device
                                    ; |          or >0000 if using parm2
                                    ; | @parm2 = Index in device list
                                    ; |          (ignored if parm1 set)
                                    ; / @parm3 = Skip filebrowser flag
        ;------------------------------------------------------        
        ; Exit
        ;------------------------------------------------------
edk.act.cmdb.updir.exit:
        mov   *stack+,tmp0          ; Pop tmp0 
        b     @edkey.keyscan.hook.debounce
                                    ; Back to editor main
