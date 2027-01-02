* FILE......: data.keymap.actions.asm
* Purpose...: Keyboard actions

* Actions that may repeat while held. Resolve the normal keymap first,
* so printable menu choices, SPACE actions, toggles and commands stay
* single-press. ENTER repeats only as the editor's newline action.
* Each entry is the action followed by its 2nd repeat speed class:
* catalog browsing repeats more gently than cursor motion, so that a
* held key can still be stopped on one entry.
keymap_repeat.actions:
        data  edk.act.left,key.repeat.class.fast
        data  edk.act.right,key.repeat.class.fast
        data  edk.act.up,key.repeat.class.fast
        data  edk.act.down,key.repeat.class.fast
        data  edk.act.del_char,key.repeat.class.fast
        data  edk.act.enter,key.repeat.class.fast
        data  edk.act.nword,key.repeat.class.fast
        data  edk.act.pword,key.repeat.class.fast
        data  edk.act.npage,key.repeat.class.fast
        data  edk.act.ppage,key.repeat.class.fast
        data  edk.act.goto.nmatch,key.repeat.class.fast
        data  edk.act.goto.pmatch,key.repeat.class.fast
        data  edk.act.cmdb.left,key.repeat.class.fast
        data  edk.act.cmdb.right,key.repeat.class.fast
        data  edk.act.cmdb.del_char,key.repeat.class.fast
        data  edk.act.cmdb.pick.prev,key.repeat.class.list
        data  edk.act.cmdb.pick.next,key.repeat.class.list
keymap_repeat.actions.end equ $

