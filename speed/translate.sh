#!/bin/sh
# speed/translate.sh [ROUNDS]: every small compiler translates its own source, and the chains run from their first byte. Writes
# results/translate.md with the smallest number of processor cycles of user code over the rounds.
. "$(dirname "$0")/../settings.sh"
set -eu
rounds=${1:-10}
work=$BUILD/translate
mkdir -p "$work"
from_a2() { cat "$1.a2" "$2" | run "$CHAIN/a2" > "$1"; }
least() {                              # least INPUT COMMAND...: the smallest cycles over the rounds
    input=$1; shift
    for i in $(seq "$rounds"); do perf stat -x, -e cycles:u -o "$work/perf" "$@" < "$input" > "$work/output"; grep cycles "$work/perf" | cut -d, -f1; done | sort -n | head -1
}
row() {                                # row NAME STYLE SOURCE RUNTIME HOST: HOST is the compiler built by the usual one
    "$5" < "$3" > "$work/$1.a2"
    from_a2 "$work/$1" "$4"
    run "$work/$1" < "$3" | cmp - "$work/$1.a2"     # its own program writes the same bytes
    own=$(least "$3" "$CHAIN/starter" "$work/$1")
    host=$(least "$3" "$5")
    read -r lines code tokens bytes <<END
$("$BUILD/count" "$2" "$3")
END
    echo "| $1 | $code | $tokens | $(stat -c %s "$work/$1") | $((own / 1000000)) | $((own / tokens)) | $((host / 1000000)) |"
}
gfortran -O2 -J "$work" -o "$work/f1-host" "$FORTOS/tests/host/bytes.f90" "$FORTOS/chain/f1.f90"
gfortran -std=f2018 -O2 -J "$work" -o "$work/fort1-host" "$HERE/fortran/fort1.f90" "$HERE/fortran/host.f90"
gcc -O2 -w -o "$work/c2-host" "$GET/cseed/c2.c" "$GET/cseed/host.c"
{ echo '#pragma checked'; cat "$GET/cseed/c2.c"; } > "$work/c2-checked.c"
go build -o "$work/g2-host" "$GET/goseed/g2.go" "$GET/goseed/host.go"
(cd "$work" && "$GNAT/gnatmake" -q -O2 -gnat2022 -o "$work/ad2-host" "$GET/adaseed/ad2.adb" "-I$GET/adaseed")
printf '#!/bin/sh\nexec python3 -B "%s"\n' "$HERE/python/py2.py" > "$work/py2-host"
chmod +x "$work/py2-host"
rustc -O -A warnings -o "$work/r2-host" "$GET/rustseed/r2.rs"
{
    echo '| Compiler | Lines with code | Tokens | Bytes of its program | Million cycles for its own source | Cycles per token | Million cycles, built by the usual compiler |'
    echo '|---|---:|---:|---:|---:|---:|---:|'
    row F1 fortran "$FORTOS/chain/f1.f90" "$FORTOS/chain/runtime.a2" "$work/f1-host"
    row fort1 fortran "$HERE/fortran/fort1.f90" "$FORTSEED/runtime.a2" "$work/fort1-host"
    row c2 c "$GET/cseed/c2.c" "$FORTSEED/runtime.a2" "$work/c2-host"
    row c2-checked c "$work/c2-checked.c" "$FORTSEED/runtime.a2" "$work/c2-host"
    row g2 c "$GET/goseed/g2.go" "$FORTSEED/runtime.a2" "$work/g2-host"
    row r2 c "$GET/rustseed/r2.rs" "$FORTSEED/runtime.a2" "$work/r2-host"
    row ad2 ada "$GET/adaseed/ad2.adb" "$FORTSEED/runtime.a2" "$work/ad2-host"
    row py2 hash "$HERE/python/py2.py" "$FORTSEED/runtime.a2" "$work/py2-host"
} > "$HERE/results/translate.md"
