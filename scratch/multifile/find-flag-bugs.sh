#!/bin/bash
# Systematic search for flag-related bugs: MOV followed by conditional jump without explicit compare

echo "=== Searching for flag discipline violations ==="
echo ""

for file in "$@"; do
    filename=$(basename "$file")
    
    # Find MOV instructions and check what follows within next few non-comment lines
    awk '
    BEGIN { in_mov = 0; mov_line = ""; prev_instr = "" }
    
    # Track previous non-empty, non-comment instruction
    /^[[:space:]]*mov[[:space:]]+@.*,[[:space:]]*(tmp|parm)[0-9]/ { 
        in_mov = 1
        mov_line = NR
        prev_instr = $0
        next
    }
    
    # Skip comments and empty lines when checking next instruction
    /^[[:space:]]*$/ || /^\s*[;]/ { 
        if (in_mov) {
            next_line = NR
            printf "%s:%d: WARNING: %s follows MOV without explicit compare\n", FILENAME, next_line, "conditional jump here would test stale flags"
            in_mov = 0
        }
        next
    }
    
    # If we hit another real instruction after mov, that's fine as long as no immediate branch
    /^[^[:space:]]/ {
        if (in_mov) {
            # Check if this is a conditional jump without explicit compare
            if ($0 ~ /^(jeq|jne|jle|jge|jl|jh)/) {
                printf "%s:%d: BUG! %s follows MOV without explicit CI/C compare first\n", FILENAME, NR, $0
                printf "   Line above: %s\n", prev_instr
            }
            in_mov = 0
        }
    }
    
    END { if (in_mov && NR <= 5) {
        printf "%s:end: warning about incomplete pattern matching\n", FILENAME
    }}
    ' "$file" || true
done
