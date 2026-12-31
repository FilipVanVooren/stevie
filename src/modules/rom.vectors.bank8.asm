* FILE......: rom.vectors.bank8.asm
* Purpose...: Bank 8 vectors for trampoline function

*--------------------------------------------------------------
* ROM 8: Vectors 1-32 (main table, bankx.vectab)
*--------------------------------------------------------------
        aorg  bankx.vectab
vec.1   data  edkey.key.repeat      ; Update keyboard autorepeat
vec.2   data  edb.table.alloc       ; Allocate FCB slot (first free), bank 8
vec.3   data  edb.table.free        ; Release FCB slot, bank 8
vec.4   data  edb.table.save        ; Snapshot resident state into FCB slot, bank 8
vec.5   data  edb.table.load        ; Restore FCB slot into resident state, bank 8
vec.6   data  edb.file.activate     ; Switch editor to another open file (FCB slot), bank 8
vec.7   data  edb.file.prepare      ; Prepare a slot for opening a file (dedupe/Q4/runs), bank 8
vec.8   data  edb.file.ixensure     ; Grow the active slot's index run (extend + ixlen), bank 8
vec.9   data  edb.file.ixfree       ; Free the active slot's index run above its base, bank 8
vec.10  data  edb.file.winrestore   ; Restore the editor windows to the active file's mapping, bank 8
vec.11  data  edb.file.loaddone     ; Load epilogue: winrestore + FCB snapshot, bank 8
vec.12  data  edb.file.reseed       ; Reset the active slot's FCB to a clean New file, bank 8
vec.13  data  fm.delfile.guard      ; Delete a file, refusing when it is open in a buffer (Q3), bank 8
vec.14  data  edk.act.del_char      ; Delete character at the cursor (moved from bank 1)
vec.15  data  edk.act.del_eol       ; Delete to end of line (moved from bank 1)
vec.16  data  edk.act.del_line      ; Delete the current line (moved from bank 1)
vec.17  data  edk.act.pword         ; Move to the previous word (moved from bank 1)
vec.18  data  edk.act.nword         ; Move to the next word (moved from bank 1)
vec.19  data  edb.file.bufrow       ; Format one buffer-list row (fixed columns, M2.2), bank 8
vec.20  data  edb.file.name         ; Copy a slot's full filename out of the FCB table (M2.2), bank 8
vec.21  data  edb.file.close        ; Close a buffer slot: free its runs, release it, activate the next (M2.4), bank 8
vec.22  data  edb.file.slotsDirty   ; Report a slot's state/dirty for the close prompt (M2.4), bank 8
vec.23  data  0                     ; fb.get.nonblank moved to bank 9 vec.17 (table-exhaustion reclaim lane bank-8 overflow; TRAP-padding kept for ladder stability)
vec.24  data  edb.file.dirty.list   ; Compose the multi-buffer unsaved-changes message (M2.5), bank 8
vec.25  data  edk.act.buf.jump      ; Jump to the numbered buffer (Ctrl+digit chords, §3.8), bank 8
vec.26  data  edb.file.saveall      ; Bulk-save core: every dirty named buffer to disk (WIP §17); vectorized so the quit-dialog ENTER body in bank 9 can reach it (previously module-internal to bank 8)
vec.27  data  edb.file.showfooter   ; Buffer-list footer: free SAMS page count (moved from bank 3 under the rebalancing playbook), bank 8
vec.28  data  0                     ;
vec.29  data  edk.act.quit.key      ; Quit dialog keys: ENTER save-all+quit, F6 discard+quit, F9 back; SPACE swallowed (WIP §17.5 + quit-dialog UX round), bank 8
vec.30  data  edb.file.syncactive   ; Refresh the active slot's FCB snapshot (flushrow+save); the buffer dialog opens on live data (WIP §24), bank 8
vec.31  data  edb.file.tablefresh   ; Force the FCB table back to lazy-init state at boot (WIP §24), bank 8
vec.32  data  edk.act.loadbuf.probe ; Boot-pristine skip-rule probe for the open-into-buffer gate (WIP stage-2b); stays in bank 8 for the _edb.table window labels

*--------------------------------------------------------------
* ROM identification string for CPU crash
*--------------------------------------------------------------
cpu.crash.showbank.bankstr:
        aorg >7fea
        stri 'ROM#8'
