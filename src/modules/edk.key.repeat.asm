* FILE......: edk.key.repeat.asm
* Purpose...: Frame-paced keyboard autorepeat (ROM bank 8)
*
* Called once per VDP frame, after Spectra2's console KSCAN.
* ANYKEY signals new presses; >8375=>ff signals release. Preserve the
* first decoded key while held: RKSCAN resets >83c7 before every scan,
* which can change >8375's translation on a held FCTN/SHIFT/CTRL key.
* The dispatcher arms repeat only for typing and approved actions.
* No Spectra2 changes are needed. State is cleared at Stevie startup.
* Repeat is two-speed: a held key starts at the slow speed and,
* once its slow quota is used up, stays at the fast speed until it
* is released or pressed again. How fast that 2nd speed is depends
* on the repeat class of the action, which the dispatcher arms in
* kb.repeat.class: cursor and text use the ceiling of one repeat
* per VDP frame, while browsing a catalog stays slow enough to
* stop on a single entry. Slow handlers, such as paging, still
* pace themselves to their own redraw time.

key.repeat.delay.ntsc  equ  30      ; 500 ms at 60 Hz
key.repeat.delay.pal   equ  25      ; 500 ms at 50 Hz
key.repeat.rate1.ntsc  equ  5       ; 12 repeats/second (1st speed)
key.repeat.rate1.pal   equ  4       ; 12.5 repeats/second (1st speed)
key.repeat.slow.count  equ  8       ; Slow repeats, 2nd speed after ~1.2 s
key.repeat.fast.ntsc   equ  1       ; 60 repeats/second (cursor and text)
key.repeat.fast.pal    equ  1       ; 50 repeats/second (cursor and text)
key.repeat.list.ntsc   equ  3       ; 20 repeats/second (catalog browsing)
key.repeat.list.pal    equ  3       ; 17 repeats/second (catalog browsing)

edkey.key.repeat:
        clr   @kb.repeat.emit
        ;-------------------------------------------------------
        ; Split-view trigger (WIP-split-view S1 stage 2): FCTN+N
        ; engages the stacked split while the EDITOR owns focus and
        ; the split is off. Lives here — not in the bank-1 keymap
        ; prescan — because bank 1 measures 40 B spare and the
        ; refresh handoff gate already claims ~30 of them; this hop
        ; runs once per frame AFTER KSCAN (the hook farjumps here
        ; before every processed key event), so keycode1 is valid
        ; and the intercept sees fresh presses plus holds. Engage's
        ; G1 idempotence makes repeats silent no-ops (FCTN+N types
        ; nothing — S0 census), and the editor-focus gate keeps
        ; dialogs/clock out. Direct rom.farjump form, no stub
        ; record: bank 8 pays ~30 B of its 70 B spare.
        ;-------------------------------------------------------
        mov   @keycode1,tmp0
        ci    tmp0,>c4               ; FCTN+N? (keycode1 byte form — the
        ; <<8 shift was dropped in the stage-3 slim-down: fewer bank-8
        ; bytes AND direct byte-unit match against kb.repeat.key, which
        ; stores the same untranslated-code form .new emits)
        jne   edkey.key.repeat.modifiers
        ; FLAP GUARD (stage 3, measured need): this intercept runs once
        ; per FRAME while any key is held — harmless for the old
        ; idempotent engage, fatal for the G1' pane toggle. kb.repeat.key
        ; is the engine's own "first decoded key while held" memory:
        ; .new stamps it on the firing frame, the release path clears
        ; it, so exactly one frame per physical press passes (quick
        ; re-presses pass after the release clear). Verified under a
        ; healthy pipeline; the earlier failed dedup attempt was
        ; contaminated by the then-unknown hop-corruption bug.
        mov   @kb.repeat.key,tmp1
        c     tmp0,tmp1                ; same press already counted?
        jeq   edkey.key.repeat.modifiers ; held frame: silent
        abs   @tv.pane.focus
        jeq   edkey.key.repeat.split     ; editor focus only
        jmp   edkey.key.repeat.modifiers
edkey.key.repeat.split:
        ; Stage-3 SWITCH lives behind engage's G1' (the intercept fires
        ; once per processed event from the dispatcher era... see WIP
        ; §16 for the placement history). FRAME-WRAP (stage 3, measured
        ; necessity): an UNFRAMED rom.farjump hop from key-handling
        ; context kills the whole key pipeline afterwards (emit stuck
        ; >ffff, repeat engine never runs again, no recovery —
        ; measured for both the process-mid-frame and the repeat-top
        ; positions). Framed actions (.pushregs 0 "r11 frame", e.g.
        ; edk.act.cmdb.load.pick) survive their identical hops; the
        ; save/restore below reproduces that contract around the hop.
        dect  stack
        mov   r11,*stack            ; Preserve r11 across the hop
        bl    @rom.farjump          ; Trampoline jump to bank 9
              data bank9.rom,vec.18,bankid  ; split.engage / split.switch
        mov   *stack+,r11           ; Restore the frame value
