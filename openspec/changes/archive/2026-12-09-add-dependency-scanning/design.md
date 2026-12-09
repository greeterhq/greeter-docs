# Design

## Context

See proposal.md, Why. greeter-acceptance holds the reference this change reuses read-only: `openspec/specs/dependency-scanning/spec.md`, `bin/check-action-pins`, `.github/dependabot.yml`, the `security` job and pinact steps in its `ci.yml`, four specs and their fixtures (archived change `2026-12-08-add-dependency-scanning`, merge commit 3c2622d).

Current state of greeter-docs:

- `.github/workflows/docs.yml` is the only workflow. It has jobs `build` and `deploy`. Top-level `permissions: {}`, `env: BUNDLE_FROZEN: "true"`, and `concurrency: {group: pages, cancel-in-progress: false}`. It runs on push to `main`, `pull_request`, `repository_dispatch` (`docs-refresh`), daily `schedule` and `workflow_dispatch`. Its `on:` key is bare, so Psych parses it as `true`.
- Every `uses:` in `docs.yml` is already pinned to a 40-character SHA with a `# vX.Y.Z` comment. `spec/workflows/docs_workflow_spec.rb` already asserts a 40-hex pin on every step of every job ("pins every action to a full commit SHA", about line 163).
- `deploy` has `needs: build`. Two examples assert that, at lines 110 ("Deploy job is declared") and 127 ("A pull request with an uncovered requirement fails before merge") of `docs_workflow_spec.rb`.
- The Gemfile has one source and three gems, each declared with `groups: %i[development test]`; there is no group block. `Gemfile.lock` is tracked, has `CHECKSUMS` (31 `sha256` lines) and `BUNDLED WITH 4.0.22`. Nothing audits it. `.bundler-audit.yml` does not exist.
- `spec/coverage_of_self_spec.rb` expects exactly one tagged example per scenario in the main specs with each in-flight change applied. While this change's delta exists and its examples do not, that example fails.
- `.rspec` requires `spec_helper`. Specs use `SpecHelpers::ROOT`. `.rubocop.yml` excludes `spec/fixtures/**/*` and lists string-described spec files under `RSpec/DescribeClass`.

## Goals / Non-Goals

**Goals:**
- Match greeter-acceptance's observable behaviour: advisory failure with no bypass, SHA pins with exact tag comments enforced in CI, pinact, weekly grouped Dependabot.
- Keep a failed scan from publishing the site.
- Keep each scenario mapped to exactly one tagged RSpec example.

**Non-Goals:**
- See proposal.md, Non-goals. In particular, no change to fetch behaviour or to the token step.

## Decisions

### D1. Security Test job

Key `security`, `name: Security Test`, `runs-on: ubuntu-latest`, `permissions: {contents: read}`, no `needs`, no `if`, no `continue-on-error`, no `secrets.` reference. Steps, in order:

1. `actions/checkout` with `persist-credentials: false`.
2. `ruby/setup-ruby` with `ruby-version: "3.3"` and `bundler-cache: true`, as in `build`.
3. `bundle exec bundle-audit check --update`.
4. `bin/check-action-pins .github/workflows/*.yml`.
5. `actions/setup-go@v6` with `go-version: stable`.
6. `go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2` and `echo "$(go env GOPATH)/bin" >> "$GITHUB_PATH"`.
7. `pinact run --fix=false --no-api`.

`--update` pulls ruby-advisory-db first, so a new advisory fails the daily scheduled run with no change to the repo. There is no `--ignore` and no `${{` in any `run:`. The top-level `BUNDLE_FROZEN` applies, so the job never rewrites the lockfile.

greeter-acceptance runs pinact in its `lint` job. greeter-docs has no lint job (RuboCop is a step in `build`), and `build` holds the App token and broker secrets. The pin check and pinact go in `security`, which holds no secret, so they run without credentials in reach.

Alternative: put pinact in `build`. Rejected: it would run a freshly installed Go binary in the job that holds the App token and the broker token.

### D2. deploy needs build and security

`deploy.needs` becomes `[build, security]`. An advisory or an unpinned action then stops the daily, refresh and main publishes, and the last good site stays live. Fixing it means bumping the gem or re-pinning, never a bypass. This modifies "The deploy job publishes to GitHub Pages except for pull requests" (delta `specs/docs-deployment/spec.md`).

