# WIP — data loss when crunching a scrolled row (work-in-progress, safe to delete when done)

Two data-loss paths were traced to `edb.line.pack.fb` rewriting a whole line from the
frame-buffer row. One is fixed; this file is the **other one, still open**.

| path | status |
| --- | --- |
| a row typed below the counted buffer is not appended | **fixed** — branch `pack-below-buffer`, commit `46fc4941` |
| editing a row while the window is scrolled overwrites the part outside the window | **open**, blocked (see below) |

Both are pre-existing and affect every caller of the crunch — goto, save and the
vertical cursor moves all go through `edb.line.pack.fb`.

## Open bug: editing a row while the window is scrolled

### Reproduction

```js
const src = ['0123456789ABCDEF'.padEnd(40, '.'), 'SECOND LINE'];
// boot with DSK1 holding SRC, open it, then:
machine.press('f5').run(30);          // FCTN 5 = scroll right, fb.vwco = 16
machine.press('home').run(10);
machine.alphaLock(true).type('X');    // edit marks the row dirty
machine.press('down').run(25);        // crunches the dirty row
machine.saveFile('DSK2.OUT');
```

The saved record comes back as `"X........................"` (25 bytes) where the
original was 40 bytes. The first 16 columns are gone.

Note the crunch only runs on a **dirty** row (`fb.cursor.down` checks
`@fb.row.dirty`), so scrolling and then merely moving the cursor loses nothing —
the row has to be edited.

### Root cause

`edb.line.unpack.fb` renders only the visible slice of a line into the frame buffer:

```
s     @rambuf+4,tmp2        ; Subtract @fb.vwco from line length
...
a     @rambuf+4,tmp0        ; Add column offset (@fb.vwco) to the source pointer
bl    @xpym2m               ; copy min(len - vwco, 80) bytes
```

So the 80-byte frame-buffer row holds `line[vwco .. vwco+n-1]`, **not** the whole
line. `edb.line.pack.fb` scans that row and stores the scan result as the *entire*
line, so everything left of `@fb.vwco` is overwritten away.

### The fix that was written, and why it is not committed

The intended fix is a prefix merge: read the stored line, keep `line[0 .. vwco-1]`,
and write *prefix + window content* with the combined length.

That needs the stored line and the free space mapped at the same time, which they
normally are not — only one SAMS page maps at a time. `edb.line.copy` already
solves exactly this, and the approach is to copy it:

```
a     @w$1000,@edb.top.ptr          ; free space maps at >d000 ...
a     @w$1000,@edb.next_free.ptr    ; ... so the source stays readable at >c000
<copy prefix from >c000 to >d000>
s     @w$1000,@edb.top.ptr          ; back to the default region
mov   @tv.sams.d000,tmp0            ; put the >d000 page back
li    tmp1,>d000
bl    @xsams.page.set
```

Two details that cost time and are worth keeping:

* The index must record the **un-shifted** pointer. `edb.line.copy` captures
  `@edb.next_free.ptr` *after* undoing the shift for this reason. The pointer has
  to be captured before `inct`/align and then shifted back by `>1000`.
* When `vwco >= ` the stored line length the row is entirely scrolled out and the
  frame-buffer row is blank. Clamping the prefix to the whole line length then
  makes the crunch a no-op, which is the correct outcome. Do not clamp it to zero —
  that would blank the line.

The blocker was **not** the logic, it was where to put it (see below).

### Blocker: bank 1 has no room, and the cross-bank call is unresolved

`edb.line.pack.fb` is copied into **bank 1** (`src/stevie_b1.asm:137`). The prefix
logic is roughly 45 instructions and pushed bank 1 **114 bytes past** its
`.ifge $, >7f88` guard, so the build aborts.

Moving it to bank 6 behind a vector stub was attempted and **works up to the
assembler but crashes at runtime**:

```
System crashed near >314A       Caller address near >0000
**WP  >8300         ROM#6
```

The wiring that was tried, in case it saves time:

1. new module `src/modules/edb.line.prefix.asm` with two entry points,
   `edb.line.prefix` (find the prefix, shift) and `edb.line.unprefix` (shift back);
2. `copy "edb.line.prefix.asm"` into `src/stevie_b6.asm`;
3. `slot 12 edb.line.prefix` / `slot 13 edb.line.unprefix` under `@vectors bank6`;
4. `stub edb.line.prefix bank6 vec.12 lean form=jmp` (and unprefix) under the
   existing `helper bank6` block of `@stubs bank1`;
5. `python3 build/tools/gen_vectors.py generate` — clean, and `check` passes;
6. `./build/build.sh 3080` — clean.

**The unresolved question is step 7: the helper calls `edb.line.mappage` and
`xsams.page.set`, and neither of those appears in any bank's `copy` list nor in any
`rom.stubs.bank*.asm`.** Yet `edb.line.copy` (bank 5) calls `@edb.line.mappage` and
links fine, so there is a resolution path that has not been identified. Calling it
from bank 6 lands in the crash above.

