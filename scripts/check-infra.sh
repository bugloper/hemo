#!/bin/sh
# Creates, changes and destroys a server with `hemo infra`, against a stand-in for DigitalOcean.
# Needs bin/hemo, OpenTofu and Python. Nothing here reaches an account.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
work=$(mktemp -d)
python3 "$root/scripts/fake-digitalocean.py" 8976 &
api=$!
trap 'kill $api; rm -rf "$work"' EXIT
export DIGITALOCEAN_TOKEN=test-token DIGITALOCEAN_API_URL=http://127.0.0.1:8976 TF_VAR_state_passphrase=only-for-this-check

(cd "$root/providers/digitalocean" && export TF_DATA_DIR="$work/tofu" && tofu fmt -check -recursive && tofu init -input=false -lockfile=readonly >/dev/null && tofu validate && tofu test) >"$work/provider.log" 2>&1 &
provider=$!

cd "$work"
mkdir .ssh app
ssh-keygen -q -t ed25519 -N "" -f .ssh/key
cd app
printf 'Package {\n    name: "shop"\n}\n' > package.blood
hemo() { "$root/bin/hemo" "$@"; }
count() { curl -fsS http://127.0.0.1:8976/all | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))'; }
fail() { echo "check-infra: $1" >&2; exit 1; }

hemo generate server production --cloud digitalocean shop.example.com
file=infra/production.toml
if hemo infra plan production; then fail "a file without ssh_from was accepted"; fi
sed -i.bak -e 's|ssh_from = ""|ssh_from = "198.51.100.7/32"|' -e "s|~/.ssh/id_ed25519.pub|$work/.ssh/key.pub|" -e 's|# dns_zone|dns_zone|' "$file"
if hemo status production; then fail "a command ran without a server"; fi

code=0; hemo infra plan production || code=$?
[ "$code" = 2 ] || fail "the first plan exited with $code"
if echo no | hemo infra apply production; then fail "a wrong word was accepted"; fi
[ "$(count)" = 0 ] || fail "something was created before it was approved"
echo production | hemo infra apply production
[ "$(count)" = 4 ] || fail "expected a key, a server, a firewall and a DNS record"
grep -q '^host = "203.0.113.10"$' "$file" || fail "the address wasn't written"
hemo infra plan production || fail "a second plan wants changes"

grep -rq "only-for-this-check\|test-token\|203.0.113.10" infra/.state && fail "the state isn't encrypted"
if TF_VAR_state_passphrase=another-passphrase "$root/bin/hemo" infra plan production; then fail "a wrong passphrase was accepted"; fi

# Moving the server would delete it, so only destroy may do that.
sed -i.bak 's/"sgp1"/"fra1"/' "$file"
if echo production | hemo infra apply production >refused.log 2>&1; then fail "a change that deletes the server was accepted"; fi
grep -q "prevent_destroy" refused.log || { cat refused.log; fail "it was refused for another reason"; }
[ "$(count)" = 4 ] || fail "a refused change did something"
sed -i.bak -e 's/"fra1"/"sgp1"/' -e 's|198.51.100.7/32|198.51.100.8/32|' "$file"
echo production | hemo infra apply production
curl -fsS http://127.0.0.1:8976/all | grep -q '198.51.100.8/32' || fail "the firewall wasn't changed"

if echo yes | hemo infra destroy production; then fail "destroy accepted a wrong word"; fi
[ "$(count)" = 4 ] || fail "a refused destroy did something"
echo production | hemo infra destroy production
[ "$(count)" = 0 ] || fail "destroy left something behind"
grep -q '^host = ""$' "$file" || fail "the old address is still in the file"
wait $provider || { cat "$work/provider.log"; fail "the provider folder's own tests failed"; }
echo "infra: ok"
