# Spec Delta

## MODIFIED Requirements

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
