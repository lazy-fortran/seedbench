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
gcc -O2 -w -o "$work/c1-host" "$HERE/c/c1.c" "$HERE/c/host.c"
{ echo '#pragma checked'; cat "$HERE/c/c1.c"; } > "$work/c1-checked.c"
go build -o "$work/g1-host" "$HERE/go/g1.go" "$HERE/go/host.go"
(cd "$work" && "$GNAT/gnatmake" -q -O2 -gnat2022 -o "$work/ada1-host" "$HERE/ada/ada1.adb" "-I$HERE/ada")
printf '#!/bin/sh\nexec python3 -B "%s"\n' "$HERE/python/py1.py" > "$work/py1-host"
chmod +x "$work/py1-host"
rustc -O -A warnings -o "$work/r1-host" "$HERE/rust/r1.rs"
{
    echo '| Compiler | Lines with code | Tokens | Bytes of its program | Million cycles for its own source | Cycles per token | Million cycles, built by the usual compiler |'
    echo '|---|---:|---:|---:|---:|---:|---:|'
    row F1 fortran "$FORTOS/chain/f1.f90" "$FORTOS/chain/runtime.a2" "$work/f1-host"
    row fort1 fortran "$HERE/fortran/fort1.f90" "$HERE/c/runtime.a2" "$work/fort1-host"
    row c1 c "$HERE/c/c1.c" "$HERE/c/runtime.a2" "$work/c1-host"
    row c1-checked c "$work/c1-checked.c" "$HERE/c/runtime.a2" "$work/c1-host"
    row g1 c "$HERE/go/g1.go" "$HERE/c/runtime.a2" "$work/g1-host"
    row r1 c "$HERE/rust/r1.rs" "$HERE/c/runtime.a2" "$work/r1-host"
    row ada1 ada "$HERE/ada/ada1.adb" "$HERE/c/runtime.a2" "$work/ada1-host"
    row py1 hash "$HERE/python/py1.py" "$HERE/c/runtime.a2" "$work/py1-host"
} > "$HERE/results/translate.md"