Do **not** guess at this. A wrong answer puts the crash in the SAMS page-mapping
path, which can corrupt the editor buffer, and the 88-case suite may not catch it.

### Two ways forward

* **Resolve the cross-bank call.** Find how `@edb.line.mappage` resolves for a bank
  that does not own it. If it is an implicit vector, the registry may be incomplete
  and should say so. Then place the helper wherever those calls resolve and
  re-verify. This is the blocker for the bank-6 route.
* **Free ~114 bytes in bank 1 instead**, by moving a cold routine out. This avoids
  the cross-bank question entirely and may well be the cheaper route.

### Known limitation either way

The prefix merge is only *complete* for a line that fits in the window. Lines can
exceed 80 characters — `edk.act.scroll.right` allows `@fb.vwco` up to 175, and
`edb.line.unpack.fb` clamps the *copy* to 80 per window, not the line — so for a
line longer than `vwco + 80` there is an untouched tail beyond the window that the
frame buffer cannot describe.

The prefix merge is still **strictly better** than today (the prefix survives
instead of being destroyed) and introduces no new corruption, because it never
touches the tail. Appending the tail naively would be *worse*: if the user inserted
characters the tail's offset shifts, so it would duplicate data.

### Scratch scripts

Both reproductions were run as standalone scripts against `tests/harness/stevie.cjs`
rather than as committed tests, since neither bug has a fix to guard yet. The (b)
one is the snippet at the top of this file. `fb.vwco` reads back through
`machine.peek16(symbolAddress('fb.vwco'))`.

---

# P1-a route decision + implementation (branch `pack-scrolled-row`, 2026-12-27)

**Status: implemented and verified.** Helper `edb.line.merge` (bank 6, vector
slot 35), dispatch in `edb.line.pack.fb`, regression cases in
`tests/cases/hscroll.test.cjs`. This section supersedes the stale
"Blocker"/"Two ways forward" narrative above where they disagree.

## The old blocker, resolved: wiring, not resolution

The claim that `edb.line.mappage` / `xsams.page.set` "appear in no bank's
copy list nor in any rom.stubs.bank*.asm" was a search artifact, not a real
gap. Both resolve in **every** bank:

* `edb.line.mappage` reaches all 16 banks through the nested copy chain
  (`ram.resident.asm` is copied into every bank image);
* `xsams.page.set` comes from spectra2 (`cpu_sams.asm`) via `runlib.asm`.

