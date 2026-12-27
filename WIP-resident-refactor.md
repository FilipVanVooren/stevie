# WIP - resident-segment refactor: offload cold code to ROM, page in on demand

Status: IDEA / investigation not started. Opened 2026-12-26 after the
T1 (composed close-confirm hint) work proved resident space is usable
again (§28.8 of WIP-multi-file-buffer.md closed the phantom growth
blocker).

## Why

The relocated resident segment (`ram.resident.asm` -> RAM >2000->3fff,
copied by stevie_b0.asm Step 3 as a fixed 8 KiB block) currently ends
around >3e7e after the 'completed'->'done' string trim freed 34 bytes
(WIP-multi-file-buffer.md §28.7). That leaves roughly 380 bytes to the
`.ifge $, >4000` guard - enough for small helpers (edb.hint.asm fits
comfortably), but the segment is still a single shared budget that every
future feature draws from, and the history of §28.3-28.5 shows how
expensive it is to guess wrong about its limits.

Bank headroom tells the same story from the other side: bank 2 has 4
bytes spare, bank 3 has 906 (the WIP-multi-file-buffer §picker move to
bank 9 freed it - was 42 when this note opened), bank 4 has 88,
bank 8 has 388 after the §32 corridors. Anything that can move out of
the crowded banks OR out of resident RAM relieves real pressure.

## The idea

Split the resident segment by access frequency:

- **Hot code stays resident**: anything on a per-keystroke or
  per-redraw path (key scan hooks, framebuffer edits, dialog redraw
  machinery, the tv.* primitives every bank far-jumps into).
- **Cold code moves to ROM/banks and gets paged in when needed**:
  features invoked rarely but currently paying permanent rent in the
  8 K window. Prime candidate named by the user: the **fg99 run code**
  (the FCMDC path - `def.fg99.fname stri 'FCMDC'` sits at the very tail
  of the resident segment, >3e7e). Running a fetched program is a
  deliberate user action; it does not need to be resident while the
  editor idles.

If cold code lives in a bank (or is fetched from ROM on demand), the
resident window shrinks, the >4000 guard gains margin, and the crowded
banks might even give bytes back if any of their resident-facing stubs
become unreachable-there-and-back-here cheaper paths.

## Open questions (the investigation list)

1. **Inventory**: enumerate everything `ram.resident.asm` copies in
   (code modules vs data.constants/data.strings/data.defaults), with
   sizes from a fresh stevie_b0.lst, and classify hot/cold by call
   site frequency. The classification, not the mechanism, is the bulk
   of the work.
2. **Paging mechanism**: what would "page in" actually mean here?
   Options worth comparing: (a) SAMS-mapped window over a ROM/bank
   image (xsams.page.set machinery already exists); (b) bank-switch the
   caller into a bank containing the code and far-jump (rom.farjump /
   trampoline path, proven but finicky - see §27/§28 bring-up logs);
   (c) true on-demand fetch: cold routine stored compressed/split in
   ROM, copied into a small scratch window at call time. Each has a
   different latency and failure profile; the fg99 case (long-running,
   user-initiated) tolerates (a) or (c) easily.
3. **Call-graph audit for fg99 specifically**: who calls it, from which
   bank, how often (expected: once per Run action), what state it
   expects resident around it (parm words, tv.stack, SAMS shadow).
4. **Interaction with the fixed 8 KiB copy**: stevie_b0.asm Step 3
   copies exactly 512 words regardless of segment end; shrinking the
   segment makes the overshoot garbage larger, not smaller. If the
   refactor lands, revisit whether the copy length should become
   segment-relative (and re-run the §28.5-style boot matrix after).
5. **Risk register**: the §28.3-28.5 saga lesson - any layout change here
   must be validated with interleaved HEAD controls and 3+ boot samples
   before verdicts are recorded (harness contention lies; §28.8).

## Next step when picked up

Produce the inventory (question 1) as a table in this file, pick the
fg99 run code as pilot offload, and prototype mechanism (a) behind a
feature flag before touching anything else. Do not start with the
mechanism; start with the measurement.
