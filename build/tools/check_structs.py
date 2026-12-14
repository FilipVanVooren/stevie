#!/usr/bin/env python3
"""Stevie struct layout check: stale .free markers (and, on request, overlaps).

Every editor/control structure in src/modules/equ.asm is laid out as a base,
a run of fields, and an end marker:

    tv.struct   equ  >a200            ; base
    tv.row      equ  tv.struct + 4    ; a field
    ...
    tv.free     equ  tv.struct + 228  ; end of the used space

The space between .free and the end of the structure is scratch. Adding a
field means putting it before .free and advancing .free past it. Forgetting
to advance .free leaves the new field sitting in (or beyond) the scratch
region, where other code overwrites it - silent corruption the assembler
cannot catch, because the field assembles just fine.

Default run (what build.sh guards with):

  ERROR   a field at or beyond its structure's .free marker (stale .free)

This is the high-signal check: it has no false positives on a healthy tree.

    --overlaps

  Additionally lists offsets where two fields share storage. Several of those
  are intentional overlays (a byte view of a word, a counter reused for two
  file kinds, a field that changes meaning between phases), so this is an
  audit to read, not a pass/fail gate.

Fields are grouped by the base they are defined against, not by symbol
prefix, so a field that carries another prefix (dsrlnk.* inside fh.struct)
is still checked against its own structure's marker. Symbols whose last name
component starts with "free" (tv.free, cmdb.free1, ...) are markers, not
fields, and are left out of both checks.

Exit status is nonzero when there is at least one ERROR, so build.sh can use
it as a guard the same way it uses 'gen_vectors.py check'. Run from anywhere.
"""

import os
import re
import sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))     # build/tools
ROOT = os.path.dirname(os.path.dirname(HERE))         # stevie
EQU = os.path.join(ROOT, "src", "modules", "equ.asm")

STRUCT_SUFFIX = ".struct"

# "symbol  equ  expression" with the comment already stripped. The expression
# is one of: >ADDR (absolute), BASE (alias, offset 0), BASE + N (offset N).
DEF_RE = re.compile(r"^\s*([A-Za-z][\w.]*)\s+equ\s+(.+?)\s*$")
ABS_RE = re.compile(r"^>\s*([0-9a-fA-F]+)$")
REL_RE = re.compile(r"^([\w.]+)\s*\+\s*(\d+)$")
ALIAS_RE = re.compile(r"^([\w.]+)$")


def is_free_marker(sym):
    """True for the end markers: last name component starts with 'free'."""
    return sym.rsplit(".", 1)[-1].startswith("free")


def parse_defs(path):
    """Return {symbol: (base, offset)}; base is None for an absolute >ADDR."""
    defs = {}
    with open(path, encoding="latin-1") as fh:
        for line in fh:
            line = line.split(";", 1)[0]              # drop the comment
            m = DEF_RE.match(line)
            if not m:
                continue
            sym, expr = m.group(1), m.group(2).strip()
            m = ABS_RE.match(expr)
            if m:
                defs[sym] = (None, int(m.group(1), 16))
                continue
            m = REL_RE.match(expr)
            if m:
                defs[sym] = (m.group(1), int(m.group(2)))
                continue
            m = ALIAS_RE.match(expr)
            if m:
                defs[sym] = (m.group(1), 0)
    return defs


def check(path, show_overlaps=False):
    defs = parse_defs(path)

    # Structures: absolute bases named X.struct. The structure's name is the
    # base without the suffix, so cfg.hist.struct -> cfg.hist -> cfg.hist.free.
    structs = {sym: sym[: -len(STRUCT_SUFFIX)]
               for sym, (base, _) in defs.items()
               if sym.endswith(STRUCT_SUFFIX) and base is None}

    # Fields: everything defined relative to a base, minus the bases themselves
    # and the free markers. Grouped by base, see module docstring.
    fields = defaultdict(list)                        # base -> [(sym, offset)]
    for sym, (base, off) in defs.items():
        if base is None or sym.endswith(STRUCT_SUFFIX) or is_free_marker(sym):
            continue
        fields[base].append((sym, off))

    errors = 0
    checked = 0
    field_total = 0
    overlap_total = 0

    for base in sorted(structs, key=lambda b: structs[b]):
        name = structs[base]
        mine = fields.get(base, [])
        field_total += len(mine)
        checked += 1

        free = defs.get(name + ".free")
        if free is None:
            print(f"check_structs: note  {name}.free is missing; "
                  f"{base} is not checked for a stale marker")
            continue
        free_off = free[1]

        # Stale marker: a field sitting at or beyond .free.
        for sym, off in sorted(mine, key=lambda t: t[1]):
            if off >= free_off:
                errors += 1
                print(f"check_structs: ERROR {sym} at {base}+{off} is at or beyond "
                      f"{name}.free ({base}+{free_off}); "
                      f"advance {name}.free past it")

        if show_overlaps:
            by_off = defaultdict(list)
            for sym, off in mine:
                by_off[off].append(sym)
            for off, syms in sorted(by_off.items()):
                if len(syms) > 1:
                    overlap_total += 1
                    print(f"check_structs: overlap {base}+{off}: "
                          f"{', '.join(sorted(syms))} share one offset "
                          f"(often an intentional alias - verify)")

    if errors:
        print(f"check_structs: {errors} error(s) across {checked} structures / "
              f"{field_total} fields")
        return 1
    tail = f", {overlap_total} shared offsets" if show_overlaps else ""
    print(f"check_structs: OK - {checked} structures, {field_total} fields, "
          f"no stale .free markers{tail}")
    return 0


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    show_overlaps = "--overlaps" in sys.argv
    if "-h" in sys.argv or "--help" in sys.argv:
        print(__doc__)
        return 0
    path = args[0] if args else EQU
    return check(path, show_overlaps)


if __name__ == "__main__":
    sys.exit(main())