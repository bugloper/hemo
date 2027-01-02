#!/bin/sh
# Serves the app in this folder, and starts it again after every change that compiles.
# `hemo dev` runs it.
set -u
[ -f app/app.blood ] || { echo "hemo: run this from the root of a hemo app" >&2; exit 1; }
seen=$(mktemp) server=
stop() {
    [ -n "$server" ] || return 0
    kill "$server" 2>/dev/null
    wait "$server" 2>/dev/null
    server=
}
trap 'stop; rm -f "$seen"' EXIT
trap 'exit 0' INT TERM
while :; do
    touch "$seen"
    if blood build -o bin/dev </dev/null; then
        stop
        ./bin/dev &
        server=$!
    elif [ -n "$server" ]; then
        echo "hemo: still serving the last version that compiled"
    fi
    # Folders count too, because they change when a file in them is removed.
    until [ -n "$(find app db vendor main.blood package.blood workspace.blood .env -newer "$seen" 2>/dev/null | head -n 1)" ]; do sleep 0.5; done
done
