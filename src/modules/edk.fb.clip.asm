* FILE......: edk.fb.clip.asm
* Purpose...: Clipboard File related actions in frame buffer pane.

*---------------------------------------------------------------
* Save clipboards
*---------------------------------------------------------------
* b   @edk.act.fb.clip.save.[1-3]
*--------------------------------------------------------------- 
* INPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
edk.act.fb.clip.save.1:
        dect  stack
        mov   tmp0,*stack           ; Push tmp0        
        li    tmp0,clip1
        jmp   !
edk.act.fb.clip.save.2:
        dect  stack
        mov   tmp0,*stack           ; Push tmp0        
        li    tmp0,clip2
        jmp   !
edk.act.fb.clip.save.3:
        dect  stack
        mov   tmp0,*stack           ; Push tmp0        
        li    tmp0,clip3
        ;-------------------------------------------------------
        ; Save block to clipboard
        ;-------------------------------------------------------
!       mov   tmp0,@parm1        
        bl    @edb.block.clip       ; Save block to clipboard
                                    ; \ i  @parm1 = Suffix clipboard filename
                                    ; /
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
edk.act.fb.clip.save.exit:
        mov   *stack+,tmp0          ; Pop tmp0

        mov   @fb.topline,@parm1    ; Get topline (copying leaves it alone)
        bl    @fb.keep.cursor       ; \ Keep view and cursor in place:
                                    ; | the copy unpacked every record into
                                    ; | row 0; restore the mirror and the
                                    ; | cursor position
                                    ; / i  @parm1 = Top line in editor buffer

        b     @edkey.keyscan.hook.debounce ; Resume key scanning
