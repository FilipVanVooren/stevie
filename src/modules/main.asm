* FILE......: main.asm
* Purpose...: Stevie Editor - Main editor module

***************************************************************
* main
* Initialize editor
***************************************************************
* b   @main.stevie
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* -
*--------------------------------------------------------------
* Notes
* Main entry point for stevie editor
***************************************************************


***************************************************************
* Main
********|*****|*********************|**************************
main.stevie:
        coc   @wbit1,config         ; F18a / PICO9918 detected?
        jeq   main.continue         ; Yes, we're good. Initialize
        ;------------------------------------------------------
        ; Show "F18A OR PICO9918 NOT FOUND" message
        ;------------------------------------------------------
        bl    @putstr
              data txt.nof18a       ; Show message
        jmp   $                     ; Halt here

main.continue:
        ; data  c99_ovrd            ; classic99: Put CPU in overdrive mode

        ;------------------------------------------------------
        ; Setup F18A VDP
        ;------------------------------------------------------
        bl    @mute                 ; Turn sound generators off
        bl    @scroff               ; Turn screen off
        ;------------------------------------------------------
        ; Clear VDP memory
        ;------------------------------------------------------
        bl    @filv
              data >0000,00,>12c0   ; Clear screen area

        bl    @filv
              data fh.vpab,0,vdp.pdt.base - fh.vpab
                                    ; \ Clear area between TAT and PDT
                                    ; / 
        ;------------------------------------------------------
        ; Initialize high memory expansion
        ;------------------------------------------------------
        bl    @film
              data >a000,00,>4f00   ; Clear a000-eeef        
        ;------------------------------------------------------
        ; Setup cursor, screen, etc.
        ;------------------------------------------------------
        bl    @f18unl               ; Unlock the F18a
                
        .ifeq vdpmode, 3080

        bl    @putvr                ; Turn on 30 rows mode.
              data >3140            ; F18a VR49 (>31), bit 40

        .endif

        .ifeq vdpmode, 6080

        bl    @putvr                ; Turn on 30   rows mode.
              data >3140            ; F18a VR49 (>31), bit 40

        .endif

        bl    @putvr                ; Turn on position based attributes
              data >3202            ; F18a VR50 (>32), bit 2

        bl    @putvr                ; Set stop sprite
              data >3300            ; F18a VR51 (>33), no sprites

        bl    @vdp.dump.patterns    ; Dump patterns to VDP

        clr   @parm1                ; Pick font 0
        bl    @tv.set.font          ; Set current font (dumps font to VDP)
                                    ; \ i  @parm1       = Font index (0-5)
                                    ; / o  @tv.font.ptr = Pointer to font
*--------------------------------------------------------------
* Initialize
*--------------------------------------------------------------
        bl    @mem.sams.setup.stevie
                                    ; Load SAMS pages for stevie
        ;------------------------------------------------------
        ; WIP §24: power-on-parity buffer tracking on EVERY entry,
        ; not just the first after power-on. SAMS and RAM persist
        ; while the machine stays on, so a previous session's FCB
        ; table (magic-marked, lazily initialised once) and pool
        ; bitmap would otherwise survive as phantom slots and a
        ; shrunken cap. Clear the table magic (first access reseeds
        ; slot 0) and the index-clear gate (tv.reset below then
        ; runs the full index clear + sams.pool.init reseed - the
        ; exact power-on path). cfg.load runs after tv.reset, so
        ; the FILES cap still lands over the reseed's default.
        ;------------------------------------------------------
        clr   @idx.booted            ; force the full index clear
        bl    @edb.file.tablefresh   ; bank-8 stub: drop the table magic
        bl    @tv.init              ; Initialize editor configuration
        bl    @tv.reset             ; Reset editor
