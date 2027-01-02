#!/bin/bash
# Sets up this machine as a server and deploys to it while it is under load. It changes the
# machine's firewall, SSH settings and packages, so it only runs in CI.
# Needs bin/hemo, Ubuntu 24.04, and a user that can use sudo.
# With `shared`, the machine already serves another site from Docker, which must not notice.
# With `hardened`, it uses that security profile.
set -euo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "check-deploy: only for CI, because it reconfigures the machine" >&2; exit 1; }
root="$(cd "$(dirname "$0")/.." && pwd)"
hemo="$root/bin/hemo"
shared= hardened=
case ${1:-} in shared) shared=yes ;; hardened) hardened=yes ;; esac
fail() { echo "check-deploy: $*" >&2; sudo journalctl -n 60 --no-pager >&2; exit 1; }

mkdir -p ~/.ssh
ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub >> ~/.ssh/authorized_keys
chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys
sudo systemctl start ssh

login=$(id -un) admin=hemo
in_database() { sudo -u postgres psql -Atc "$1" shop; }
neighbour() { :; }
if [ -n "$shared" ]; then
    login=root admin=root
    in_database() { sudo docker exec -u postgres hemo-shop-db psql -Atc "$1" shop; }
    # What must be the same afterwards: the other containers, SSH settings and packages.
    neighbour() { sudo docker inspect caddy client -f '{{.Id}} {{.State.StartedAt}}'; sudo sshd -T | sha256sum; dpkg -l | sha256sum; }
    sudo mkdir -p /root/.ssh /opt/proxy/sites
    sudo cp ~/.ssh/authorized_keys /root/.ssh/authorized_keys
    echo 'import sites/*.caddy' | sudo tee /opt/proxy/Caddyfile >/dev/null
    printf 'client.localhost {\n\treverse_proxy client:80\n}\n' | sudo tee /opt/proxy/sites/client.caddy >/dev/null
    sudo docker network create edge
    sudo docker run -q -d --name client --network edge caddy:2 caddy respond --listen :80 "client site"
    # On some of GitHub's machines port 443 is taken for a moment. Say by what, and wait.
    for _ in 1 2 3 4 5 6; do
        sudo docker run -q -d --name caddy --network edge -p 80:80 -p 443:443 -v /opt/proxy/Caddyfile:/etc/caddy/Caddyfile:ro \
            -v /opt/proxy/sites:/etc/caddy/sites:ro caddy:2 caddy run --config /etc/caddy/Caddyfile --adapter caddyfile && break
        sudo ss -tanp 'sport = :443 or sport = :80' >&2
        sudo docker rm -f caddy >/dev/null
        sleep 5
    done
    [ "$(sudo docker inspect -f '{{.State.Running}}' caddy)" = true ] || fail "the other site's Caddy didn't start"
fi

cd "$(mktemp -d)"
"$hemo" new shop
cd shop
blood pkg lock
"$hemo" generate scaffold Post title:str
"$hemo" generate scaffold Page title:str --html
"$hemo" generate controller Uploads
cat > app/controllers/uploads.blood <<'BLOOD'
namespace shop

@derive(http.Api)
pub service Uploads {
    @http.post(path: "/", body_plan: .Worker)
    @http.request(req)
    fn add(req: http.Request) -> hemo.File fails { hemo.Error }
    @http.get(path: "/{id}", body_plan: .Worker)
    fn show(id: i64) -> http.Response fails { hemo.Error }
    @http.get(path: "/crash/{at}", body_plan: .Worker)
    fn crash(at: u64) -> str
    @http.get(path: "/live", body_plan: .Worker)
    fn live() -> http.Response fails { hemo.Error }
    @http.post(path: "/changed", status: 204, body_plan: .Worker)
    fn changed() fails { hemo.Error }
}

pub layer Uploads.Live: Uploads needs { sql.Db, hemo.Storage, hemo.Secrets } {
    fn add(req: http.Request) -> hemo.File fails { hemo.Error } {
        let .Some(upload) = hemo.read_upload_form(req)?.file("file") else { fail .Invalid }
        hemo.save_file(upload)?
    }
    fn show(id: i64) -> http.Response fails { hemo.Error } { hemo.send_file(id)? }
    fn crash(at: u64) -> str {
        let few: Vec<u64> = [1, 2, 3]
        "${few[at]}"
    }
    fn live() -> http.Response fails { hemo.Error } { hemo.live(["uploads"])? }
    fn changed() fails { hemo.Error } { hemo.changed("uploads")? }
}
BLOOD
rm app/controllers/uploads_tests.blood
"$hemo" generate server production 127.0.0.1 shop.localhost
if [ -n "$shared" ]; then
    printf '[shared]\nuser = "root"\ncaddy = "caddy"\nnetwork = "edge"\nsites = "/opt/proxy/sites"\n' >> infra/production.toml
