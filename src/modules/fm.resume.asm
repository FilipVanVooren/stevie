* FILE......: fm.resume.asm
* Purpose...: RESUME - load the most recent history file at boot

***************************************************************
* fm.resume - The RESUME boot load
***************************************************************
* bl  @fm.resume          (cross-bank: stub in bank 1)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none; the most recent history file is loaded when RESUME is on
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Remarks
* RESUME = ON opens the most recent file of the file history
* automatically at startup. It is off by default and does nothing
* while HISTORY is off, because the list is only read then. The
* load runs exactly like a manual one: fm.loadfile shows the
* progress, the "Load completed" message and records the file
* again. A file that is gone reports its I/O error and Stevie
* boots into an empty editor.
*
* The block lives in bank 2 with the file manager: fm.loadfile is
* local here, and the RESUME flags and the history list are
* page-0 RAM every bank can read. Bank 1, the editor core, had
* no room for it - the merge of the RESUME and favorites branches
* overflowed its guard (the favorites work had taken bank 1 down
* to 22 free bytes).
*
* A space bar held while Stevie boots skips the resume: the
* kernel scans the keyboard only once tmgr runs, so this one
* scan is what sees a key held during the boot - it reads the
* matrix right now, and >8375 holds the code of the key held,
* >ff when no key is.
********|*****|*********************|**************************
fm.resume:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Is there anything to resume?
        ;------------------------------------------------------
        mov   @cfg.hist.resume,tmp0 ; Resume the most recent file?
        jeq   fm.resume.exit        ; No, start with an empty editor
        mov   @cfg.hist.enabled,tmp0 ; Is the history tracked at all?
        jeq   fm.resume.exit        ; No, the list was never read
        mov   @cfg.hist.count,tmp0  ; Is a file recorded?
        jeq   fm.resume.exit        ; No, nothing to resume
        ;------------------------------------------------------
        ; A space bar held while Stevie boots skips the resume
        ;------------------------------------------------------
 .ifge rom0_kscan_on,2
        ; Engine selected (rom0_kscan_on = 2): the scan body lives
        ; in bank 9. Inline farjump - this is the only rkscan
        ; caller, and a per-bank stub would not fit in every bank
        ; (bank 1 has 4 B spare). p2 = bankid: fm.resume is
        ; assembled into bank 2, so the engine call hands control
        ; back to bank 2 and this code keeps running from its own
        ; bank (the kernel-thread kbscan stub in ram.resident.asm
        ; hardcodes bank 1 instead - it is only ever called with
        ; bank 1 mapped).
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; | i  p0 = bank address
              data bankx.vectab     ; | i  p1 = Vector with target address
                                    ; |    (bank 9 slot 1 = kbe.scan; see
                                    ; |    edk.kbengine.stub.asm for why
                                    ; |    bankx.vectab instead of the
                                    ; |    slot-1 symbol)
              data bankid           ; / i  p2 = Source ROM bank for return
 .else
        bl    @rkscan               ; Scan the keyboard for a held key
 .endif
        szc   @wbit11,config        ; Consume the ANYKEY flag: RKSCAN sets it
                                    ; for a key it finds, and the first frame
                                    ; after tmgr would then treat a key held
                                    ; through the boot as a fresh press
        movb  @>8375,tmp0           ; Get the code of the key held
        srl   tmp0,8                ; Right align it
        ci    tmp0,key.space        ; Space bar held down?
        jeq   fm.resume.exit        ; Yes, start with an empty editor
        ;------------------------------------------------------
        ; Load the most recent file - exactly like a manual load
        ;------------------------------------------------------
        li    tmp0,cfg.hist.list    ; The most recent file
        mov   tmp0,@parm1           ; Pass it to the file manager
        bl    @fm.loadfile          ; Load it into the editor buffer
        bl    @fb.cursor.top        ; Cursor at the top of the file
fm.resume.exit:
        .popregs 0                  ; Pop registers and return to caller