* FILE......: fb.rowdirty.asm
* Purpose...: Dirty-row flags for the partial VDP dump

***************************************************************
* fb.markrow
* Mark one frame buffer row as changed
***************************************************************
* bl @fb.markrow            (cross-bank: via stub from banks 4/8)
*--------------------------------------------------------------
* INPUT
* none - marks the current frame buffer row @fb.row. Cross-bank
*   callers cannot pass the row in a tmp register: the farjump
*   trampoline overwrites tmp0-tmp2 with its own parameters
*   (see rom.farjump.asm). Every phase-1 site marks the row the
*   cursor sits on; a future "mark row N" variant would have to
*   take it through the @parm memory block.
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
fb.markrow:
        .pushregs 3                 ; Push return address and registers on stack
                                    ; (tmp0-tmp2 all used below)
        ;------------------------------------------------------
        ; Wake the display pipeline FIRST - before the parity
        ; branch! The pane gate fires on @fb.dirty only (unchanged
        ; HEAD behaviour); every marked row must raise it or the
        ; dump never runs. (Putting this after the branch made
        ; odd rows jump to the exit without raising it - measured,
        ; WIP §7.) fb.dumpdirty consumes @fb.dirty again when a
        ; partial dump covers the change.
        ;------------------------------------------------------
        seto  @fb.dirty
        ;------------------------------------------------------
        ; HARD RULE (WIP-dirtyrow-redraw §7): flag-block accesses
        ; use whole-word read-modify-write through *tmp0 only.
        ; Row r sits at fb.rowdirty+r; the block base >a3c6 is
        ; even, so even rows live in the HIGH half of their word
        ; and odd rows in the LOW half (big-endian memory).
        ;------------------------------------------------------
        mov   @fb.row,tmp0          ; Row index
        andi  tmp0,>fffe            ; Clear bit 0 -> word-aligned offset
        li    tmp1,fb.rowdirty      ; Flag block base
        a     tmp0,tmp1             ; tmp1 = word address of the row
        mov   tmp1,tmp0             ; Address -> tmp0: every flag-block ref
                                     ; in this routine goes through *tmp0 -
                                     ; one indirect base keeps the word RMW
                                     ; auditable (WIP §7 L6)
        mov   @fb.row,tmp1          ; Reload row for the parity test
        andi  tmp1,1                ; 0 = even row, 1 = odd row
        jeq   fb.markrow.even
        ;--- Odd row: target byte is the LOW half ---
        mov   *tmp0,tmp2            ; Read the word
        andi  tmp2,>ff00            ; Keep the neighbour byte
        ori   tmp2,>00ff            ; Flag this row
        mov   tmp2,*tmp0            ; Write back
        jmp   fb.markrow.exit
        ;--- Even row: target byte is the HIGH half ---
fb.markrow.even:
        mov   *tmp0,tmp2            ; Read the word
        andi  tmp2,>00ff            ; Keep the neighbour byte
        ori   tmp2,>ff00            ; Flag this row
        mov   tmp2,*tmp0            ; Write back
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.markrow.exit:
        .popregs 3                  ; Pop registers and return to caller


***************************************************************
* fb.rowdirty.clear
* Clear all dirty-row flags (29 words cover rows 0..57)
***************************************************************
* bl @fb.rowdirty.clear
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
fb.rowdirty.clear:
        .pushregs 3                 ; Push return address and registers on stack
                                    ; (tmp0-tmp2 all used below)
        li    tmp0,fb.rowdirty      ; Flag block base (>a3c6, word aligned)
        clr   tmp1                  ; Fill value >0000
        li    tmp2,29               ; 58 row bytes = 29 words
fb.rowdirty.clear.loop:
        mov   tmp1,*tmp0+           ; Clear one word (MOV: lands)
        dec   tmp2
        jne   fb.rowdirty.clear.loop
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        .popregs 3                  ; Pop registers and return to caller
