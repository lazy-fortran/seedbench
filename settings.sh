# Folders and programs, used by all scripts. Everything built or downloaded stands in BUILD.
HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
while [ ! -f "$HERE/settings.sh" ]; do HERE=$(dirname "$HERE"); done
BUILD=${BUILD:-$HERE/build}
GET=$BUILD/get                         # downloads
FORTOS=${FORTOS:-$GET/fortos}
FORTSEED=$GET/fortseed                # the runtime of the small compilers
CHAIN=$FORTOS/build/x86_64
run() { "$CHAIN/starter" "$@"; }       # starts a program of FortOS under Linux
GNAT=$GET/gnat/bin
PROVE=$GET/gnatprove/bin
FILC=$GET/filc/build/bin/clang
export HERE BUILD GET FORTOS FORTSEED CHAIN GNAT PROVE FILC