fi
if [ -n "$hardened" ]; then
    sed -i 's|^# destination = .*|destination = "local:/var/backups/restic"|' infra/production.toml
    printf '[security]\nprofile = "hardened"\nssh_from = "127.0.0.1/32"\nhost_key = "%s"\n' \
        "$(sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub | cut -d' ' -f2)" >> infra/production.toml
fi
before=$(neighbour)
# GitHub's own proxy sometimes holds port 443 for a moment, and Caddy needs it.
if [ -z "$shared" ]; then for _ in $(seq 24); do [ -n "$(sudo ss -Hltn 'sport = :443')" ] || break; sleep 5; done; fi
echo yes | "$hemo" setup production $([ -n "$shared" ] || echo "--as $login") || {
    sudo journalctl -u caddy -n 30 --no-pager >&2 || true
    sudo ss -tanp 'sport = :443 or sport = :80' >&2
    fail "setup failed"
}
"$hemo" setup production --check | tee ../again.log
grep -q 'changed=0 .*failed=0' ../again.log || fail "running setup again would change something"

if [ -n "$hardened" ]; then openssl rand -hex 24 | "$hemo" secrets set production RESTIC_PASSWORD --backup; fi

# The app's tests need a Postgres of their own.
if [ -n "$shared" ]; then sudo systemctl start postgresql; fi
sudo -u postgres psql -qc "CREATE ROLE ci LOGIN SUPERUSER PASSWORD 'ci'"
sudo -u postgres createdb ci_test
export TEST_DATABASE_URL="postgres://ci:ci@127.0.0.1:5432/ci_test?sslmode=disable"
git init -q && git add -A && git -c user.name=ci -c user.email=ci@localhost commit -qm one
"$hemo" deploy production

site() { curl -fsSk --resolve shop.localhost:443:127.0.0.1 "$@"; }
site https://shop.localhost/app.css | cmp - public/app.css || fail "public/ isn't served"
site -H "Origin: https://shop.localhost" -d title=Hi -o /dev/null -w '%{http_code} %{redirect_url}\n' https://shop.localhost/pages | grep '^303 https://shop.localhost/pages/1$' || fail "a form didn't work"
head -c 300000 /dev/urandom > ../upload
site -F "file=@../upload" https://shop.localhost/uploads; echo

python3 "$root/scripts/load.py" ${shared:+client.localhost} > ../load.log &
load=$!
python3 "$root/scripts/watch.py" > ../watch.log &
watch=$!
git -c user.name=ci -c user.email=ci@localhost commit -q --allow-empty -m two
"$hemo" deploy production
"$hemo" rollback production
# A new database password while requests run, and one that can't start changes nothing.
"$hemo" secrets rotate production DATABASE_URL
echo 0 | "$hemo" secrets set production HEMO_MAX_IN_FLIGHT
if "$hemo" secrets rotate production DATABASE_URL; then fail "a rotation worked although the app couldn't start"; fi
"$hemo" secrets undo production
"$hemo" secrets rotate production DATABASE_URL
in_database "SELECT string_agg(rolname, ' ') FROM pg_authid WHERE rolname LIKE 'shop%' AND rolpassword IS NOT NULL" | grep '^shop$' || fail "the old database password still works"
echo gone | "$hemo" secrets set production OLD_KEY
"$hemo" secrets revoke production OLD_KEY
if sudo grep -rq OLD_KEY= /etc/hemo; then fail "a revoked secret is still on the server"; fi
"$hemo" secrets history production | tee ../secrets.log
grep -q ' revoke *OLD_KEY ' ../secrets.log || fail "the revoke isn't in the history"
if grep -q gone ../secrets.log; then fail "the history shows a value"; fi
printf '#!/bin/sh\n[ "$1" = db ] || { echo "I am broken"; exit 1; }\n' > ../broken
if ssh -o UserKnownHostsFile=infra/.state/known_hosts "$admin@127.0.0.1" sudo hemo-release shop deploy \
    20990101000000-abcdef0 "$(sha256sum ../broken | cut -d' ' -f1)" "$(realpath ../broken)" > ../broken.log 2>&1; then fail "a broken release was accepted"; fi
# An archive can't bring a link to something else on the server.
mkdir -p ../evil/public && echo app > ../evil/app && ln -s /etc/shadow ../evil/public/shadow.txt
tar -cf ../evil.tar -C ../evil app public
if ssh -o UserKnownHostsFile=infra/.state/known_hosts "$admin@127.0.0.1" sudo hemo-release shop deploy \
    20990101000001-abcdef0 "$(sha256sum ../evil.tar | cut -d' ' -f1)" "$(realpath ../evil.tar)" > ../evil.log 2>&1; then fail "an archive with a link was accepted"; fi
