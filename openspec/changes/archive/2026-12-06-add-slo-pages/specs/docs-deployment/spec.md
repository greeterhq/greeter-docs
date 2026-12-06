# Spec Delta

## MODIFIED Requirements

### Requirement: Sources are fetched as shallow main clones and latest main traces
For each of greeter-core, greeter-cli, greeter-http and greeter-acceptance,
`bin/fetch-sources` SHALL clone `main` with depth 1 into `tmp/repos/<repo>`. It
SHALL download into `tmp/traces/<repo>/` the `repo-trace` artifact of that
repo's latest successful `main` run of `ci.yml` triggered by `push` or
`schedule`. A repo with no such run gets no trace. It SHALL not fetch
greeter-docs or write outside those directories, `tmp/contracts/` and `tmp/reports/`.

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

## ADDED Requirements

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
