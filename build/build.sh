#!/usr/bin/env bash

################################################################################
# Stevie Cartridge Binary Builder
# Author: Filip van Vooren
#
#
# Always run shellcheck 
################################################################################
# shellcheck disable=SC1091,SC2086,SC2181


set -e

# Layout: entry points live in build/, shell helpers in build/lib/, python
# tools in build/tools/. Resolve them from this script's location and work
# from build/ so all relative paths (bin/, list/, .buildinfo/) stay valid.
BUILD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="$BUILD_DIR/lib"
TOOLS_DIR="$BUILD_DIR/tools"
cd "$BUILD_DIR" || exit 1

source "$LIB_DIR/helper.sh"

# Guards: fail the build before assembling on
#   - vector tables/stubs that drifted away from build/vector-registry.txt
#   - a struct field placed at or past its .free marker (stale marker means
#     the field sits in scratch space and will be overwritten; see the tool)
if command -v python3 >/dev/null 2>&1; then
    python3 "$TOOLS_DIR/gen_vectors.py" check
    python3 "$TOOLS_DIR/check_structs.py"
else
    log "**** Warning **** python3 not found; skipping vector registry and struct checks"
fi


setbin() {    
    vdpmode="${1:-3080}"
    case "$vdpmode" in
        # F18a/PICO9918 24x80
        2480)
          binary="stevie24_8.bin"
          return
          ;;

        # F18a/PICO9918 30x80
        3080)
          binary="stevie30_8.bin"
          return          
          ;;

        # PICO9918 48x80 - DROPPED (user directive, 2026-12-30): the
        # mode-conditional source is gone (equ.vdp.4880.asm,
        # data.help.4880.asm and the .ifeq vdpmode,4880 blocks), so a
        # 4880 image cannot be assembled. The branch stays as the
        # documented re-entry point: restore per
        # docs/devs/building.md#restoring-vdp-mode-4880 first.
        4880)
          echo "**** Error **** VDP mode 4880 was dropped from the source tree." >&2
          echo '**** Error **** Restore procedure: docs/devs/building.md ("Restoring VDP mode 4880"). Aborting!' >&2
          exit 1
          ;;

        # F18a 60x80
        6080)
          binary="stevie60_8.bin"
          return          
          ;;

        *)
          echo "**** Error **** Unsupported VDP mode $vdpmode. Aborting!"
          exit 1
          ;;
   esac
}

# Constants
IMAGE="${IMAGE:-easyxdt99:3.5.0-cpython3.11-alpine}"

# Banks
banks="stevie_b0 stevie_b1 stevie_b2 stevie_b3"
banks+=" stevie_b4 stevie_b5 stevie_b6 stevie_b7"
banks+=" stevie_b8 stevie_b9 stevie_ba stevie_bb"
banks+=" stevie_bc stevie_bd stevie_be stevie_bf"

# VDP mode(s)
if [ "$#" -eq 0 ]; then
    vdpmodes=(3080)
else
    vdpmodes=("$@")
fi

# ---------------------------------------------------------------------------
# Bank headroom report
#
# Informational summary of how close each ROM bank is to its size guard. The
# hard limit is the '.ifge $, >xxxx' check in each stevie_bN.asm, which fails
# the build on overflow; this surfaces the remaining headroom on every build so
# pressure is visible before it breaks. The end address is the last emitted
# address in the bank's listing, so "spare" is approximate to within a byte or
# two (even-alignment padding after the last data byte). Banks under 128 bytes
# spare are flagged. Banks without a guard (b0) or listing are skipped.
#
# The numbers reflect the listings of the last mode built; bank sizes vary by a
# few to a few tens of bytes across VDP modes (some code is mode-conditional).
# The '.ifge' guard itself is checked per mode during assembly, so a real
# overflow fails the build regardless of what this report shows.
# ---------------------------------------------------------------------------
bank_report() {
    local bank b list src limit end spare status warn=0
    log "Bank headroom (spare bytes before the .ifge guard, under 128 flagged):"
    for bank in $banks; do
        b="${bank#stevie_b}"
        list="list/${bank}.lst"
        src="../src/${bank}.asm"
        [ -f "$list" ] && [ -f "$src" ] || continue
        grep -q "Bank full check" "$list" || continue
        limit=$(grep -oE 'ifge \$, >[0-9a-fA-F]+' "$src" | head -1 | grep -oE '[0-9a-fA-F]+$' || true)
        [ -n "$limit" ] || continue
        # The address column is field 2 on line-numbered lines and field 1 on
        # continuation lines (which start with a space). Take the last one
        # before the guard comment: that is the end of program + data.
        # shellcheck disable=SC2016
        end=$(awk '
            /Bank full check/ { exit }
            {
                a = ""
                if (substr($0, 1, 1) == " ") {
                    if ($1 ~ /^[0-9A-F][0-9A-F][0-9A-F][0-9A-F]$/) a = $1
                } else if ($2 ~ /^[0-9A-F][0-9A-F][0-9A-F][0-9A-F]$/) {
                    a = $2
                }
                if (a != "") last = a
            }
            END { print last }
        ' "$list")
        [ -n "$end" ] || continue
        spare=$(( 0x$limit - 0x$end ))
        status="ok"
        if (( spare < 128 )); then
            status="LOW"
            warn=1
        fi
        printf "  bank %-2s  end >%-5s limit >%-5s spare %5d  %s\n" \
            "$b" "$end" "$limit" "$spare" "$status"
    done
    if (( warn )); then
        log "**** Warning **** a bank is under 128 bytes spare;"
        log "**** Warning **** the next change to it may overflow the bank"
    fi
}

# Directories
workdir="/workspace/stevie/src"
include="../../spectra2/src/equates,../../spectra2/src/modules,"
include+="../../spectra2/src,../src/modules/,../src,../build/.buildinfo,"
include+="../src/assets/"

for vdpmode in "${vdpmodes[@]}"; do
    # Set name of output binary
    setbin "$vdpmode"

    # Call xas99 wrapper
    log "Building stevie binary for vdp mode $vdpmode"
    export workdir="$workdir"
    export include="$include"
    export xas99_options="-D vdpmode=$vdpmode"

    if bash "$LIB_DIR/assemble.sh" $banks; then
        # Concatenate banks to binary
        bash "$LIB_DIR/concat.sh" "bin/$binary" $banks
    else
        log "**** Error **** Error during assembly process for mode $vdpmode. Skipping to next mode."
        continue
    fi

    # Copy final binary to output directory when available
    if [ -f "bin/$binary" ] && [ -d "/Volumes/FINALGROM" ]; then
        cp "bin/$binary" /Volumes/FINALGROM
        log "Final binary copied to /Volumes/FINALGROM/$binary"
    elif [ -f "bin/$binary" ]; then
        log "Skipping copy to /Volumes/FINALGROM: destination not available"
    fi
done

# Surface per-bank headroom from the last mode's listings.
bank_report
