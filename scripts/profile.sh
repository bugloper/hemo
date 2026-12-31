#!/bin/sh
# Runs an app, sends it requests, and writes what its threads were doing. `hemo profile` runs it.
# Usage: profile.sh BINARY PATH OUTPUT [HEADER]
set -eu
binary=$1 path=$2 output=$3 header=${4:-X-Profile: 1}
port=3939
say() { echo "hemo: $*" >&2; exit 1; }
if curl -s -o /dev/null -m 1 "http://127.0.0.1:$port/up"; then say "port $port is in use"; fi
if [ "$(uname)" != Darwin ]; then
    command -v perf >/dev/null || say "perf is missing; on Ubuntu: sudo apt install linux-tools-generic"
    perf record -q -o /dev/null -- true 2>/dev/null || say "Linux doesn't let you profile; until the next restart: sudo sysctl kernel.perf_event_paranoid=1"
fi

HOST=127.0.0.1 PORT=$port "$binary" >"$output.log" 2>&1 &
server=$!
load=
# curl's own time limit is for each request, so it has to be stopped too.
trap 'kill $load "$server" 2>/dev/null || true' EXIT
trap 'exit 1' INT TERM
ready=
for _ in $(seq 40); do
    if curl -fs -o /dev/null -m 1 "http://127.0.0.1:$port/ready"; then ready=yes; break; fi
    sleep 0.25
done
[ -n "$ready" ] || { tail -n 5 "$output.log" >&2; say "the app didn't get ready"; }
status=$(curl -s -o /dev/null -w '%{http_code}' -m 10 -H "$header" "http://127.0.0.1:$port$path")
case $status in 2* | 3*) ;; *) say "GET $path answers $status, so there is nothing useful to profile" ;; esac

# The part after # is never sent; it only makes curl repeat the request on one connection.
for _ in 1 2 3 4; do
    curl -s -o /dev/null -m 10 -H "$header" "http://127.0.0.1:$port$path#[1-10000000]" >/dev/null 2>&1 &
    load="$load $!"
done
sleep 1
if [ "$(uname)" = Darwin ]; then
    sample "$server" 5 -mayDie -file "$output" >/dev/null 2>&1
else
    perf record -q -F 999 -g -p "$server" -o "$output.perf" -- sleep 5 >/dev/null
    perf script -i "$output.perf" -F ip,sym >"$output"
    rm -f "$output.perf"
fi
