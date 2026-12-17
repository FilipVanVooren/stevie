* FILE......: idx.insert.asm
* Purpose...: Insert index entry

***************************************************************
* _idx.entry.insert.reorg
* Reorganize index slot entries
***************************************************************
* bl @_idx.entry.insert.reorg
*--------------------------------------------------------------
*  Remarks
*  Private, only to be called from idx_entry_insert
********|*****|*********************|**************************
_idx.entry.insert.reorg:
        ;------------------------------------------------------
        ; Assert 1
        ;------------------------------------------------------ 
        ci    tmp2,2048*5           ; Crash if loop counter value is unrealistic
                                    ; Max. 5 SAMS pages, each with 2048 index
                                    ; entries.

        jle   !                     ; Continue if ok
        ;------------------------------------------------------
        ; Crash and burn
        ;------------------------------------------------------        
_idx.entry.insert.reorg.crash:        
        mov   r11,@>ffce            ; \ Save caller address        
        bl    @cpu.crash            ; / Crash and halt system     
        ;------------------------------------------------------
        ; Reorganize index entries 
        ;------------------------------------------------------        
!       ai    tmp0,idx.top          ; Add index base to offset
        mov   tmp0,tmp1             ; a = current slot
        inct  tmp1                  ; b = current slot + 2
        inc   tmp2                  ; One time adjustment for current line
        ;------------------------------------------------------
        ; Assert 2
        ;------------------------------------------------------
        mov   tmp2,tmp3             ; Number of slots to reorganize
        sla   tmp3,1                ; adjust to slot size
        neg   tmp3                  ; tmp3 = -tmp3
        a     tmp0,tmp3             ; tmp3 = tmp3 + tmp0
        ci    tmp3,idx.top - 4      ; Address before top of index ?
        jgt   _idx.entry.insert.reorg.loop 
                                    ; No, jump to loop start
        ;------------------------------------------------------
        ; Crash and burn
        ;------------------------------------------------------
        mov   r11,@>ffce            ; \ Save caller address        
        bl    @cpu.crash            ; / Crash and halt system                                        
        ;------------------------------------------------------
        ; Loop backwards from end of index up to insert point
        ;------------------------------------------------------        
_idx.entry.insert.reorg.loop:
        mov   *tmp0,*tmp1           ; Copy a -> b
        dect  tmp0                  ; Move pointer up
        dect  tmp1                  ; Move pointer up
        dec   tmp2                  ; Next index entry
        jgt   _idx.entry.insert.reorg.loop
                                    ; Repeat until done
        ;------------------------------------------------------
        ; Clear index entry at insert point
        ;------------------------------------------------------         
        inct  tmp0                  ; \ Clear index entry for line
        clr   *tmp0                 ; / following insert point

        b     *r11                  ; Return to caller




***************************************************************
* idx.entry.insert
* Insert index entry
***************************************************************
* bl @idx.entry.insert
*--------------------------------------------------------------
* INPUT
* @parm1    = Line number in editor buffer to insert
* @parm2    = Line number of last line to check for reorg
* @parm3    = ROM bank write address of the caller - needed by
*             the complex path, which far jumps to the bank 6
*             reorg driver and must return to the caller's bank
*--------------------------------------------------------------
* OUTPUT
* NONE
*--------------------------------------------------------------
* Register usage
* tmp0,tmp2,tmp3
********|*****|*********************|**************************
idx.entry.insert:
        .pushregs 3                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Prepare for index reorg
        ;------------------------------------------------------
        mov   @parm2,tmp2           ; Get last line to check
        s     @parm1,tmp2           ; Calculate loop         
        ;------------------------------------------------------
        ; Reorganize index entries 
        ;------------------------------------------------------
idx.entry.insert.reorg:
        mov   @parm2,tmp3
        ci    tmp3,2048-1
        jlt   idx.entry.insert.reorg.simple
                                    ; The last slot is copied to the next
                                    ; slot, so slot 2047 already crosses
                                    ; into a second SAMS index page.
                                    ; This applies to appending as well.
        ;------------------------------------------------------
        ; Complex index reorganization (multiple SAMS pages)
        ;------------------------------------------------------
        ; The tail no longer has to fit in one five-page window:
        ; the bank 6 driver (sams.idx.reorg.asm) shifts the slots
        ; in chunks of at most 8192 entries, remapping the window
        ; per chunk, and clears the insert-point slot afterwards.
        ; The driver lives in bank 6 because bank 0 ROM has no
        ; room for the chunking logic. The far jump must return to
        ; the ROM bank of the CALLER - this code is resident and
        ; its callers sit in different banks (2, 4 and 5) - so the
        ; caller passes its bank write address in @parm3.
        ;------------------------------------------------------
idx.entry.insert.reorg.complex:        
        li    tmp0,bank6.rom        ; \ Target: bank 6 driver
        li    tmp1,vec.23           ; | Multi-pass index shift up
        mov   @parm3,tmp2           ; | Return to caller's ROM bank
        bl    @xrom.farjump         ; /

        jmp   idx.entry.insert.exit
        ;------------------------------------------------------
        ; Simple index reorganization
        ;------------------------------------------------------
idx.entry.insert.reorg.simple:
        mov   @parm2,tmp0           ; Last line number in editor buffer

        bl    @_idx.samspage.get    ; Get SAMS page for index
                                    ; \ i  tmp0     = Line number
                                    ; / o  outparm1 = Slot offset in SAMS page

        mov   @outparm1,tmp0        ; Index offset

        bl    @_idx.entry.insert.reorg
                                    ; Reorganize index
                                    ; \ i  tmp0 = Last line in index
                                    ; / i  tmp2 = Num. of index entries to move
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------      
idx.entry.insert.exit:
        .popregs 3                  ; Pop registers and return to caller
