#!/bin/sh
# Looks at a server the way a stranger can, for `hemo audit`. Prints one `name=value` a line.
# Usage: audit-outside.sh HOST DOMAIN SSH_PORT
set -u
host=$1 domain=$2 ssh_port=$3
fact() { [ -z "$2" ] || printf '%s=%s\n' "$1" "$2"; }

# Ports that must never answer: databases, Docker, Caddy's admin page, app and monitoring ports.
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
for port in $ssh_port 2375 2376 2019 2080 3000 3001 3306 4318 5432 6379 8080 9090 9200 11211 27017; do
    (
        seconds=$(curl -s -o /dev/null --connect-timeout 4 -m 5 -w '%{time_connect}' "telnet://$host:$port" </dev/null)
        awk "BEGIN { exit !(${seconds:-0} > 0) }" && echo "$port" >"$folder/$port"
    ) &
done
wait
# Nothing was learned if even SSH doesn't answer, or if these were this computer's own ports.
case $host in 127.* | localhost) rm -f "$folder/$ssh_port" ;; esac
if [ -e "$folder/$ssh_port" ]; then
    rm "$folder/$ssh_port"
    fact reachable_ports "$(cat "$folder"/* 2>/dev/null | sort -n | tr '\n' ' ')."
fi

if headers=$(curl -sS -m 10 -o /dev/null -D - "https://$domain/up" 2>"$folder/error"); then
    fact https works
    fact dashboard "$(curl -s -m 10 -o /dev/null -w '%{http_code}' "https://$domain/hemo")"
    fact metrics "$(curl -s -m 10 -o /dev/null -w '%{http_code}' "https://$domain/metrics")"
    fact hsts "$(printf %s "$headers" | grep -qi '^strict-transport-security:' && echo yes || echo no)"
    if certificate=$(echo | openssl s_client -connect "$domain:443" -servername "$domain" 2>/dev/null | openssl x509 2>/dev/null); then
        fact certificate_lasts_two_weeks "$(printf %s "$certificate" | openssl x509 -noout -checkend 1209600 >/dev/null && echo yes || echo no)"
    fi
else
    fact https "$(head -n 1 "$folder/error")"
fi
fact http "$(curl -s -m 10 -o /dev/null -w '%{http_code} %{redirect_url}' "http://$domain/up")"
