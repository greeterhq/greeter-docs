# docs-sources Specification

## Purpose

Defines how the docs build reads its inputs (spec headings, repo traces,
ledgers, the API description, ADRs, diagrams, contracts and SLOs) and how it
reports an input that is invalid or not yet available.

## Requirements

### Requirement: Requirements and scenarios are read from main spec headings
The build SHALL read every `openspec/specs/**/spec.md` in the shallow clones of
greeter-core, greeter-cli, greeter-http, greeter-acceptance and
greeter-infra-modules, and in the greeter-docs checkout being built. The
capability is the directory path relative to `openspec/specs/`. Each
`### Requirement:` heading is a requirement, and each `#### Scenario:` heading
is a scenario of the requirement above it. Both are slugged by the shared rule.

#### Scenario: Headings in a nested capability are read
- **WHEN** a fixture clone of greeter-cli has `openspec/specs/tooling/live-docs-traceability/spec.md` with two `### Requirement:` headings, each followed by `#### Scenario:` headings
- **THEN** the source returns capability `tooling/live-docs-traceability`, both requirement slugs in file order, each with its own scenario slugs, and the spec file path

#### Scenario: Other heading levels are not requirements
- **WHEN** a fixture `spec.md` has `## Requirements`, `##### Note` and a fenced code block containing `### Requirement: Fake`
- **THEN** none of them is returned as a requirement or scenario

#### Scenario: A greeter-infra-modules requirement appears in the coverage pages
- **WHEN** the fixture clone `spec/fixtures/repos/greeter-infra-modules` and its fixture trace, where every requirement has a passed result, are built
- **THEN** the greeter-infra-modules repo page lists each of its requirements with its scenarios and latest result, and the index lists greeter-infra-modules with its coverage

#### Scenario: An uncovered greeter-infra-modules requirement fails the build
- **WHEN** a greeter-infra-modules requirement on main has no passed result in its trace, or the repo has no trace
- **THEN** the build exits non-zero with a message containing `greeter-infra-modules`, the capability, the requirement slug and the spec file path, as it does for any other producer repo

### Requirement: Repo traces are validated before use
The build SHALL read `tmp/traces/<repo>/repo-trace.json` for each repo. A trace
whose `schema` is not `greeterhq.repo-trace.v1`, whose `repo` differs from
`<repo>`, or that is not valid JSON SHALL fail the build with a message naming
the file and the reason. A missing trace file is not an error.

#### Scenario: A real trace is read
- **WHEN** the source reads the fixture trace downloaded from greeter-http's `ci.yml` run
- **THEN** it returns every result with its requirement, scenario, status, source and location, plus the trace's `sha`, `run_id` and `recorded_at`

#### Scenario: A trace with the wrong schema fails the build and is named
- **WHEN** `tmp/traces/greeter-core/repo-trace.json` has `schema` `greeterhq.traceability.v1`
- **THEN** the build exits non-zero with a message containing `tmp/traces/greeter-core/repo-trace.json` and `schema`

#### Scenario: A trace for another repo fails the build and is named
- **WHEN** `tmp/traces/greeter-cli/repo-trace.json` has `repo` `greeter-http`
- **THEN** the build exits non-zero with a message containing `tmp/traces/greeter-cli/repo-trace.json`, `greeter-cli` and `greeter-http`

#### Scenario: Malformed JSON fails the build and is named
- **WHEN** a trace file is not valid JSON
- **THEN** the build exits non-zero with a message naming the file

### Requirement: A prod smoke trace supplements a repo's CI trace
The build SHALL also read `tmp/traces/<repo>/prod-smoke/repo-trace.json` when it
exists, validated like the CI trace: schema `greeterhq.repo-trace.v1` and `repo`
equal to `<repo>`. Its results SHALL count for coverage alongside the CI
trace's. A missing prod smoke trace is not an error.

#### Scenario: A passed prod smoke result covers a requirement CI only skipped
- **WHEN** greeter-http's CI trace has `deployed-stage-exposes-version-headers` only `skipped`, its prod smoke trace has it `passed`, and every other requirement is covered
- **THEN** the coverage rule returns no violation for it and the build exits zero

