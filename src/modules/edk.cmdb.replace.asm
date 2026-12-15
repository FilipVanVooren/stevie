* FILE......: edk.cmdb.replace.asm
* Purpose...: Actions in dialog "Replace"

***************************************************************
* edk.act.cmdb.replace.enter
* ENTER in dialog "Replace". Step 1 keeps the text to replace and
* asks for the replacement text. Step 2 keeps the replacement text,
* scans, and arms the prompt that walks the matches. ^T enters
* here with no replace dialog open and shows step 1 first.
***************************************************************
* b   @edk.act.cmdb.replace.enter
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog = id.dialog.replace, id.dialog.replace.with,
*                or anything else (^T, no dialog open)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
edk.act.cmdb.replace.enter:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Which step is the dialog in? ^R enters here with no
        ; replace dialog open and shows step 1 first.
        ;-------------------------------------------------------
        mov   @cmdb.dialog,tmp0
        ci    tmp0,id.dialog.replace
        jeq   edk.act.cmdb.replace.find
        ci    tmp0,id.dialog.replace.with
        jne   edk.act.cmdb.replace.open
        ;-------------------------------------------------------
        ; Step 2 - replacement text. An empty replacement deletes
        ; every match, so there is no check on the input length.
        ;-------------------------------------------------------
        bl    @cpym2m
              data cmdb.cmdall,edb.rpl.str,80
                                    ; Save replacement string

        movb  @cmdb.cmdlen,tmp0     ; \ Get length of replacement string
        srl   tmp0,8                ; | MSB to LSB
        mov   tmp0,@edb.rpl.strlen  ; / Save replacement string length
        ;-------------------------------------------------------
        ; The scan takes the search string from the command
        ; buffer, so put it back before scanning.
        ;-------------------------------------------------------
        bl    @cpym2m
              data edb.srch.str,cmdb.cmdall,80
                                    ; Restore text to replace
        ;-------------------------------------------------------
        ; Arm the prompt that walks the matches, then hide the
        ; command buffer. The prompt has no panel of its own - the
        ; matches have to stay on screen - so it keeps a dialog ID
        ; to scope its keys (see keymap_actions.editor) and shows
        ; its key list in the bottom status line (pane.botline).
        ; Hiding before the scan lets edb.find.replace.dump use the
        ; whole screen, and leaves the cursor on the first match.
        ;-------------------------------------------------------
        li    tmp0,id.dialog.replace.confirm
        mov   tmp0,@cmdb.dialog     ; Arm the prompt keys

        bl    @pane.cmdb.hide       ; Full screen for the matches
        seto  @fb.status.dirty      ; Show the prompt in the bottom line
        ;-------------------------------------------------------
        ; Scan for matches and position on the first one
        ;-------------------------------------------------------
        bl    @edb.find.replace.start

        mov   @outparm1,tmp0        ; Anything to replace?
        jeq   edk.act.cmdb.replace.nohits
                                    ; No, disarm and back to the editor

        jmp   edk.act.cmdb.replace.enter.exit
        ;-------------------------------------------------------
        ; Step 1 - keep the text to replace and continue
        ;-------------------------------------------------------
edk.act.cmdb.replace.find:
        bl    @cmdb.cmd.getlength   ; Get length of input
        mov   @outparm1,tmp0        ; Empty input?
        jeq   edk.act.cmdb.replace.enter.exit
                                    ; Yes, stay in the dialog

        bl    @cpym2m
              data cmdb.cmdall,edb.srch.str,80
                                    ; Save text to replace

        movb  @cmdb.cmdlen,tmp0     ; \ Get length of text to replace
        srl   tmp0,8                ; | MSB to LSB
        mov   tmp0,@edb.srch.strlen ; / Save search string length

        bl    @dialog.replace.with  ; Ask for the replacement text
        jmp   edk.act.cmdb.replace.enter.exit
        ;-------------------------------------------------------
        ; ^T - no replace dialog open yet: show step 1
        ;-------------------------------------------------------
edk.act.cmdb.replace.open:
        ;-------------------------------------------------------
        ; The dialog trampoline normally shows the pane after the
        ; dialog routine has set it up. This action also runs for
        ; the ENTER keys of an open dialog, where showing the pane
        ; would be wrong, so it shows the pane itself - with calls
        ; that return, unlike the trampoline's tail jump.
        ;-------------------------------------------------------
        bl    @pane.cursor.hide     ; Hide cursor while the dialog is set up
        bl    @dialog.replace       ; Ask for the text to replace
        clr   @cmdb.column          ; Input column = 0 (see edk.act.cmdb.show)
        bl    @pane.cmdb.show       ; Show the dialog pane
        jmp   edk.act.cmdb.replace.enter.exit
        ;-------------------------------------------------------
        ; Nothing found to replace
        ;-------------------------------------------------------
edk.act.cmdb.replace.nohits:
        bl    @cmdb.dialog.close    ; Back to the editor
        ;-------------------------------------------------------
        ; Exit. R11 points to the keyboard hook, so returning from
        ; the action resumes scanning the keyboard.
        ;-------------------------------------------------------
