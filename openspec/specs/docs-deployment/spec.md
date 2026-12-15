# docs-deployment Specification

## Purpose

Defines when and how the live documentation site is fetched, built, checked
and deployed to GitHub Pages, how greeter-docs records its own trace, and the
least-privilege credentials the docs workflow uses.

## Requirements

### Requirement: The docs workflow runs on main, refresh, schedule, request and pull request
`.github/workflows/docs.yml` SHALL run on push to `main`, on
`repository_dispatch` of type `docs-refresh`, daily on schedule `23 5 * * *`,
on `workflow_dispatch`, and on `pull_request`. The workflow SHALL declare no
workflow-level `concurrency`.

#### Scenario: Triggers and concurrency are declared
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** `on` has `push.branches: [main]`, `repository_dispatch.types: [docs-refresh]`, `schedule` with cron `23 5 * * *`, `workflow_dispatch` and `pull_request`, and the top level has no `concurrency` key

### Requirement: The dispatch payload never steers the build
No step of `docs.yml` SHALL read `github.event.client_payload`. Every run SHALL
fetch and build the same sources from `main` whatever the payload says. A
`docs-refresh` dispatch SHALL be accepted whatever its `client_payload.repo`,
including `greeter-infra-modules`.

#### Scenario: No step reads the client payload
- **WHEN** `.github/workflows/docs.yml` is read as text
- **THEN** it does not contain `client_payload`

#### Scenario: A dispatch naming greeter-infra-modules runs the full build
- **WHEN** `.github/workflows/docs.yml` is parsed, and a `repository_dispatch` of type `docs-refresh` arrives with `client_payload.repo` `greeter-infra-modules`
- **THEN** `on.repository_dispatch.types` is exactly `[docs-refresh]`, no job or step has an `if:` that tests the payload, and the `build` job runs the same steps as for any other trigger

### Requirement: The build job fetches with a read-only app token
The `build` job SHALL have `permissions: {contents: read}`. It SHALL mint a
token with `actions/create-github-app-token@v3`, with client-id
`vars.DOCS_READER_APP_CLIENT_ID`, private-key
`secrets.DOCS_READER_APP_PRIVATE_KEY`, owner `greeterhq` and repositories
`greeter-core,greeter-cli,greeter-http,greeter-acceptance,greeter-infra-modules`,
limited to `permission-contents: read` and `permission-actions: read`. It SHALL
pass the token to `bin/fetch-sources` only as `GH_TOKEN` in `env`.

#### Scenario: Build job permissions and token are least-privilege
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** `build` has `permissions` exactly `{contents: read}`, the token step uses `actions/create-github-app-token@v3` with those inputs and no other `permission-*` input, the fetch step sets `GH_TOKEN` from the token step's output in `env`, and no `run:` step contains a `${{` expression

#### Scenario: The token repositories include greeter-infra-modules and no other new repo
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** the token step's `repositories` input is exactly `greeter-core,greeter-cli,greeter-http,greeter-acceptance,greeter-infra-modules`, and `permission-contents` and `permission-actions` are both `read`

### Requirement: The build job tests, builds and link-checks before uploading
The `build` job SHALL set up Ruby with `ruby-version: "3.3"` (the latest 3.3
patch), then run, in this order: `bin/fetch-sources`, `bundle exec rspec` with
the repo-trace formatter, `bin/build-docs`, lychee on `_site` with `--offline`,
and `actions/upload-pages-artifact` for `_site`. A failure in any step SHALL
stop the job before the upload.

#### Scenario: Build steps run in order
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** `ruby/setup-ruby` has `ruby-version` `"3.3"`, and the `build` steps run `bin/fetch-sources`, `bundle exec rspec` with `--format RepoTraceFormatter` and `REPO_TRACE_PATH=tmp/traces/greeter-docs/repo-trace.json` in `env`, `bin/build-docs`, lychee with `--offline` on `_site`, and `actions/upload-pages-artifact` with path `_site`, in that order, with no `continue-on-error` and no `if:` on any of them

