* FILE......: edk.fb.linenum.asm
* Purpose...: Toggle line numbers in the editor pane

***************************************************************
* edk.act.toggle.linenum
* Toggle line numbers in the editor pane
***************************************************************
* b   @edk.act.toggle.linenum
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Notes
* The toggle is reached from the "Shortcuts" menu, so it takes
* the same actions as when hiding the CMDB - the menu's panel
* yields to the editor. Unlike the ruler, the gutter does not
* consume a row of the frame buffer, so there is no overflow
* check on the bottom row. The setting survives a reboot through
* the settings file (LINENUM, see data.cfg.asm).
********|*****|*********************|**************************
edk.act.toggle.linenum:
        dect  stack
        mov   tmp0,*stack           ; Push tmp0
        dect  stack
        mov   @wyx,*stack           ; Push cursor YX. pane.cmdb.hide below
                                    ; repositions it from cmdb.fb.yxsave,
                                    ; which is stale when toggling from the
                                    ; editor, so the cursor task it schedules
                                    ; would draw at the wrong row
        mov   @tv.linenum.visible,tmp0
        jeq   edk.act.toggle.linenum.on
        ;------------------------------------------------------
        ; Turn line numbers off
        ;------------------------------------------------------
        clr   @tv.linenum.visible
        jmp   edk.act.toggle.linenum.fb
        ;------------------------------------------------------
        ; Turn line numbers on
        ;------------------------------------------------------
edk.act.toggle.linenum.on:
        seto  @tv.linenum.visible
        ;------------------------------------------------------
        ; Update the editor pane
        ;------------------------------------------------------
edk.act.toggle.linenum.fb:
        seto  @fb.dirty             ; Screen refresh necessary
        bl    @pane.cmdb.hide       ; Same actions as when hiding CMDB
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edk.act.toggle.linenum.exit:
        mov   *stack+,@wyx          ; Restore cursor YX
        mov   *stack+,tmp0          ; Restore tmp0
        b     @edkey.keyscan.hook.debounce; Back to editor main