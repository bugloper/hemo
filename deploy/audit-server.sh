#!/bin/bash
# Prints facts about this server for `hemo audit`, one `name=value` a line. It only reads, and it
# is sent over SSH and never saved. A fact that can't be read is left out, which the audit reports
# as unknown. Secrets are never printed, only whether they are set and how long they are.
set -uo pipefail
app=$1 shared=$2 caddy=$3
export LC_ALL=C
[[ $app =~ ^[a-z][a-z0-9_]*$ ]] || exit 2
fact() { [ -z "$2" ] || printf '%s=%s\n' "$1" "$(printf %s "$2" | tr '\n' ' ')"; }
has() { command -v "$1" >/dev/null; }

fact system "$(. /etc/os-release && echo "$VERSION_ID")"
fact restart_needed "$([ -e /run/reboot-required ] && echo yes || echo no)"
fact automatic_updates "$(apt-config dump APT::Periodic::Unattended-Upgrade 2>/dev/null | sed -n 's/.*"\(.*\)";/\1/p')"
fact update_timer "$(systemctl is-active apt-daily-upgrade.timer 2>/dev/null)"
# From the package lists already on the server; reading them again would change it.
if updates=$(apt-get -s -o Debug::NoLocking=1 dist-upgrade 2>/dev/null); then
    fact security_updates "$(grep -c '^Inst .*-security' <<<"$updates")"
    fact lists_age_days "$(($(($(date +%s) - $(stat -c %Y /var/lib/apt/lists)))/ 86400))"
fi
# It stays "synchronised" for a while after synchronising is turned off, so both count.
fact clock_synced "$(timedatectl show -p NTP -p NTPSynchronized 2>/dev/null | sort)"

if settings=$(sshd -T 2>/dev/null); then
    for name in passwordauthentication kbdinteractiveauthentication permitrootlogin permitemptypasswords; do
        fact "ssh_$name" "$(awk -v n="$name" '$1 == n { print $2 }' <<<"$settings")"
    done
    fact ssh_ports "$(awk '$1 == "port" { print $2 }' <<<"$settings")"
    fact ssh_match_blocks "$(cat /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null | grep -ciE '^\s*match\s')"
fi
fact root_accounts "$(awk -F: '$3 == 0 { print $1 }' /etc/passwd)"
[ ! -r /etc/shadow ] || fact no_password_needed "$(awk -F: '$2 == "" { print $1 } END { print "." }' /etc/shadow)"

if has ufw; then fact firewall "$(ufw status verbose | sed -n 's/^Status: //p; s/^Default: \([a-z]*\) (incoming).*/\1/p')"; else fact firewall missing; fi
if ports=$(ss -Hltn 2>/dev/null); then
    # Reachable addresses only: not loopback, and not one network card's private side.
    fact open_ports "$(awk '{ print $4 }' <<<"$ports" | grep -vE '^(127\.|\[::1\]|\[::ffff:127\.)' | sed 's/.*://' | sort -nu; echo .)"
fi

env=/etc/hemo/$app.env
if [ -r "$env" ]; then
    fact secrets_file "$(stat -c '%a %U' "$env")"
    fact secrets_folder "$(stat -c '%a %U' /etc/hemo)"
    fact observe_token_length "$(sed -n 's/^HEMO_OBSERVE_TOKEN="\(.*\)"$/\1/p' "$env" | awk '{ n = length($0) } END { print n + 0 }')"
fi
fact ssh_from_anywhere "$(has ufw && { ufw show added | grep -qE "^ufw (allow|limit) (OpenSSH|$(sshd -T 2>/dev/null | awk '$1 == "port" { print $2 }' | paste -sd'|'))(/tcp)?( |\$)" && echo yes || echo no; })"
fact audit_log "$(systemctl is-active auditd 2>/dev/null) $(auditctl -l 2>/dev/null | grep -c 'hemo')"
fact backup_destination "$(grep -q '^RESTIC_REPOSITORY=.' "/etc/hemo/$app.backup.conf" 2>/dev/null && grep -q '^RESTIC_PASSWORD=' "/etc/hemo/$app.backup.env" && echo set || echo none)"
fact restore_tested_hours "$([ -e "/var/backups/hemo/$app.tested" ] && echo $((($(date +%s) - $(stat -c %Y "/var/backups/hemo/$app.tested")) / 3600)) || echo never)"
fact release_tool "$(sha256sum /usr/local/sbin/hemo-release 2>/dev/null | cut -d' ' -f1)"
[ ! -e "/srv/$app" ] || fact writable_programs "$(find "/srv/$app" /usr/local/sbin/hemo-release \( -not -user root -o -perm /022 \) -not -type l 2>/dev/null | head -3; echo .)"

