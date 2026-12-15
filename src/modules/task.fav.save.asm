* FILE......: task.fav.save.asm
* Purpose...: Write the favorites list to its file, deferred

***************************************************************
* Task - Write the favorites file (deferred)
***************************************************************
* Runs as slot 4 task; cfg.fav.defer re-arms it after a change
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none; @cfg.fav.pending is cleared, the list is in its file
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Remarks
* The flag/unflag/drop actions used to write the file
* synchronously, inside the keyboard hook - which runs inside
* TMGR. The write blocks TMGR for its duration (~30 frames),
* and a key still held when the block ends is re-delivered as a
* fresh press: the list toggled again, so one press of F1 in the
* Open dialog showed "Added to favorites" and then immediately
* "Favorite removed" (the double-fire found in manual
* verification). The actions now defer to this task instead.
*
* The write is postponed while any key is held (>8375), so it
* lands after the press that caused it is released - a re-fired
* key can no longer extend the cycle. Multiple changes within
* the slot period coalesce into one write of the latest list.
********|*****|*********************|**************************
task.fav.save:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Nothing to do unless a change asked for a write
        ;------------------------------------------------------
        mov   @cfg.fav.pending,tmp0
        ci    tmp0,0
        jeq   task.fav.save.exit    ; No change since the last write
        ;------------------------------------------------------
        ; Defer while a key is held
        ;------------------------------------------------------
        movb  @>8375,tmp0           ; Read actual held key
        srl   tmp0,8
        ci    tmp0,>00ff            ; No key held?
        jne   task.fav.save.defer   ; A key is held, postpone
        ;------------------------------------------------------
        ; Write the list (bank 6)
        ;------------------------------------------------------
        clr   @cfg.fav.pending      ; One write per change; a new
                                    ; change re-arms the slot
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank6.rom        ; | i  p0 = bank address
              data vec.16           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        jmp   task.fav.save.exit
        ;------------------------------------------------------
        ; A key is held - re-arm the countdown and try later
        ;------------------------------------------------------
task.fav.save.defer:
        bl    @rsslot               ; \ Reset loop counter slot 4
              data 4                ; /
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
task.fav.save.exit:
        mov   *stack+,r11           ; Pop r11
        b     @slotok               ; Exit task