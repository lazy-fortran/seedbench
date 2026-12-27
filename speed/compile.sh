#!/bin/sh
# speed/compile.sh VARIANT PROGRAM: builds the five programs with one compiler
. "$(dirname "$0")/../settings.sh"
variant=$1 program=$2
cd "$HERE/speed"
from_a2() {
    cat "$program.a2" "$1" | run "$CHAIN/a2" > "$program.fortos" || return 1
    printf '#!/bin/sh\nexec "%s" "%s"\n' "$CHAIN/starter" "$program.fortos" > "$program"
    chmod +x "$program"
}
fortran() { mkdir -p "$program.mod"; "$@" -o "$program" host.f90 core.f90; }
c() { "$@" -Wno-unknown-pragmas -o "$program" c.c $GET/cseed/host.c; }
ada() { mkdir -p "$program.d" && PATH=$GNAT:$PATH gnatmake -q "$@" -D "$program.d" -o "$program" ada_speed.adb; }
case $variant in
f1) run "$CHAIN/f1" < core.f90 > "$program.a2" && from_a2 "$FORTOS/chain/runtime.a2" ;;
gfortran-O0) fortran gfortran -O0 -J "$program.mod" ;;
gfortran-O2) fortran gfortran -O2 -J "$program.mod" ;;
gfortran-O2-bounds) fortran gfortran -O2 -fcheck=bounds,mem -J "$program.mod" ;;
flang-O2) fortran flang -O2 -module-dir "$program.mod" ;;
lfortran-fast)
    mkdir -p "$program.mod" && cd "$program.mod" && for part in host core; do lfortran -c --fast --implicit-interface --no-style-suggestions "$HERE/speed/$part.f90" -o $part.o || exit 1; done &&
        lfortran --fast host.o core.o -o "$program" ;;
c2) "$BUILD/c2" < c.c > "$program.a2" && from_a2 $FORTSEED/runtime.a2 ;;
c2-checked) { echo '#pragma checked'; cat c.c; } | "$BUILD/c2" > "$program.a2" && from_a2 $FORTSEED/runtime.a2 ;;
tcc) c tcc ;;
gcc-O0) c gcc -O0 ;;
gcc-O2) c gcc -O2 ;;
clang-O2) c clang -O2 ;;
clang-O2-bounds) c clang -O2 -fsanitize=bounds,array-bounds,local-bounds -fsanitize-trap=all ;;
filc-O2) c "$FILC" -O2 ;;
rust-O) rustc -O -o "$program" rust.rs ;;
go) go build -o "$program" go.go ;;
go-unchecked) go build -gcflags=-B -o "$program" go.go ;;
zig-safe) zig build-exe -O ReleaseSafe -lc "-femit-bin=$program" zig.zig ;;
zig-fast) zig build-exe -O ReleaseFast -lc "-femit-bin=$program" zig.zig ;;
ada-O2) ada -O2 ;;
ada-O2-unchecked) ada -O2 -gnatp ;;
*) echo "unknown variant $variant"; exit 1 ;;
esac
