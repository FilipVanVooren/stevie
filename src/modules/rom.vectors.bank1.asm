* FILE......: rom.vectors.bank1.asm
* Purpose...: Bank 1 vectors for trampoline function

*--------------------------------------------------------------
* ROM 1: Vectors 1-32 (main table, bankx.vectab)
*--------------------------------------------------------------
        aorg  bankx.vectab
vec.1   data  mem.sams.setup.stevie ;
vec.2   data  tv.clock.start        ; Start clock task
vec.3   data  edb.line.pack.fb      ;
vec.4   data  edb.line.unpack.fb    ;
vec.5   data  cpu.crash             ; Wave-1 cmdb reorg (S2): moved to bank C; inbound bank-3 record retargeted there
vec.6   data  cpu.crash             ;
vec.7   data  fb.vdpdump            ;
vec.8   data  pane.errline.hide     ;
vec.9   data  cpu.crash             ;
vec.10  data  cpu.crash             ;
vec.11  data  pane.errline.show     ;
vec.12  data  edkey.keyscan.hook.debounce ; Keyboard scanning hook
vec.13  data  edk.act.home          ; Move cursor to the start of the line (bank 9 calls it)
vec.14  data  edk.act.up            ; Move cursor up one line (bank 9 calls it)
vec.15  data  edk.act.top.via       ; S2 fleet V-a: SP-repair landing for the bank-C mirror farjump; bare-tails to resident edk.act.top (goto top of file)
vec.16  data  edkey.fb.goto.toprow.via ; S2 fleet V-a: SP-repair landing for the bank-C mirror farjump; bare-tails to resident edkey.fb.goto.toprow (position cursor at @parm1/@parm2)
vec.17  data  edk.act.goto.via      ; S2 fleet V-a: SP-repair landing for the bank-C mirror farjump; bare-tails to resident edk.act.goto (goto line numbered in @parm1)
vec.18  data  edk.act.cmdb.debounce.via ; S2 ALT-1 pilot: SP-repair landing for the bank-C debounce-mirror farjump (tmgr1 never unwinds); bare-tails to the resident debounce entry
vec.19  data  cpu.crash             ;
vec.20  data  cpu.crash             ;
vec.21  data  cpu.crash             ;
vec.22  data  cpu.crash             ;
vec.23  data  cpu.crash             ;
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
        stri 'ROM#1'