slot=$(cat "/srv/$app/active" 2>/dev/null)
sql() { :; }
if [ "$shared" = yes ]; then
    if [ -n "$slot" ]; then
        fact app_runs "$(docker inspect -f '{{.State.Status}}' "$slot" 2>/dev/null)"
        fact app_limits "$(docker inspect -f 'user={{.Config.User}} readonly={{.HostConfig.ReadonlyRootfs}} privileged={{.HostConfig.Privileged}} drop={{.HostConfig.CapDrop}} security={{.HostConfig.SecurityOpt}}' "$slot" 2>/dev/null)"
    fi
    fact app_ports "$(docker inspect -f '{{range $p, $b := .HostConfig.PortBindings}}{{$p}} {{end}}.' "$slot" 2>/dev/null)"
    fact database_ports "$(docker inspect -f '{{range $p, $b := .HostConfig.PortBindings}}{{$p}} {{end}}.' "hemo-$app-db" 2>/dev/null)"
    # Whoever can use Docker's socket controls the server.
    fact docker_socket "$(docker ps -q 2>/dev/null | xargs -r docker inspect -f '{{$n := .Name}}{{range .Mounts}}{{if eq .Source "/var/run/docker.sock"}}{{$n}} {{end}}{{end}}' 2>/dev/null; echo .)"
    fact caddy_runs "$(docker inspect -f '{{.State.Status}}' "$caddy" 2>/dev/null)"
    sql() { docker exec -u postgres "hemo-$app-db" psql -XAtc "$1" 2>/dev/null; }
    timer=hemo-$app-backup.timer
else
    if [ -n "$slot" ]; then
        fact app_runs "$(systemctl is-active "$app@$slot")"
        fact app_programs "$(systemctl show "$app@$slot" -P NoExecPaths)."
        fact app_outbound "deny=$(systemctl show "$app@$slot" -P IPAddressDeny) allow=$(systemctl show "$app@$slot" -P IPAddressAllow)"
        fact app_limits "$(systemctl show "$app@$slot" -p User -p NoNewPrivileges -p ProtectSystem -p CapabilityBoundingSet -p MemoryDenyWriteExecute)"
    fi
    fact caddy_runs "$(systemctl is-active caddy)"
    fact database_listens "$(ss -Hltn 'sport = :5432' 2>/dev/null | awk '{ print $4 }')"
    sql() { runuser -u postgres -- psql -XAtc "$1" 2>/dev/null; }
    timer=$app-backup.timer
fi
fact database_role "$(sql "SELECT CASE WHEN rolsuper OR rolcreaterole OR rolbypassrls OR rolreplication THEN 'powerful' ELSE 'ordinary' END FROM pg_roles WHERE rolname IN ('$app', '$app-2') ORDER BY 1 DESC LIMIT 1")"
fact database_trust "$(sql "SELECT count(*) FROM pg_hba_file_rules WHERE auth_method = 'trust' AND type <> 'local' AND coalesce(address, '') NOT IN ('127.0.0.1', '::1')")"

fact backup_timer "$(systemctl is-active "$timer" 2>/dev/null)"
if [ -d /var/backups/hemo ]; then
    newest=$(ls -1 /var/backups/hemo/"$app"-*.dump 2>/dev/null | grep -v -- -before-restore | sort | tail -n 1)
    fact backup_age_hours "$([ -n "$newest" ] && echo $((($(date +%s) - $(stat -c %Y "$newest")) / 3600)) || echo none)"
    fact backups_folder "$(stat -c '%a %U' /var/backups/hemo)"
fi
fact finished yes
