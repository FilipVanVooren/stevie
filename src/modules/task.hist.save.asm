* FILE......: task.hist.save.asm
* Purpose...: Write the history list to its file, deferred

***************************************************************
* Task - Write the history file (deferred)
***************************************************************
* Runs as slot 5 task; cfg.hist.defer re-arms it after a change
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none; @cfg.hist.pending is cleared, the list is in its file
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Remarks
* The picker's drop (FCTN/1 in "File history") used to write the
* file synchronously, inside the keyboard hook - which runs
* inside TMGR. The write blocks TMGR for its duration (~30
* frames), and a key still held when the block ends is
* re-delivered as a fresh press: one press of FCTN/1 dropped two
* entries (the same re-fire the favorites flag had, see
* WIP-favorites.md). The drop now defers to this task instead.
*
* The write is postponed while any key is held (>8375), so it
* lands after the press that caused it is released - a re-fired
* key can no longer extend the cycle. Multiple drops within the
* slot period coalesce into one write of the latest list.
********|*****|*********************|**************************
task.hist.save:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Nothing to do unless a drop asked for a write
        ;------------------------------------------------------
        mov   @cfg.hist.pending,tmp0
        ci    tmp0,0
        jeq   task.hist.save.exit   ; No change since the last write
        ;------------------------------------------------------
        ; Defer while a key is held
        ;------------------------------------------------------
        movb  @>8375,tmp0           ; Read actual held key
        srl   tmp0,8
        ci    tmp0,>00ff            ; No key held?
        jne   task.hist.save.defer  ; A key is held, postpone
        ;------------------------------------------------------
        ; Write the list (bank 5)
        ;------------------------------------------------------
        clr   @cfg.hist.pending     ; One write per change; a new
                                    ; change re-arms the slot
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank5.rom        ; | i  p0 = bank address
              data vec.29           ; | i  p1 = Vector with target address
              data bankid           ; / i  p2 = Source ROM bank for return
        jmp   task.hist.save.exit
        ;------------------------------------------------------
        ; A key is held - re-arm the countdown and try later
        ;------------------------------------------------------
task.hist.save.defer:
        bl    @rsslot               ; \ Reset loop counter slot 5
              data 5                ; /
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
task.hist.save.exit:
        mov   *stack+,r11           ; Pop r11
        b     @slotok               ; Exit task