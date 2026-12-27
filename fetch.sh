#!/bin/sh
# fetch.sh [NAME...]: downloads what sources.txt lists into build/get, six at a time, checks the hashes, and builds the chain of
# FortOS, c2 and the counter of lines with ordinary compilers. What is there already stays.
. "$(dirname "$0")/settings.sh"
set -eu
if [ "${1:-}" = one ]; then            # fetch.sh one NAME: a single download
    name=$2
    [ ! -e "$GET/$name" ] || exit 0
    set -- $(grep "^$name " "$HERE/sources.txt")
    new=$GET/$name.new
    rm -rf "$new"
    mkdir "$new"
    if [ "$2" = git ]; then
        git -C "$new" init -q
        git -C "$new" fetch -q --depth 1 "$3" "$4"
        git -C "$new" -c advice.detachedHead=false checkout -q FETCH_HEAD
        [ ! -f "$new/.gitmodules" ] || git -C "$new" submodule update -q --init --recursive --depth 1
    else
        curl -sSfL -o "$GET/$name.archive" "$3"
        echo "$4  $GET/$name.archive" | sha256sum -c --quiet
        tar -xf "$GET/$name.archive" -C "$new" --strip-components=1
        rm "$GET/$name.archive"
    fi
    mv "$new" "$GET/$name"
    echo "$name"
    exit 0
fi
mkdir -p "$GET"
for name in ${*:-$(grep -v '^#' "$HERE/sources.txt" | cut -d' ' -f1)}; do echo "$name"; done | xargs -P 6 -n 1 "$HERE/fetch.sh" one
# The archive of Fil-C sets its paths with a script of its own, which needs patchelf
if [ -d "$GET/filc" ] && [ ! -d "$GET/filc/pizfix/os-include" ]; then (cd "$GET/filc" && ./setup.sh > /dev/null 2>&1); fi
[ -x "$CHAIN/f1" ] || make -s -C "$FORTOS" -j4 all > "$GET/fortos.log" 2>&1
gcc -O2 -w -o "$BUILD/c2" "$GET/cseed/c2.c" "$GET/cseed/host.c"
gfortran -O2 -J "$BUILD" -o "$BUILD/count" "$HERE/tools/count.f90"