### Requirement: greeter-docs records its own trace
greeter-docs SHALL use the RSpec formatter and trace document copied from greeter-cli, with `repo` `greeter-docs`. Run in the build job, it SHALL write `tmp/traces/greeter-docs/repo-trace.json` (schema `greeterhq.repo-trace.v1`) with one result per example tagged with both `requirement` and `scenario`. Each result SHALL hold only the requirement, scenario, status, source and location. Expected scenarios are the main specs with each in-flight change applied.

#### Scenario: The suite writes a v1 trace for greeter-docs
- **WHEN** a fixture suite with one passing and one skipped tagged example runs with the formatter and `REPO_TRACE_PATH` set
- **THEN** the file has `schema` `greeterhq.repo-trace.v1`, `repo` `greeter-docs`, `sha`, `run_id` (`GITHUB_RUN_ID` or `null`), `recorded_at`, and two results with statuses `passed` and `skipped`, each with exactly the keys `requirement`, `scenario`, `status`, `source` and `location`

#### Scenario: Every greeter-docs scenario has exactly one tagged example
- **WHEN** the full suite runs with the formatter
- **THEN** for every `#### Scenario:` heading in greeter-docs' main specs with each in-flight change applied, the trace has exactly one result with that requirement slug and scenario slug, and no result names a slug that is not such a heading

#### Scenario: A requirement an in-flight change removes is not counted
- **WHEN** a temporary openspec tree has a main spec with requirements `Kept` and `Dropped`, and a change whose delta lists `Dropped` under `## REMOVED Requirements`, adds `New` with one scenario under `## ADDED Requirements`, and gives `Kept` a new scenario list under `## MODIFIED Requirements`
- **THEN** the expected scenarios are `Kept`'s scenarios from the delta and `New`'s scenario, and none of `Dropped`'s

### Requirement: The deploy job publishes to GitHub Pages except for pull requests
The `deploy` job SHALL need `build` and `security`, run only when
`github.event_name != 'pull_request'`, use environment `github-pages` with its
URL from the deploy step, have `permissions` exactly `pages: write` and
`id-token: write`, and run `actions/deploy-pages`. The `deploy` job SHALL
declare `concurrency` with group `pages` and `cancel-in-progress: false`.

#### Scenario: Deploy job is declared
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** `deploy` has `needs: [build, security]`, `if: github.event_name != 'pull_request'`, `environment.name: github-pages`, `permissions` exactly `{pages: write, id-token: write}`, and a step using `actions/deploy-pages`

#### Scenario: A pull request with an uncovered requirement fails before merge
- **WHEN** the workflow is parsed and a pull request run's `bin/build-docs` exits non-zero
- **THEN** the `build` job fails and `deploy` does not run, because it needs `build` and `security` and is skipped for `pull_request`

#### Scenario: A dispatch run does not cancel a pending pull request run
- **WHEN** `.github/workflows/docs.yml` is parsed, and a `repository_dispatch` run starts while a `pull_request` run is pending
- **THEN** the pull request run is not cancelled, because the workflow has no top-level `concurrency`, only `deploy` has `concurrency` group `pages` with `cancel-in-progress: false`, and `pull_request` runs never reach `deploy`

### Requirement: Sources are fetched as shallow main clones and latest main traces
For each of greeter-core, greeter-cli, greeter-http, greeter-acceptance and
greeter-infra-modules, `bin/fetch-sources` SHALL clone `main` with depth 1 into
`tmp/repos/<repo>`. It SHALL download into `tmp/traces/<repo>/` the
`repo-trace` artifact of that repo's latest successful `main` run of `ci.yml`
triggered by `push` or `schedule`. A repo with no such run gets no trace. It
SHALL not fetch greeter-docs or write outside those directories,
`tmp/contracts/` and `tmp/reports/`.

#### Scenario: Fetch issues the expected commands
- **WHEN** `bin/fetch-sources` runs with a stubbed command runner where every repo has a successful run
- **THEN** it runs, for each repo, `gh repo clone greeterhq/<repo> tmp/repos/<repo> -- --depth 1 --branch main`, then `gh run list -R greeterhq/<repo> --workflow ci.yml --branch main --status success --event <event> --limit 1 --json databaseId,createdAt` for `push` and for `schedule`, then `gh run download <id> -R greeterhq/<repo> -n repo-trace -D tmp/traces/<repo>` for the more recent of the two, and runs no command naming greeter-docs

