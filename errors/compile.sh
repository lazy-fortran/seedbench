#!/bin/sh
# errors/compile.sh VARIANT SOURCE PROGRAM: status 0 and a program that a shell can start, or messages and another status
. "$(dirname "$0")/../settings.sh"
variant=$1 source=$2 program=$3
from_a2() {                            # from_a2 RUNTIME: assembles for the starter of FortOS
    cat "$program.a2" "$1" | run "$CHAIN/a2" > "$program.fortos" || return 1
    printf '#!/bin/sh\nexec "%s" "%s"\n' "$CHAIN/starter" "$program.fortos" > "$program"
    chmod +x "$program"
}
fortran() { mkdir -p "$program.mod"; "$@" -o "$program" "$HERE/speed/host.f90" "$source"; }
c() { "$@" -std=c11 -Wall -Wextra -Wno-unused-function -o "$program" "$source" -lm; }
rust() {                               # in a folder of its own, because rustc derives the names of its files from the output
    mkdir -p "$program.d" && rustc --crate-name main -A dead_code -A unused_imports "$@" -o "$program.d/main" "$source" && mv "$program.d/main" "$program"
}
ada_units() {                          # one file for each unit, in a folder of its own
    mkdir -p "$program.d" && cp "$source" "$program.d/all.ada" && cd "$program.d" && export PATH="$PROVE:$GNAT:$PATH" && gnatchop -q -w all.ada
}
case $variant in
f1) run "$CHAIN/f1" < "$source" > "$program.a2" && from_a2 "$FORTOS/chain/runtime.a2" ;;
gfortran) fortran gfortran -O2 -Wall -J "$program.mod" ;;
gfortran-check) fortran gfortran -O1 -Wall -g -fcheck=all -fsanitize=undefined,address -fno-sanitize-recover=all -J "$program.mod" ;;
c2) "$BUILD/c2" < "$source" > "$program.a2" && from_a2 "$FORTSEED/runtime.a2" ;;
c2-checked) { echo '#pragma checked'; cat "$source"; } | "$BUILD/c2" > "$program.a2" && from_a2 "$FORTSEED/runtime.a2" ;;
gcc) c gcc -O2 ;;
gcc-hardened) c gcc -O2 -fhardened -fstrict-flex-arrays=3 -fsanitize=bounds -fsanitize-trap=bounds ;;
gcc-sanitize) c gcc -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all ;;
filc) c "$FILC" -O2 ;;
rust) rust -O ;;
rust-debug) rust ;;
go) CGO_ENABLED=0 go build -o "$program" "$source" ;;
zig) zig build-exe -O ReleaseSafe -lc -fstrip -fsingle-threaded --cache-dir "$program.cache" "-femit-bin=$program" "$source" ;;
ada) ada_units && gnatmake -q -O2 -gnato -gnatwa -gnatwJ -gnatw.X -o "$program" main.adb ;;
spark)
    ada_units && echo 'project P is for Main use ("main.adb"); end P;' > p.gpr &&
        gnatprove -P p.gpr --level=1 -j1 --checks-as-errors=on -q && gnatmake -q -O2 -gnatp -o "$program" main.adb ;;
*) echo "unknown variant $variant"; exit 1 ;;
esac
