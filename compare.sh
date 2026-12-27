#!/bin/sh
# compare.sh: everything, from the downloads to the README
. "$(dirname "$0")/settings.sh"
set -eu
"$HERE/fetch.sh"
"$HERE/lines/run.sh"
"$HERE/lines/extras.sh"
"$HERE/speed/translate.sh" 10
"$HERE/speed/run.sh" "${ROUNDS:-5}"
"$HERE/errors/run.sh"
"$HERE/readme.sh"