*---------------------------------------------------------------
* Action keys mapping table: Editor
*---------------------------------------------------------------
keymap_actions.editor:
        ;-------------------------------------------------------
        ; Replace prompt. Walking the matches keeps the command
        ; buffer hidden, so focus is on the frame buffer and the
        ; prompt is scoped to its dialog ID. These entries have to
        ; come first: ENTER and F9 would otherwise insert text or
        ; open the main menu, and ^R, ^N and ^A are the editor's
        ; run, gutter and append keys. The bare letters the prompt
        ; used to answer with are unbound again - while it is
        ; armed they type into the buffer, like any other key.
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.replace.confirm
        data  edk.act.cmdb.replace.one

        byte  key.ctrl.r, id.dialog.replace.confirm
        data  edk.act.cmdb.replace.one

        byte  key.ctrl.n, id.dialog.replace.confirm
        data  edk.act.cmdb.replace.skip

        byte  key.ctrl.a, id.dialog.replace.confirm
        data  edk.act.cmdb.replace.all

        byte  key.fctn.9, id.dialog.replace.confirm
        data  cmdb.dialog.close
        ;-------------------------------------------------------
        ; Movement keys
        ;-------------------------------------------------------
        byte  key.enter, pane.focus.fb
        data  edk.act.enter

        byte  key.fctn.s, pane.focus.fb
        data  edk.act.left

        byte  key.fctn.d, pane.focus.fb
        data  edk.act.right

        byte  key.fctn.e, pane.focus.fb
        data  edk.act.up

        byte  key.fctn.x, pane.focus.fb
        data  edk.act.down

        byte  key.fctn.h, pane.focus.fb
        data  edk.act.home

        byte  key.fctn.j, pane.focus.fb
        data  edk.act.pword

        byte  key.fctn.k, pane.focus.fb
        data  edk.act.nword

        byte  key.fctn.l, pane.focus.fb
        data  edk.act.end

        byte  key.fctn.4, pane.focus.fb
        data  edk.act.npage

        byte  key.fctn.5, pane.focus.fb
        data  edk.act.scroll.right

        byte  key.fctn.6, pane.focus.fb
        data  edk.act.ppage

        ; Tab navigation: the FCTN chords stay; the Ctrl side moved
        ; from ^7 to ^T when the digits became buffer-access chords.
        byte  key.ctrl.t, pane.focus.fb
        data  edk.act.fb.tab.prev

        byte  key.fctn.7, pane.focus.fb
        data  edk.act.fb.tab.next

        byte  key.ctrl.e, pane.focus.fb
        data  edk.act.ppage

        byte  key.ctrl.g, pane.focus.fb
        data  dialog.goto

        byte  key.ctrl.x, pane.focus.fb
        data  edk.act.npage

        byte  key.fctn.v, pane.focus.fb
        data  edk.act.topscr

        byte  key.fctn.b, pane.focus.fb
        data  edk.act.botscr

        byte  key.ctrl.v, pane.focus.fb
        data  edk.act.top

        byte  key.ctrl.b, pane.focus.fb
        data  edk.act.bot

        byte  key.ctrl.comma, pane.focus.fb
        data  edk.act.goto.pmatch

        byte  key.ctrl.dot, pane.focus.fb
        data  edk.act.goto.nmatch
        ;-------------------------------------------------------
        ; Modifier keys - Delete
        ;-------------------------------------------------------
        byte  key.fctn.1, pane.focus.fb
        data  edk.act.del_char

        byte  key.fctn.3, pane.focus.fb
        data  edk.act.del_line

        byte  key.ctrl.l, pane.focus.fb
        data  edk.act.del_eol
        ;-------------------------------------------------------
        ; Modifier keys - Insert
        ;-------------------------------------------------------
        byte  key.fctn.2, pane.focus.fb
        data  edk.act.ins_char.ws

        byte  key.fctn.dot, pane.focus.fb
        data  edk.act.ins_onoff

        byte  key.fctn.8, pane.focus.fb
        data  edk.act.ins_line
        ;-------------------------------------------------------
        ; Block marking/modifier
        ;-------------------------------------------------------
        byte  key.ctrl.space, pane.focus.fb
        data  edk.act.block.mark

        byte  key.ctrl.c, pane.focus.fb
        data  edk.act.copyblock_or_clipboard

        byte  key.ctrl.m, pane.focus.fb
        data  edk.act.block.move

        byte  key.ctrl.g, pane.focus.fb
        data  edk.act.block.goto.m1
        ;-------------------------------------------------------
        ; Buffer access
        ; ^1..^9 select buffers #1..#9 and ^0 selects buffer #10
        ;-------------------------------------------------------
        byte  key.ctrl.0, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.1, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.2, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.3, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.4, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.5, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.6, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.7, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.8, pane.focus.fb
        data  edk.act.buf.jump

        byte  key.ctrl.9, pane.focus.fb
        data  edk.act.buf.jump
        ;-------------------------------------------------------
        ; Other action keys
        ;-------------------------------------------------------
        byte  key.fctn.plus, pane.focus.fb
        data  edk.act.quit

        ; View-window scroll left stayed with the movement keys until
        ; the digits became buffer access; it now sits on ^W, the
        ; mirror of ^5's old partner fctn+5 (scroll right).
        byte  key.ctrl.w, pane.focus.fb
        data  edk.act.scroll.left

        byte  key.ctrl.q, pane.focus.fb
        data  edk.act.quit

        byte  key.ctrl.z, pane.focus.fb
        data  pane.colorscheme.cycle

        byte  key.ctrl.n, pane.focus.fb
        ; ^N IS CONTEXT-DECIDED since the cycle-chord fast-follow lane
        ; (Jan-2 owner ratification; lineage: FCTN+N engage shipped ->
        ; switch-on-second-press superseded by toggle-close, PR #193 ->
        ; split-gated ^N cycling revived here). This record keeps pointing
        ; at the LEGACY gutter action: the displacement decision rides
        ; INSIDE that action's own entry (edk.fb.linenum.asm), which
        ; tail-hops to the bank-9 cycle dispatcher only while the split is
        ; engaged, editor-focused, dialog-free and overlay-free. Every
        ; other context -- including the Shortcuts-menu consumer of the
        ; same action -- runs the shipped body byte-for-byte unchanged.
        ; Replace-dialog skip-match keeps winning ABOVE this record by map
        ; precedence (proved by splitview.cyclechord T2, never assumed).
        data  edk.act.toggle.linenum

        byte  key.fctn.0, pane.focus.fb
        data  tibasic

        byte  key.ctrl.slash, pane.focus.fb
        data  dialog.shortcuts
        ;-------------------------------------------------------
        ; Dialog keys
        ;-------------------------------------------------------
        byte  key.ctrl.a, pane.focus.fb
        data  dialog.append

        byte  key.ctrl.d, pane.focus.fb
        data  edk.act.delblock_or_filedel

        byte  key.ctrl.h, pane.focus.fb
        data  dialog.help

        byte  key.ctrl.f, pane.focus.fb
        data  dialog.find

        byte  key.ctrl.i, pane.focus.fb
        data  dialog.insert

        byte  key.ctrl.l, pane.focus.fb
        data  edk.act.cmdb.lock

        byte  key.ctrl.s, pane.focus.fb
        data  dialog.save

        byte  key.ctrl.o, pane.focus.fb
        data  dialog.open

        byte  key.ctrl.u, pane.focus.fb
        data  edk.act.cmdb.unlock

        byte  key.ctrl.p, pane.focus.fb
        data  dialog.print

        byte  key.ctrl.y, pane.focus.fb
        data  dialog.hist

        ; ^K opens the buffer-list switcher directly
        byte  key.ctrl.k, pane.focus.fb
        data  dialog.bufs

        ; FCTN+M saves every dirty buffer at once (Save All)
        byte  key.fctn.m, pane.focus.fb
        data  edk.act.save.all

        ; FCTN-Y opens the favorites picker directly;
        byte  key.fctn.y, pane.focus.fb
        data  dialog.fav

        ; ^R opens the Replace dialog
        byte  key.ctrl.r, pane.focus.fb
        data  edk.act.cmdb.replace.enter

        ; ^J runs the program image
        byte  key.ctrl.j, pane.focus.fb
        data  dialog.run

        ;
        ; FCTN-9 has multiple purposes, if block mode is on
        ; reset block, otherwise show dialog "Main Menu".
        ;
        byte  key.fctn.9, pane.focus.fb
        data  dialog.main
        ;-------------------------------------------------------
        ; End of list
        ;-------------------------------------------------------
        data  EOL                           ; EOL


