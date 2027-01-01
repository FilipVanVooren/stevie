* FILE......: rom.vectors.bankc.asm
* Purpose...: Bank C vectors for trampoline function

*--------------------------------------------------------------
* ROM C: Vectors 1-32 (main table, bankx.vectab)
*--------------------------------------------------------------
        aorg  bankx.vectab
vec.1   data  edk.act.cmdb.am.toggle.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
vec.2   data  edk.act.cmdb.append.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
vec.3   data  edk.act.cmdb.autoinsert.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
vec.4   data  edk.act.cmdb.cfg.clip.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
vec.5   data  edk.act.cmdb.char.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
vec.6   data  edk.act.cmdb.clear.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
vec.7   data  edk.act.cmdb.clock.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
vec.8   data  edk.act.cmdb.close.about.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
vec.9   data  edk.act.cmdb.close.dialog.via ; S2 ALT-1 pilot: SP-repair shim landing; repairs rom.farjump temp stranding, then bare-tails to the moved action
vec.10  data  edk.act.cmdb.del_char.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
vec.11  data  edk.act.cmdb.end.via  ; S2 fleet B1: SP-repair landing; bare-tails to moved action
vec.12  data  edk.act.cmdb.file.delete.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.13  data  edk.act.cmdb.file.directory.1.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.14  data  edk.act.cmdb.file.directory.2.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.15  data  edk.act.cmdb.file.directory.3.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.16  data  edk.act.cmdb.file.directory.4.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.17  data  edk.act.cmdb.file.directory.5.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.18  data  edk.act.cmdb.file.directory.6.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.19  data  edk.act.cmdb.file.directory.7.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.20  data  edk.act.cmdb.file.directory.8.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.21  data  edk.act.cmdb.file.directory.9.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
vec.22  data  edk.act.cmdb.file.directory.ide1.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.23  data  edk.act.cmdb.file.directory.ide2.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.24  data  edk.act.cmdb.file.directory.ide3.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.25  data  edk.act.cmdb.file.directory.scs1.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.26  data  edk.act.cmdb.file.directory.scs2.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.27  data  edk.act.cmdb.file.directory.scs3.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.28  data  edk.act.cmdb.file.directory.tipi.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.29  data  edk.act.cmdb.file.new.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.30  data  edk.act.cmdb.file.run.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
vec.31  data  edk.act.cmdb.find.search.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
vec.32  data  edk.act.cmdb.font1.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
*--------------------------------------------------------------
* ROM C: Vectors 33-52 (extension island, bankx.exttab)
*           Referenced from other banks as bankx.exttab+offset
*--------------------------------------------------------------
        aorg  bankx.exttab
extvec.33 data  edk.act.cmdb.font2.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
extvec.34 data  edk.act.cmdb.goto.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
extvec.35 data  edk.act.cmdb.home.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
extvec.36 data  edk.act.cmdb.insert.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
extvec.37 data  edk.act.cmdb.left.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
extvec.38 data  edk.act.cmdb.linelen.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
extvec.39 data  edk.act.cmdb.lineterm.toggle.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
extvec.40 data  edk.act.cmdb.load.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
extvec.41 data  edk.act.cmdb.load.pick.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
extvec.42 data  edk.act.cmdb.lock.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
extvec.43 data  edk.act.cmdb.pick.next.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
extvec.44 data  edk.act.cmdb.pick.prev.via ; S2 fleet B2: SP-repair landing; bare-tails to moved action
extvec.45 data  edk.act.cmdb.print.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
extvec.46 data  edk.act.cmdb.proceed.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
extvec.47 data  edk.act.cmdb.right.via ; S2 fleet B1: SP-repair landing; bare-tails to moved action
extvec.48 data  edk.act.cmdb.save.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
extvec.49 data  edk.act.cmdb.show.via ; S2 ALT-1 pilot: SP-repair shim landing; repairs rom.farjump temp stranding, then bare-tails to the moved action
extvec.50 data  edk.act.cmdb.unlock.via ; S2 fleet B4: SP-repair landing; bare-tails to moved action
extvec.51 data  edk.act.cmdb.updir.via ; S2 fleet B3: SP-repair landing; bare-tails to moved action
extvec.52 data  cpu.crash           ;

*--------------------------------------------------------------
* ROM identification string for CPU crash
*--------------------------------------------------------------
cpu.crash.showbank.bankstr:
        aorg >7fea
        stri 'ROM#C'
