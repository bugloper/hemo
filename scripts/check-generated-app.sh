#!/bin/sh
# Generates an app outside this checkout, tests it, serves a release build and stops it.
# With `export`, it also starts `hemo observe` and looks for the app's requests there (needs Docker).
# Needs bin/hemo, and TEST_DATABASE_URL for a server where it may create and drop databases.
set -eu
hemo="$(cd "$(dirname "$0")/.." && pwd)/bin/hemo"
work=$(mktemp -d)
server=
# PORT keeps clear of an app already running on 3000.
export PORT=3210 DATABASE_URL="${TEST_DATABASE_URL%/*}/hemo_smoke_development?sslmode=disable"
export TEST_DATABASE_URL="${TEST_DATABASE_URL%/*}/hemo_smoke_test?sslmode=disable"
app="$work/smoke"
cleanup() {
    if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; fi
    if [ -d "$app" ]; then (cd "$app" && "$hemo" db drop) || true; fi
    rm -rf "$work"
}
trap cleanup EXIT

"$hemo" new "$app"
cd "$app"
blood pkg lock
"$hemo" generate scaffold Post title:str 'body:str?'
"$hemo" generate scaffold Book title:str 'pages:i64?' 'rating:f64?' done:bool 'lent:bool?' --html
"$hemo" generate scaffold Note book:references text:str --html
echo "User-agent: *" > public/robots.txt
"$hemo" generate auth
"$hemo" generate mail Welcome
cat > app/models/note_tests.blood <<'BLOOD'
namespace smoke

test "a note's book, and a book's notes" {
    provide { hemo.TestPlatform } {
        let url = hemo.test_url()?
        provide { hemo.TestDatabase(url, migrations()), hemo.Db } {
            let book = hemo.create<Book, BookInput>(BookInput { title: "Dune", pages: .None, rating: .None, done: false, lent: .None })?
            let note = hemo.create<Note, NoteInput>(NoteInput { book_id: book.id, text: "sand" })?
            assert note.book()?.title == "Dune" && book.notes().count()? == 1
            hemo.deliver(welcome_mail("a@example.com"))?
        }
    }
}
BLOOD
# GNU and BSD sed disagree about -i.
sed 's|fn limits() -> Vec<hemo.Limit> { \[\] }|fn limits() -> Vec<hemo.Limit> { [hemo.Limit { route: "GET /", most: 20, seconds: 60 }] }|' app/app.blood > ../app.blood
mv ../app.blood app/app.blood
blood check --all-errors
# An app with an older hemo gets this one back.
git init -q . && echo "// older" >> vendor/hemo/app.blood && echo "// gone" > vendor/hemo/gone.blood
git add -A && git -c user.name=ci -c user.email=ci@example.com commit -qm "an older hemo"
"$hemo" update
[ ! -e vendor/hemo/gone.blood ] && cmp vendor/hemo/app.blood "$(dirname "$hemo")/../hemo/app.blood"
"$hemo" db create
"$hemo" db migrate
"$hemo" test
"$hemo" openapi
blood build --release -o bin/smoke

HEMO_CORS_ORIGINS=https://friend.example ./bin/smoke >server.log 2>&1 &
server=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do
    if curl -fs "http://127.0.0.1:$PORT/ready" >/dev/null; then break; fi
    sleep 1
done
curl -fsS "http://127.0.0.1:$PORT/ready"; echo
curl -fsS -H 'content-type: application/json' -d '{"title":"Hi","body":null}' "http://127.0.0.1:$PORT/posts"; echo
curl -fsS "http://127.0.0.1:$PORT/app.css" | cmp - public/app.css
curl -fsS "http://127.0.0.1:$PORT/robots.txt" | cmp - public/robots.txt
curl -sS -d title= "http://127.0.0.1:$PORT/books" | grep -q "id=\"title-error\""
curl -fsSL -c jar -b jar -d title=Dune "http://127.0.0.1:$PORT/books" | grep -q "The book was created."
curl -fsS -o /dev/null -c cookies -H 'content-type: application/json' -d '{"email":"a@example.com","password":"a long password"}' "http://127.0.0.1:$PORT/account"
curl -fsS -b cookies "http://127.0.0.1:$PORT/account"; echo
sleep 3
# A job worker "sent" the verification email. In development that means the log, link included.
link=$(grep -o '/account/verify?token=[0-9a-f]*' server.log | head -1)
curl -fsS "http://127.0.0.1:$PORT$link" | grep -q '<form method="post">'
curl -fsS -X POST "http://127.0.0.1:$PORT$link"; echo
curl -fsS -b cookies "http://127.0.0.1:$PORT/account" | grep -q '"verified":true'
curl -fsS "http://127.0.0.1:$PORT/hemo" | grep -q "POST /account"
curl -fsS "http://127.0.0.1:$PORT/hemo/logo.svg" | cmp - "$(dirname "$hemo")/../docs/assets/hemo.svg"
curl -fsS "http://127.0.0.1:$PORT/metrics" | grep -q '^hemo_queries_total{method="POST",route="/posts"} 1$'
python3 "$(dirname "$hemo")/../scripts/check-api.py" openapi.json "http://127.0.0.1:$PORT"
kill -TERM "$server"
wait "$server" || { cat server.log; exit 1; }
server=
if [ "${1:-}" = export ]; then
    "$hemo" observe
    "$hemo" db rollback
    python3 "$(dirname "$hemo")/../scripts/check-export.py" ./bin/smoke
fi
echo "generated app: ok"
