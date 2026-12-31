#!/bin/bash
# Sets up this machine as a server and deploys to it while it is under load. It changes the
# machine's firewall, SSH settings and packages, so it only runs in CI.
# Needs bin/hemo, Ubuntu 24.04, and a user that can use sudo.
set -euo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "check-deploy: only for CI, because it reconfigures the machine" >&2; exit 1; }
root="$(cd "$(dirname "$0")/.." && pwd)"
hemo="$root/bin/hemo"
fail() { echo "check-deploy: $*" >&2; sudo journalctl -n 60 --no-pager >&2; exit 1; }

mkdir -p ~/.ssh
ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub >> ~/.ssh/authorized_keys
chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys
sudo systemctl start ssh

cd "$(mktemp -d)"
"$hemo" new shop
cd shop
blood pkg lock
"$hemo" generate scaffold Post title:str
"$hemo" generate server production 127.0.0.1 shop.localhost
echo yes | "$hemo" setup production --as "$(id -un)"
"$hemo" setup production --check | tee ../again.log
grep -q 'changed=0 .*failed=0' ../again.log || fail "running setup again would change something"

sudo -u postgres psql -qc "CREATE ROLE ci LOGIN SUPERUSER PASSWORD 'ci'"
sudo -u postgres createdb ci_test
export TEST_DATABASE_URL="postgres://ci:ci@127.0.0.1:5432/ci_test?sslmode=disable"
git init -q && git add -A && git -c user.name=ci -c user.email=ci@localhost commit -qm one
"$hemo" deploy production

python3 "$root/scripts/load.py" 40 > ../load.log &
load=$!
git -c user.name=ci -c user.email=ci@localhost commit -q --allow-empty -m two
"$hemo" deploy production
"$hemo" rollback production
printf '#!/bin/sh\n[ "$1" = db ] || { echo "I am broken"; exit 1; }\n' > ../broken
if ssh -o UserKnownHostsFile=infra/.state/known_hosts hemo@127.0.0.1 sudo hemo-release shop deploy \
    20990101000000-abcdef0 "$(sha256sum ../broken | cut -d' ' -f1)" "$(realpath ../broken)" > ../broken.log 2>&1; then fail "a broken release was accepted"; fi
grep -q "I am broken" ../broken.log || fail "a broken release's output wasn't shown"
wait "$load" || { cat ../load.log; fail "requests were lost"; }
cat ../load.log
written=$(sed -n 's/^written //p' ../load.log)
[ "$(sudo -u postgres psql -Atc 'SELECT count(*) FROM posts' shop)" = "$written" ] || fail "writes were lost"

"$hemo" backup run production
"$hemo" backup check production | tee ../backup.log
grep -q "^$written rows in posts" ../backup.log || fail "the backup is incomplete"
"$hemo" status production
echo "deploy: ok"
