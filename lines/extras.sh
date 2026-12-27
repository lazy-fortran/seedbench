#!/bin/sh
# lines/extras.sh: counts the procedures of F1 that extras.txt names and writes results/extras.md
. "$(dirname "$0")/../settings.sh"
set -eu
part=$BUILD/part.f90 source=$FORTOS/chain/f1.f90 sum_code=0 sum_tokens=0
row() { echo "| $1 | $2 | $3 |"; }
{
    echo '| Part of F1 | Lines with code | Tokens |'
    echo '|---|---:|---:|'
    while IFS='|' read -r name procedures; do
        case $name in '#'*) continue ;; esac
        awk -v list="$procedures" '
            BEGIN { n = split(list, a, " "); for (i = 1; i <= n; i++) wanted[a[i]] = 1 }
            /^ *end (subroutine|function) / { if (inside) print; inside = 0; next }
            /^ *(recursive |pure )*(subroutine|function) / {
                name = $0; sub(/.*(subroutine|function) /, "", name); sub(/\(.*/, "", name)
                if (name in wanted) { inside = 1; found++ }
            }
            inside
            END { if (found != n) { print "lines/extras.txt: a procedure is missing in F1" > "/dev/stderr"; exit 1 } }' "$source" > "$part"
        read -r lines code tokens bytes <<END
$("$BUILD/count" fortran "$part")
END
        row "${name% }" "$code" "$tokens"
        sum_code=$((sum_code + code)) sum_tokens=$((sum_tokens + tokens))
    done < "$HERE/lines/extras.txt"
    read -r lines code tokens bytes <<END
$("$BUILD/count" fortran "$source")
END
    row '**rest of F1**' "$((code - sum_code))" "$((tokens - sum_tokens))"
} > "$HERE/results/extras.md"
