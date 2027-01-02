* FILE......: rom.vectors.bank9.asm
* Purpose...: Bank 9 vectors for trampoline function

*--------------------------------------------------------------
* ROM 9: Vectors 1-32 (main table, bankx.vectab)
*--------------------------------------------------------------
        aorg  bankx.vectab
vec.1   data  dialog.hist           ; Dialog "File history"
vec.2   data  dialog.hist.prev      ; Select the more recent file
vec.3   data  dialog.hist.next      ; Select the less recent file
vec.4   data  dialog.hist.delete    ; Drop the selected file from the history
vec.5   data  dialog.fav            ; Dialog "Favorites"
vec.6   data  dialog.fav.to.open    ; Hand a directory catalog over to the file dialog
vec.7   data  dialog.loadbuf.fields ; Wire the open-into-buffer prompt's pane fields to the SAMS-page strings (WIP stage-2b; reuses a TRAP-padding slot per the cfg.hist.save precedent)
vec.8   data  edk.act.cmdb.load.buf ; Open-into-buffer prompt machinery (WIP stage-2b): raise/parse/occupied-gate/confirm/proceed via fm.loadfile.slot - moved from bank 8 (ruling seq 33c)
vec.9   data  edk.act.loadbuf.key   ; Open-into-buffer prompt key dispatch: ENTER parses the buffered target and proceeds, F9 cancels (WIP stage-2b)
vec.10  data  edk.act.quit.enter    ; ENTER body of the quit-confirm dialog: save-all + rescan + pre-save view restore + retry re-raise (quit-dialog UX round; moved out of ceiling-bound bank 8 per the seq 33c precedent, reuses a TRAP-padding slot per the cfg.hist.save precedent)
vec.11  data  fb.scan.fname         ; Scan current line for possible filename (moved from bank 4 vec.4 - dump-flag reclaim; slot bumped 10->11 during dev sync: #147 landed edk.act.quit.enter at vec.10 first)
vec.12  data  edb.file.slottag      ; Top status line slot tag "#N", column-0 field (M2.1, Q10) - moved from bank 6 island slot 31 to fund headroom for the message-pane cluster; reuses a TRAP-padding slot (renumbered 11->12 resolving the feat-info-pane/#151 bank-9 TRAP-slot collision; dev claims stay canon)
vec.13  data  edk.act.save.all      ; Save every dirty buffer - the FCTN+M chord (WIP §17); moved from ceiling-bound bank 8 with the message machinery it reports through (seq 33c precedent), reuses a TRAP-padding slot (renumbered 12->13 resolving the feat-info-pane/#151 bank-9 TRAP-slot collision)
vec.14  data  pane.cursor.blink     ; Blink cursor - moved from bank 6 vec.17 to fund headroom for the message-pane cluster (#160 sync bank-6 overflow); reuses a TRAP-padding slot per the cfg.hist.save precedent
vec.15  data  pane.cursor.hide      ; Hide cursor - moved with pane.cursor.blink (bank 6 vec.18 -> bank 9), same reason
vec.16  data  sams.gc.compact       ; SAMS pool compaction: move every live slot's text+index runs into contiguous blocks, rebuild bitmap/free.cnt/block.end (GC Phase 2) - re-minted from old slot 12 during dev sync: the post-#160/#154-era canon claimed slots 12-15 (edb.file.slottag / edk.act.save.all / pane.cursor.blink / pane.cursor.hide); slot 16 verified the first free main-table slot
vec.17  data  fb.get.nonblank       ; Get column of first non-blank character - moved from bank 8 vec.23 to fund headroom for the table-exhaustion orphan reclaim (bank-8 >7f88 overflow by 20 B); reuses a TRAP-padding slot per the cfg.hist.save precedent
vec.18  data  split.engage          ; Split-view: engage the stacked split from FCTN+N (WIP S1 stage 2; prescan-gated on mode=0)
vec.19  data  split.paint           ; Split-view: activate-gate body painting the freshly activated lens into its pane region (WIP S1 stage 2)
vec.20  data  split.strip.task      ; Split-view: slim per-event dual-strip refresher — pane.topline mode-gate target (WIP S1 stage 3)
vec.21  data  split.collapse        ; Split-view: auto-collapse an engaged split to a clean single view while a special file displays (WIP S1 stage 4d/PKG-3; tib.uncrunch flow hook — mode-gated, idempotent)
vec.22  data  split.refresh.task    ; Split-view: whole-frame refresh owner while engaged and dialog-free (WIP S1 stage 2; pane.vdpdump handoff-gate target)
vec.23  data  split.cycle.key       ; Split-view: contextual ^N pane-cycle dispatcher entry (cycle-chord fast-follow lane; Jan-2 owner ratification) - owns the whole ^N role decision engine-side: cycle when editor-focused + dialog-free + engaged, else fall back to the legacy gutter action via bank1 vec.6; consumes the preserved stage-3 switch machinery
vec.24  data  cpu.crash             ;
vec.25  data  cpu.crash             ;
vec.26  data  cpu.crash             ;
vec.27  data  cpu.crash             ;
vec.28  data  cpu.crash             ;
vec.29  data  cpu.crash             ;
vec.30  data  cpu.crash             ;
vec.31  data  cpu.crash             ;
vec.32  data  cpu.crash             ;

*--------------------------------------------------------------
* ROM identification string for CPU crash
*--------------------------------------------------------------
cpu.crash.showbank.bankstr:
        aorg >7fea
        stri 'ROM#9'
