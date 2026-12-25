* FILE......: edk.kbengine.stub.asm
* Purpose...: Resident stub for the bank-9 keyboard engine
*             (rom0_kscan_on = 2) - KTHREAD ENTRY ONLY

* The kernel thread (Spectra2's TMGR, RAM-resident) calls @kbscan
* once per VDP frame when rom0_kscan_on = 2. The engine body
* (spectra2's keyb_engine.asm) is too large for the resident region
* (WIP-keyboard-timing.md §12: bank 0 leaves only ~100 B of ROM
* spare for reloc.resident; the engine is ~740 B), so Stevie
* assembles it into bank 9 (8000 B free) and reaches it through this
* stub via rom.farjump - the same mechanism the keyboard hook uses
* for bank 8 every frame.

* THIS STUB IS FOR THE KERNEL THREAD ONLY. p2 restores bank1.rom,
* hardcoded: the kernel thread only ever runs with bank 1 mapped
* (the home bank - main.asm and the keyboard hook live there, and
* every farjump chain unwinds back to it), so bank 1 is always the
* correct restore target here.
*
* DO NOT call this stub from bank-resident code. A caller running
* from another bank (e.g. fm.resume, which runs from bank 2 via an
* outer farjump) needs the farjump to restore ITS bank - a single
* RAM-resident copy cannot know that. fm.resume therefore inlines
* its own farjump with p2 = bankid instead (see fm.resume.asm);
* calling kbscan from bank 2 code would restore bank 1 and leave
* fm.resume executing unmapped code.
*
* p1 MUST be bankx.vectab (>7F88), NOT the slot-1 vector symbol:
* bank 0 redefines that symbol as new.stevie (>6030, the cartridge
* cold-start entry), and this stub's runtime copy is assembled into
* bank 0's relocated block - with the slot-1 symbol the farjump
* would dereference >6030 of the TARGET bank (bank 9) and jump into
* garbage (measured: boot crash at the bank-9 "should never get
* here" stub, ROM#9 mapped).
* bankx.vectab is the universal vector-table address in every bank,
* and the existing RAM-resident tv.quit stub uses it the same way.
* (fm.resume's inline farjump assembles in bank 2, where the
* slot-1 symbol is bankx.vectab anyway, so it works there too - but
* using bankx.vectab everywhere keeps both call sites identical in
* intent.)
*
* The rkscan symbol is NOT aliased here: fm.resume inlines its
* farjump (above), and bank assemblies would see a duplicate rkscan
* definition (this file is copied into every bank too).
********|*****|*********************|**************************
kbscan:
        dect  stack
        mov   r11,*stack            ; Save return address
        ;------------------------------------------------------
        ; Call the keyboard engine in bank 9
        ;------------------------------------------------------
        bl    @rom.farjump          ; \ Trampoline jump to bank
              data bank9.rom        ; |  i  p0 = bank address
              data bankx.vectab     ; |  i  p1 = Vector with target address
                                    ; |     (bank 9 slot 1 = kbe.scan)
              data bank1.rom        ; /  i  p2 = Source ROM bank for return
                                    ;      (kernel-thread context: bank 1)
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        mov   *stack+,r11           ; Pop r11
        b     *r11                  ; Return to caller
