* FILE......: task.file.preview.asm
* Purpose...: Preview the selected catalog file, deferred

***************************************************************
* Task - Preview the selected catalog file (deferred)
***************************************************************
* Runs as slot 6 task; fm.browse.fname.set arms it on every
* selection change while the preview mode is on
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none; fm.browse.preview (bank 6) clears @pv.pending and fills
* the preview pane, or postpones itself via rsslot while a key
* is held or a file operation is running
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Remarks
* The stub is deliberately minimal - bank 0 has only a handful
* of free bytes - so it does the pending check and the far jump
* and nothing else. The guards and the deferral (key held, file
* operation in progress) live in fm.browse.preview, the same
* split task.fav.save uses for the favorites file.
********|*****|*********************|**************************
task.file.preview:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Nothing to do unless a selection change asked for one
        ;------------------------------------------------------
        mov   @pv.pending,tmp0
        jeq   task.file.preview.exit
                                    ; No preview requested
        ;------------------------------------------------------
        ; Preview the selected file (bank 6)
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data vec.20           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
task.file.preview.exit:
        mov   *stack+,r11           ; Pop r11
        b     @slotok               ; Exit task