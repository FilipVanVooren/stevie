* FILE......: edk.kbengine.stub.asm
* Purpose...: Resident stub for the bank-9 keyboard engine
*             (rom0_kscan_on = 2)

* The kernel thread (Spectra2's TMGR, RAM-resident) calls @kbscan
* once per VDP frame when rom0_kscan_on = 2. The engine body
* (spectra2's keyb_engine.asm) is too large for the resident region
* (WIP-keyboard-timing.md §12: bank 0 leaves only ~100 B of ROM
* spare for reloc.resident; the engine is ~740 B), so Stevie
* assembles it into bank 9 (8000 B free) and reaches it through this
* stub via rom.farjump - the same mechanism the keyboard hook uses
* for bank 8 every frame.

* p2 restores bank1.rom, NOT bankid: this stub is assembled into
* every bank (ram.resident is copied into all of them for symbol
* resolution), but the copy that runs is bank 0's RAM-resident one,
* where bankid = bank0.rom. Restoring bank 0 would unmap the home
* bank - the keyboard hook (assembled into bank 1; wtiusr points at
* it) and the task routines fault on their next access. Bank 1 is
* the bank mapped while TMGR idles (main.asm and the hook live
* there; every farjump chain unwinds back to it), so the engine
* call must hand control back to bank 1.

* The rkscan alias keeps Stevie's fm.resume.asm working: it calls
* @rkscan directly at boot (the held-key check for the RESUME skip);
* with the engine selected, runlib does not assemble rkscan, so the
* alias routes it through this stub. fm.resume's contract - scan
* once, read ANYKEY - is preserved: the engine's shim sets ANYKEY on
* a delivery frame, and kbe.scan samples before mirroring.
********|*****|*********************|**************************
kbscan:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call the keyboard engine in bank 9
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; | i  p0 = bank address
              data vec.1            ; | i  p1 = Vector with target address
                                    ; |    (bank 9 slot 1 = kbe.scan)
              data bank1.rom        ; / i  p2 = Source ROM bank for return
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller

rkscan  equ   kbscan                ; fm.resume compatibility alias
