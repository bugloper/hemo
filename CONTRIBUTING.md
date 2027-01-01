# Contributing

```sh
export TEST_DATABASE_URL=postgres://USER@127.0.0.1:5432/hemo_test?sslmode=disable   # an empty database
blood check --all-errors    # every definition
blood test                  # every test
```

Run both, one after the other: two `blood` commands in the same project cancel each other. `blood test` compiles only what tests reach, so it can pass while other code is broken.

- `hemo/` is the framework, `cli/` the `hemo` command. The files that `hemo new` writes are in `cli/templates.blood`.
- **Never guess Blood syntax or APIs.** Look them up in `~/.blood/toolchains/v0.0.28/share/skill/std.sig` and `pkg.sig`, and prove unusual ideas in a small program first.
- After changing a template or a public function, build `bin/hemo` and run `scripts/check-generated-app.sh`. It creates and drops two databases named `hemo_smoke_*`. The repository's own tests don't compile the templates.
- For server changes, also run a built app: fill the workers, send SIGTERM, and confirm that every open request finishes.
- Claims about speed need a measurement against plain `http`.
- Update the status table in `ROADMAP.md`. A feature without an automated test is not "Tested".
- Record choices that are expensive to reverse in `DESIGN_DECISIONS.md`.

## Releasing

1. Set the version in `cli/main.blood`, `cli/package.blood`, `hemo/package.blood`, `hemo/export.blood` (twice) and the two `git` commands in `README.md`.
2. Give the version a heading in `CHANGELOG.md`, with what an existing app must do.
3. When CI has passed on `main`, tag that commit `vX.Y.Z` and publish the release with the changelog's text.
