* FILE......: pane.cmdb.show.asm
* Purpose...: Show command buffer pane

***************************************************************
* pane.cmdb.show
* Show command buffer pane
***************************************************************
* bl @pane.cmdb.show
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Notes
********|*****|*********************|**************************
pane.cmdb.show:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Backup framebuffer cursor position
        ;------------------------------------------------------
        mov   @cmdb.fb.yxsave,tmp0  ; Check if variable is "write protected"
        inv   tmp0                  ; \ Was it >ffff before, so now >0000 ?
        jne   pane.cmdb.show.rest   ; / No, it's write protected.
        mov   @wyx,@cmdb.fb.yxsave  ; Save YX position in frame buffer
        ;------------------------------------------------------
        ; Further processing
        ;------------------------------------------------------
pane.cmdb.show.rest:
        ;------------------------------------------------------
        ; Show command buffer pane
        ;------------------------------------------------------        
        li    tmp0,pane.botrow      ; \
        s     @cmdb.scrrows,tmp0    ; | Determine framebuffer rows
        mov   tmp0,@fb.scrrows      ; / 

        sla   tmp0,8                ; LSB to MSB (Y), X=0
        mov   tmp0,@cmdb.yxtop      ; Set position of command buffer header line
        ;------------------------------------------------------
        ; Hide framebuffer cursor
        ;------------------------------------------------------
        cb    @fb.prevcursor,@fb.scrrows+1
        jgt   !
        clr   @fb.curtoggle         ; \ Hide cursor in frambuffer
        mov   @fb.prevcursor,@wyx   ; / Hide it where it is recorded, not at
        bl    @vdp.cursor.tat.fb    ;   the @wyx a dialog action may leave
                                    ;   behind - vdp.cursor.tat.fb records
                                    ;   @wyx as the new FB cursor position
        ;------------------------------------------------------
        ; Determine initial cursor position
        ;------------------------------------------------------
!       ai    tmp0,>0202            ; \ 
        mov   tmp0,@cmdb.yxprompt   ; | Screen position of prompt in cmdb pane
                                    ; / Y=@cmdb.yxtop + 2, X=2

        mov   tmp0,@cmdb.cursor 
        mov   tmp0,@cmdb.prevcursor
        bl    @cmdb.cmd.cursor_eol  ; Move cursor to end of line
        ;------------------------------------------------------
        ; Show pane
        ;------------------------------------------------------
        seto  @cmdb.visible         ; Show pane

        li    tmp0,tv.1timeonly     ; \ Set CMDB dirty flag (trigger redraw),
        mov   tmp0,@cmdb.dirty      ; / but colorize CMDB pane only once.

        li    tmp0,pane.focus.cmdb  ; \ CMDB pane has focus
        mov   tmp0,@tv.pane.focus   ; /

        bl    @pane.errline.hide    ; Hide error pane
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
pane.cmdb.show.exit:
        .popregs 2                  ; Pop registers and return to caller