Alternative: leave `deploy` on `build` only and rely on the red check. Rejected by the owner: the site could then publish with a known advisory in the build. The owner accepts that a new advisory stops scheduled and refresh publishes until the gem is bumped (Risks).

### D3. Advisory fixture proof (fixture provenance)

Copy greeter-acceptance's `spec/fixtures/advisory/` unchanged. Its `Gemfile.lock` pins rack 2.0.7 (`BUNDLED WITH 2.5.23`). `db/gems/rack/CVE-2019-16782.yml` is copied unchanged from rubysec/ruby-advisory-db (GHSA-hrqr-hxpp-chr3), with patched versions `~> 1.6.12` and `>= 2.0.8` and no unaffected versions. 2.0.7 is in neither range, so the advisory applies. The fixture came to greeter-acceptance from greeter-http; greeter-acceptance's merge commit is 3c2622d.

`spec/security/advisory_scan_spec.rb` runs the real `bundle exec bundle-audit check <fixture> --gemfile-lock Gemfile.lock --database <fixture>/db`. With no `--update` and an existing database directory it makes no network call. `ADVISORY_FIXTURE` points it at another directory for the mutation proof. See D9 for why it is red in the red step and how task 2.2 proves it can fail.

The fixture `Gemfile.lock` is under `spec/fixtures/`, not at the root, so Dependabot (`directory: "/"`) does not scan it.

### D4. bin/check-action-pins

Copy greeter-acceptance's script unchanged apart from its header comment, which names this repo; no `MAJOR_ONLY` constant is added (owner decision). It already has no `MAJOR_ONLY` list and no suite-tag branch, which is the "MAJOR_ONLY empty" case: every action used here (`actions/checkout`, `ruby/setup-ruby`, `actions/create-github-app-token`, `actions/upload-pages-artifact`, `actions/deploy-pages`, `actions/setup-go`) publishes exact `vX.Y.Z` tags. It is stdlib-only, skips `./` and `docker://` references, prints `FILE:LINE: ACTION: reason`, exits 1 on a problem and 2 with no arguments. It checks form only.

### D5. Pinning by pinact

The new `actions/checkout`, `ruby/setup-ruby` and `actions/setup-go` lines in `security` are written by tag (`@v7`, `@v1`, `@v6`, matching the majors already pinned in `build`). The owner then runs pinact over `.github/workflows/`. No SHA or tag comment is written by hand, in workflows, specs or fixtures; the fixtures reuse greeter-acceptance's values.

Result: pinact pinned `ruby/setup-ruby` at v1.349.0 (`d04e0ade5751d863a3a446549819cebffb0a6973`) in `security`, while `build` stays at v1.343.0 (`be3c7df29b3349ec6bcfc6b4792f1cf9f5237d18`). Both satisfy the pin check. They are left as they are; Dependabot's weekly grouped `github-actions` update will align them.

Until the owner runs pinact, two examples are red: the new "Workflows in this repo pin every action" and the existing "pins every action to a full commit SHA". Both go green after task 5.1.

### D6. Dependabot

`.github/dependabot.yml`, copied from greeter-acceptance: `version: 2`, entries `bundler` and `github-actions`, directory `/`, `schedule.interval: weekly`, `labels: [dependencies]` (the owner has created the label), and a `minor-and-patch` group with `update-types: [minor, patch]`. No `ignore` entry. Dependabot rewrites the SHA and the tag comment together, which keeps the pin check green.

### D7. Dependabot pull requests and the build job's secrets (owner decision: option (a), app key only)

Dependabot `pull_request` runs are treated like fork runs: they get a read-only `GITHUB_TOKEN` and only Dependabot secrets, never Actions secrets ([GitHub docs](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/troubleshoot-dependency-security/troubleshooting-dependabot-on-github-actions)).

What happens to `build` with no secrets:

- `actions/create-github-app-token@v3.4.0` declares `private-key` with `required: true` in its `action.yml`. An empty `secrets.DOCS_READER_APP_PRIVATE_KEY` therefore fails that step, and with it the job, before `bin/fetch-sources` runs. A fork-style pull request build does not pass today.
- `GreeterDocs::FetchSources` (clones and traces) has no empty-token path. Without `GH_TOKEN`, `gh` fails and the fetch exits 1.
- `GreeterDocs::ContractFetch` tolerates an empty `PACT_BROKER_READ_TOKEN` when `GITHUB_EVENT_NAME` is `pull_request`. It writes `tmp/contracts/fetch.json` with state `not_fetched`, exits 0, and the Contracts page says "contract status unavailable (not fetched)". It still validates `PACT_BROKER_BASE_URL` first, so an unset variable fails the fetch.
- `GreeterDocs::SloReportFetch` tolerates an empty `GH_TOKEN` on `pull_request` (state `not_fetched`), but it runs only after the two fetches above have succeeded.
- The specs run with stubbed runners and fetchers and need no secret.

Options as proposed: (a) the owner adds the secrets as Dependabot secrets; (b) the build tolerates their absence, as fork pull requests would need. Option (b) means changing the token step and `FetchSources`, for example by skipping the mint on pull requests with no key. Fork and Dependabot builds would then pass, but they would build a site with no producer specs or traces, and the coverage gate would no longer show what a merge does. Option (a) changes no code and keeps Dependabot builds exercising the real fetch and coverage gate. Its cost is a second copy of the App's private key, readable by any workflow that Dependabot triggers.

Decision (owner): option (a), limited to the app key.