edk.act.cmdb.replace.enter.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* edk.act.cmdb.replace.one
* SPACE - replace the current match and goto the next one
***************************************************************
* b   @edk.act.cmdb.replace.one
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
edk.act.cmdb.replace.one:
        .pushregs 0                 ; Push return address and registers on stack
        abs   @edb.srch.matches     ; Any match left? <FCTN-4> resets them
        jeq   edk.act.cmdb.replace.one.disarm
        ;-------------------------------------------------------
        bl    @edb.find.replace.one ; Replace current match, next match
        jmp   edk.act.cmdb.replace.one.exit
        ;-------------------------------------------------------
        ; Nothing left to replace, so give the keys back to the editor
        ;-------------------------------------------------------
edk.act.cmdb.replace.one.disarm:
        bl    @cmdb.dialog.close    ; Disarm the prompt
edk.act.cmdb.replace.one.exit:
        .popregs 0                  ; Pop registers and back to editor main

***************************************************************
* edk.act.cmdb.replace.skip
* 'N' - goto the next match without replacing the current one
***************************************************************
* b   @edk.act.cmdb.replace.skip
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
edk.act.cmdb.replace.skip:
        .pushregs 0                 ; Push return address and registers on stack
        abs   @edb.srch.matches     ; Any match left? <FCTN-4> resets them
        jeq   edk.act.cmdb.replace.skip.disarm
        ;-------------------------------------------------------
        bl    @edb.find.replace.skip; Walk on to the next match
        jmp   edk.act.cmdb.replace.skip.exit
        ;-------------------------------------------------------
        ; Nothing left to walk, so give the keys back to the editor
        ;-------------------------------------------------------
edk.act.cmdb.replace.skip.disarm:
        bl    @cmdb.dialog.close    ; Disarm the prompt
edk.act.cmdb.replace.skip.exit:
        .popregs 0                  ; Pop registers and back to editor main

***************************************************************
* edk.act.cmdb.replace.all
* 'A' - replace the current match and all matches that follow it
***************************************************************
* b   @edk.act.cmdb.replace.all
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
edk.act.cmdb.replace.all:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Disarm the prompt first, so the busy indicator and the
        ; result report own the status lines.
        ;-------------------------------------------------------
        bl    @cmdb.dialog.close    ; Back to the editor

        bl    @edb.find.replace.all ; Replace the remaining matches
        .popregs 0                  ; Pop registers and back to editor main

***************************************************************
* edk.act.cmdb.case.toggle
* ^C in a Find or Replace dialog - toggle case sensitivity and
* show the new state in the prompt of the dialog.
***************************************************************
* b   @edk.act.cmdb.case.toggle
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog = id.dialog.find, id.dialog.replace or
*                id.dialog.replace.with
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
edk.act.cmdb.case.toggle:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Toggle the case-insensitive flag
        ;------------------------------------------------------
        mov   @edb.srch.case,tmp0   ; Case-insensitive now?
        jeq   edk.act.cmdb.case.toggle.on
        clr   @edb.srch.case        ; Yes, so search case-sensitively
        jmp   edk.act.cmdb.case.toggle.hint
edk.act.cmdb.case.toggle.on:
        seto  @edb.srch.case        ; No, so search case-insensitively
        ;------------------------------------------------------
        ; Update the prompt of the dialog that is open
        ;------------------------------------------------------
edk.act.cmdb.case.toggle.hint:
        mov   @cmdb.dialog,tmp0     ; Which dialog is open?
        ci    tmp0,id.dialog.find
        jeq   edk.act.cmdb.case.toggle.find
        ci    tmp0,id.dialog.replace
        jeq   edk.act.cmdb.case.toggle.replace
        ;------------------------------------------------------
        ; Dialog "Replace", step 2 - replacement text
        ;------------------------------------------------------
        mov   @edb.srch.case,tmp0
        jeq   edk.act.cmdb.case.toggle.with.sens
        li    tmp0,txt.hint.replace.with.ci
        mov   tmp0,@cmdb.panhint2
        jmp   edk.act.cmdb.case.toggle.redraw
edk.act.cmdb.case.toggle.with.sens:
        li    tmp0,txt.hint.replace.with
        mov   tmp0,@cmdb.panhint2
        jmp   edk.act.cmdb.case.toggle.redraw
        ;------------------------------------------------------
        ; Dialog "Find"
        ;------------------------------------------------------
edk.act.cmdb.case.toggle.find:
        mov   @edb.srch.case,tmp0
        jeq   edk.act.cmdb.case.toggle.find.sens
        li    tmp0,txt.hint.find2.ci
        mov   tmp0,@cmdb.panhint2
        jmp   edk.act.cmdb.case.toggle.redraw
edk.act.cmdb.case.toggle.find.sens:
        li    tmp0,txt.hint.find2
        mov   tmp0,@cmdb.panhint2
        jmp   edk.act.cmdb.case.toggle.redraw
        ;------------------------------------------------------
        ; Dialog "Replace", step 1 - text to replace
        ;------------------------------------------------------
edk.act.cmdb.case.toggle.replace:
        mov   @edb.srch.case,tmp0
        jeq   edk.act.cmdb.case.toggle.replace.sens
        li    tmp0,txt.hint.replace.ci
        mov   tmp0,@cmdb.panhint2
        jmp   edk.act.cmdb.case.toggle.redraw
edk.act.cmdb.case.toggle.replace.sens:
        li    tmp0,txt.hint.replace
        mov   tmp0,@cmdb.panhint2
        ;------------------------------------------------------
        ; Redraw the dialog with the new prompt
        ;------------------------------------------------------
edk.act.cmdb.case.toggle.redraw:
        seto  @cmdb.dirty           ; Redraw command buffer pane
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
        .popregs 0                  ; Pop registers and return to caller