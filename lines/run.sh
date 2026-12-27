#!/bin/sh
# lines/run.sh: counts the parts in parts.txt and writes results/lines.md
. "$(dirname "$0")/../settings.sh"
set -eu
last=
grep -v '^#' "$HERE/lines/parts.txt" | while IFS='|' read -r chain step language style files; do
    if [ "$chain" != "$last" ]; then
        [ -z "$last" ] || [ "$steps" = 1 ] || echo "| **all** | | $sum_lines | $sum_code | $sum_tokens |"
        printf '\n**%s**\n\n| Step | Written in | Lines | with code | Tokens |\n|---|---|---:|---:|---:|\n' "${chain% }"
        last=$chain steps=0 sum_lines=0 sum_code=0 sum_tokens=0
    fi
    read -r lines code tokens bytes <<END
$(cd "$GET" && "$BUILD/count" $style $files)
END
    echo "|${step}|${language}| $lines | $code | $tokens |"
    case $chain in *"to C "*) steps=2 ;; *) steps=1 ;; esac
    sum_lines=$((sum_lines + lines)) sum_code=$((sum_code + code)) sum_tokens=$((sum_tokens + tokens))
done > "$HERE/results/lines.md"