#### Scenario: Without a prod smoke trace the requirement stays uncovered
- **WHEN** greeter-http has no `tmp/traces/greeter-http/prod-smoke/repo-trace.json` and its CI trace has `deployed-stage-exposes-version-headers` only `skipped`
- **THEN** the build exits non-zero and names `greeter-http`, `version-headers`, `deployed-stage-exposes-version-headers` and `openspec/specs/version-headers/spec.md`, as it does with no prod smoke source

#### Scenario: An invalid prod smoke trace fails the build and is named
- **WHEN** `tmp/traces/greeter-http/prod-smoke/repo-trace.json` has `schema` `greeterhq.traceability.v1`, or `repo` `greeter-cli`
- **THEN** the build exits non-zero with a message containing `tmp/traces/greeter-http/prod-smoke/repo-trace.json` and the field (`schema` or `repo`)

#### Scenario: A failed or skipped prod smoke result does not cover
- **WHEN** the prod smoke trace's only results for `deployed-stage-exposes-version-headers` have statuses `failed` or `skipped`, and the CI trace has it only `skipped`
- **THEN** the coverage rule returns a violation for it

### Requirement: Ledgers are read for prod and stage
The build SHALL fetch `ledger.json` for `prod` and `stage` from
`https://raw.githubusercontent.com/greeterhq/greeter-acceptance/ledger-<env>/ledger.json`.
A ledger SHALL be used only if its `schema` is `greeterhq.ledger.v2` and its
`environment` equals `<env>`. Otherwise the build SHALL fail and name the
environment and the reason.

#### Scenario: The real prod ledger is read
- **WHEN** the fetcher returns the fixture `ledger.json` taken from `ledger-prod`
- **THEN** the source returns channels `cli` and `http` with their verification and run IDs, and the requirement keys `greeting-count`, `greeting-happy`, `greeting-idempotent`, `greeting-invalid` and `greeting-returning` with per-channel statuses

#### Scenario: A ledger with the wrong schema fails the build and is named
- **WHEN** the fetcher returns a stage ledger with `schema` `greeterhq.ledger.v1`
- **THEN** the build exits non-zero with a message containing `stage` and `schema`

### Requirement: A missing ledger is not yet recorded
When the fetcher reports that a ledger does not exist (HTTP 404), the source
SHALL return that environment as "not yet recorded" and the build SHALL
continue. Any other fetch failure SHALL fail the build and name the
environment.

#### Scenario: A missing ledger renders not yet recorded and the build passes
- **WHEN** the fetcher returns 404 for `stage` and every requirement is otherwise covered
- **THEN** the build exits zero and the traceability page's stage section says "not yet recorded"

#### Scenario: A server error is not treated as missing
- **WHEN** the fetcher returns HTTP 500 for `prod`
- **THEN** the build exits non-zero with a message containing `prod`

### Requirement: The API description is read from greeter-http
The build SHALL read `tmp/repos/greeter-http/openapi.yaml` as plain YAML data
(no aliases, tags or object loading). A missing or unparsable file SHALL fail
the build and name the file.

#### Scenario: The real API description is read
- **WHEN** the source reads a fixture copy of greeter-http's `openapi.yaml`
- **THEN** it returns the title `greeter-http`, the version, and the `POST /greetings` operation with its summary, parameters and responses

#### Scenario: A YAML file using a custom tag is refused and named
- **WHEN** the API description contains a `!ruby/object` tag
- **THEN** the build exits non-zero with a message naming `openapi.yaml`, and no object is created

### Requirement: ADRs and diagrams are read from docs folders
The build SHALL read ADRs from `docs/adr/*.md` in greeter-docs and in the
greeter-http clone, taking each title from the file's first `# ` heading. It
SHALL read diagrams from greeter-docs' `docs/diagrams/*.mmd`. ADRs and diagrams
are ordered by file name.

#### Scenario: ADRs from both repos are returned with their titles
- **WHEN** the source reads fixture folders with two ADRs for greeter-docs and two for greeter-http
- **THEN** it returns four ADRs, each with its repo, file name, title and body, ordered by repo and file name

