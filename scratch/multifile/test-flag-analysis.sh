#!/bin/bash
# Systematic flag discipline check
echo "=== Checking for flag-related bugs ==="
echo ""
echo "Pattern: mov @X,tmp0 followed immediately by jeq/jne without ci/c compare first"
echo ""

for file in "$@"; do
    filename=$(basename "$file")
    echo "--- $filename ---"
    
    # Find all MOV instructions and check what follows
    awk '
    /^[[:space:]]*mov[[:space:]]+@/ { 
        prev_line = NR
        prev_instr = $0
        in_mov = 1
        next
    }
    /^[[:space:]]*(jeq|jne)[[:space:]]+/ && in_mov {
        printf "%s:%d: WARNING: %s follows MOV without explicit compare\n", FILENAME, NR, $0
        in_mov = 0
    }
    /^[^[:space:]]/ { in_mov = 0 }
    ' "$file" || true
done

echo ""
echo "Checking stack frame ordering..."
# Look for push/pop patterns that might be mismatched
grep -n "\.pushregs\|\.popregs\|dect.*stack\|mov.*\*stack" "$@" | head -20
