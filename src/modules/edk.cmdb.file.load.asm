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
        ; STAGE-2B GATE (shape ii, approved seq 33 - the pristine
        ; check itself lives in the bank-8 probe: _edb.table.* are
        ; bank-8-internal labels, orchestrator ruling seq 33a; the
        ; machinery moved to bank 9, ruling seq 33c).
        ; Only id.dialog.open triggers gating; catalog/history/
        ; favorites fall through to the existing auto-load path.
        ; The probe answers via the pending.slot sentinel:
        ;   >ffff = boot-pristine -> straight load below (current
        ;          behaviour, unchanged);
        ;   0     = prompt parked in the bank-9 machinery -> clean
        ;          return; later keys dispatch through the
        ;          id.dialog.loadbuf keymap bindings.
        ;===========================================================
        mov     @loadbuf.pending.slot,tmp0  ; Word read: the entry clr made
                                            ; the high byte clean (MOV B alone
                                            ; would leave it dirty - house
                                            ; idiom compares whole words)
        ci      tmp0,id.dialog.open         ; Is this the Open dialog? (ID=10)
        jne     edk.act.cmdb.load.file      ; No -> skip gate, use existing path

        bl      @rom.farjump               ; Hand control to the bank-8 pristine
              data bank8.rom,vec.32,bankid  ; probe; its return resumes us here
        mov     @loadbuf.pending.slot,tmp0 ; Sentinel read-back (word!)
        ci      tmp0,>ffff
        jeq     edk.act.cmdb.load.file     ; Boot-pristine -> straight auto-load
        .popregs 0                         ; Prompt parked: return to keyscan
        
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
