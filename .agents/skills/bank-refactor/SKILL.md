---
name: bank-refactor
description: Move a cohesive module cluster between the 8 KB ROM banks of the Stevie cartridge image and rewire the cross-bank vector/stub layer. Use when a bank fails its `.ifge` size guard ("cartridge program too large") in any of the three VDP modes — especially overflow that appears only in 6080 — when rebalancing headroom between tight banks, or before adding code to a bank with under ~128 bytes spare. Covers per-mode overflow diagnosis, the dependency audit, vector-registry surgery, trampoline twins, generator regeneration, and scoped binary-diff verification. Read docs/devs/function-bank-overview.md (rebalancing playbook, farjump tmp-register contract, data residency rules) alongside this skill; it explains why, this explains how.
---

# Bank refactor: moving a module cluster between ROM banks

The cartridge is 16 × 8 KB banks mapped at `>6000`. Every bank main file
(`src/stevie_b<N>.asm`) ends with a hard size guard; crossing it aborts the
build:

```asm
        .ifge $, >7f60            ; >7f88 in banks without the extension island
              .error 'Aborted. Bank N cartridge program too large!'
        .endif
```

Two rules frame everything below:

1. **Move a cohesive cluster, never scattered single modules.** One `copy`
   family that moves together (dialogs that share helpers, a bridge and its
   token table) keeps intra-cluster calls local and bounds the rewiring.
2. **`build/vector-registry.txt` is the single source of truth for the
   cross-bank layer.** Never hand-edit `rom.vectors.bank*.asm`,
   `rom.stubs.bank*.asm` or `equ.rom.build.asm`; edit the registry and run
   `python3 build/tools/gen_vectors.py generate`. `check` is the build guard.

## Phase 0 — Diagnose before moving anything

**Always build all three modes.** Bank sizes vary by a few tens of bytes per
mode (mode-conditional blocks such as the `.ifge cmdb.rows,9` marker rows in
`pane.cmdb.draw.asm`), so a bank can pass 2480/3080 and overflow 6080:

```bash
./build/build.sh 2480 3080 6080           # the guard fires per mode
python3 build/tools/bank_report.py        # headroom census; <128 B spare = LOW
```

Note which banks carry the extension island (guard `>7F60`: currently banks 3
and 4) versus the plain table (guard `>7F88`). `gen_vectors.py` owns that
coupling (`ceiling_errors`), so never hand-adjust a guard.

**Find what grows per mode.** xas99 writes *no listing when a `.error`
fires*, so to measure a failing mode, assemble a throwaway copy with a
relaxed guard — keep the repo untouched (include paths are CWD-relative, so
run from `src/` with an absolute main-file path):

```bash
docker run --rm -d --name bka --mount type=bind,source="$PWD/../",target=/workspace \
  --workdir /workspace/stevie/src easyxdt99:3.6.5-cpython3.14-slim sleep infinity
INC='../../spectra2/src/equates,../../spectra2/src/modules,../../spectra2/src,../src/modules/,../src,../build/.buildinfo,../src/assets/'
docker exec bka sh -c 'cd /workspace/stevie/src && sed "s/\.ifge \$, >7f60/.ifge \$, >7fff/" stevie_b3.asm > /tmp/b3x.asm'
for m in 2480 3080 6080; do
  docker exec -e include="$INC" bka sh -c "xas99.py --quiet-unused-syms --quiet-opts \
    --listing-file /tmp/b3_\$m.lst -S -b -o /tmp /tmp/b3x.asm -I \"\$include\" \
    -D build_date=analysis -D vdpmode=\$m"
done
```

Diff the symbol tables xas99 appends to each listing (pattern
`^\s+(\S+?)\.{2,}\s+>([0-9a-f]+)\s*:`): the **first label whose address
shifts** localises the growth, and a delta histogram separates a uniform
shift (one big insert) from scattered ones. Compare geometry *equates*
(`cmdb.rows`, `vdp.sit.size`, …) with care — their **values** differ per mode
by design; only emitted code/data consumes bank bytes. Clean up the container
and scratch dir afterwards (`docker rm -f bka`).

