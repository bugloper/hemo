#!/bin/sh
# Makes sure that the server is the one with this fingerprint, before anything logs in.
# Usage: known-host.sh HOST PORT KNOWN_HOSTS FINGERPRINT
# The fingerprint is of any of the server's keys, as `ssh-keygen -lf` prints it: SHA256:...
set -u
host=$1 port=$2 file=$3 wanted=$4
name=$host
[ "$port" = 22 ] || name="[$host]:$port"
known=$(ssh-keygen -F "$name" -f "$file" 2>/dev/null | grep -v '^#')
offered=${known:-$(ssh-keyscan -T 10 -p "$port" "$host" 2>/dev/null)}
[ -n "$offered" ] || { echo "hemo: $host doesn't answer on port $port" >&2; exit 1; }
# ssh refuses any other key once this one is in the file.
match=$(printf '%s\n' "$offered" | while IFS= read -r line; do
    [ "$(printf '%s\n' "$line" | ssh-keygen -lf - 2>/dev/null | cut -d' ' -f2)" != "$wanted" ] || { printf '%s\n' "$line"; break; }
done)
if [ -z "$match" ]; then
    echo "hemo: $host is NOT the server with the fingerprint $wanted. Don't connect until you know why." >&2
    exit 1
fi
[ -n "$known" ] || printf '%s\n' "$match" >> "$file"
