* FILE......: idx_delete.asm
* Purpose...: Delete index entry

***************************************************************
* _idx.entry.delete.reorg
* Reorganize index slot entries
***************************************************************
* bl @_idx.entry.delete.reorg
*--------------------------------------------------------------
*  Remarks
*  Private, only to be called from idx_entry_delete
********|*****|*********************|**************************
_idx.entry.delete.reorg:
        ;------------------------------------------------------
        ; Reorganize index entries 
        ;------------------------------------------------------
        ai    tmp0,idx.top          ; Add index base to offset        
        mov   tmp0,tmp1             ; a = current slot
        inct  tmp1                  ; b = current slot + 2
        ;------------------------------------------------------
        ; Loop forward until end of index
        ;------------------------------------------------------
_idx.entry.delete.reorg.loop:        
        mov   *tmp1+,*tmp0+         ; Copy b -> a       
        dec   tmp2                  ; tmp2--
        jne   _idx.entry.delete.reorg.loop
                                    ; Loop unless completed
        b     *r11                  ; Return to caller



***************************************************************
* idx.entry.delete
* Delete index entry - Close gap created by delete
***************************************************************
* bl @idx.entry.delete
*--------------------------------------------------------------
* INPUT
* @parm1    = Line number in editor buffer to delete
* @parm2    = Line number of last line to check for reorg
* @parm3    = ROM bank write address of the caller - needed by
*             the complex path, which far jumps to the bank 6
*             reorg driver and must return to the caller's bank
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
idx.entry.delete:
        .pushregs 3                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Get index slot
        ;------------------------------------------------------      
        mov   @parm1,tmp0           ; Line number in editor buffer

        bl    @_idx.samspage.get    ; Get SAMS page for index
                                    ; \ i  tmp0     = Line number
                                    ; / o  outparm1 = Slot offset in SAMS page
        
        mov   @outparm1,tmp0        ; Index offset
        ;------------------------------------------------------
        ; Prepare for index reorg
        ;------------------------------------------------------
        mov   @parm2,tmp2           ; Get last line to check
        jeq   idx.entry.delete.lastline
                                    ; Exit early if last line = 0

        s     @parm1,tmp2           ; Calculate loop         
        jgt   idx.entry.delete.reorg
                                    ; Reorganize if loop counter > 0
        ;------------------------------------------------------
        ; Special treatment for last line
        ;------------------------------------------------------
idx.entry.delete.lastline:        
        ai    tmp0,idx.top          ; Add index base to offset        
        clr   *tmp0                 ; Clear index entry        
        jmp   idx.entry.delete.exit ; Exit early
        ;------------------------------------------------------
        ; Reorganize index entries 
        ;------------------------------------------------------
idx.entry.delete.reorg:
        mov   @parm2,tmp3           ; Get last line to reorganize
        ci    tmp3,2048
        jlt   idx.entry.delete.reorg.simple
                                    ; The source includes slot parm2, so
                                    ; slot 2048 already needs a second page.
        ;------------------------------------------------------
        ; Complex index reorganization (multiple SAMS pages)
        ;------------------------------------------------------
        ; The bank 6 driver (sams.idx.reorg.asm) shifts the slots
        ; down in chunks of at most 8192 entries, remapping the
        ; window per chunk, and clears the trailing slot
        ; afterwards. The far jump must return to the ROM bank of
        ; the CALLER - this code is resident and its callers sit
        ; in different banks - so the caller passes its bank write
        ; address in @parm3.
        ;------------------------------------------------------
idx.entry.delete.reorg.complex:        
        li    tmp0,bank6.rom        ; \ Target: bank 6 driver
        li    tmp1,vec.24           ; | Multi-pass index shift down
        mov   @parm3,tmp2           ; | Return to caller's ROM bank
        bl    @xrom.farjump         ; /

        jmp   idx.entry.delete.exit
        ;------------------------------------------------------
        ; Simple index reorganization
        ;------------------------------------------------------
idx.entry.delete.reorg.simple:
        bl    @_idx.entry.delete.reorg
        ;------------------------------------------------------
        ; Clear index entry (base + offset already set)
        ;------------------------------------------------------              
!       clr   *tmp0                 ; Clear index entry
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------      
idx.entry.delete.exit:
        .popregs 3                  ; Pop registers and return to caller