*--------------------------------------------------------------
* The options are read after tv.init installed its defaults and after the
* editor was reset, so the settings file overrides both. Keep it that way: an
* option whose variable a boot routine clears is lost on every boot (AUTOLOCK
* keeps its own flag, @edb.autolock, which no reset routine touches -
* fm.loadfile resets the editor while it loads).
*--------------------------------------------------------------
        bl    @cfg.load             ; Load options from DSK1.STEVCFG
                                    ; \ i  none
                                    ; / o  @outparm1 = File not available
        bl    @dialog               ; Setup memory for shared dialogs stringa
        ;------------------------------------------------------
        ; Load dialogs data to ram
        ;------------------------------------------------------
        bl    @rom.dialogs2ram      ; Load dialogs into RAM area              
        ;------------------------------------------------------
        ; Load colorscheme and turn on screen
        ;------------------------------------------------------
        clr   @parm1                ; Screen off while reloading color scheme
        clr   @parm2                ; Don't skip colorizing marked lines
        clr   @parm3                ; Colorize all panes

        li    tmp0,col.keys.default
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers

        bl    @pane.colorscheme.load
                                    ; Reload color scheme
                                    ; \ i  @parm1 = Skip screen off if >FFFF
                                    ; | i  @parm2 = Skip colorizing marked lines
                                    ; |             if >FFFF
                                    ; | i  @parm3 = Only colorize CMDB pane
                                    ; /             if >FFFF
        ;-------------------------------------------------------
        ; Setup editor tasks
        ;-------------------------------------------------------
        bl    @at
              data  >0000           ; Cursor YX position = >0000

        li    tmp0,timers           ; \ Set pointer to timers table
        mov   tmp0,@wtitab          ; /

        bl    @mkslot                      ; Setup Task Scheduler slots         
              data >0002,task.vdp.panes    ; \ Task 0 - Draw VDP editor panes
              data >017f,task.clock        ; | Task 1 - Read clock device              
              data >020f,task.vdp.cursor   ; | Task 2 - Toggle VDP cursor shape
              data >0360,task.oneshot      ; | Task 3 - One shot task
              data >0406,task.fav.save     ; | Task 4 - Write the favorites file
              data >0506,task.hist.save    ; | Task 5 - Write the history file
              data >0606,task.file.preview ; | Task 6 - Preview the selected catalog file
              data eol                     ; /

        li    tmp0,>0600            ; \ Set highest slot to use in MSB.
        mov   tmp0,@btihi           ; / Tell Task Scheduler 

        mov   @tv.clock.state,tmp0  ; Show clock?
        jne   !                     ; Yes

        bl    @clslot
              data 1                ; Disable clock task slot
        ;-------------------------------------------------------
        ; Setup keyboard scanning and start kernel/timers
        ;-------------------------------------------------------
!       bl    @mkhook
              data edkey.keyscan.hook
                                    ; Setup keyboard scanning hook
        ;-------------------------------------------------------
        ; RESUME = ON loads the most recent file of the history
        ;-------------------------------------------------------
* The load runs exactly like a manual one: fm.loadfile shows the
* progress, the "Load completed" message and records the file
* again. A file that is gone reports its I/O error and Stevie
* boots into an empty editor. Nothing loads while HISTORY is off:
* the list is only read when it is on, so there is nothing to
* resume. The block itself lives in fm.resume (bank 2, with the
* file manager): bank 1 had no room for it after the favorites
* merge took it down to 22 free bytes.
        bl    @fm.resume            ; Load the most recent history file
        ;-------------------------------------------------------
        ; Initialisation complete
        ;-------------------------------------------------------
        li    tmp0,>37D7            ; \ Silence classic99 debugger console,
        mov   tmp0,@>8370           ; | otherwise message flood with text
        clr   tmp0                  ; / "VDP disk buffer header corrupted at PC"
        ;-------------------------------------------------------
        ; Start kernel
        ;-------------------------------------------------------
        b     @tmgr                 ; Run kernel and timers


 .ifeq vdpmode, 2480
txt.nof18a stri 'NO F18A OR PICO9918 FOUND. CANNOT RUN.'
 .endif

 .ifeq vdpmode, 3080
txt.nof18a stri 'NO F18A OR PICO9918 FOUND. CANNOT RUN.'
 .endif

 .ifeq vdpmode, 4880
txt.nof18a stri 'NO PICO9918 FOUND. CANNOT RUN.'
 .endif

 .ifeq vdpmode, 6080
txt.nof18a stri 'NO PICO9918 FOUND. CANNOT RUN.'
 .endif