- The owner has added `DOCS_READER_APP_PRIVATE_KEY` as a Dependabot secret. It is a second private key for the same read-only App, so it can be revoked on its own.
- `DOCS_READER_APP_CLIENT_ID` and `PACT_BROKER_BASE_URL` are Actions variables. Dependabot runs read Actions variables but only Dependabot secrets ([community discussion 44088](https://github.com/orgs/community/discussions/44088)). Task 6.7 confirms this on the first Dependabot pull request.
- No Dependabot `PACT_BROKER_READ_TOKEN`: ContractFetch records `not_fetched` on `pull_request`.
- `bin/fetch-sources` and the token step do not change. Fork pull requests from outside the org still fail at the token step, as they do today.

### D8. Spec layout and tags

| greeter-acceptance path | Path here |
|---|---|
| `spec/bin/check_action_pins_spec.rb` | same path, unchanged apart from the comment |
| `spec/workflows/security_ci_spec.rb` | same path. Reads `docs.yml` (override `DOCS_WORKFLOW`), reads `on` as `true` when the key is bare, checks the `security` job's permissions, `persist-credentials`, no `secrets.`, and the lockfile's `bundler-audit` dependency. The pin example expects `docs.yml`. The pinact example reads the `security` job and includes the pin-check step in the order. |
| `spec/workflows/dependabot_config_spec.rb` | same path, unchanged (override `DEPENDABOT_CONFIG`) |
| `spec/security/advisory_scan_spec.rb` | same path, unchanged |
| `spec/fixtures/action_pins/*`, `spec/fixtures/advisory/*` | same paths, copied unchanged |

Every example carries `requirement:` and `scenario:` slugs from the delta headings. The two deploy examples in `docs_workflow_spec.rb` keep their tags (the scenario names do not change) and expect `needs` to equal `%w[build security]`. The four new spec files describe strings, so implementation adds them to the `RSpec/DescribeClass` exclusions in `.rubocop.yml`. This is not a `spec/` edit.

### D9. Gemfile

`gem 'bundler-audit', '~> 0.9', require: false, groups: %i[development test]`, following the Gemfile's per-gem `groups:` style and its `~>` constraints (owner decision; latest is 0.9.3). `bundle install` adds `bundler-audit` (and `thor`, its dependency, unless already locked) to `Gemfile.lock` with their checksums.

Until then `bundle exec bundle-audit` is not in the bundle, so the advisory example is red in the red step: the command fails and its output lacks `Name: rack`. It goes green when the gem is installed, not because of repo code, so it gets a mutation proof (task 2.2). `Gemfile.lock` stays tracked and `.bundler-audit.yml` stays untracked.

## Security review (.kiro/steering/security-review.md)

| # | Item | Finding | Result |
|---|---|---|---|
| 1 | OWASP API Top 10, handler, input reflection, error leakage, log injection | No handler, endpoint or page changes. The pin check prints workflow file lines from this repo only. | N/A |
| 2 | IAM scope | `security` has `permissions: {contents: read}`, uses no secret and mints no token. Top-level `permissions: {}` is unchanged. `deploy` keeps `pages: write`, `id-token: write`. | OK |
| 3 | Dependency confusion on greeter-core | The Gemfile keeps one `source 'https://rubygems.org'` and no greeter-* gem (asserted by the existing "resolves gems from a single rubygems.org source" example). bundler-audit and thor come from rubygems.org with lockfile checksums. Dependabot adds no source. | OK |
| 4 | New tooling sending traffic to a deployed stage | bundle-audit fetches ruby-advisory-db from github.com. `go install` uses the Go module proxy and checksum database. Neither touches a stage or prod, so `X-Greeter-Synthetic` does not apply. | OK |
| 5 | New tokens or secrets | No new Actions secret. A second private key for the existing read-only App is stored as the Dependabot secret `DOCS_READER_APP_PRIVATE_KEY` (D7). It has the App's scope only: contents and actions read on the four producer repos. It is a GitHub secret, and the `build` job passes it only to the token step. It can be revoked apart from the Actions key. | Accepted |
| 6 | Telemetry, raw guest names | None added. | N/A |
| 7 | Third-party actions pinned to full SHAs with the tag in a comment | Already true for `docs.yml`. This change enforces it in CI: `bin/check-action-pins` and `pinact --no-api` run in `security`, and `deploy` needs `security`. The new steps are pinned by the owner's pinact run. pinact itself is installed by Go module tag `v5.0.2`, verified by the Go checksum database, not by a SHA. | Accepted |
| 8 | Event payloads as data | `security` reads no event field, and no `run:` contains `${{` (asserted). `client_payload` stays unread (existing example). | OK |
| 9 | `actions/setup-go` with `go-version: stable` floats | The Go toolchain that builds pinact is not pinned. Same choice as the other four repos. It runs in a job with no secrets. | Accepted |
| 10 | `pinact --no-api` and the pin check check form, not that a tag matches its SHA | A wrong SHA/tag pairing is caught only when the owner runs pinact with the API, and by review of Dependabot PRs. | Accepted |
| 11 | `bundle-audit --update` trusts ruby-advisory-db at run time | A compromised database could hide an advisory or fail CI. It fails closed on a fetch error. Same trade-off as the other repos. | Accepted |
| 12 | Dependabot-triggered `build` runs hold an App key | Dependabot PRs run this repo's workflow with Dependabot secrets. A malicious dependency update could run code in `build` (`bundle install`, rspec) with the App token in the job, but only after the token step. The token is read-only on four repos and expires within an hour. Dependabot PRs are reviewed before merge. | Accepted |
| 13 | Shared `pages` concurrency group | `security` runs inside the workflow-level `pages` group with `cancel-in-progress: false`, so it adds a few minutes to each queued run. No security effect. | OK |

No finding blocks the change.

## Risks / Trade-offs

- [A new advisory stops the daily publish] → The site stays at its last good build until the gem is bumped. Never add `--ignore` or `.bundler-audit.yml`. Task 2.1 runs `bundle-audit check --update` locally, so the first CI run is known.
- [The first Dependabot build fails if Actions variables are unreadable] → Task 6.7 confirms the first Dependabot pull request's `build` job passes. If it fails, stop and report; do not change the fetch code in this change.
- [The pin examples stay red between implementation and the owner's pinact run] → Expected (D5). Task 5.2 checks they are green after it.
- [Dependabot opens a burst of PRs on its first weekly run] → Minor and patch updates are grouped, so each ecosystem opens at most one grouped PR plus any major bumps.
- [Pull request runs are cancelled by the workflow-level `pages` concurrency group] → Observed after merge. The `docs` runs for Dependabot PRs #7 and #9 were cancelled by the workflow-level `concurrency: {group: pages}` group and were re-run. Moving `concurrency` from the workflow to the `deploy` job is a later change.
- ["Security Test" is not a required check] → Rulesets are outside this change; the owner decides.

## Migration Plan

No data migration. Rollback means reverting the commit: `deploy` goes back to `needs: build`, and the Dependabot secret can be removed.