edkey.key.repeat.modifiers:
        ; Read physical modifiers. KSCAN's cached byte at >83c7 is
        ; reset by RKSCAN, so it cannot identify held modifiers.
        dect  stack
        mov   r12,*stack
        clr   tmp1                 ; Keyboard column 0
        li    r12,>0024
        ldcr  tmp1,3
        li    r12,>0006
        stcr  tmp2,8
        andi  tmp2,>7000            ; FCTN, SHIFT, CTRL (active low)
        mov   *stack+,r12

        movb  @>8375,tmp0           ; Read actual held key, not cached event
        srl   tmp0,8
        ci    tmp0,>00ff            ; No key held?
        jne   edkey.key.repeat.check
        ;-------------------------------------------------------
        ; Released: forget the key and cancel pending repeat.
        ;-------------------------------------------------------
        szc   @wbit11,config
        clr   @keycode1
        clr   @keycode2
        clr   @kb.repeat.key
        soc   @w$0001,@kbflags
        jmp   edkey.key.repeat.cancel
        ;-------------------------------------------------------
        ; A fresh press (including a quick re-press of the same
        ; key) is immediate. Let KSCAN identify fresh presses.
        ;-------------------------------------------------------
edkey.key.repeat.check:
        coc   @wbit11,config
        jeq   edkey.key.repeat.new
        ;-------------------------------------------------------
        ; Do not carry a held key into another pane/dialog, or
        ; reinterpret it after modifier changes (e.g. CTRL-space).
        ;-------------------------------------------------------
        c     @tv.pane.focus,@kb.repeat.focus
        jne   edkey.key.repeat.cancel
        c     @cmdb.dialog,@kb.repeat.dialog
        jne   edkey.key.repeat.cancel
        c     tmp2,@kb.repeat.mods
        jne   edkey.key.repeat.cancel
        mov   @kb.repeat.allow,tmp1
        jeq   edkey.key.repeat.exit
        dec   @kb.repeat.count
        jne   edkey.key.repeat.exit
        ;-------------------------------------------------------
        ; Repeat due. The first key.repeat.slow.count repeats run
        ; at the 1st speed. The quota is left at zero afterwards,
        ; so the rest of the hold keeps the 2nd speed.
        ;-------------------------------------------------------
        mov   @kb.repeat.slow,tmp1
        jeq   edkey.key.repeat.fast ; Quota spent, keep the 2nd speed
        dec   tmp1                  ; Spend one repeat at the 1st speed
        mov   tmp1,@kb.repeat.slow

        li    tmp1,key.repeat.rate1.ntsc
        coc   @wbit2,config         ; Spectra2 PAL flag
        jne   edkey.key.repeat.rate
        li    tmp1,key.repeat.rate1.pal
        jmp   edkey.key.repeat.rate
        ;-------------------------------------------------------
        ; 2nd speed, after the slow quota is used up. The class
        ; of the repeated action selects the interval, so that
        ; catalog browsing stays far below the engine's ceiling.
        ;-------------------------------------------------------
edkey.key.repeat.fast:
        mov   @kb.repeat.class,tmp1 ; Class armed by the dispatcher
        sla   tmp1,2                ; 4 bytes per class in key.repeat.rate2
        ai    tmp1,key.repeat.rate2
        coc   @wbit2,config         ; Spectra2 PAL flag
        jne   edkey.key.repeat.fast.select
        ai    tmp1,2                ; Use the PAL interval
edkey.key.repeat.fast.select:
        mov   *tmp1,tmp1            ; Frames until the next repeat
edkey.key.repeat.rate:
        mov   tmp1,@kb.repeat.count
        mov   @kb.repeat.key,tmp0   ; Keep first press's translated code
        jmp   edkey.key.repeat.emit
        ;-------------------------------------------------------
        ; First press: remember context and start the long delay.
        ; Repeat remains off unless the selected handler arms it.
        ;-------------------------------------------------------
edkey.key.repeat.new:
        szc   @wbit11,config
        clr   @kb.repeat.allow
        mov   tmp0,@kb.repeat.key
        mov   @tv.pane.focus,@kb.repeat.focus
        mov   @cmdb.dialog,@kb.repeat.dialog
        mov   tmp2,@kb.repeat.mods
        li    tmp1,key.repeat.slow.count
        mov   tmp1,@kb.repeat.slow  ; Start over at the 1st speed

        li    tmp1,key.repeat.delay.ntsc
        coc   @wbit2,config
        jne   edkey.key.repeat.delay
        li    tmp1,key.repeat.delay.pal
edkey.key.repeat.delay:
        mov   tmp1,@kb.repeat.count
edkey.key.repeat.emit:
        mov   tmp0,@keycode1
        mov   tmp0,@keycode2
        szc   @w$0001,@kbflags
        seto  @kb.repeat.emit
edkey.key.repeat.exit:
        b     *r11                  ; Return through ROM trampoline

edkey.key.repeat.cancel:
        clr   @kb.repeat.allow
        clr   @kb.repeat.count
        b     *r11

*---------------------------------------------------------------
* 2nd repeat speed, in frames between repeats. The class armed by
* the dispatcher indexes one entry per class (4 bytes), NTSC first.
* Cursor and text run at the ceiling of one repeat per VDP frame;
* catalog browsing keeps a third of that so a held key can still be
* stopped on the wanted entry.
*---------------------------------------------------------------
key.repeat.rate2:
        data  key.repeat.fast.ntsc,key.repeat.fast.pal
        data  key.repeat.list.ntsc,key.repeat.list.pal