grep -q "isn't a release" ../evil.log || fail "an archive with a link was refused for another reason"
# The hardened sandbox doesn't even start it, because it's a shell script.
[ -n "$hardened" ] || grep -q "I am broken" ../broken.log || fail "a broken release's output wasn't shown"
kill "$load" "$watch"
wait "$load" || { cat ../load.log; fail "requests were lost"; }
cat ../load.log
wait "$watch" || { cat ../watch.log; fail "open pages didn't survive the deploys"; }
cat ../watch.log
written=$(sed -n 's/^written //p' ../load.log)
[ "$(in_database 'SELECT count(*) FROM posts')" = "$written" ] || fail "writes were lost"

# A release that was built before is deployed as it is, and the server says so.
processor=x64; [ "$(uname -m)" = x86_64 ] || processor=arm64
"$hemo" build "$processor" | tee ../build.log
release=$(sed -n 's/^release  //p' ../build.log) sum=$(sed -n 's/^sha256   //p' ../build.log) built=infra/.state/releases
"$hemo" deploy production --release "$release"
"$hemo" status production | grep "^sha256  *$sum\$" || fail "the server runs something else than what was built"
site https://shop.localhost/posts >/dev/null || fail "the built release doesn't serve"
"$hemo" releases production | tee ../releases.log
tail -n 1 ../releases.log | grep "$release *deploy *${sum:0:12} " || fail "the deploy isn't in the history"
grep -q ' rollback ' ../releases.log || fail "the rollback isn't in the history"
# A file that changed is refused here, and by the server if this machine doesn't notice.
echo changed >> "$built/$release/$processor"
if "$hemo" deploy production --release "$release"; then fail "a changed release was deployed"; fi
sha256sum "$built/$release/$processor" | cut -d' ' -f1 > "$built/$release/$processor.sha256"
if "$hemo" deploy production --release "$release"; then fail "the server took another file for the same release"; fi
"$hemo" status production | grep "^sha256  *$sum\$" || fail "a refused release changed what is serving"

