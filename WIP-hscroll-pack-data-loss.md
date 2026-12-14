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