#### Scenario: A fork pull request from a branch named main is not used
- **WHEN** the latest successful `ci.yml` run with head branch `main` came from a `pull_request` event and the latest `push` run is older
- **THEN** the fetch downloads the `push` run's artifact and never the `pull_request` run's

#### Scenario: A repo with no successful run gets no trace
- **WHEN** the stubbed `gh run list` returns `[]` for greeter-cli
- **THEN** no `gh run download` runs for greeter-cli and the fetch exits zero

#### Scenario: The token is not echoed
- **WHEN** `bin/fetch-sources` runs with `GH_TOKEN` set and a command fails
- **THEN** neither its output nor its error message contains the token value

#### Scenario: greeter-infra-modules is cloned and its trace downloaded
- **WHEN** `bin/fetch-sources` runs with a stubbed command runner where greeter-infra-modules has a successful `ci.yml` `push` run
- **THEN** it runs `gh repo clone greeterhq/greeter-infra-modules tmp/repos/greeter-infra-modules -- --depth 1 --branch main` and `gh run download <id> -R greeterhq/greeter-infra-modules -n repo-trace -D tmp/traces/greeter-infra-modules`, and the commands for the other four repos are unchanged

### Requirement: Prod smoke traces come from the latest successful smoke-prod run
After the four CI traces, `bin/fetch-sources` SHALL read `workflow_runs[0]` from
`gh api 'repos/greeterhq/greeter-http/actions/workflows/smoke-prod.yml/runs?branch=main&status=success&per_page=1'`.
It SHALL use the run only if `path` is `.github/workflows/smoke-prod.yml`,
`head_branch` is `main` and `event` is not `pull_request`. An empty
`workflow_runs`, or any other run, means no successful run.

#### Scenario: The prod smoke trace is fetched from smoke-prod.yml
- **WHEN** `bin/fetch-sources` runs with a stubbed runner where greeter-http's latest successful `smoke-prod.yml` run has path `.github/workflows/smoke-prod.yml`, head branch `main`, event `schedule`, a non-expired `repo-trace-smoke-prod` artifact holding only `repo-trace-smoke-prod.json`, and that file's `sha` equals the run's `head_sha`
- **THEN** after the four repos' CI commands it runs `gh api 'repos/greeterhq/greeter-http/actions/workflows/smoke-prod.yml/runs?branch=main&status=success&per_page=1'`, `gh api repos/greeterhq/greeter-http/actions/runs/<id>/artifacts` and `gh run download <id> -R greeterhq/greeter-http -n repo-trace-smoke-prod -D tmp/traces/greeter-http/prod-smoke`, in that order, and leaves the file as `tmp/traces/greeter-http/prod-smoke/repo-trace.json`

#### Scenario: A run of a workflow at another path is not used
- **WHEN** the returned run has path `.github/workflows/other/smoke-prod.yml`
- **THEN** no artifact lookup or download runs for it, the output says there is no prod smoke trace, and the fetch exits zero

#### Scenario: A run from another branch or a pull request is not used
- **WHEN** the returned run has head branch `feature/x`, or has head branch `main` and event `pull_request`
- **THEN** no artifact lookup or download runs for it, the output says there is no prod smoke trace, and the fetch exits zero

#### Scenario: No successful smoke-prod run downloads nothing
- **WHEN** the runs lookup returns an empty `workflow_runs`
- **THEN** no artifact lookup or download runs for it, the output says there is no prod smoke trace, and the fetch exits zero

### Requirement: The prod smoke artifact is downloaded only when live
For a usable run, `bin/fetch-sources` SHALL download the run's
`repo-trace-smoke-prod` artifact into `tmp/traces/greeter-http/prod-smoke/` only
when the run's artifact list has it with `expired` false. Otherwise it SHALL
download nothing, say so, and exit zero.