#### Scenario: Diagrams are returned in file-name order
- **WHEN** the source reads a fixture folder with `c4-container.mmd` and `c4-context.mmd`
- **THEN** it returns two diagrams, `c4-container` first, each with its Mermaid text

### Requirement: The contract matrix is fetched from the Pact Broker
`bin/fetch-sources` SHALL GET `$PACT_BROKER_BASE_URL/matrix?q[][pacticipant]=greeter-acceptance&q[][pacticipant]=greeter-http&q[][branch]=main&latestby=cvp&limit=100` with `Authorization: Bearer $PACT_BROKER_READ_TOKEN` and `Accept: application/hal+json`, through an injected fetcher that follows no redirects and reads at most 5 MiB. On HTTP 200 it SHALL write the body unchanged to `tmp/contracts/matrix.json`.

#### Scenario: The fetch requests the two-sided main matrix
- **WHEN** `bin/fetch-sources` runs with a base URL, a token and a stubbed fetcher that returns 200 with the captured matrix fixture
- **THEN** the fetcher received exactly that URL and those two headers, it was not asked to follow redirects, `tmp/contracts/matrix.json` is byte-identical to the fixture, and the fetch exits zero

### Requirement: A broker outage is recorded and does not fail the build
A refused or reset connection, a DNS failure, a timeout or an HTTP 5xx SHALL be recorded under `tmp/contracts/` as an outage with its reason (`HTTP <3 digits>` or a named error class) and no body. The fetch SHALL print a `::warning::` saying contract status is unavailable and exit zero. A TLS error, or a reason of any other form, is not an outage and SHALL fail the fetch.

#### Scenario: A timeout is recorded as an outage
- **WHEN** the stubbed fetcher raises a timeout
- **THEN** the fetch exits zero, prints a line starting `::warning::` that contains `contract status unavailable`, writes an outage record, and writes no `tmp/contracts/matrix.json`

#### Scenario: A broker 5xx is recorded without its body
- **WHEN** the stubbed fetcher returns HTTP 503 with body `upstream down`
- **THEN** the fetch exits zero, prints a `::warning::` line containing `503`, and no file under `tmp/contracts/` contains `upstream down`

#### Scenario: TLS error fails the build
- **WHEN** the stubbed fetcher raises `OpenSSL::SSL::SSLError` with message `certificate verify failed`
- **THEN** the fetch exits non-zero with a message containing `TLS verification failed` and `OpenSSL::SSL::SSLError`, not containing `certificate verify failed`, prints no `::warning::` line, and writes nothing under `tmp/contracts/`

#### Scenario: Outage reason must match the allowed pattern
- **WHEN** the stubbed fetcher raises an anonymous subclass of `SocketError`, whose class has no name, so its reason is neither `HTTP <3 digits>` nor a named class
- **THEN** the fetch exits non-zero with a message containing `outage reason`, prints no line starting `::warning::`, and writes nothing under `tmp/contracts/`

### Requirement: A rejected or misdirected broker request fails the fetch
HTTP 401 or 403 SHALL fail the fetch with a message that the read token was rejected. HTTP 404 SHALL fail with a message to check `PACT_BROKER_BASE_URL` and the pacticipant names. Any other non-200 status SHALL fail and name the status. Only the status code is read on these paths; the body is never read, stored or echoed.

#### Scenario: A 401 says the token was rejected
- **WHEN** the stubbed fetcher returns 401 with the captured `matrix-401.json` body
- **THEN** the fetch exits non-zero, its error output contains `401` and `token was rejected`, does not contain `Unauthorized`, and nothing is written under `tmp/contracts/`

#### Scenario: A 404 points at the base URL and pacticipants
- **WHEN** the stubbed fetcher returns 404
- **THEN** the fetch exits non-zero and its error output contains `404`, `PACT_BROKER_BASE_URL`, `greeter-acceptance` and `greeter-http`