headers=$(site -H 'Accept-Encoding: gzip' -D - -o /dev/null https://shop.localhost/posts)
[[ ${headers,,} == *"content-encoding: gzip"* ]] || fail "pages aren't compressed"

# A browser asks for compression, which must not hold a change back.
site --compressed -N -m 4 https://shop.localhost/uploads/live > ../stream & sleep 2
site -X POST https://shop.localhost/uploads/changed
wait $! || true
grep -q 'changed' ../stream || fail "a compressed stream holds changes back"

"$hemo" backup run production
"$hemo" backup check production | tee ../backup.log
grep -q "^$written rows in posts" ../backup.log || fail "the backup is incomplete"

# Everything is well, and then the database isn't. The machine has to trust Caddy's own certificates first.
if [ -n "$shared" ]; then
    sudo docker cp caddy:/data/caddy/pki/authorities/local/root.crt /usr/local/share/ca-certificates/caddy.crt
else
    sudo cp /var/lib/caddy/.local/share/caddy/pki/authorities/local/root.crt /usr/local/share/ca-certificates/caddy.crt
fi
sudo update-ca-certificates >/dev/null
"$hemo" health production | tee ../health.log || true
for part in app database certificate backup site; do grep -q "^ok  *$part " ../health.log || fail "health says that the $part isn't well"; done
database=(systemctl X postgresql); [ -z "$shared" ] || database=(docker X hemo-shop-db)
sudo "${database[@]/X/stop}"
if "$hemo" health production > ../health.log; then fail "health didn't notice that the database stopped"; fi
sudo "${database[@]/X/start}"
grep '^PROBLEM  database ' ../health.log || fail "health noticed something else than the database"
for _ in $(seq 30); do in_database 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done

# What was deleted comes back, and what was replaced can come back too.
posts() { in_database 'SELECT count(*) FROM posts'; }
in_database "INSERT INTO posts (title) VALUES ('written after the backup')" >/dev/null
in_database "DELETE FROM posts WHERE title <> 'written after the backup'" >/dev/null
[ -z "$hardened" ] || sudo find /var/lib/hemo/shop -type f -delete
if echo no | "$hemo" backup restore production; then fail "a restore went on without being confirmed"; fi
[ "$(posts)" = 1 ] || fail "a restore that wasn't confirmed changed something"
echo production | "$hemo" backup restore production | tee ../restore.log
[ "$(posts)" = "$written" ] || fail "the restore didn't bring the posts back"
site https://shop.localhost/posts >/dev/null || fail "the app doesn't serve after a restore"
site -d '{"title":"new"}' -H 'content-type: application/json' https://shop.localhost/posts >/dev/null || fail "the app can't write after a restore"
site https://shop.localhost/uploads/1 | cmp - ../upload || fail "the uploaded file didn't come back"
replaced=$(sed -n 's/^the database it replaced is saved as //p' ../restore.log)
# A damaged backup leaves everything as it is.
newest=$(sudo ls /var/backups/hemo | grep -E '^shop-[0-9]{14}.dump$' | tail -n 1)
sudo sh -c "head -c 3000 /var/backups/hemo/$newest > /var/backups/hemo/shop-20200101000000.dump"
if echo production | "$hemo" backup restore production 20200101000000; then fail "a damaged backup was restored"; fi
[ "$(posts)" = $((written + 1)) ] || fail "a damaged backup changed something"
sudo rm /var/backups/hemo/shop-20200101000000.dump
echo production | "$hemo" backup restore production "$replaced"
[ "$(in_database 'SELECT title FROM posts')" = "written after the backup" ] || fail "the replaced database can't be restored"
"$hemo" backup list production | tee ../list.log
grep -q "^$replaced .*Z$" ../list.log || fail "the list doesn't say that a backup was proved"
[ "$(in_database "SELECT count(*) FROM pg_database WHERE datname LIKE 'shop_%'")" = 0 ] || fail "a restore left a database behind"
echo production | "$hemo" backup restore production
"$hemo" status production | tee ../status.log
serving=$(sed -n "s/^serving *//p" ../status.log)
sudo sh -c "grep -qszx 'HEMO_RELEASE=$serving' /proc/[0-9]*/environ" || fail "the app doesn't know its release"
sudo sh -c "grep -qszx 'MALLOC_MMAP_THRESHOLD_=1048576' \$(grep -lszx 'HEMO_RELEASE=$serving' /proc/[0-9]*/environ)" || fail "the app would keep the memory of password hashes"
if [ -z "$shared" ]; then
    sudo journalctl -o cat -t shop-127.0.0.2 -t shop-127.0.0.3 | grep '"hemo.request"' >/dev/null || fail "the app's log isn't in the journal"
    if sudo grep -q '"hemo.request"' /var/log/syslog; then fail "the app's log is also in syslog, which has no size limit"; fi
fi

# The machine CI lends out isn't a tidy server, so only what hemo looks after must pass.
"$hemo" audit production > ../audit.log || true
cat ../audit.log
expect="ssh.passwords ssh.keyboard ssh.root firewall database.private app.running app.sandbox app.programs app.tool secrets.file secrets.folder
    dashboard.password database.role database.trust web.running web.redirect backups.timer backups.recent backups.folder"
[ -z "$shared" ] || expect="database.private app.private app.running app.sandbox app.programs app.tool secrets.file secrets.folder
    dashboard.password database.role database.trust web.running web.redirect backups.timer backups.recent backups.folder"
[ -z "$hardened" ] || expect="$expect hardened.ssh hardened.programs hardened.outbound hardened.record hardened.offsite hardened.restore"
passed=$(sed -n '/^Passed:/,/^Not checked:/p' ../audit.log)
for id in $expect; do [[ $passed == *"[$id]"* ]] || fail "the audit doesn't pass $id"; done
sudo chmod 644 /etc/hemo/shop.env
"$hemo" audit production > ../audit.log || true
sudo chmod 600 /etc/hemo/shop.env
passed=$(sed -n '/^Passed:/,/^Not checked:/p' ../audit.log)
[[ $passed != *"[secrets.file]"* ]] || fail "the audit missed a readable secrets file"

# Two releases later the upload is still there.
site https://shop.localhost/uploads/1 | cmp - ../upload || fail "the uploaded file was lost"

# A crash becomes an issue that names the function and the line. The timer's minute is skipped.
site https://shop.localhost/uploads/crash/7 && fail "the app didn't crash"
unit=shop-crashes; [ -z "$shared" ] || unit=hemo-shop-crashes
systemctl is-active -q "$unit.timer" || fail "nothing looks for crashes"
sudo systemctl start "$unit.service"
for _ in $(seq 40); do crash=$(in_database "SELECT title FROM hemo_issues WHERE title LIKE 'crashed:%'"); [ -z "$crash" ] || break; sleep 1; done
echo "$crash"
[[ $crash == *bounds_check*"uploads.blood:"*"index 7 out of bounds for len 3" ]] || fail "the crash wasn't reported"
sudo systemctl start "$unit.service"
[ "$(in_database "SELECT count(*) FROM hemo_crashes")" = 0 ] || fail "the crash was found twice"
[ "$(neighbour)" = "$before" ] || fail "setup or a deploy changed something that isn't the app's"
echo "deploy: ok"
