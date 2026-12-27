* FILE......: edk.cmdb.file.load.asm
* Purpose...: Load file from command buffer pane.

*---------------------------------------------------------------
* Load file
*---------------------------------------------------------------
edk.act.cmdb.load:
        .pushregs 0                 ; Push return address and registers on stack
        
        ;===========================================================
        ; STAGE-2B GATE PREPARATION: Save triggering dialog identifier
        ; Needed to distinguish Open dialog (gets new gating per WIP §6)
        ; from Catalog/History/Favorites (keep old auto-path behavior).
        ; Stored in temp RAM word; init-on-entry in callee resets safely.
        ; Per shape-(ii) approved seq 33 + binding condition iii.
        ;===========================================================
        movb    @cmdb.dialog,tmp0   ; Read dialog ID byte (values: 10=open, 25=cat, etc.)
        clr     @loadbuf.pending.slot  ; Clear target slot field first
        movb    tmp0,@loadbuf.pending.slot  ; Store dialog ID temporarily here
        
        ;-------------------------------------------------------
        ; Read directory if last character is '.'
        ;-------------------------------------------------------
        movb  @cmdb.cmdlen,tmp0     ; Get length-byte prefix of filename
        srl   tmp0,8                ; MSB to LSB
        ai    tmp0,cmdb.cmdall      ; Add pointer base address to offset   
        movb  *tmp0,tmp0            ; Get character into MSB
        srl   tmp0,8                ; MSB to LSB
        ci    tmp0,46               ; Is it a '.' ?
        jne   edk.act.cmdb.load.checklen
                                    ; No, check filename length
        ;-------------------------------------------------------
        ; Read directory and exit
        ;-------------------------------------------------------
        li    tmp0,cmdb.cmdall      ; \ Pass filename as parm1
        mov   tmp0,@parm1           ; /

        clr   @parm3                ; Show filebrowser after reading directory
        bl    @fm.directory         ; Read device directory
                                    ; \ @parm1 = Pointer to length-prefixed 
                                    ; |          string containing device
                                    ; |          or >0000 if using parm2
                                    ; | @parm2 = Index in device list
                                    ; |          (ignored if parm1 set)
                                    ; / @parm3 = Skip filebrowser flag

        jmp   edk.act.cmdb.load.exit
        ;-------------------------------------------------------
        ; Check filename length
        ;-------------------------------------------------------
edk.act.cmdb.load.checklen:        
        bl    @cmdb.cmd.getlength            ; Get length of current command
        mov   @outparm1,tmp0                 ; Length == 0 ?
        jeq   edk.act.cmdb.load.exit    ; Yes, exit early
        ;-------------------------------------------------------
        ; Get filename
        ;-------------------------------------------------------