#### Scenario: A redirect is not followed and fails
- **WHEN** the stubbed fetcher returns 302
- **THEN** the fetch exits non-zero, its error output contains `302`, and the fetcher was called once

### Requirement: Broker settings are checked before fetching
A missing or non-https `PACT_BROKER_BASE_URL` SHALL fail the fetch. A missing `PACT_BROKER_READ_TOKEN` SHALL be recorded as "not fetched" and exit zero only when `GITHUB_EVENT_NAME` is `pull_request`; on any other event it SHALL fail the fetch. No request is made in any of these cases.

#### Scenario: A pull request without a token is not fetched
- **WHEN** `bin/fetch-sources` runs with `GITHUB_EVENT_NAME=pull_request`, a valid base URL and no token
- **THEN** the fetcher is not called, a "not fetched" record is written, and the fetch exits zero

#### Scenario: A push without a token fails
- **WHEN** `bin/fetch-sources` runs with `GITHUB_EVENT_NAME=push`, a valid base URL and no token
- **THEN** the fetcher is not called and the fetch exits non-zero with a message containing `PACT_BROKER_READ_TOKEN` and `push`

#### Scenario: A missing or http base URL fails
- **WHEN** `PACT_BROKER_BASE_URL` is unset, or is `http://greeterhq.pactflow.io`
- **THEN** the fetcher is not called and the fetch exits non-zero with a message containing `PACT_BROKER_BASE_URL` and `https`

### Requirement: Broker URL is validated before any request
`PACT_BROKER_BASE_URL` SHALL be an absolute `https` URL with a host and no userinfo, query or fragment. Otherwise the fetch SHALL fail before any request, naming the variable and the rule broken but not echoing its value. The matrix URL SHALL be the base URL without a trailing `/`, plus `/matrix` and the fixed query. The build SHALL apply the same rule to the recorded `broker_url`.

#### Scenario: Userinfo is rejected
- **WHEN** `PACT_BROKER_BASE_URL` is `https://reader:s3cret@greeterhq.pactflow.io`
- **THEN** the fetcher is not called and the fetch exits non-zero with a message containing `PACT_BROKER_BASE_URL` and `userinfo`, and no output contains `s3cret`

#### Scenario: Query or fragment is rejected
- **WHEN** `PACT_BROKER_BASE_URL` is `https://greeterhq.pactflow.io/?x=1`, or `https://greeterhq.pactflow.io/#top`
- **THEN** the fetcher is not called and the fetch exits non-zero with a message containing `PACT_BROKER_BASE_URL` and `query` or `fragment` respectively

#### Scenario: Matrix URL is built from fixed parts
- **WHEN** `PACT_BROKER_BASE_URL` is `https://greeterhq.pactflow.io/`, and again `https://greeterhq.pactflow.io/broker`
- **THEN** the fetcher is called with `https://greeterhq.pactflow.io/matrix?` and `https://greeterhq.pactflow.io/broker/matrix?` respectively, each followed by exactly the fixed query, with no `//` after the host

#### Scenario: Build rechecks the broker URL
- **WHEN** `tmp/contracts/fetch.json` has `broker_url` `https://reader:s3cret@greeterhq.pactflow.io`
- **THEN** the build exits non-zero with a message containing `tmp/contracts/fetch.json`, `broker_url` and `userinfo`, not containing `s3cret`, and publishes nothing

### Requirement: The broker token is never echoed
No output, error message or file written by the fetch or the build SHALL contain the value of `PACT_BROKER_READ_TOKEN`.

#### Scenario: The broker token is not echoed on failure
- **WHEN** the fetch runs with token `pb-secret-123` and the stubbed fetcher raises an error whose message contains `pb-secret-123`, and again returns 500
- **THEN** neither run's output, error output nor any file under `tmp/contracts/` contains `pb-secret-123`

### Requirement: The contract matrix is validated before use
The build SHALL read `tmp/contracts/`. Each `matrix[]` row SHALL have string `consumer.name` and `consumer.version.number`, `consumer.version.environments` as objects with a string `name`, `provider.version` null or likewise shaped, and `verificationResult` null or with boolean `success` and ISO 8601 `verifiedAt`. Anything else SHALL fail the build naming the file and field. Unknown fields are ignored.

