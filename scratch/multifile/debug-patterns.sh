#!/bin/bash
# Systematic check for flag-related assembly bugs in modified files
echo "=== Checking for flag-related issues ==="
echo ""

for file in "$@"; do
    filename=$(basename "$file")
    
    # Find mov @X,tmpN followed by jeq/jne without ci/c first
    awk 'BEGIN{in_mov=0; prev_line=""}
    /^[[:space:]]*mov[[:space:]]+@.*,[[:space:]]*(tmp|parm)[0-9]/ { 
        in_mov = 1
        prev_instr = $0
        next
    }
    /^[[:space:]]*(jeq|jne)[[:space:]]+/ && in_mov {
        printf "%s:%d: WARNING: %s follows MOV instruction\n", FILENAME, NR, $0
        printf "   Line above: %s\n", prev_instr
        in_mov = 0
    }
    /^[^[:space:]]/ || /^\s*;/ { in_mov = 0 }
    ' "$file" || true
done
