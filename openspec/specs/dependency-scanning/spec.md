# dependency-scanning Specification

## Purpose
Keeps greeter-docs' gems and workflow actions free of known advisories and moving references. CI fails on a gem advisory in the committed lockfile, every GitHub Action is pinned to a commit SHA with its exact tag in a comment, and Dependabot proposes gem and action updates.

## Requirements

### Requirement: CI fails on a known advisory
A job named "Security Test" in `.github/workflows/docs.yml` SHALL run `bundle exec bundle-audit check --update` against the committed `Gemfile.lock` and SHALL fail when any gem in that lockfile has a known advisory. The output SHALL name the gem, its version and the advisory. The job SHALL read only repository contents, use no secret, and have no bypass.

#### Scenario: Advisory in the lockfile fails and is named
- **WHEN** bundler-audit checks a fixture `Gemfile.lock` that pins a gem version covered by an advisory in a fixture advisory database, with no network
- **THEN** it exits non-zero and its output names that gem (`Name: rack`), its version (`Version: 2.0.7`) and the advisory id (`CVE: CVE-2019-16782`), and it neither downloads nor updates the database

#### Scenario: Security Test job audits the committed lockfile with no bypass
- **WHEN** `.github/workflows/docs.yml`, `Gemfile.lock` and `git ls-files` are read
- **THEN** `Gemfile.lock` is tracked and lists `bundler-audit` under `DEPENDENCIES`, `.bundler-audit.yml` is not tracked, `docs.yml` runs on push, pull_request and schedule, and the job with key `security` is named "Security Test", has `permissions` exactly `{contents: read}`, has no `needs`, mentions no `secrets.`, and has a checkout step with `persist-credentials: false`, a setup-ruby step with `bundler-cache: true`, and a step running `bundle exec bundle-audit check --update`; no `run:` in it contains `--ignore`, `bundle update` or `bundle lock`, it sets no `continue-on-error` on itself or any step, it has no `if:`, and no `run:` step contains a `${{` expression

### Requirement: Every action is pinned to a commit SHA
Every `uses:` in `.github/workflows/*.yml` SHALL reference a full 40-character commit SHA followed by the exact tag `vX.Y.Z` in a comment, and the Security Test job SHALL fail when one does not. No action is exempt: a major tag `vN` in the comment is not accepted. Each problem SHALL be reported with its file, line, action and reason. Every `ruby/setup-ruby` step in `docs.yml` SHALL be pinned to `d04e0ade5751d863a3a446549819cebffb0a6973` with the comment `# v1.349.0`, so all setup-ruby pins in `docs.yml` are identical.

#### Scenario: Tag-only action fails the pin check
- **WHEN** the pin check runs on a fixture workflow with `uses: actions/checkout@v5`
- **THEN** it exits non-zero and its output names the fixture file and line (`<file>:<line>`) and `actions/checkout@v5`, and does not name the pinned `ruby/setup-ruby` line in the same file

#### Scenario: SHA without an exact tag comment fails the pin check
- **WHEN** the pin check runs on a fixture workflow whose action is pinned to a 40-character SHA but has no `# vX.Y.Z` comment, and on one whose SHA is shorter than 40 characters
- **THEN** it exits non-zero and its output names each file and line and each action reference

#### Scenario: A major tag comment is not accepted
- **WHEN** the pin check runs on a fixture workflow with `actions/checkout@<40 hex> # v5`
- **THEN** it exits non-zero and reports that line with its file, line, action and the reason "SHA has no exact vX.Y.Z tag comment"

#### Scenario: Workflows in this repo pin every action
- **WHEN** the pin check runs on every file in `.github/workflows/`
- **THEN** it exits zero with no output, and the files checked include `docs.yml`

#### Scenario: Security Test job runs the pin check and pinact
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** the `security` job runs `bin/check-action-pins .github/workflows/*.yml`, then uses `actions/setup-go` with `go-version: stable`, then runs `go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2`, then appends `$(go env GOPATH)/bin` to `$GITHUB_PATH`, then runs `pinact run --fix=false --no-api`, in that order

#### Scenario: Every setup-ruby step uses the same pin
- **WHEN** `.github/workflows/docs.yml` is parsed and read as text
- **THEN** every step using `ruby/setup-ruby`, in every job, has `uses: ruby/setup-ruby@d04e0ade5751d863a3a446549819cebffb0a6973 # v1.349.0`, there are at least two such steps, and all their pins are identical

### Requirement: Dependabot opens update PRs for bundler and GitHub Actions
`.github/dependabot.yml` SHALL configure the `bundler` and `github-actions` ecosystems so Dependabot opens update pull requests for both, weekly, with minor and patch updates grouped and the label `dependencies`.

#### Scenario: Both ecosystems update weekly
- **WHEN** `.github/dependabot.yml` is parsed
- **THEN** it is `version: 2` and has exactly the ecosystems `bundler` and `github-actions`, each for directory `/` with `schedule.interval` `weekly`

#### Scenario: Minor and patch updates are grouped and labelled
- **WHEN** `.github/dependabot.yml` is parsed
- **THEN** each ecosystem has one group whose `update-types` are exactly `minor` and `patch`, and the labels exactly `[dependencies]`
