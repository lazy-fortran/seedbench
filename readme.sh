#!/bin/sh
# readme.sh: writes README.md from README.in and the results
. "$(dirname "$0")/settings.sh"
set -eu
r=$HERE/results
awk -v results="$r" '
function whole(file, last,    line) { while ((getline line < file) > 0) { if (line == "" && last) break; print line } close(file) }
function totals(file,    line, name, part) {
    print "| Way to C | Lines with code | Tokens |"; print "|---|---:|---:|"
    while ((getline line < file) > 0) {
        if (line ~ /^\*\*.*\*\*$/) name = substr(line, 3, length(line) - 4)
        if (line ~ /^\| \*\*all/) { split(line, part, "|"); print "| " name " |" part[5] "|" part[6] "|" }
    }
    close(file)
    print ""; print "[All parts](results/lines.md)"
}
/^@translate$/ { whole(results "/translate.md", 0); next }
/^@extras$/ { whole(results "/extras.md", 0); next }
/^@lines$/ { totals(results "/lines.md"); next }
/^@speed$/ { whole(results "/speed.md", 1); next }
/^@errors$/ { whole(results "/errors.md", 0); next }
{ print }' "$HERE/README.in" > "$HERE/README.md"
