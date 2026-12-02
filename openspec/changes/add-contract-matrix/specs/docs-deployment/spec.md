# docs-deployment delta

## ADDED Requirements

### Requirement: Only the fetch step receives the broker settings
The "Fetch sources" step of the `build` job SHALL set `PACT_BROKER_READ_TOKEN` from `secrets.PACT_BROKER_READ_TOKEN` and `PACT_BROKER_BASE_URL` from `vars.PACT_BROKER_BASE_URL` in `env`. No other step or job SHALL reference either name.

#### Scenario: The broker token and URL reach only the fetch step
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** the step running `bin/fetch-sources` has `env.PACT_BROKER_READ_TOKEN` `${{ secrets.PACT_BROKER_READ_TOKEN }}` and `env.PACT_BROKER_BASE_URL` `${{ vars.PACT_BROKER_BASE_URL }}`, and no other step, job or top-level `env` mentions `PACT_BROKER_READ_TOKEN` or `PACT_BROKER_BASE_URL`

## MODIFIED Requirements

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

### Requirement: Sources are fetched as shallow main clones and latest main traces
For each of greeter-core, greeter-cli, greeter-http and greeter-acceptance,
`bin/fetch-sources` SHALL clone `main` with depth 1 into `tmp/repos/<repo>`. It
SHALL download into `tmp/traces/<repo>/` the `repo-trace` artifact of that
repo's latest successful `main` run of `ci.yml` triggered by `push` or
`schedule`. A repo with no such run gets no trace. It SHALL not fetch
greeter-docs or write outside those directories and `tmp/contracts/`.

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
