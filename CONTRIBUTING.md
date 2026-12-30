# Contributing

```sh
blood check --all-errors    # every definition
blood test                  # every test
```

Run both. `blood test` compiles only what tests reach, so it can pass while other code is broken.

- `hemo/` is the framework, `cli/` the `hemo` command. The files that `hemo new` writes are in `cli/templates.blood`.
- **Never guess Blood syntax or APIs.** Look them up in `~/.blood/toolchains/v0.0.28/share/skill/std.sig` and `pkg.sig`, and prove unusual ideas in a small program first.
- After changing a template or a public function, generate an app and a controller outside this checkout, then run `blood check` and `hemo test` in it. The repository's own tests don't compile the templates.
- For server changes, also run a built app: fill the workers, send SIGTERM, and confirm that every open request finishes.
- Claims about speed need a measurement against plain `http`.
- Update the status table in `ROADMAP.md`. A feature without an automated test is not "Tested".
- Record choices that are expensive to reverse in `DESIGN_DECISIONS.md`.
