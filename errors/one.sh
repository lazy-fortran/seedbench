#!/bin/sh
# errors/one.sh VARIANT SOURCE: translates and starts one program, and prints  NAME bad|good RESULT
#   rejected  no program          stopped  ended with a message or a trap put there on purpose
#   crashed   ended by the processor, status of a signal          hangs   not ended after 10 seconds
#   warned    ended as if nothing had happened, but the compiler printed a warning          silent   the same without warning
dir=$(dirname "$2")/$1
name=$(basename "$2")
name=${name%.*}
work=$dir/$name
ulimit -c 0
export ASAN_OPTIONS=detect_leaks=0       # memory that is never freed does no harm here
"$(dirname "$0")/compile.sh" "$1" "$2" "$work" > "$work.messages" 2>&1
if [ $? != 0 ]; then
    result=rejected
else
    echo 0 | timeout 10 "$work" > "$work.output" 2> "$work.stderr"
    status=$?
    if [ $status = 124 ]; then result=hangs
    elif [ $status = 0 ] && grep -aq '^ok$' "$work.output"; then
        result=silent
        [ ! -s "$work.messages" ] || result=warned
        case $name in large_local*) ! grep -q '^ *7$' "$work.output" || result=works ;; esac     # 100 MB of local variables, no error here
    elif [ $status -gt 128 ] && [ $status != 133 ] && [ $status != 134 ] && [ $status != 132 ]; then result=crashed
    else result=stopped
    fi
fi 2> /dev/null
echo "${name%.*} ${name##*.} $result"
rm -rf "$work" "$work".fortos "$work".a2 "$work".mod "$work".d "$work".cache