!       sla   tmp0,8                ; LSB to MSB 
        movb  tmp0,@cmdb.cmdlen     ; Set length-prefix of command line string

        bl    @cpym2m
              data cmdb.cmdlen,heap.top,80
                                    ; Copy filename from command line to buffer

        clr   @cmdb.dialog          ; The load consumes the command line
                                    ; and pane.cmdb.hide hides the pane,
                                    ; but the dialog ID would linger -
                                    ; dialog-scoped keys (digits, FCTN
                                    ; E/X, and F6 since M2.4b) would
                                    ; keep dispatching to the hidden
                                    ; dialog. Clear it with the pane.
        bl    @pane.cmdb.hide       ; Hide CMDB pane
        
        ;===========================================================
        ; STAGE-2B GATE INSERTION POINT (shape ii, approved seq 33)
        ; Only id.dialog.open triggers new gating behavior; catalog/
        ; history/favorites fall through to existing auto-load path.
        ; Skip-gate detects boot-pristine state per Q4 precondition:
        ;   cur==0 && count==1 && !edb.dirty && filename.ptr==txt.newfile
        ; Pristine -> straight load (current behavior); else -> prompt.
        ;===========================================================
        movb    @loadbuf.pending.slot,tmp0  ; Retrieve saved dialog ID
        ci      tmp0,id.dialog.open         ; Is this the Open dialog? (ID=10)
        jne     edk.act.cmdb.load.file      ; No -> skip gate, use existing path
        
        ; Yes: Open dialog detected — run skip-gate check
        ; Read table state via FCB window (_edb.table.enter/exit pattern)
        bl      @_edb.table.enter           ; Map FCB table into viewable window
        
        ; Check condition 1: cur==0 (no active slot selected)
        li      tmp0,edb.table.win + edb.tbl.hdr.cur
        mov     *tmp0,tmp1
        ci      tmp1,0
        jne     edk.act.cmdb.load.gate_not_pristine
        
        ; Check condition 2: count==1 (exactly one slot allocated)
        li      tmp0,edb.table.win + edb.tbl.hdr.count
        mov     *tmp0,tmp1
        ci      tmp1,1
        jne     edk.act.cmdb.load.gate_not_pristine
        
        ; Check condition 3: edb.dirty==0 (resident flag for current slot)
        clr     tmp1                        ; Will compare against resident word
        c       @edb.dirty,tmp1             ; Z=1 when dirty==0
        jeq     edk.act.cmdb.load.gate_check_filename
        jmp     edk.act.cmdb.load.gate_not_pristine
        
edk.act.cmdb.load.gate_check_filename:
        ; Check condition 4: filename.ptr points to txt.newfile string
        ; (indicates clean [New file] buffer, not user-modified content)
        li      tmp0,edb.filename.ptr       ; Resident word address
        mov     *tmp0,tmp1
        li      tmp2,txt.newfile            ; Expected pointer value
        c       tmp1,tmp2
        jne     edk.act.cmdb.load.gate_not_pristine
        
        ; All four conditions met: BOOT-PRISTINE state confirmed
        bl      @_edb.table.exit            ; Unmap FCB table window
        jmp     edk.act.cmdb.load.file      ; Proceed with straight auto-load
        
edk.act.cmdb.load.gate_not_pristine:
        ; Non-pristine state detected -> raise prompt instead of auto-loading
        bl      @_edb.table.exit            ; Unmap FCB table window BEFORE branching
        b       @edk.act.cmdb.load.buf      ; Tail-branch to bank-8 prompt machinery
        ; L1 NOTE: parm block scratch across farjump boundary is acceptable here
        ; because callee performs init-on-entry resetting all pending-state words
        ; unconditionally. No reliance on caller's parm values post-call.
        
        ;-------------------------------------------------------
        ; Load file (existing path for all dialogs + pristine Open)
        ;-------------------------------------------------------
edk.act.cmdb.load.file:       
        clr   @edb.special.file     ; Reset special file flag
        clr   @tv.specmsg.ptr       ; Reset special message

        li    tmp0,heap.top         ; Pass filename as parm1
        mov   tmp0,@parm1           ; (1st line in heap)

        seto  @parm7                ; Target slot: >ffff = auto-pick. Stage-2a plumbing
                                    ; proof - behaviour-identical to plain fm.loadfile
                                    ; per the S-wrapper canonicalisation (ci >ffff/jeq
                                    ; keeps the exact auto branch; plain fm.loadfile never
                                    ; consults parm7). See WIP-open-into-buffer §6/§9.
        bl    @fm.loadfile.slot     ; Load DV80 file into chosen buffer slot
                                    ; \ i  parm1 = Pointer to length-prefixed
                                    ; |         device/filename string
                                    ; | i  parm7 = Target slot (>ffff = auto-pick;
                                    ; /         canonicalised by wrapper, stale-safe)
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
edk.act.cmdb.load.exit:
        mov   *stack+,tmp0          ; Pop tmp0
        mov   *stack+,r11           ; Pop R11        
        b     @edk.act.top     ; Goto 1st line in editor buffer 