**Pick the cluster.** Rank candidates by *bytes freed × coldness ÷ dependency
risk*: hot per-frame/keypath code (pane drawing, `cmdb.cmd*`, editor core)
stays; rarely-invoked UI clusters (pickers, config dialogs, cart management)
go. Measure sizes from listing symbol gaps between module entry labels.
Destination: the overflow pool — banks 8–D hold ~7.7–8 KB free each (bank 8
partly used by the autorepeat engine; 9/A/B/C/D pristine). Free slots in the
old bank and dead stub records left behind are bonus space, counted in the
same pass.

## Phase 1 — Dependency audit (do this exhaustively; it is the whole job)

**Outbound: what the movers call.** Extract every `@label` operand from the
moving modules and classify each definition site:

| Defined in | Resolution in the new bank | Action |
|---|---|---|
| the moving files themselves | local | none (this is why the cluster moves as one) |
| runlib / ram.resident / spectra2 | present in every bank (step-1 copies) | none |
| `equ*.asm` equates | included per bank | none |
| `data.dialogs.asm` labels (`txt.*`, `col.keys.*`, …) | assemble-time only | add the zero-cost scaffold to the destination bank (below) |
| another bank's Stevie module | unresolved | new `@stubs <dst>` record; confirm the target already owns a vector slot (if not, exporting it costs a slot in a possibly tight bank — weigh hard) |

**Inbound: who calls the movers.** Grep every moved label across
`src/modules/*.asm`, `src/stevie_b*.asm`, `build/stub-raw/*.blk` and the
registry. Each calling bank reaches them through a *stub record*; retarget
those records. Two patterns need no source edits: keymap tables
(`data.keymap.actions.asm`, assembled in bank 1 only) store stub *labels*
(`data dialog.hist`), and remote callers already use generated stubs. Direct
local calls from code that *stays behind* would break the build — grep proves
there are none before you start.

**The farjump contract** (full story: function-bank-overview.md §*The farjump
tmp-register contract*) — violations here crash at runtime, not at build time:

- Cross-bank entry points take parameters in the `@parm` block, never tmp
  registers (the trampoline overwrites tmp0-tmp2 with its own values).
- Callee code cannot read the caller's ROM after the switch.
- A lean/trmp stub stored in `@trmpvector` must never run inside another
  stub's far-jump window (that is why the `pane.cursor.hide` stub stays
  `inline variant=plain`).
- Key-action entries return via `bl` into the stub and end with
  `b @edkey.keyscan.hook.debounce` — never a tail `b @stub`.

**Data residency.** Shared read-mostly tables have exactly one *runtime*
home. `data.dialogs.asm` lives in bank E and is copied to SAMS pages #2/#3 at
boot; banks re-include it under `aorg >b000` purely for label resolution —
free, because `save >6000,>8000` emits only the `>6000..>7FFF` window (every
bank bin is exactly 8192 bytes; that is the proof). If the audit found
data.dialogs labels in the movers, mirror the scaffold into the destination
bank main file. Do not create further runtime copies.

## Phase 2 — Execute

Checklist, in order:

1. **Source move.** Cut the `copy` lines from the old bank main file; paste
   them into the destination's step-2 section *preserving relative order*
   (dependants after dependees). Add the `>b000` scaffold to the destination
   if the audit requires it. Fix header comments/banners the move falsifies.
