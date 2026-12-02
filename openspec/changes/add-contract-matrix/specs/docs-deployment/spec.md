# docs-deployment delta

## ADDED Requirements

### Requirement: Only the fetch step receives the broker settings
The "Fetch sources" step of the `build` job SHALL set `PACT_BROKER_READ_TOKEN` from `secrets.PACT_BROKER_READ_TOKEN` and `PACT_BROKER_BASE_URL` from `vars.PACT_BROKER_BASE_URL` in `env`. No other step or job SHALL reference either name.

#### Scenario: The broker token and URL reach only the fetch step
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** the step running `bin/fetch-sources` has `env.PACT_BROKER_READ_TOKEN` `${{ secrets.PACT_BROKER_READ_TOKEN }}` and `env.PACT_BROKER_BASE_URL` `${{ vars.PACT_BROKER_BASE_URL }}`, and no other step, job or top-level `env` mentions `PACT_BROKER_READ_TOKEN` or `PACT_BROKER_BASE_URL`

## MODIFIED Requirements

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
