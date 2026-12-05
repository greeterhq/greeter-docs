# Spec Delta

## ADDED Requirements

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

## REMOVED Requirements

### Requirement: SLOs are not yet available
**Reason**: Replaced by `FileSloSource`, which reads greeter-http's SLO definitions and its latest prod SLO report.
**Migration**: The SLO source now returns an SLO view; see "SLO definitions are read from greeter-http", "The SLO report is validated before use" and "A missing SLO report is not an error".
