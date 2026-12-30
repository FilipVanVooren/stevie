* FILE......: edk.act.loadbuf.probe.asm
* Purpose...: Boot-pristine skip-rule probe for the open-into-buffer
*            gate (WIP stage-2b, Q4 precondition):
*              cur==0 && count==1 && !edb.dirty && name ptr == [New file]
*
* STATUS (open-flow-autoslot lane): DORMANT. Skip-by-default removed
* the two-step gate that used to call this through bank 8 slot 32 -
* bare ENTER now straight-loads from every dialog, and the picker is
* opt-in via the id.dialog.open FCTN/B chord (edk.act.cmdb.load.pick,
* bank 1), which farjumps past the pristine test straight to the
* bank-9 raise (slot 8). The module stays compiled because its slot 32
* registration predates this lane and dropping it would move the
* vector registry; nothing calls it any more.
*            Stays in bank 8 because _edb.table.enter/exit are
*            bank-8-internal labels (every FCB-table window user is
*            bank-8 resident). The prompt machinery itself moved to
*            bank 9 (orchestrator ruling seq 33c: bank 8 could not
*            fit it under the >7f60 island guard).
*---------------------------------------------------------------
* Called from the bank-1 gate via stub (bank 8, slot 32)
* (HISTORICAL - see STATUS above: the gate is gone; slot 32 is
* dormant. The hand-off shape below is what edk.act.cmdb.load.pick
* replicates toward the bank-9 raise.)
*---------------------------------------------------------------
* OUTPUT
* loadbuf.pending.slot: >ffff = boot-pristine (caller straight-loads,
*                                  unchanged behaviour);
*                       0     = prompt parked in the bank-9 machinery
* Register usage
* tmp0-tmp2 used; _edb.table.enter documents "callers run under
* .pushregs 3" (it clobbers tmp0-tmp3) - this frame matches exactly
***************************************************************
edk.act.loadbuf.probe:
        .pushregs 3                 ; tmp0-tmp3 + r11 (table.enter contract)
        clr     @loadbuf.pending.slot       ; 0 = parked until proven pristine
        bl      @_edb.table.enter           ; Map the FCB table page
        ;-------------------------------------------------------
        ; Condition 1: cur == 0 (no active slot selected)
        ;-------------------------------------------------------
        li      tmp0,edb.tbl.cur            ; edb.table.win + hdr.cur
        mov     *tmp0,tmp1
        ci      tmp1,0
        jne     edk.act.loadbuf.probe.nonpristine
        ;-------------------------------------------------------
        ; Condition 2: count == 1 (exactly one slot allocated)
        ;-------------------------------------------------------
        li      tmp0,edb.tbl.count          ; edb.table.win + hdr.count
        mov     *tmp0,tmp1
        ci      tmp1,1
        jne     edk.act.loadbuf.probe.nonpristine
        ;-------------------------------------------------------
        ; Condition 3: edb.dirty == 0 (resident flag)
        ;-------------------------------------------------------
        clr     tmp1
        c       @edb.dirty,tmp1
        jeq     edk.act.loadbuf.probe.name
        jmp     edk.act.loadbuf.probe.nonpristine
        ;-------------------------------------------------------
        ; Condition 4: filename.ptr points at txt.newfile
        ;-------------------------------------------------------
edk.act.loadbuf.probe.name:
        li      tmp0,edb.filename.ptr       ; Resident word address
        mov     *tmp0,tmp1
        li      tmp2,txt.newfile            ; Expected pointer value
        c       tmp1,tmp2
        jne     edk.act.loadbuf.probe.nonpristine
        ;-------------------------------------------------------
        ; Boot-pristine confirmed: sentinel + plain return
        ;-------------------------------------------------------
        bl      @_edb.table.exit            ; Unmap before returning
        seto    @loadbuf.pending.slot       ; >ffff = boot-pristine (real)
        .popregs 3                          ; Return; caller reads sentinel
        ;-------------------------------------------------------
        ; Non-pristine: hand off to the bank-9 machinery through
        ; the resident farjump (same hand-off shape as edk.key.hook's
        ; repeat-state call: the target's return resumes us below,
        ; so the bank-1 gate stays byte-neutral). Sentinel stays 0.
        ;-------------------------------------------------------
edk.act.loadbuf.probe.nonpristine:
        bl      @_edb.table.exit            ; Unmap before the hand-off
        bl      @rom.farjump                ; Raise the prompt in bank 9
              data bank9.rom,vec.8,bankid
        .popregs 3                          ; Parked: return; sentinel reads 0