Verified by grepping the built listings: all 16 bank `.lst` files contain
both labels (plus `xpym2m`). The historical `System crashed near >314A /
Caller >0000 / ROM#6` crash was therefore **stub wiring** — the `form=jmp`
attempt under a helper block produced a bad trampoline geometry — not an
unresolvable symbol. The working geometry is the generated
`lean form=bindirect` stub (same family as the dirtyrow lane's slots 33/34),
placed immediately after the `helper bank6` record in `@stubs bank1` per the
stub-geometry house rule.

## What the fix actually is

`edb.line.pack.fb` gains an ~18 B dispatch right after the row scan:
`@fb.vwco == 0` falls into the untouched classic body (byte-identical fast
path, pinned by test); otherwise `bl @edb.line.merge` decides via
`@outparm1` whether the merged record is ready (jump to the classic
finishers) or the classic path takes over (unwritten line, or the capacity
guard below).

`edb.line.merge` (new module, bank 6, ~292 B) rebuilds the record as
`stored[0 .. min(vwco,L)-1] + frame-buffer window`:

* **Clamp rule** (from this doc): `vwco >= L` ⇒ prefix = whole line, never
  zero — the crunch degrades to a no-op rewrite instead of blanking.
* **Capacity guard**: `edb.hipage.alloc` assumes 82 B/line when it checks
  the 4K boundary; if prefix+window+2 would not fit the page remainder the
  helper defers to the classic path rather than overflow the next slot.
* **Window sequencing** (the subtle part — see below).
* **Handover contract**: the helper writes `[mergedLen][prefix][window]` at
  `next_free`, leaves `next_free` un-inct'ed, and sets `rambuf+2/+4` to the
  merged data/length so pack.fb's own finishers write the length word again
  (same value), re-copy the bytes over themselves (src == dst identity),
  update the index with the natural (unshifted) pointer, and do the
  align/below-buffer-count bookkeeping unchanged.

### Why edb.line.copy's shift trick could NOT be copied verbatim

The merge touches **three** SAMS pages — stored line (prefix source), frame
buffer (window source, mapped at `>d000`), free space (destination, reached
through the `>c000` window) — but only **two** windows exist. `edb.line.copy`
shifts `top.ptr`/`next_free.ptr` by `w$1000` so `edb.hipage.alloc`'s closing
`page.set(hipage, top.ptr)` maps the destination over `>d000`. That works
for a single src→dst line copy, but here it would **blind the frame-buffer
read**: segment A must read the FB row while the destination is mapped.

The shipped sequence keeps every source mapped while it is read:

1. `edb.hipage.alloc` (unshifted) maps the destination page at `>c000`;
   shadows `@tv.sams.c000`/`@edb.sams.page` updated to the hipage id;
2. copy the **window** segment (FB still visible at `>d000`) to `D+2+prefixLen`;
3. map the **stored page over `>d000`** (FB no longer needed);
4. copy the **prefix** through the `>d000` mirror (`storedPtr+2+>1000` reads
   it back; the c000/d000 windows mirror at exactly `>1000`);
5. put the FB page back at `>d000` (`@tv.sams.d000` shadow untouched).

An earlier iteration used the pointer-shift variant and corrupted records in
exactly this way (the window segment silently read editor-buffer bytes
instead of FB bytes) — caught by the region-diff probe before commit.

### Copy-safety notes

* Every `xpym2m` call gets its count register loaded fresh **at the call
  site** — two separate bugs during development were a missing/stale `tmp2`
  (window copy ran with the prefix count, then with a garbage count).
  `xpym2m` crashes on count == 0, so both segments are zero-guarded.
* The window destination can be odd when `prefixLen` is odd, which routes
  `xpym2m` through `cpyodd` — that path sets CONFIG bit 0 and never clears
  it (the `tv.uint16.unpack` incident). The helper clears the bit once at
  the merged exit.
* `@parm` does not survive the farjump boundary (WIP-dirtyrow-redraw §7 L1),
  so the helper takes **globals only** and returns its verdict in
  `@outparm1`.

## Measurements (fresh `bank_report`, all four modes build clean)

| | before | after |
| --- | --- | --- |
| bank 1 spare | 156–158 B | **134 B** (dispatch + stub ≈ 22 B) |
| bank 6 spare | 1288 B (guard `>7f88`) | **996 B** (helper ≈ 292 B; guard lowered to `>7f60` for the slot-33+ extension island) |
| bank 4 | — | **untouched** (zero involvement, as designed) |

The doc's "~114 B past the bank-1 guard" figure was stale (pre-multifile
PR #120 shifted the layouts); bank 1 never actually blocked this route, but
the helper (≈292 B) still would not fit there — bank 6 remains the right
home.

**Slot numbering dependency**: bank 6 slots 33/34 are reserved by
`dirtyrow-redraw` (`fb.dumpdirty`, `fb.markrow`, behind the `bankx.exttab`
island at `>7f60`). This lane reserves **slot 35** and skips 33/34; the
registry comment says so. At merge time `pack-scrolled-row` rebases onto
whatever `dev` carries then; expected conflicts are additive-only (equ fb
tail region untouched here; `build/vector-registry.txt` tail sections).

**Post-rebase re-check (coordinator condition (a), PENDING)**: after
`dirtyrow-redraw` lands, bank 6 loses the island + its two helpers (~370 B
projected). Projected post-rebase spare ≈ 996 − 370 ≈ **620 B** — still
absorbing margin, but the number must be re-measured with `bank_report`
after the rebase and recorded here.

## Regression tests (`tests/cases/hscroll.test.cjs`, +2 cases)

1. **"a scrolled row crunch keeps the hidden prefix (P1-a repro)"** — the
   doc's scenario verbatim (40-col padded line, F5 → vwco=16, home, type
   `X`, down-crunch, save). Asserts the visible window after the crunch and
   the saved records: `['0123456789ABCDEF' + 'X' + '.'×24, 'SECOND LINE']`.
   **Falsification-verified**: with the dispatch forced to always defer,
   the case fails with exactly the doc's symptom — actual
   `'X........................'` (25 B), the first 16 columns gone.
2. **"the unscrolled crunch path is unchanged (vwco==0 pin)"** — load, move
   off an exactly-80-column row, save; records round trip byte-identical.
   Pins coordinator condition (b): the fast-path guard changes nothing on
   the `vwco == 0` flow. (Deliberately avoids >80-column rows: the
   pre-existing tail clip beyond 80 columns on *unscrolled* crunched rows
   is real but out of P1-a's scope — see "Known limitation" above.)

Results: hscroll 5/5 on **2480 / 3080 / 4880 / 6080**. Full-suite gates:
see the commit message / coordinator report.

## Debug-channel lessons for the consolidated notes

* **VRAM sentinel reliability is address- and mode-dependent.** In 3080,
  `>0a50..>0a69` survived probes while `>0a78+` and `>0b00+` read back as
  zeros (likely display-adjacent). Pick sentinel addresses empirically per
  mode; a canary byte plus a region-diff RAM probe (`>c000` editor-buffer
  window before/after each step) proved more trustworthy than VRAM alone.
* **`rambuf` is shared scratch** — post-hoc peeks of its slots reflect the
  *last* user, not the call under inspection. Capture values at call time
  (sentinels) or diff stable regions (editor buffer, disk images) instead.
* **xas99 operand forms bite**: `a @sym,reg` is fine, `a @sym+offset,reg`
  is rejected ("Expected register, found address"); `ci` takes no
  `@sym+offset` either; `jge`/`jle` do not exist (use `jhe`/`jlt` with the
  operands arranged for the intended unsigned comparison — `c A,B / jlt`
  fires when A < B per the house precedents).