#### Scenario: A smoke-prod run without a live artifact downloads nothing
- **WHEN** the run's artifact list has no `repo-trace-smoke-prod`, or has it with `expired` true
- **THEN** no `gh run download` runs for it, the output says there is no prod smoke trace, and the fetch exits zero

### Requirement: The prod smoke artifact must hold only the smoke trace file
The downloaded artifact SHALL hold exactly one file, named
`repo-trace-smoke-prod.json`. Anything else SHALL remove
`tmp/traces/greeter-http/prod-smoke/`, exit non-zero and name the run ID. After
the shape check and the `sha` check pass, the file SHALL be renamed to
`repo-trace.json` in the same directory.

#### Scenario: An artifact with no file fails the fetch
- **WHEN** the download leaves `tmp/traces/greeter-http/prod-smoke/` empty
- **THEN** the fetch exits non-zero, its error output names the run ID, and `tmp/traces/greeter-http/prod-smoke/` does not exist afterwards

#### Scenario: An artifact with two files fails the fetch
- **WHEN** the download leaves `repo-trace-smoke-prod.json` and `extra.json` in `tmp/traces/greeter-http/prod-smoke/`
- **THEN** the fetch exits non-zero, its error output names the run ID, and `tmp/traces/greeter-http/prod-smoke/` does not exist afterwards

#### Scenario: An artifact file with another name fails the fetch
- **WHEN** the download leaves only `trace.json` in `tmp/traces/greeter-http/prod-smoke/`
- **THEN** the fetch exits non-zero, its error output names the run ID, and `tmp/traces/greeter-http/prod-smoke/` does not exist afterwards

### Requirement: A downloaded prod smoke trace must name its run's commit
After the shape check, `bin/fetch-sources` SHALL compare the trace's `sha` with
the run's `head_sha`. If they differ, or the trace cannot be read, it SHALL
remove `tmp/traces/greeter-http/prod-smoke/`, exit non-zero, and print a message
naming the run ID. The trace's own value is not echoed.

#### Scenario: A sha mismatch fails the fetch and leaves no trace
- **WHEN** the downloaded `repo-trace-smoke-prod.json` has `sha` `aaaa…` (40 hex) and the run's `head_sha` is `bbbb…`
- **THEN** the fetch exits non-zero, its error output names the run ID, and `tmp/traces/greeter-http/prod-smoke/` does not exist afterwards

### Requirement: Only the fetch step receives the broker settings
The "Fetch sources" step of the `build` job SHALL set `PACT_BROKER_READ_TOKEN` from `secrets.PACT_BROKER_READ_TOKEN` and `PACT_BROKER_BASE_URL` from `vars.PACT_BROKER_BASE_URL` in `env`. No other step or job SHALL reference either name.

#### Scenario: The broker token and URL reach only the fetch step
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** the step running `bin/fetch-sources` has `env.PACT_BROKER_READ_TOKEN` `${{ secrets.PACT_BROKER_READ_TOKEN }}` and `env.PACT_BROKER_BASE_URL` `${{ vars.PACT_BROKER_BASE_URL }}`, and no other step, job or top-level `env` mentions `PACT_BROKER_READ_TOKEN` or `PACT_BROKER_BASE_URL`

### Requirement: The SLO report comes from the latest successful slo-report run
`bin/fetch-sources` SHALL read `workflow_runs[0]` from `gh api 'repos/greeterhq/greeter-http/actions/workflows/slo-report.yml/runs?branch=main&status=success&per_page=1'`. It SHALL use the run only if `path` is `.github/workflows/slo-report.yml`, `head_branch` is `main` and `event` is `schedule` or `workflow_dispatch`. An empty `workflow_runs`, or any other run, means no report: nothing is downloaded and the fetch exits zero.

#### Scenario: The SLO report is fetched from slo-report.yml
- **WHEN** `bin/fetch-sources` runs with a stubbed runner where the latest successful `slo-report.yml` run has path `.github/workflows/slo-report.yml`, head branch `main`, event `schedule`, and a non-expired `slo-report` artifact holding only `slo-report.json`
- **THEN** it runs `gh api 'repos/greeterhq/greeter-http/actions/workflows/slo-report.yml/runs?branch=main&status=success&per_page=1'`, `gh api repos/greeterhq/greeter-http/actions/runs/<id>/artifacts` and `gh run download <id> -R greeterhq/greeter-http -n slo-report -D tmp/reports/greeter-http`, in that order, and leaves only `tmp/reports/greeter-http/slo-report.json`, byte-identical to the artifact file

