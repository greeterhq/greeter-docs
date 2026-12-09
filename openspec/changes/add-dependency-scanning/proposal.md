# Proposal

## Why

greeter-core, greeter-cli, greeter-http and greeter-acceptance already fail CI on a gem advisory, check that every GitHub Action is pinned to a commit, and get weekly Dependabot updates. greeter-docs has none of this: nothing audits `Gemfile.lock`, nothing stops a tag-only `uses:` from landing, and gem and action updates arrive only by hand. The docs workflow mints a read-only App token for the four producer repos and deploys to GitHub Pages, so a compromised action or gem reaches more than this repo.

## What Changes

- Add `gem 'bundler-audit', '~> 0.9', require: false` to the Gemfile in the development and test groups, and lock it in the tracked `Gemfile.lock`.
- Add a job `security`, named "Security Test", to `.github/workflows/docs.yml`. It has `permissions: {contents: read}`, no secrets and no `needs`. It runs `bundle exec bundle-audit check --update`, `bin/check-action-pins .github/workflows/*.yml`, and pinact (`actions/setup-go@v6`, `go install ...pinact@v5.0.2`, `pinact run --fix=false --no-api`). It has no bypass.
- `deploy` needs both `build` and `security`, so neither an advisory nor an unpinned action can publish the site. This changes the existing deploy requirement.
- Add `bin/check-action-pins`, copied from greeter-acceptance, with no exempt action.
- Add `.github/dependabot.yml` for `bundler` and `github-actions`: weekly, minor and patch grouped, label `dependencies`, no `ignore` entry.
- The new `uses:` lines are written by tag. The owner pins them with pinact; no SHA or tag comment is written by hand.
- Dependabot pull requests get no Actions secrets. The owner has added `DOCS_READER_APP_PRIVATE_KEY` as a Dependabot secret so their build job can fetch sources (design.md D7). `bin/fetch-sources` and the token step do not change.

## Capabilities

### New Capabilities
- `dependency-scanning`: CI fails on a known gem advisory, every GitHub Action in this repo is pinned to a commit SHA with an exact tag comment, and Dependabot proposes gem and action updates.

### Modified Capabilities
- `docs-deployment`: "The deploy job publishes to GitHub Pages except for pull requests" now needs `build` and `security`; both of its scenarios change.

## Source ports, pages and producer artifacts

- Source ports: none. No port, adapter or domain class changes.
- Pages: none. `_site/` output is unchanged.
- Producer repos' artifacts: no new dependency. At CI time `bundle-audit --update` reads rubysec/ruby-advisory-db from GitHub, and the Security Test job downloads Go and pinact v5.0.2 from the Go module proxy. Neither is a greeterhq artifact.

## Non-goals

- Changing bin/fetch-sources, the create-github-app-token step, ContractFetch or any other fetch behaviour, including for Dependabot or fork pull requests.
- A Dependabot `PACT_BROKER_READ_TOKEN`. On `pull_request`, ContractFetch already records `not_fetched`.
- Checking offline or in CI that a comment tag resolves to its SHA. `pinact --no-api` and `bin/check-action-pins` check form only.
- Making "Security Test" a required status check, or editing rulesets.
- Editing `.talismanrc`. The owner refreshes it at commit time.
- Changing the four producer repos.

## Impact

- `.github/workflows/docs.yml` (new `security` job; `deploy.needs`), new `.github/dependabot.yml`.
- `Gemfile`, `Gemfile.lock` (bundler-audit and its dependencies).
- New `bin/check-action-pins`.
- New specs `spec/bin/check_action_pins_spec.rb`, `spec/workflows/security_ci_spec.rb`, `spec/workflows/dependabot_config_spec.rb` and `spec/security/advisory_scan_spec.rb`, with fixtures under `spec/fixtures/action_pins/` and `spec/fixtures/advisory/`. Two deploy examples in `spec/workflows/docs_workflow_spec.rb` change.
- `.rubocop.yml`: the new spec files join the `RSpec/DescribeClass` exclusions.
- No change to `lib/`, `templates/` or `docs/`.
