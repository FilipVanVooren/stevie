* FILE......: edk.cmdb.file.load.asm
* Purpose...: Load file from command buffer pane. Skip-by-default
*            (open-flow-autoslot lane): every dialog - Open included -
*            chains straight into the >ffff auto load; the slot picker
*            is opt-in via the id.dialog.open FCTN/B chord
*            (edk.act.cmdb.load.pick below).

*---------------------------------------------------------------
* Load file
*---------------------------------------------------------------
edk.act.cmdb.load:
        .pushregs 0                 ; Push return address and registers on stack
        
        ;-------------------------------------------------------
        ; Table-full reroute hygiene (owner decision, option A):
        ; every plain open starts with a clean in-flight marker, so
        ; the bank-9 fail.noslot reroute can discriminate THIS chain
        ; (fresh raise of the picker) from a loadbuf session (error-
        ; stay). Stale markers also die at the prompt's init-on-
        ; entry and at cancel; this is the plain-open guarantee.
        ;-------------------------------------------------------
        clr     @loadbuf.inflight
        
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
        bl    @pane.cmdb.hide       ; Kill the pane before the table work:
                                    ; the FCB-table window mapping and
                                    ; the dialog-string window share
                                    ; >b000.
        ;===========================================================
        ; SKIP-BY-DEFAULT (open-flow-autoslot lane, user-approved
        ; spec): EVERY dialog - Open included - chains straight into
        ; the >ffff auto load below. The stage-2b two-step gate
        ; (pristine probe toward bank 8 slot 32 + post-pick prompt)
        ; used to park non-pristine opens on the "Load into buffer"
        ; prompt; that raise is now opt-in only, through the FCTN/B
        ; chord under id.dialog.open (edk.act.cmdb.load.pick at the
        ; end of this file). The bank-8 probe module stays compiled
        ; (slot-32 registration predates this lane; dropping it would
        ; move the vector registry) but nothing calls it any more.
        ; D2 confirm-replace is unreachable ON THIS PATH BY
        ; CONSTRUCTION: parm7 =>ffff is canonicalised by
        ; fm.loadfile.slot (out-of-range drops to >ffff too) before
        ; prepare's 0z, and _edb.file.claim - the only writer of a
        ; SPECIFIC slot state - sits behind prepare's explicit-target
        ; branch, which the >ffff normal flow never takes; the auto
        ; flow allocates exclusively through edb.table.alloc's
        ; state==0 scan (first-free), and Q4 reuse demands an
        ; untouched, sole-occupant [New file]. Same canonicalisation
        ; chain is what makes fail.busy unreachable here as well.
        ; Conditional failure-surface (T1) deferred to a follow-up
        ; lane paired with same-slot replace semantics - orchestrator
        ; ruling option (a); see WIP-open-into-buffer.md completion
        ; note.
        ;===========================================================
        
        ;-------------------------------------------------------
        ; Load file (all dialogs, Open included: auto slot)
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

***************************************************************
* edk.act.cmdb.load.pick
* Explicit slot-picker raise for the Open dialog (FCTN/B chord)
***************************************************************
* Skip-by-default made bare ENTER chain straight into the >ffff
* auto load; this action is the opt-in inverse: it prepares the
* filename exactly like the load path, then raises the bank-9
* "Load into buffer" prompt INSTEAD of loading. Everything past
* the raise is unchanged stage-2b machinery: digit target / bare
* ENTER (auto) / occupied-slot confirm / F9 cancel behave exactly
* as they did under the old gate - bare ENTER inside the prompt
* stays auto (#1 default behaviour, spec §6).
*--------------------------------------------------------------
*  Reached from the keymap, same bank:
*        byte  key.fctn.b, id.dialog.open
*        data  edk.act.cmdb.load.pick
*--------------------------------------------------------------
* INPUT
* cmdb.cmd = typed filename (length-prefixed); empty command
* line -> nothing raised, dialog stays alive (parity with the
* load path's zero-length guard).
*--------------------------------------------------------------
* Register usage
* tmp0 + r11 (.pushregs 0 frame, matching edk.act.cmdb.load)
*--------------------------------------------------------------
* Remarks
* No pane hide before the farjump (the old gate hid because the
* pristine probe ran _edb.table.enter/exit, whose window mapping
* shares >b000 with the dialog strings; this path touches no table
* window until proceed). pane.cmdb.show inside the raise is safe
* on a visible pane. The prompt captures heap.top as its descriptor
* on entry (§11.21 ordering: it sets id.dialog.loadbuf first, so
* digits and F9 route to its dispatcher from there on).
********|*****|*********************|**************************
edk.act.cmdb.load.pick:
        .pushregs 0                 ; Push return address and tmp0

        ;-------------------------------------------------------
        ; Zero-length guard: nothing typed -> nothing to pick for.
        ; Same check as the load path (cmdb.cmd.getlength stub).
        ;-------------------------------------------------------
        bl      @cmdb.cmd.getlength
        mov     @outparm1,tmp0
        jeq     edk.act.cmdb.load.pick.exit

        ;-------------------------------------------------------
        ; Copy the filename into heap.top exactly like the load
        ; path does (descriptor channel the prompt captures).
        ;-------------------------------------------------------
!       sla     tmp0,8              ; LSB to MSB
        movb    tmp0,@cmdb.cmdlen   ; Set length-prefix of the string

        bl      @cpym2m
              data cmdb.cmdlen,heap.top,80
                                    ; Copy filename from command line to buffer

        ;-------------------------------------------------------
        ; Consume the dialog scope, then raise the prompt in bank 9
        ; through the resident farjump - the same hand-off shape the
        ; stage-2b gate used toward the bank-8 probe, retargeted at
        ; slot 8 (the prompt machinery). bankid carries THIS bank as
        ; the return bank, so the raise returns here once pane +
        ; scope are set.
        ;-------------------------------------------------------
        clr     @cmdb.dialog
        bl      @rom.farjump
              data bank9.rom,vec.8,bankid

        ;-------------------------------------------------------
        ; Exit: plain return to the key dispatcher - NOT
        ; edk.act.top. The prompt owns the screen from here (same
        ; contract as the old parked-gate path, which also popped
        ; its frame straight back to keyscan).
        ;-------------------------------------------------------
edk.act.cmdb.load.pick.exit:
        .popregs 0                  ; Pop tmp0 + r11 and return
