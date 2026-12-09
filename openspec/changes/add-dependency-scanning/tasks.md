# Tasks

## 1. Red tests

The owner opens the test guard before this group and closes it before group 2. Never create or remove `tmp/allow-test-edits`, never commit, and never answer a prompt on the owner's behalf. This change has no domain, adapter or publisher snapshot specs; the red tests are tooling and workflow specs. Every new example carries `requirement:` and `scenario:` slugs from `specs/dependency-scanning/spec.md`. Copy greeter-acceptance's files (`~/code/greeterhq/greeter-acceptance`, read-only) and do not write a SHA or tag comment by hand.

- [x] 1.0 Recorded baseline (seed 13273): `223 examples, 1 failure`, the failure being `rspec ./spec/coverage_of_self_spec.rb:91` with the 9 new scenarios missing. Before any test is written, run `bundle exec rspec` on the current tree and record its summary line here. Verify: the line is recorded. The expected baseline is `223 examples, 1 failure`. The failure is "every greeter-docs scenario has exactly one tagged example" in `spec/coverage_of_self_spec.rb`, because this change's delta adds 9 scenarios with no tagged example. It goes green in 1.7, once the red examples carry the 9 tags. Any other failure is reported to the owner before going on.
- [x] 1.1 Copy `spec/fixtures/advisory/` (rack 2.0.7 `Gemfile.lock`, `db/gems/rack/CVE-2019-16782.yml`) and `spec/fixtures/action_pins/` (`tag_only.yml`, `sha_without_comment.yml`, `short_sha.yml`, `major_tag.yml`) from greeter-acceptance unchanged. Verify: `diff -r` against greeter-acceptance's two fixture directories is empty, and no fixture name ends in `_spec.rb`.
- [x] 1.2 Copy `spec/security/advisory_scan_spec.rb` for "Advisory in the lockfile fails and is named". Verify: `bundle exec rspec spec/security/advisory_scan_spec.rb` fails with an expectation failure (output lacks `Name: rack` because `bundle-audit` is not in the bundle yet), not a `NameError` or syntax error.
- [x] 1.3 Copy `spec/bin/check_action_pins_spec.rb` with three examples for "Tag-only action fails the pin check", "SHA without an exact tag comment fails the pin check" and "A major tag comment is not accepted". Verify: all three fail with expectation failures (the script does not exist, so its output lacks the file, line and action).
- [x] 1.4 Write `spec/workflows/security_ci_spec.rb` from greeter-acceptance's, adapted as in design.md D8. It reads `docs.yml` with a `DOCS_WORKFLOW` override and has three examples: "Security Test job audits the committed lockfile with no bypass", "Workflows in this repo pin every action" (expects `.github/workflows/docs.yml` in the file list) and "Security Test job runs the pin check and pinact" (the `security` job; pin check, setup-go, install, `$GITHUB_PATH`, pinact in order). Verify: all three fail with expectation failures: no job named "Security Test", the pin-check output is not empty, and there is no pin-check or setup-go step.
- [x] 1.5 Copy `spec/workflows/dependabot_config_spec.rb` with two examples for "Both ecosystems update weekly" and "Minor and patch updates are grouped and labelled". Verify: both fail with ".github/dependabot.yml is missing".
- [x] 1.6 In `spec/workflows/docs_workflow_spec.rb`, change both deploy examples: "Deploy job is declared" (line 110) and "A pull request with an uncovered requirement fails before merge" (line 127) expect `deploy['needs']` to eq `%w[build security]`. Keep their tags, and update the `it` text to say "needs build and security". Leave the 40-hex pin example (about line 163) unchanged. Verify: both fail with `expected: ["build", "security"] got: "build"`.
- [x] 1.7 Run `bundle exec rspec` and `bundle exec rubocop`, and keep both outputs for the PR. Verify: the summary is `232 examples, 11 failures` (the baseline's 223 plus 9 new examples). The 11 failures are the new or changed examples: 1.2: 1, 1.3: 3, 1.4: 3, 1.5: 2, 1.6: 2. Each fails for the reason given above. The self-coverage example, red at the baseline, is green because the red examples carry the 9 tags. If the count differs, stop and report why. The rest of the suite, including the 40-hex pin example, passes. RuboCop's only offences are `RSpec/DescribeClass` on the four new spec files, which group 4 excludes.
- [ ] 1.8 Hand the red tests to the owner to commit, and ask the owner to close the guard. Verify: the self-coverage example reports no missing, repeated or unknown `requirement:`/`scenario:` pair.

## 2. Gemfile and advisory scan

The guard is closed from here. Do not edit `spec/`.

- [x] 2.1 Add `gem 'bundler-audit', '~> 0.9', require: false, groups: %i[development test]` (latest is 0.9.3) to the Gemfile (design.md D9) and run `bundle install`. Verify: `git diff Gemfile.lock` adds only `bundler-audit` (and `thor` if not already locked), with checksums, from `https://rubygems.org/`. The advisory example and "resolves gems from a single rubygems.org source" pass. `bundle exec bundle-audit check --update` exits 0. If it reports an advisory, stop and report it; do not add `--ignore` or `.bundler-audit.yml`.
- [x] 2.2 Mutation proof for the advisory example. Copy `spec/fixtures/advisory` to a temporary directory outside the repo, change the locked rack to `2.0.8` in the copy, and run `ADVISORY_FIXTURE=<copy> bundle exec rspec spec/security/advisory_scan_spec.rb`. Verify: it fails because bundle-audit exits 0 and prints no `CVE-2019-16782`. `git status --short spec/` is empty, and the example is green again without the variable. Keep the output for the PR.

## 3. Pin check script

- [x] 3.1 Copy `bin/check-action-pins` from greeter-acceptance, executable, with no `MAJOR_ONLY` exemption (design.md D4). Only its header comment changes, to name this repo. Verify: the three examples from 1.3 pass, `bin/check-action-pins` with no arguments exits 2, and `diff` against greeter-acceptance's copy shows only comment lines.
- [x] 3.2 Run `bin/check-action-pins .github/workflows/*.yml` on the current `docs.yml`, before group 4. Verify: it exits 0 with no output, because every existing `uses:` is already pinned.

## 4. Security Test job, deploy and Dependabot

- [x] 4.1 Add the `security` job to `.github/workflows/docs.yml` as in design.md D1. Write the new `uses:` by tag (`actions/checkout@v7`, `ruby/setup-ruby@v1`, `actions/setup-go@v6`) and leave pinning to the owner (group 5). Add a short comment above the job saying what it does. Verify: "Security Test job audits the committed lockfile with no bypass" and "Security Test job runs the pin check and pinact" pass. "Workflows in this repo pin every action" and the existing "pins every action to a full commit SHA" are now red on the three tag-only lines, which is expected until group 5.
- [x] 4.2 Change `deploy` to `needs: [build, security]` (design.md D2). Verify: both deploy examples from 1.6 pass.
- [x] 4.3 Add `.github/dependabot.yml` (design.md D6). Verify: both examples from 1.5 pass.
- [x] 4.4 Add the four new spec files to the `RSpec/DescribeClass` exclusions in `.rubocop.yml`. Verify: `bundle exec rubocop` reports no offences, including on `bin/check-action-pins`.
- [x] 4.5 Mutation proofs for the green-on-arrival clauses of the job examples. On temporary copies of `docs.yml` outside the repo, make one change per copy and run `DOCS_WORKFLOW=<copy> bundle exec rspec spec/workflows/security_ci_spec.rb`. The changes are: `--ignore` in the audit step, `continue-on-error: true` on the job, `continue-on-error` on a step, an `if:` on the job, `needs: build`, a `${{` in a `run:`, a `secrets.` reference in a step `env`, `permissions: {contents: write}`, `persist-credentials: true`, and the pin-check step moved after pinact. In a throwaway clone, also stage a `.bundler-audit.yml` and run the job example there. Verify: each mutation fails the matching example, and the real `docs.yml` still passes. Keep the output for the PR.

## 5. Pin the actions (owner runs pinact)

- [ ] 5.1 Ask the owner to run the `pinact` task over `.github/workflows/`. Do not run it, and do not write a SHA or tag comment by hand. Verify: `git diff .github/workflows/docs.yml` shows the three new `uses:` lines as 40-character SHAs with `# vX.Y.Z` comments, and no other `uses:` line changed. Keep the owner's pinact output for the PR.
- [x] 5.2 Run `bin/check-action-pins .github/workflows/*.yml` and `bundle exec rspec spec/workflows`. Verify: the script exits 0 with no output, and "Workflows in this repo pin every action" and "pins every action to a full commit SHA" pass. Any remaining line goes back to the owner, not into a hand edit.

## 6. Verify and docs

- [x] 6.1 Run `bundle exec rspec` and `bundle exec rubocop`. Verify: `232 examples, 0 failures` and no offences. The 11 red examples from 1.7 are green.
- [ ] 6.2 Run `bin/fetch-sources` (with a `GH_TOKEN` that can read the four producer repos), `bin/build-docs` and `lychee --offline --no-progress _site`. Verify: all three exit 0 and `_site/` builds as before.
- [ ] 6.3 Ask the owner to run `pinact run --fix=false --no-api`, and run `bundle exec bundle-audit check --update`, before pushing. Verify: both exit 0.
- [x] 6.4 Check `git ls-files Gemfile.lock .bundler-audit.yml` and `git diff --stat .talismanrc`. Verify: `Gemfile.lock` is tracked, `.bundler-audit.yml` is not, and `.talismanrc` is unchanged.
- [x] 6.5 Run `openspec validate add-dependency-scanning --strict --no-interactive` and `openspec validate --all --strict --no-interactive`. Verify: both pass.
- [ ] 6.6 Write the PR description. It must contain: the red output from 1.7 (with the baseline line from 1.0), the mutation proofs from 2.2 and 4.5, the pinact result from 5.1 and 6.3, and the URLs of the first green CI runs (pull_request and push to main, plus the first schedule run once it happens). Verify: the description contains all four items.
- [ ] 6.7 After merge, find the first Dependabot pull request (label `dependencies`) and its `docs` run. Verify: its `build` job passed (the token step minted a token with the Dependabot `DOCS_READER_APP_PRIVATE_KEY`, the fetch read `DOCS_READER_APP_CLIENT_ID` and `PACT_BROKER_BASE_URL`, and contracts were `not_fetched`), and its Security Test job passed. Record the PR and run URLs in the PR description. If `build` fails, stop and report the failing step to the owner; do not change `bin/fetch-sources` or the token step in this change.

## Workflow follow-up

- The owner commits the red tests, the implementation and the pinact result, and opens the PR.
- Archive the change after 6.6 and 6.7 are recorded.