#### Scenario: The captured matrix is read
- **WHEN** the source reads the captured `matrix-greeter-http-main.json`
- **THEN** it returns four rows in response order: the first with consumer version `c177381c6af2a84b0f69abba0cfa9db3d7dc7f38` in `stage` and `prod`, provider version `a72479115e0aba05ba6070fadeb164889e32be18` in `stage` and `prod`, passed at `2026-12-01T15:17:35Z`; the last two failed against provider version `7dc4371a910f26f70838ad2b98112c414ddb1565` with no environments

#### Scenario: A missing field fails the build and is named
- **WHEN** the matrix fixture's second row has no `consumer.version.number`
- **THEN** the build exits non-zero with a message containing `tmp/contracts/matrix.json` and `matrix[1].consumer.version.number`

#### Scenario: A field of the wrong type fails the build and is named
- **WHEN** the matrix fixture's first row has `verificationResult.success` `"true"` (a string)
- **THEN** the build exits non-zero with a message containing `tmp/contracts/matrix.json` and `matrix[0].verificationResult.success`

#### Scenario: A matrix that is not JSON fails the build
- **WHEN** `tmp/contracts/matrix.json` is not valid JSON, or has no `matrix` array
- **THEN** the build exits non-zero with a message containing `tmp/contracts/matrix.json` and, for the second case, `matrix`

#### Scenario: A build without a fetch record fails
- **WHEN** `tmp/contracts/` holds neither a matrix nor an outage or "not fetched" record
- **THEN** the build exits non-zero with a message containing `tmp/contracts/` and `bin/fetch-sources`

### Requirement: A matrix row without a verification is not verified
A row whose `verificationResult` is null SHALL be returned as "not verified", whether or not its `provider.version` is also null.

#### Scenario: Null verification rows are not verified
- **WHEN** the source reads the derived not-verified fixture, whose first row has `verificationResult` and `provider.version` null and whose second row has only `verificationResult` null
- **THEN** both rows are returned as "not verified", the first with no provider version and the second with its provider version

### Requirement: An empty matrix is valid
A matrix with no rows SHALL be returned as an empty matrix and SHALL NOT fail the build.

#### Scenario: An empty matrix is read
- **WHEN** the source reads the derived empty fixture (`"matrix": []`)
- **THEN** it returns a recorded matrix with no rows and no error

### Requirement: SLO definitions are read from greeter-http
The build SHALL read `tmp/repos/greeter-http/docs/slos.yaml` as plain YAML data (no aliases, tags or object loading). It SHALL use the file only if its `schema` is `greeterhq.slos.v1` and each `slos[]` entry has a string `name` and `description`, a numeric `objective` and an integer `window_days`. A missing or unparsable file, another schema, or a missing field SHALL fail the build and name the file.

#### Scenario: The real SLO definitions are read
- **WHEN** the source reads the committed fixture `slo/slos.yaml`, copied from greeter-http main
- **THEN** it returns `availability` (objective `0.999`, window 28 days) and then `latency_p95` (objective `300`, unit `ms`, percentile `95`, window 28 days), each with its description

#### Scenario: SLO definitions with the wrong schema fail the build and are named
- **WHEN** the source reads the fixture `slo/slos-wrong-schema.yaml`, whose `schema` is `greeterhq.slos.v0`
- **THEN** the build exits non-zero with a message containing `tmp/repos/greeter-http/docs/slos.yaml` and `schema`

#### Scenario: SLO definitions that cannot be parsed fail the build and are named
- **WHEN** `slos.yaml` is not valid YAML, or contains a `!ruby/object` tag
- **THEN** the build exits non-zero with a message containing `tmp/repos/greeter-http/docs/slos.yaml`, and no object is created

#### Scenario: An SLO definition with a missing field fails the build and is named
- **WHEN** the second `slos[]` entry of a copy of the fixture `slo/slos.yaml` has no `objective`
- **THEN** the build exits non-zero with a message containing `tmp/repos/greeter-http/docs/slos.yaml` and `slos[1].objective`

