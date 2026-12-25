* FILE......: ram.resident.asm
* Purpose...: Resident modules in LOW MEMEXP RAM callable from all ROM banks.

  ; Watch out! Avoid relying on calling code stored in the cartridge ROM area.
  ; It's easier to directly do farjmp call, and this is what we do.
  ; Especially for the spectra2 tasks.

        ;------------------------------------------------------
        ; Low-level modules
        ;------------------------------------------------------
        copy  "rom.farjump.asm"      ; ROM bankswitch trampoline
        copy  "fb.asm"               ; Framebuffer
        copy  "fb.row2line.asm"      ; Calculate line in editor buffer
        copy  "fb.calc.pointer.asm"  ; Calculate pointer address frame buffer
        copy  "fb.calc.scrrows.asm"  ; Calculate number of rows frame buffer
        copy  "idx.asm"              ; Index management
        copy  "edb.asm"              ; Editor Buffer
        copy  "cmdb.asm"             ; Command buffer
        copy  "errpane.asm"          ; Error pane
        copy  "tv.asm"               ; Main editor configuration
        copy  "tv.quit.asm"          ; Exit Stevie and return to monitor
        copy  "tv.uint16.pack.asm"   ; Pack string to 16bit unsigned integer
        copy  "tv.uint16.unpack.asm" ; Unpack 16bit unsigned integer to string
        copy  "tv.pad.string.asm"    ; Pad string to specified length
        ;-----------------------------------------------------------------------
        ; Logic for Index management
        ;-----------------------------------------------------------------------
        copy  "idx.update.asm"       ; Index management - Update entry
        copy  "idx.pointer.asm"      ; Index management - Get pointer to line
        copy  "idx.delete.asm"       ; Index management - delete slot
        copy  "idx.insert.asm"       ; Index management - insert slot
        ;-----------------------------------------------------------------------
        ; Logic for editor buffer
        ;-----------------------------------------------------------------------
        copy  "edb.line.mappage.asm"    ; Activate edbuf SAMS page for line
        copy  "edb.line.getlength.asm"  ; Get line length
        copy  "edb.line.getlength2.asm" ; Get length of current row
        copy  "edb.hipage.alloc.asm"    ; Check/increase highest SAMS page
        ;-----------------------------------------------------------------------
        ; Utility functions
        ;-----------------------------------------------------------------------
        copy  "pane.topline.clearmsg.asm" ; Remove overlay msg in top line
        copy  "cart.fg99.run.asm"         ; Run FinalGROM cartridge image                                       
        ;-----------------------------------------------------------------------
        ; Background tasks
        ;-----------------------------------------------------------------------
        copy  "task.vdp.cursor.asm"         ; Set cursor shape in VDP (blink)    
        copy  "task.oneshot.asm"            ; Run "one shot" task                                       
        copy  "task.fav.save.asm"           ; Write the favorites file (deferred)
        copy  "task.hist.save.asm"          ; Write the history file (deferred)
        ;------------------------------------------------------
        ; Keyboard engine stub (rom0_kscan_on >= 2)
        ;------------------------------------------------------
        .ifge rom0_kscan_on,2
*       kbscan - the kernel thread's scan entry (timers_kthread.asm).
*       The engine body (keyb_engine.asm) is too large for the resident
*       region and lives in bank 9 (WIP-keyboard-timing.md section 12);
*       these stubs farjump through bank 9's vector slot 1 and tail-jump
*       back to their caller. The source bank (p2) is the bank mapped
*       while the caller runs - the farjump restores it on the way back,
*       and the TMS9900 cannot query the mapped bank, so each caller
*       context needs its own stub:
kbscan:
        li    tmp0,bank9.rom         ; Target bank: 9 "Q"
        li    tmp1,bankx.vectab      ; Slot 1 = kbe.scan (dereferenced after the switch)
        li    tmp2,bank1.rom         ; Source: bank 1 is mapped while kthread runs
                                     ; (TMGR branches straight into bank 1's user hook)
        b     @xrom.farjump          ; Tail-jump; returns straight to kthread
*       rkscan - fm.resume's scan entry (bank 2, via the bank 1 stub).
*       Same farjump, but bank 2 is mapped while fm.resume runs: its
*       code is fetched from bank 2, so the farjump must restore bank 2.
rkscan:
        li    tmp0,bank9.rom
        li    tmp1,bankx.vectab
        li    tmp2,bank2.rom
        b     @xrom.farjump
        .endif
        ;------------------------------------------------------
        ; Program data
        ;------------------------------------------------------
        even
        copy  "data.constants.asm"          ; Constants
        copy  "data.strings.asm"            ; Strings
        copy  "data.defaults.asm"           ; Default values (devices, ...)