#### Scenario: A run of a workflow at another path is not used for the SLO report
- **WHEN** the returned run has path `.github/workflows/other/slo-report.yml`
- **THEN** no artifact lookup or download runs for it, the output says there is no SLO report, and the fetch exits zero

#### Scenario: A run from another branch or another event is not used for the SLO report
- **WHEN** the returned run has head branch `feature/x`, or has head branch `main` and event `pull_request`, or has head branch `main` and event `push`
- **THEN** no artifact lookup or download runs for any of them, the output says there is no SLO report, and the fetch exits zero

#### Scenario: No successful slo-report run downloads nothing
- **WHEN** the runs lookup returns an empty `workflow_runs`
- **THEN** no artifact lookup or download runs, the output says there is no SLO report, `tmp/reports/greeter-http/` does not exist, and the fetch exits zero

### Requirement: The SLO report artifact is downloaded only when live
For a usable run, `bin/fetch-sources` SHALL download the run's `slo-report` artifact into `tmp/reports/greeter-http/` only when the run's artifact list has it with `expired` false. Otherwise it SHALL download nothing, say so, and exit zero.

#### Scenario: An slo-report run without a live artifact downloads nothing
- **WHEN** the run's artifact list has no `slo-report`, or has it with `expired` true
- **THEN** no `gh run download` runs for it, the output says there is no SLO report, `tmp/reports/greeter-http/` does not exist, and the fetch exits zero

### Requirement: The SLO report artifact must hold only slo-report.json
The downloaded artifact SHALL hold exactly one file, named `slo-report.json`. Anything else SHALL remove `tmp/reports/greeter-http/`, exit non-zero and print a message naming the run ID.

#### Scenario: An SLO report artifact with no file fails the fetch
- **WHEN** the download leaves `tmp/reports/greeter-http/` empty
- **THEN** the fetch exits non-zero, its error output names the run ID, and `tmp/reports/greeter-http/` does not exist afterwards

#### Scenario: An SLO report artifact with two files fails the fetch
- **WHEN** the download leaves `slo-report.json` and `extra.json` in `tmp/reports/greeter-http/`
- **THEN** the fetch exits non-zero, its error output names the run ID, and `tmp/reports/greeter-http/` does not exist afterwards

#### Scenario: An SLO report artifact file with another name fails the fetch
- **WHEN** the download leaves only `report.json` in `tmp/reports/greeter-http/`
- **THEN** the fetch exits non-zero, its error output names the run ID, and `tmp/reports/greeter-http/` does not exist afterwards

### Requirement: The SLO report is not fetched without a token on a pull request
When `GH_TOKEN` is empty and `GITHUB_EVENT_NAME` is `pull_request`, the SLO report step SHALL run no command, write `tmp/reports/greeter-http/fetch.json` recording that the report was not fetched, say so, and exit zero.

#### Scenario: A pull request without a token does not fetch the SLO report
- **WHEN** the SLO report step runs with `GITHUB_EVENT_NAME=pull_request` and no `GH_TOKEN`
- **THEN** the runner is not called, `tmp/reports/greeter-http/` holds only `fetch.json` with state `not_fetched`, and the step exits zero

### Requirement: SLO report fetch output is log-safe
Every line the SLO report step prints SHALL go through the log-safe filter, with the `GH_TOKEN` value redacted, so no line starts a workflow command or carries the token.

#### Scenario: A failing command's output is redacted and neutralised
- **WHEN** the SLO report step runs with `GH_TOKEN` `ghs_s3cr3tT0kenValue` and the runs lookup fails with stderr `::error::ghs_s3cr3tT0kenValue`
- **THEN** the step exits non-zero, no output line starts with `::`, and neither output nor error output contains `ghs_s3cr3tT0kenValue`