### Requirement: The SLO report is validated before use
When `tmp/reports/greeter-http/slo-report.json` exists, the build SHALL use it only if it is a JSON object with `schema` `greeterhq.slo-report.v1`, an ISO 8601 `generated_at`, a string `stack`, and a `slos` list whose entries have a string `name` and `objective`, `window_days`, `sli`, `budget_remaining`, `burn_rate_1h` and `burn_rate_6h` each a number or null. Anything else SHALL fail the build and name the file.

#### Scenario: The real SLO report is read
- **WHEN** the source reads the committed fixture `slo/slo-report-null-figures.json`, the `slo-report.json` of `slo-report.yml` run 47507274713 copied in as a file
- **THEN** it returns `generated_at` `2026-12-05T10:02:18Z`, stack `greeter-http-prod`, `availability` with all four figures null, and `latency_p95` with `sli` `170.07274096581054` and the other three figures null

#### Scenario: A healthy SLO report is read
- **WHEN** the source reads the derived fixture `slo/slo-report-healthy.json`
- **THEN** it returns every figure of `availability` as a number, and `latency_p95` with a numeric `sli`

#### Scenario: An SLO report with the wrong schema fails the build and is named
- **WHEN** `tmp/reports/greeter-http/slo-report.json` is the fixture `slo/slo-report-wrong-schema.json`, whose `schema` is `greeterhq.slo-report.v0`
- **THEN** the build exits non-zero with a message containing `tmp/reports/greeter-http/slo-report.json` and `schema`

#### Scenario: An SLO report that is not JSON fails the build and is named
- **WHEN** `tmp/reports/greeter-http/slo-report.json` is the fixture `slo/slo-report-invalid.json`, which is not valid JSON
- **THEN** the build exits non-zero with a message containing `tmp/reports/greeter-http/slo-report.json`

#### Scenario: An SLO report figure of the wrong type fails the build and is named
- **WHEN** a copy of `slo/slo-report-healthy.json` has `slos[0].sli` `"0.9996"` (a string)
- **THEN** the build exits non-zero with a message containing `tmp/reports/greeter-http/slo-report.json` and `slos[0].sli`

### Requirement: A missing SLO report is not an error
With no `tmp/reports/greeter-http/slo-report.json`, the source SHALL return the definitions with "no report" and the build SHALL continue. When `tmp/reports/greeter-http/fetch.json` records that the report was not fetched, the source SHALL return "not fetched" instead. A record with another schema or state SHALL fail the build and name the file.

#### Scenario: No report returns the definitions without figures
- **WHEN** the source reads the fixture `slo/slos.yaml` and `tmp/reports/greeter-http/` does not exist
- **THEN** it returns both definitions in the "no report" state without raising

#### Scenario: A not fetched record returns not fetched
- **WHEN** `tmp/reports/greeter-http/` holds only a `fetch.json` with state `not_fetched`
- **THEN** the source returns both definitions in the "not fetched" state without raising

#### Scenario: An unknown fetch record fails the build and is named
- **WHEN** `tmp/reports/greeter-http/fetch.json` has `state` `fetched-ish`
- **THEN** the build exits non-zero with a message containing `tmp/reports/greeter-http/fetch.json` and `state`

### Requirement: SLO report figures are matched to definitions by name
The SLO view SHALL hold one entry per definition, in definition order, each with the figures of the report entry of the same `name`. A report entry with no matching definition SHALL be ignored. A definition with no matching report entry SHALL have no figures.

#### Scenario: A report SLO not in the definitions is ignored
- **WHEN** the view is built in memory from definitions `availability` and `latency_p95` and a report with `availability`, `latency_p95` and `error_rate`
- **THEN** the view has exactly two entries, `availability` then `latency_p95`, and no `error_rate`

#### Scenario: A defined SLO missing from the report has no figures
- **WHEN** the view is built in memory from definitions `availability` and `latency_p95` and a report with only `availability`
- **THEN** `availability` has the report's figures and `latency_p95` has none
