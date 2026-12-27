#!/bin/sh
# errors/run.sh [VARIANT...]: plants the errors and writes results/errors-VARIANT.txt. JOBS programs at a time
. "$(dirname "$0")/../settings.sh"
set -eu
work=$BUILD/errors
mkdir -p "$work" "$HERE/results"
gfortran -O1 -J "$work" -o "$work/plant.$$" "$HERE/errors/plant.f90" && mv "$work/plant.$$" "$work/plant"
variants=${*:-$(cut -d' ' -f1 "$HERE/errors/variants.txt")}
for variant in $variants; do
    set -- $(grep "^$variant " "$HERE/errors/variants.txt")
    folder=$work/$2
    rm -rf "$folder/$variant"
    mkdir -p "$folder/$variant"
    "$work/plant" "$HERE/errors/$2.txt" "$folder" "$3" > "$folder/$variant.planted"
    {
        for file in "$folder"/*.excluded; do [ ! -e "$file" ] || echo "$(basename "$file" .excluded) bad excluded"; done
        ls "$folder"/*."$3" | xargs -P "${JOBS:-8}" -n 1 "$HERE/errors/one.sh" "$variant"
    } | sort > "$HERE/results/errors-$variant.txt"
    echo "$variant: errors $(awk '$2 == "bad" { print $3 }' "$HERE/results/errors-$variant.txt" | sort | uniq -c | tr -s ' \n' ' ')" \
        "| corrected $(awk '$2 == "good" { print $3 }' "$HERE/results/errors-$variant.txt" | sort | uniq -c | tr -s ' \n' ' ')"
done
gfortran -O1 -J "$work" -o "$work/table" "$HERE/errors/table.f90"
"$work/table" "$HERE/errors/variants.txt" "$HERE/results" > "$HERE/results/errors.md"
