#!/bin/sh
# speed/run.sh [ROUNDS]: builds all variants and writes results/speed.md. A compiler that is missing or fails is left out and named.
. "$(dirname "$0")/../settings.sh"
set -eu
work=$BUILD/speed
mkdir -p "$work" "$HERE/results"
gfortran -O2 -Wall -J "$work" -o "$work/measure" "$HERE/speed/measure.f90"
for variant in $(cut -d' ' -f1 "$HERE/speed/variants.txt"); do
    rm -f "$work/$variant"
    "$HERE/speed/compile.sh" "$variant" "$work/$variant" > "$work/$variant.messages" 2>&1 || { rm -f "$work/$variant"; echo "left out: $variant"; }
done
"$work/measure" "$HERE/speed/variants.txt" "$work" "${1:-3}" > "$HERE/results/speed.md"
