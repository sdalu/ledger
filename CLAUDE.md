# ledger

The orchestration skill's ledger as a command: one SQLite journal, the
hooks that keep a session to it, and a local viewer.

## Where things are

- `README.md` -- how it works
- `docs/journal.md` -- why it is shaped so
- `HISTORY.md` -- what was tried
- `docs/guide.md` -- a first read
- `CHECKLIST.md` -- what closes a round

## Gate

Gate: `low-priority bin/gate-run.sh run` (`rake` calls it): the steps of
`.gate` on the git index, rubocop, the suite, and `test/browser_run.rb`
with `ONLY=chrome` and with `ONLY=firefox` when the staged change touches
`lib/ledger_viewer/`, `views/` or `public/`. A commit is
`bin/gate-run.sh run && bin/gate-run.sh require && git commit -F msg`.

Ruby style: the `ruby` skill (4-space indentation; its `rubocop.yml` is
the rule set, `Rakefile` layers `.rubocop.local.yml` on it).

## Traps

- **The real journal is never opened by a test or a trial**: the suite
  sandboxes `LEDGER_JOURNAL` (`test/test_helper.rb`), a migration is
  tried on a copy (`CHECKLIST.md`, Gates).
- **`rake gate:partial` is not the gate**: it runs only tests naming the
  changed files, in the working copy; the gate runs the index
  (`CHECKLIST.md`, Gates). Unstaged edits and untracked files are not in
  what it tests.
- **A commit needs a verdict.** `rake` runs `bin/gate-run.sh run` on the
  git index; in a Claude session the pre-commit check passes only a staged
  tree with a green verdict for this `.gate` and this environment, so
  changing the index after the gate voids it (`lib/ledger/gate_stamp.rb`).
  The commit is `bin/gate-run.sh run && bin/gate-run.sh require && git commit
  -F msg`.
- **Project relaxations never go in `.rubocop.yml`.** RuboCop would load
  it alone and drop the house rules (`.rubocop.local.yml`).
- **No private address or estate name in a tracked file**: they live in
  `config/app.local.rb` or the untracked `test/local.rb`
  (`test/tracked_files_test.rb`).
- **Gates never write a ledger**; the record hooks file what landed, through `bin/ledger` (`README.md`, At a glance).