*---------------------------------------------------------------
* Action keys mapping table: Command Buffer (CMDB)
*---------------------------------------------------------------
keymap_actions.cmdb:
        ;-------------------------------------------------------
        ; Find and Replace dialogs: ^C toggles case sensitivity.
        ; These entries come first so they win over the catalog
        ; browser's ^C (scope pane.focus.cmdb) while one of the
        ; dialogs has focus.
        ;-------------------------------------------------------
        byte  key.ctrl.c, id.dialog.find
        data  edk.act.cmdb.case.toggle

        byte  key.ctrl.c, id.dialog.replace
        data  edk.act.cmdb.case.toggle

        byte  key.ctrl.c, id.dialog.replace.with
        data  edk.act.cmdb.case.toggle
        ;-------------------------------------------------------
        ; Dialog: Main Menu
        ;-------------------------------------------------------
        byte  key.uc.f, id.dialog.main
        data  dialog.file

        byte  key.uc.b, id.dialog.main
        data  dialog.basic

        byte  key.uc.c, id.dialog.main
        data  dialog.cartridge

        byte  key.uc.o, id.dialog.main
        data  dialog.config

        byte  key.uc.s, id.dialog.main
        data  dialog.shortcuts

        byte  key.uc.h, id.dialog.main
        data  dialog.help

        byte  key.uc.q, id.dialog.main
        data  edk.act.quit

        byte  key.uc.l, id.dialog.main
        data  edk.act.cmdb.lock

        byte  key.uc.u, id.dialog.main
        data  edk.act.cmdb.unlock

        byte  key.fctn.9, id.dialog.main
        data  edk.act.cmdb.close.dialog

        ; ^K opens the File Buffers list from the main menu - changed
        ; from bare K on user spec ("changed from K to ^K"), so plain k
        ; is deliberately inert here (no silent alias). Same action the
        ; editor's ^K chord uses; chord-under-dialog-id pattern per the
        ; id.dialog.open binding further down.
        byte  key.ctrl.k, id.dialog.main
        data  dialog.bufs
        ;-------------------------------------------------------
        ; Dialog: File
        ;-------------------------------------------------------
        byte  key.uc.n, id.dialog.file
        data  edk.act.cmdb.file.new

        byte  key.uc.o, id.dialog.file
        data  dialog.open

        byte  key.uc.s, id.dialog.file
        data  dialog.save

        byte  key.uc.i, id.dialog.file
        data  dialog.insert

        byte  key.uc.a, id.dialog.file
        data  dialog.append

        byte  key.uc.d, id.dialog.file
        data  dialog.delete

        byte  key.uc.p, id.dialog.file
        data  dialog.print

        byte  key.uc.r, id.dialog.file
        data  dialog.run

        ; 'Recent/Favorites' row carries TWO marked triggers since PR
        ; #155: E opens the recent-files picker (dialog.hist) and F
        ; opens the favorites list (dialog.fav); pos.info.file and
        ; pos.info.filelock in data.dialogs.asm mark both letters
        ; accordingly. H stays bound to the same picker as the legacy
        ; trigger, unmarked (discoverability rides the manual and ^Y).
        byte  key.uc.e, id.dialog.file
        data  dialog.hist

        byte  key.uc.h, id.dialog.file
        data  dialog.hist

        byte  key.uc.f, id.dialog.file
        data  dialog.fav

        ;-------------------------------------------------------
        ; Dialog: Open file
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.open
        data  edk.act.cmdb.load

        byte  key.fctn.e, id.dialog.open
        data  edk.act.cmdb.pick.prev

        byte  key.fctn.x, id.dialog.open
        data  edk.act.cmdb.pick.next

        byte  key.space, id.dialog.open
        data  edk.act.cmdb.updir

        ; ^K flags or unflags the selection. Not F1: FCTN/1 is the
        ; delete-character key of the filename field (pane.focus.cmdb
        ; below), and the dialog scope would shadow it here.
        byte  key.ctrl.k, id.dialog.open
        data  edk.act.cmdb.fav.toggle

        byte  key.ctrl.r, id.dialog.open
        data  dialog.run                    

        ; FCTN/B raises the "Load into buffer" slot picker explicitly.
        ; Skip-by-default: bare ENTER auto-loads straight away; the
        ; picker is opt-in here (open-flow-autoslot lane). This
        ; shadows the pane.focus.fb 'Screen bottom' use of the same
        ; chord inside this dialog only - the same scope-shadowing
        ; pattern as the ^K fav-toggle comment above. Equate live
        ; (>be), single global use verified non-conflicting.
        byte  key.fctn.b, id.dialog.open
        data  edk.act.cmdb.load.pick
        ;-------------------------------------------------------
        ; Dialog: Insert file at line ...
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.insert
        data  edk.act.cmdb.insert

        byte  key.fctn.e, id.dialog.insert
        data  edk.act.cmdb.pick.prev

        byte  key.fctn.x, id.dialog.insert
        data  edk.act.cmdb.pick.next

        byte  key.space, id.dialog.insert
        data  edk.act.cmdb.updir        
        ;-------------------------------------------------------
        ; Dialog: Append file
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.append
        data  edk.act.cmdb.append

        byte  key.fctn.e, id.dialog.append
        data  edk.act.cmdb.pick.prev

        byte  key.fctn.x, id.dialog.append
        data  edk.act.cmdb.pick.next

        byte  key.space, id.dialog.append
        data  edk.act.cmdb.updir                
        ;-------------------------------------------------------
        ; Dialog: Run program image (EA5)
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.run
        data  edk.act.cmdb.file.run

        byte  key.fctn.e, id.dialog.run
        data  edk.act.cmdb.pick.prev

        byte  key.fctn.x, id.dialog.run
        data  edk.act.cmdb.pick.next

        byte  key.space, id.dialog.run
        data  edk.act.cmdb.updir 

        byte  key.ctrl.o, id.dialog.run
        data  dialog.open                        
        ;-------------------------------------------------------
        ; Dialog: Copy clipboard to line ...
        ;-------------------------------------------------------
        byte  key.fctn.7, id.dialog.clipboard
        data  dialog.clipdev

        byte  key.num.1, id.dialog.clipboard
        data  edk.act.cmdb.clip.1

        byte  key.num.2, id.dialog.clipboard
        data  edk.act.cmdb.clip.2

        byte  key.num.3, id.dialog.clipboard
        data  edk.act.cmdb.clip.3
        ;-------------------------------------------------------
        ; Dialog: Recent files
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.hist
        data  edk.act.cmdb.load

        byte  key.fctn.e, id.dialog.hist
        data  dialog.hist.prev

        byte  key.fctn.x, id.dialog.hist
        data  dialog.hist.next

        byte  key.fctn.1, id.dialog.hist
        data  dialog.hist.delete
        ;-------------------------------------------------------
        ; Dialog: Favorites - the list picker is shared with the
        ; Recent files picker: the actions below dispatch on the dialog
        ; ID and work on the favorites list when it is active
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.fav
        data  edk.act.cmdb.load

        byte  key.fctn.e, id.dialog.fav
        data  dialog.hist.prev

        byte  key.fctn.x, id.dialog.fav
        data  dialog.hist.next

        byte  key.fctn.1, id.dialog.fav
        data  dialog.hist.delete
        ;-------------------------------------------------------
        ; Dialog: File Buffers - the buffer-list switcher. One
        ; dispatch action serves ENTER, FCTN E/X, the digit keys
        ; and F6/F9: it reads @keycode1 itself (the keymap
        ; entries carry no payload). ENTER acts on the selected
        ; row directly - the dialog ID is >= 100, so there is no
        ; command line to ride (switch, or New file on a free
        ; slot); F6 closes the selected buffer (M2.4b, with the
        ; dirty confirm), F9 the dialog.
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.fctn.e, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.fctn.x, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.0, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.1, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.2, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.3, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.4, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.5, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.6, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.7, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.8, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.num.9, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.fctn.6, id.dialog.bufs
        data  dialog.bufs.key

        byte  key.fctn.9, id.dialog.bufs
        data  dialog.bufs.key
        ;-------------------------------------------------------
        ; Dialog: Unsaved changes - the quit confirm (WIP §17.5).
        ; One dispatch action serves ENTER / F6 / SPACE / F9: it
        ; reads @keycode1 itself. ENTER saves all dirty buffers
        ; and quits when none remain (else the dialog re-raises
        ; with the updated list); F6 discards and quit; F9 back.
        ; SPACE stays bound ONLY so the action can swallow it -
        ; discarding takes the deliberate FCTN/6 chord, and an
        ; unbound SPACE would hit the range's SPACE-closes
        ; fallback instead. The ID is >= 100: no prompt.
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.quit
        data  edk.act.quit.key

        byte  key.fctn.6, id.dialog.quit
        data  edk.act.quit.key

        byte  key.space, id.dialog.quit
        data  edk.act.quit.key

        byte  key.fctn.9, id.dialog.quit
        data  edk.act.quit.key
        ;-------------------------------------------------------
        ; Dialog: Options
        ;-------------------------------------------------------
        byte  key.uc.a, id.dialog.opt
        data  edk.act.cmdb.autoinsert

        byte  key.uc.c, id.dialog.opt
        data  dialog.clipdev

        byte  key.uc.o, id.dialog.opt
        data  edk.act.cmdb.clock

        byte  key.uc.f, id.dialog.opt
        data  dialog.font

        byte  key.uc.l, id.dialog.opt
        data  edk.act.cmdb.linelen

        byte  key.uc.s, id.dialog.opt
        data  edk.act.cmdb.cfg.save
        ;-------------------------------------------------------
        ; Dialog: Configure clipboard
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.opt.clip
        data  edk.act.cmdb.cfg.clip
        ;-------------------------------------------------------
        ; Dialog: Configure font
        ;-------------------------------------------------------
        byte  key.num.1, id.dialog.font
        data  edk.act.cmdb.font1

        byte  key.num.2, id.dialog.font
        data  edk.act.cmdb.font2
        ;-------------------------------------------------------
        ; Dialog: Save file
        ;-------------------------------------------------------
        byte  key.fctn.e, id.dialog.save
        data  edk.act.cmdb.pick.prev

        byte  key.fctn.x, id.dialog.save
        data  edk.act.cmdb.pick.next

        byte  key.space, id.dialog.save
        data  edk.act.cmdb.updir 

        byte  key.enter, id.dialog.save
        data  edk.act.cmdb.save

        byte  key.fctn.6, id.dialog.save
        data  edk.act.cmdb.lineterm.toggle

        byte  key.fctn.m, id.dialog.save
        data  edk.act.save.all
        ;-------------------------------------------------------
        ; Dialog: Save block to file
        ;-------------------------------------------------------
        byte  key.fctn.e, id.dialog.saveblock
        data  edk.act.cmdb.pick.prev

        byte  key.fctn.x, id.dialog.saveblock
        data  edk.act.cmdb.pick.next

        byte  key.space, id.dialog.saveblock
        data  edk.act.cmdb.updir 

        byte  key.enter, id.dialog.saveblock
        data  edk.act.cmdb.save

        byte  key.fctn.6, id.dialog.saveblock
        data  edk.act.cmdb.lineterm.toggle        
        ;-------------------------------------------------------
        ; Dialog: Print file
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.print
        data  edk.act.cmdb.print

        byte  key.enter, id.dialog.printblock
        data  edk.act.cmdb.print

        byte  key.fctn.6, id.dialog.print
        data  edk.act.cmdb.lineterm.toggle

        byte  key.fctn.6, id.dialog.printblock
        data  edk.act.cmdb.lineterm.toggle             
        ;-------------------------------------------------------
        ; Dialog: Delete file
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.delete
        data  edk.act.cmdb.file.delete

        byte  key.fctn.e, id.dialog.delete
        data  edk.act.cmdb.pick.prev

        byte  key.fctn.x, id.dialog.delete
        data  edk.act.cmdb.pick.next

        byte  key.space, id.dialog.delete
        data  edk.act.cmdb.updir     
        ;-------------------------------------------------------
        ; Dialog: Unsaved changes
        ;-------------------------------------------------------
        byte  key.fctn.6, id.dialog.unsaved
        data  edk.act.cmdb.proceed

        byte  key.space, id.dialog.unsaved
        data  edk.act.cmdb.proceed

        byte  key.enter, id.dialog.unsaved
        data  dialog.save
        ;-------------------------------------------------------
        ; Dialog: Cartridge Type
        ;-------------------------------------------------------
        byte  key.uc.f, id.dialog.cart.type
        data  dialog.cart.fg99
        ;-------------------------------------------------------
        ; Dialog: FinalGROM 99
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.cart.fg99
        data  cart.fg99.mgr
        ;-------------------------------------------------------
        ; Dialog: Basic
        ;-------------------------------------------------------
        byte  key.num.1, id.dialog.basic
        data  tibasic1

        byte  key.num.2, id.dialog.basic
        data  tibasic2

        byte  key.num.3, id.dialog.basic
        data  tibasic3

        byte  key.fctn.5, id.dialog.basic
        data  edk.act.cmdb.am.toggle

        byte  key.space, id.dialog.basic
        data  tibasic.uncrunch
        ;-------------------------------------------------------
        ; Dialog: Run program image (EA5)
        ;-------------------------------------------------------        
        byte  key.enter, id.dialog.run
        data  edk.act.cmdb.file.run
        ;-------------------------------------------------------
        ; Dialog: Shortcuts
        ;-------------------------------------------------------
        byte  key.uc.c, id.dialog.shortcuts
        data  pane.colorscheme.cycle

        byte  key.uc.r, id.dialog.shortcuts
        data  edk.act.cmdb.replace.enter

        byte  key.uc.u, id.dialog.shortcuts
        data  edk.act.toggle.ruler

        byte  key.uc.t, id.dialog.shortcuts
        data  edk.act.toggle.linenum

        byte  key.num.1, id.dialog.shortcuts
        data  edk.act.block.m1

        byte  key.num.2, id.dialog.shortcuts
        data  edk.act.block.m2

        byte  key.uc.f, id.dialog.shortcuts
        data  dialog.find

        byte  key.uc.g, id.dialog.shortcuts
        data  dialog.goto
        ;-------------------------------------------------------
        ; Dialog: Goto
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.goto
        data  edk.act.cmdb.goto
        ;-------------------------------------------------------
        ; Dialog: Load into buffer (stage-2b WIP §6 shape ii)
        ; Post-pick prompt for targeting specific buffer slot.
        ; ENTER parses digit/picks the highlighted slot/proceeds;
        ; F9 cancels entirely. All keys route through the single
        ; dispatcher reading @keycode1 - the dialog.bufs convention.
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.loadbuf
        data  edk.act.loadbuf.key
        
        byte  key.fctn.9, id.dialog.loadbuf
        data  edk.act.loadbuf.key
        
        ; Cursor-key slot navigation (nav lane, stacked on #179): the
        ; File Buffers mechanism mirrored - FCTN E/X (the house
        ; cursor-up/down chords, key.fctn.e/key.fctn.x in equ.keys)
        ; move the panel highlight, ENTER picks it. Dialog-scoped
        ; entries only: zero new global bindings, and the editor-scope
        ; FCTN E/X cursor chords stay untouched outside this ID.
        byte  key.fctn.e, id.dialog.loadbuf
        data  edk.act.loadbuf.key

        byte  key.fctn.x, id.dialog.loadbuf
        data  edk.act.loadbuf.key
        ;-------------------------------------------------------
        ; Dialog: find
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.find
        data  edk.act.cmdb.find.search
        ;-------------------------------------------------------
        ; Dialog: replace (step 1 = text to replace, step 2 =
        ; replacement text; the prompt that follows has no panel and
        ; is mapped in keymap_actions.editor)
        ;-------------------------------------------------------
        byte  key.enter, id.dialog.replace
        data  edk.act.cmdb.replace.enter

        byte  key.enter, id.dialog.replace.with
        data  edk.act.cmdb.replace.enter
        ;-------------------------------------------------------
        ; Dialog: Help
        ;-------------------------------------------------------
        byte  key.space, id.dialog.help
        data  dialog.help.next

        byte  key.fctn.9, id.dialog.help
        data  edk.act.cmdb.close.about

        byte  key.enter, id.dialog.help
        data  edk.act.cmdb.close.about
        ;-------------------------------------------------------
        ; Movement keys
        ;-------------------------------------------------------
        byte  key.fctn.s, pane.focus.cmdb
        data  edk.act.cmdb.left

        byte  key.fctn.d, pane.focus.cmdb
        data  edk.act.cmdb.right

        byte  key.fctn.h, pane.focus.cmdb
        data  edk.act.cmdb.home

        byte  key.fctn.l, pane.focus.cmdb
        data  edk.act.cmdb.end
        ;-------------------------------------------------------
        ; Modifier keys
        ;-------------------------------------------------------
        byte  key.fctn.1, pane.focus.cmdb
        data  edk.act.cmdb.del_char

        byte  key.fctn.3, pane.focus.cmdb
        data  edk.act.cmdb.clear
        ;-------------------------------------------------------
        ; Other action keys
        ;-------------------------------------------------------
        byte  key.fctn.9, pane.focus.cmdb
        data  dialog.main

        byte  key.fctn.plus, pane.focus.cmdb
        data  edk.act.quit

        byte  key.ctrl.0, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.tipi

        byte  key.ctrl.1, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.1

        byte  key.ctrl.2, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.2

        byte  key.ctrl.3, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.3

        byte  key.ctrl.4, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.4

        byte  key.ctrl.5, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.5

        byte  key.ctrl.6, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.6

        byte  key.ctrl.7, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.7

        byte  key.ctrl.8, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.8

        byte  key.ctrl.9, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.9

        byte  key.ctrl.a, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.scs1        

        byte  key.ctrl.b, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.scs2

        byte  key.ctrl.c, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.scs3

        byte  key.ctrl.i, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.ide1        

        byte  key.ctrl.f, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.ide2

        byte  key.ctrl.g, pane.focus.cmdb
        data  edk.act.cmdb.file.directory.ide3

        byte  key.ctrl.s, pane.focus.cmdb
        data  edk.act.filebrowser.prevcol

        byte  key.ctrl.d, pane.focus.cmdb
        data  edk.act.filebrowser.nextcol

        byte  key.ctrl.e, pane.focus.cmdb
        data  edk.act.filebrowser.prevpage

        byte  key.ctrl.x, pane.focus.cmdb
        data  edk.act.filebrowser.nextpage

        byte  key.ctrl.z, pane.focus.cmdb
        data  pane.colorscheme.cycle   
  
        byte  key.ctrl.v, pane.focus.cmdb
        data  edk.act.filebrowser.preview
        ;------------------------------------------------------
        ; End of list
        ;-------------------------------------------------------
        data  EOL                           ; EOL
