********************************************************************************
*   Stevie
*   Modern Programming Editor for the Texas Instruments TI-99/4a Home Computer.
*   Copyright (C) 2018-2026 / Filip van Vooren
*
*   This program is free software: you can redistribute it and/or modify
*   it under the terms of the GNU General Public License as published by
*   the Free Software Foundation, either version 3 of the License, or
*   (at your option) any later version.
*
*   This program is distributed in the hope that it will be useful,
*   but WITHOUT ANY WARRANTY; without even the implied warranty of
*   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
*   GNU General Public License for more details.
*
*   You should have received a copy of the GNU General Public License
*   along with this program.  If not, see <https://www.gnu.org/licenses/>.
********************************************************************************
* File: stevie_b0.asm
*
* Bank 0 "Jill"
* Setup resident Spectra2 modules + low-level stevie modules, start kernel.
********************************************************************************
        copy  "buildinfo.asm"       ; "build/.buildinfo/buildinfo.asm"
        ;-----------------------------------------------------------------------
        ; Equates
        ;-----------------------------------------------------------------------            
        copy  "equ.rom.build.asm"   ; Cartridge build options
        copy  "equ.romseq.asm"      ; ROM bank order "non-inverted"        
        copy  "equ.vdp.asm"         ; VDP configuration (F18a/9938/...)
        copy  "equ.asm"             ; Stevie main configuration
        copy  "equ.c99.asm"         ; Classic99 emulator configuration
        copy  "equ.keys.asm"        ; Equates for keyboard mapping
        ;-----------------------------------------------------------------------
        ; Macros 
        ;-----------------------------------------------------------------------    
        copy  "macros/pushregs.mac" ; Push registers macro
        copy  "macros/popregs.mac"  ; Pop registers macro        
***************************************************************
* BANK 0
********|*****|*********************|**************************
romhead equ   1                     ; Include rom header
bankid  equ   bank1.rom             ; Set bank identifier to bank 1!
                                    ; We never want to return to bank 0, after
                                    ; doing trampoline call, from low memexp.
        aorg  >6000
        save  >6000,>8000           ; Save bank
        copy  "rom.header.asm"      ; Include cartridge header

***************************************************************
* Step 1: Setup SAMS banks (inline code because no SP2 yet!)
********|*****|*********************|**************************
new.stevie:        
        aorg  kickstart.code1       ; >6030

        li    r12,>1e00             ; SAMS CRU address
        sbz   1                     ; Disable SAMS mapper
        sbo   0                     ; Enable access to SAMS registers
        li    r0,>0000              ; \ Page 0 in >2000 - >2fff
        movb  r0,@>4004             ; /

        li    r0,>0100              ; \ Page 1 in >3000 - >3fff
        movb  r0,@>4006             ; /

        li    r0,>0400              ; \ Page 4 in >a000 - >afff
        movb  r0,@>4014             ; /

        li    r0,>2000              ; \ Page 20 in >b000 - >bfff
        movb  r0,@>4016             ; /

        li    r0,>4000              ; \ Page 40 in >c000 - >bfff
        movb  r0,@>4018             ; /

        li    r0,>0500              ; \ Page 5 in >d000 - >dfff
        movb  r0,@>401a             ; /

        li    r0,>0600              ; \ Page 6 in >ec000 - >efff
        movb  r0,@>401c             ; /

        li    r0,>0700              ; \ Page 7 in >f000 - >ffff
        movb  r0,@>401e             ; /

        sbz   0                     ; Disable access to SAMS registers
        sbo   1                     ; Enable SAMS mapper

***************************************************************
* Step 3: Copy resident modules from ROM to RAM >2000 - >3fff
********|*****|*********************|**************************
        li    r0,reloc.resident     ; Start of code to relocate
        li    r1,>2000
        li    r2,512                ; Copy 8K (320 * 16 bytes)
        ;------------------------------------------------------
        ; Copy memory to destination
        ; r0 = Source CPU address
        ; r1 = Target CPU address
        ; r2 = Bytes to copy/16
        ;------------------------------------------------------
!       mov   *r0+,*r1+             ; Copy word 1
        mov   *r0+,*r1+             ; Copy word 2
        mov   *r0+,*r1+             ; Copy word 3
        mov   *r0+,*r1+             ; Copy word 4
        mov   *r0+,*r1+             ; Copy word 5
        mov   *r0+,*r1+             ; Copy word 6
        mov   *r0+,*r1+             ; Copy word 7
        mov   *r0+,*r1+             ; Copy word 8
        dec   r2
        jne   -!                    ; Loop until done
***************************************************************
* Step 4: Start SP2 kernel (runs in low MEMEXP)
********|*****|*********************|**************************
        b     @ext.trampoline       ; \ Hand off to the extended boot
                                    ; | trampoline (runs in RAM): it maps
                                    ; / bank 9, which starts the kernel.
        ;------------------------------------------------------
        ; Assert. Should not get here!
        ;------------------------------------------------------
        li    r0,$                  ; Current location
        mov   r0,@>ffce             ; \ Save caller address
        bl    @cpu.crash            ; / Crash and halt system

        ;-----------------------------------------------------------------------
        ; Stubs
        ;-----------------------------------------------------------------------
        copy  "rom.stubs.bankx.asm" ; Stubs to include in all banks

***************************************************************
* Code data: Relocated code
********|*****|*********************|**************************
reloc.resident:
        ;------------------------------------------------------
        ; Resident libraries
        ;------------------------------------------------------
        xorg  >2000                 ; Relocate to >2000
        copy  "runlib.asm"
        copy  "ram.resident.asm"    ; Resident modules relocated to RAM
        ;------------------------------------------------------
        ; Stevie main entry point
        ;------------------------------------------------------
main:
        clr   @bank1.rom            ; Activate bank 1 "James" ROM

        .ifeq device.fg99.mode.adv,1
        clr   @bank1.ram            ; Activate bank 1 "James" RAM
        .endif

        b     @kickstart.code2      ; Jump to entry routine
        ;------------------------------------------------------
        ; Extended boot trampoline (relocated to RAM, sits just above main)
        ; Entered from the bank 0 boot stub right after the resident copy.
        ; It must execute from RAM: mapping bank 9 unmapped bank 0, so the
        ; branch that follows is fetched from RAM, not from bank 0's ROM.
        ; r11 carries the runlib entry address across the bank switch.
        ;------------------------------------------------------
ext.trampoline:
        li    r11,runlib            ; r11 = runlib RAM entry address
        clr   @bank9.rom            ; Activate bank 9 "Q" (unmaps bank 0)
        b     @kickstart.code2      ; Jump to bank 9's extended boot stub
        ;------------------------------------------------------
        ; Memory full check
        ;------------------------------------------------------
        .ifge $, >4000              ; 8K limit (>2000 & >3000) reached?
              .error '***** Aborted. Bank 0 cartridge program too large!'
        .else
              data $                ; Bank 0 ROM size OK.
        .endif
        ;-----------------------------------------------------------------------
        ; Show ROM bank in CPU crash screen
        ;-----------------------------------------------------------------------
cpu.crash.showbank  equ  bankx.crash.showbank
        ;-----------------------------------------------------------------------
        ; Table for VDP modes
        ;-----------------------------------------------------------------------
        copy  "data.vdpmodes.asm"   ; Table for VDP modes
        ;-----------------------------------------------------------------------
        ; Vector table
        ;-----------------------------------------------------------------------
        copy  "rom.vectors.bank0.asm"
                                    ; Vector table bank 0