2. **Stub include.** If the destination bank was a placeholder (banks 9–F
   historically copied another bank's empty stub file), point it at its own
   `rom.stubs.bank<N>.asm`.
3. **Tooling, if needed.** Stubs are only generated for `STUB_BANKS`; promote
   the destination out of `EMPTY_STUB_BANKS` in `build/tools/gen_vectors.py`
   (and the `[1-8]` mentions in its docstring / `REGISTRY_HEADER`) when the
   destination gains an `@stubs` section.
4. **Trampolines.** The raw `_trampoline.bank<N>` blocks hard-code
   `data bank<N>.rom` as the far-jump target — a stub may not reuse another
   bank's trampoline. Create a twin raw block
   (`build/stub-raw/bank<caller>-NN-_trampoline.bank<dst>.blk`, copied
   verbatim except the label and the bank operand; the trailing
   `b @edk.act.cmdb.show` / cursor-hide behaviour is deliberate for dialog
   shows — do not "simplify" it into the `.ret` helper form). Place the new
   record next to its proven sibling in the caller's `@stubs` section so
   branch reachability is identical. `helper bank<D>` records generate the
   clean-return `_trampoline.bank<D>.ret` variants; one instance per
   (caller, target) pair, ~18 B.
5. **Registry surgery** (record shapes are in the registry header):
   - Old bank: delete the cluster's `slot` lines — `normalize_slots`
     TRAP-fills them; the island survives while any ext slot remains, so the
     guard does not move.
   - New bank: add `slot` entries. Prefer numbers ≤ 32 (main table) so the
     bank needs no island and its guard stays `>7F88`. Slot numbers are
     per-bank addresses, not identities — renumbering freely is safe.
   - Callers: retarget each stub record's `bank<D> vec.<N>` (and `helper=`)
     keeping its **form** (`trmp`+raw-twin for dialog shows, `lean` for
     pass-throughs, `inline` for bodies with real behaviour). Check the
     caller bank's headroom first: a form change that grows a stub by even
     8 B kills a bank like 2 (single-digit spare bytes). Prefer
     size-neutral swaps there.
   - Destination: add the `@stubs bank<D>` section with one record per
     outbound dependency from the audit, mirroring the forms the old bank
     used for the same targets, plus the `helper bank<X>` records they need.
   - Prune stub records in the old bank whose *only* callers were the
     movers — prove it by grep (exclude generated files and the defining
     module) before deleting; keep shared `helper` records other stubs use.
6. **Regenerate and guard:**

   ```bash
   python3 build/tools/gen_vectors.py generate
   python3 build/tools/gen_vectors.py check        # must pass before building
   ```

## Phase 3 — Verify

1. **All three modes build:** `./build/build.sh 2480 3080 6080`. The
   assembler resolving every label across the new wiring is itself a strong
   proof — a missed stub is a hard error, not silent corruption. Read the
   headroom report: relief should appear where planned, and no bank should
   have gotten tighter than before.
2. **Scoped binary diff.** Save the pre-move image *before editing sources*
   (`cp build/bin/stevie30_8.bin /tmp/pre.bin`), then compare per-bank
   slices after the rebuild (`dd bs=8192 skip=<bank>` + `cmp`). Exactly the
   touched banks (plus caller banks whose stub bytes changed) may differ.
   Exception: **bank E always differs by the build stamp** —
   `data.dialogs.asm` embeds `buildstr.asm`'s date. Confirm with a `strings`
   diff showing only the `EBuild:` line before accepting it.
3. **Inspect the generated files** for the moved bank: vector table targets,
   TRAP-filled old slots, stub bodies jumping to the right bank/slot, the
   new `@stubs` section rendered with correct helpers.
4. **Emulator tests** where the environment allows:
   `JS99ER_HOME=<js99er checkout> ./tests/run.sh 3080 boot picker history
   favorites` (add `6080 picker` when the overflow was tall-mode-only — that
   is the mode that was broken). Known environment drift: the harness imports
   `emulator/classes/ti994a.ts` while some js99er checkouts ship
   `emulator/devices/ti994a.ts`; that is a checkout/harness mismatch, not a
   regression from the move — report it, don't patch the harness mid-refactor.
5. Optional round-trip proof: `gen_vectors.py extract` re-derives the
   registry from sources; a clean diff confirms your hand-written records are
   canonical. Beware: extract renames raw blocks *positionally*, so inserting
   a raw record mid-section causes cosmetic renumbering on the next extract
   (self-healing; adjacency beats numbering aesthetics when reachability is
   in question).

## Phase 4 — Finish

- **Docs:** update `docs/devs/function-bank-overview.md` (move the cluster's
  bullets to the destination bank's section, note the vacancy in the old
  section, extend the data-residency bullet if the scaffold moved, and append
  a dated entry to the *Rebalancing tight banks* playbook) and
  `docs/devs/code-map.md` (*Where to start* rows that name bank numbers).
- **No version bump** for a pure move: per `docs/devs/building.md` §Version
  string, bumps ride with user-visible string changes; a relocation changes
  none.
- **Commits:** follow repo convention — keep tooling (`build/tools/*`,
  `build/stub-raw/*`), docs and skill changes in their own commits, separate
  from the source/registry commit and from `build/` artifact churn. Regenerated
  binaries and listings belong to the source commit; say in the body what
  moved, which banks changed in the diff, and the measured headroom delta.

## Pitfalls catalogue (all hit or narrowly missed in practice)

- Mode-conditional `.ifge` blocks make tall-screen images bigger; "builds on
  my mode" means nothing until all three pass.
- xas99 emits no listing on `.error` — analyse failing modes with a
  relaxed-guard *copy*, never by editing the repo file.
- `save >6000,>8000` covers `>6000..>7FFF` only; `>B000` includes cost zero
  image bytes (8192-byte bins prove it) — but they do cost listing volume.
- Freed slots must TRAP-fill, not vanish: slot numbers are addresses; gaps
  are fine, re-use by a different label under an old number is a bug farm.
  `gen_vectors.py compact --reap` renumbers properly when you want packing.
  The EMITTED WORD for a TRAP-filled slot is a separate question — never
  zero (next bullet).
- Vector tables must never carry `data 0` slot words: a zero vector makes
  any stray jump a silent wrap to >0000. Undefined/TRAP-filled slots point
  at `cpu.crash` — same word size, address stability preserved, faults
  loud. Found live in rom.vectors.bank8.asm (vec.23/vec.28, historical
  reclaim-lane TRAP padding) on owner inspection Jan 2 2027; generator
  enforcement + migration tracked in `delegations/vector-zero-audit/`;
  standing grep gate lives in shipping §5 item 5.
- The build-date string in bank E poisons naive whole-image byte diffs.
- Raw trampoline blocks are per-target-bank by construction (hard-coded p0);
  copying one and forgetting the `data bank<N>.rom` operand silently jumps
  into the wrong bank at runtime — the build cannot catch that.
- Caller-bank headroom is part of the design space: retargeting is
  size-neutral, converting forms usually is not. Check `bank_report.py`
  before choosing `inline`/`lean`/`trmp` for a bank with <128 B spare.
- Deleting a stub record while any caller still references its label is a
  build error (good); adding one nothing calls is dead weight (bad hygiene,
  caught by `vector_report.py`).
- Tests that cannot run (emulator drift, missing deps) are an environment
  finding to report — not a reason to skip Phases 0–3, and not a licence to
  "fix" the harness inside a refactor commit.

## Worked example (2026-12-26)

Bank 3 overflowed its `>7F60` guard in 4880/6080 only: +46 B of
`.ifge cmdb.rows,9` marker rows in `pane.cmdb.draw.asm` (kept — hot render
path) turned 34 B spare into −13 B. Moved the picker cluster
(`dialog.hist.asm` + `dialog.fav.asm`, ~914 B, all external interaction
already vectorised) bank 3 → bank 9: six slots re-homed (bank 9 slots 1–6;
bank 3's 40–43/49/50 TRAP-filled), five bank-1 show/nav stubs and the bank-2
`dialog.fav.to.open` stub retargeted through a new `_trampoline.bank9` raw
twin (+18 B in bank 1, size-neutral in bank 2), a fresh `@stubs bank9` with
eight outbound stubs, two dead bank-3 stub records pruned, and
`gen_vectors.py` extended to treat bank 9 as a stub bank. Result: 34 B →
922 B spare in bank 3 across all modes; binary diff confined to banks 1/2/3/9
(+ bank E's build stamp).

## Dated notes

- 2026-12-31: VDP mode 4880 was dropped from the source tree by owner
  directive (PR #148); the census is THREE modes {2480, 3080, 6080} and
  build.sh fails loud on 4880. Recovery recipe: docs/devs/building.md
  §Restoring VDP mode 4880. The four-mode citations above were corrected
  surgically (frontmatter, Phase 0, Phase 3, pitfalls); the 2026-12-26
  worked example keeps its original 4880 references verbatim as history.
- 2027-01-02: Owner inspection of `rom.vectors.bank8.asm` caught
  `vec.23 data 0` (comment cites the bank-8 overflow reclaim lane's
  TRAP-padding "for ladder stability") and a bare `vec.28 data 0`.
  OWNER RULE DECLARED: a vector is NEVER 0; undefined ⇒ `cpu.crash`.
  Full inventory at declaration time: bank8-only ×2; the other fifteen
  vector files clean. Context worth knowing: `gen_vectors.py` today
  normalizes explicit `cpu.crash` registry targets to TRAP and TRAP-fills
  unused slots (all-or-nothing extension islands) — emission-path mapping,
  consumer audit, auto-substitution prototype and the migration plan are
  tracked by the vector-zero-audit lane (`delegations/vector-zero-audit/
  AUDIT-REPORT.md`). The address-stability rationale SURVIVES the rule
  change: the sentinel word is the same size as zero.
  Queued since PR #174's disclosure section; night-batch docs lane.