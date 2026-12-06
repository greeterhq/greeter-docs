# Design

## Context

See proposal.md for why. Today `bin/build-docs` wires `NullSloSource`, whose
`slos` returns `:not_yet_available`, and `ErbHtmlPublisher` renders `slo.html`
from `placeholder.erb` (its only user). `Build#documents` reads `slos` without
`attempt`, so an SLO source cannot fail the build today.

`bin/fetch-sources` runs `FetchSources` (clones and CI traces, then
`DeployedTraceFetch` for greeter-http's prod smoke trace) and, only if that
returned 0, `ContractFetch`. `DeployedTraceFetch` is the model for the new
step: REST runs endpoint, re-checked run, live artifact, exact file, and
`FileUtils.rm_rf` plus a failure naming the run ID on any failed check.

Two existing specs pin `bin/fetch-sources` behaviour:

- `spec/bin/fetch_sources_spec.rb` "Fetch issues the expected commands"
  asserts the exact list of commands `FetchSources#call` runs.
- `spec/bin/contract_fetch_spec.rb` "bin/fetch-sources order" loads the script
  with `FetchSources` and `ContractFetch` stubbed; an unstubbed new step would
  run real `gh`.

Observed in the workspace on 2026-12-05: `tmp/repos/greeter-http` is a stale
clone at `ff82805` and has neither `docs/slos.yaml` nor
`.github/workflows/slo-report.yml`. greeter-http main is
`c91e4ae895de1a399111dac85fc0da192128f977`, where both exist (`slos.yaml`
last changed in `c352bc56a5c899e6b56006d7d228de2ba2187710`). The tests and
tasks therefore never read `tmp/repos` or `tmp/reports`: they use fixtures
committed under `spec/fixtures/slo/` (D6), and no task needs a fresh
`bin/fetch-sources` run.

## Goals / Non-Goals

**Goals:**
- Same trust model as the prod smoke trace: fetch re-checks the run and the
  artifact shape; build validates the content.
- Keep the matching of report to definitions in the domain, testable with
  in-memory models.
- Leave `FetchSources#call` and its command list untouched.

**Non-Goals:**
- A shared "workflow artifact fetch" abstraction for `DeployedTraceFetch` and
  the new step (see D1, alternative).
- Interpreting figures (healthy / at risk labels, colours). Figures are shown
  as reported.

## Decisions

### D1. A separate `SloReportFetch`, called from `bin/fetch-sources`

New `GreeterDocs::SloReportFetch` in `lib/greeter_docs/slo_report_fetch.rb`. It
takes `root:`, `env:`, `runner:`, `out:` and `err:`, and `#call` returns an exit
status. The default runner is `Open3.capture3` with `FetchSources::CHILD_ENV`
and `chdir: root`, as `FetchSources#capture` does.

`bin/fetch-sources` runs `FetchSources`, then `ContractFetch`, then
`SloReportFetch`, each only if the previous returned 0, and exits with the
first non-zero status. Running it outside `FetchSources#call` keeps the "Fetch
issues the expected commands" example valid. The "bin/fetch-sources order"
examples must stub `SloReportFetch` as they stub `ContractFetch`; that spec
edit is part of the red tests (task 1.9) and adds order examples for the new
step.

*Alternative considered:* generalise `DeployedTraceFetch` with an `events:`
option and an optional sha check, and add greeter-http's report to
`DEPLOYED_TRACES`. Rejected: it changes `FetchSources#call`'s command list (an
existing tagged example), its messages say "prod smoke trace", and the report
has no `sha` to check. The duplication is about 60 lines.

### D2. Fetch steps

1. `FileUtils.rm_rf(tmp/reports/greeter-http)` so no stale report survives.
2. If `env['GH_TOKEN']` is empty and `env['GITHUB_EVENT_NAME']` is
   `pull_request`: write `tmp/reports/greeter-http/fetch.json`
   `{"schema": "greeterhq.slo-report-fetch.v1", "state": "not_fetched"}`, say
   so, return 0. No command runs.
3. `gh api 'repos/greeterhq/greeter-http/actions/workflows/slo-report.yml/runs?branch=main&status=success&per_page=1'`;
   take `workflow_runs[0]`. Usable only if it is a Hash, `path` is
   `.github/workflows/slo-report.yml`, `head_branch` is `main`, `event` is in
   `%w[schedule workflow_dispatch]` and `id` is all digits. Otherwise say
   "no SLO report (…)" and return 0.
4. `gh api repos/greeterhq/greeter-http/actions/runs/<id>/artifacts`; require
   an entry named `slo-report` with `expired == false`. Otherwise say and
   return 0.
5. `gh run download <id> -R greeterhq/greeter-http -n slo-report -D tmp/reports/greeter-http`.
6. Require `Dir.children(dir) == ['slo-report.json']`; otherwise `rm_rf(dir)`
   and fail "greeter-http: SLO report from run <id> refused: the artifact must
   hold only slo-report.json".

No content check at fetch time: the build validates the JSON (D5). A failed
`gh` command or an unexpected listing shape fails as in `DeployedTraceFetch`.
Every line goes through `LogSafe.line` after redacting `GH_TOKEN` (and
`PACT_BROKER_READ_TOKEN`, for parity with `FetchSources::SECRETS`).

No other event is allowed without a token: on `push` or `schedule` with no
`GH_TOKEN`, `FetchSources` has already failed at the first clone, so
`SloReportFetch` is never reached.

### D3. Domain models

In `lib/greeter_docs/domain/slo.rb`, no I/O:

- `SloDefinition = Data.define(:name, :description, :objective, :unit, :percentile, :window_days)`
- `SloFigures = Data.define(:sli, :budget_remaining, :burn_rate_1h, :burn_rate_6h)`
  (each a Numeric or nil)
- `SloReport = Data.define(:generated_at, :stack, :figures)`; `figures` maps
  name to `SloFigures`.
- `SloView = Data.define(:state, :generated_at, :stack, :entries)`, `state` one
  of `:reported`, `:no_report`, `:not_fetched`; `Entry = Data.define(:definition, :figures)`.
  `SloView.build(definitions:, report:, state:)` returns one entry per
  definition in order, with `report.figures[name]` or nil. Report names with
  no definition are dropped.

`DocsModel#slos` holds an `SloView`. The `SloSource` port doc changes to
"@return [Domain::SloView]".

### D4. `FileSloSource` reads definitions

`Adapters::FileSloSource.new(workspace_root:)` reads
`tmp/repos/greeter-http/docs/slos.yaml` with `Limits.read` and `Limits.yaml`
(plain YAML, 5 MiB cap), so a custom tag is refused as it is for
`openapi.yaml`. Every error message starts with the repo-relative path. Checks:
`schema == 'greeterhq.slos.v1'`, `slos` a list, and per entry
`name` and `description` strings, `objective` Numeric, `window_days` Integer,
`unit` nil or String, `percentile` nil or Integer. Failures name the field as
`slos[<i>].<field>`. Values are echoed only through `LogSafe.value`. Other keys
(`sli`, `alarms`, `alarm`, `service`) are ignored.

A missing `slos.yaml` fails the build. The file is on greeter-http main and
the clone is fetched on every run, so its absence means the fetch did not run
or greeter-http moved the file.

### D5. `FileSloSource` reads the report

If `tmp/reports/greeter-http/slo-report.json` exists: `Limits.read`,
`JSON.parse`, then require a Hash with `schema == 'greeterhq.slo-report.v1'`,
`generated_at` a String that `Time.iso8601` accepts, `stack` a String, `slos`
an Array of Hashes with String `name` and each of `objective`, `window_days`,
`sli`, `budget_remaining`, `burn_rate_1h`, `burn_rate_6h` Numeric or nil.
`objective` and `window_days` are validated but not shown: the page shows the
definition's values. Failures name the file and `slos[<i>].<field>`.

Else if `tmp/reports/greeter-http/fetch.json` exists: require
`schema == 'greeterhq.slo-report-fetch.v1'` and `state == 'not_fetched'`,
giving `:not_fetched`. Else `:no_report`.

`Build#documents` reads `slos` through `attempt`, so an SLO `SourceError` is
collected with the other source errors and printed through `LogSafe.line`.

### D6. Fixtures

All fixtures are committed under `spec/fixtures/slo/`. Examples copy them into
a temp workspace (`tmp/repos/greeter-http/docs/slos.yaml`,
`tmp/reports/greeter-http/slo-report.json`) and never read the real `tmp/`.
No example calls `gh` or the network: fetch examples use
`SpecHelpers::StubRunner`, and the default-runner example stubs
`Open3.capture3`.

Copied in as files, unchanged (task 1.1):

| Fixture | Source | SHA-256 |
|---|---|---|
| `spec/fixtures/slo/slos.yaml` | greeter-http `docs/slos.yaml` at main `c91e4ae895de1a399111dac85fc0da192128f977` (file last changed in `c352bc5`) | `234c20bf8b77686e0caaa546d8b4558480f7521f7c917623ff6c43b5e977d341` |
| `spec/fixtures/slo/slo-report-null-figures.json` | `slo-report.json` in artifact `slo-report` (id 15927291842) of `slo-report.yml` run 47507274713 (`workflow_dispatch`, main, head `420e3eb575f41941dcb11f461ef23a90f703eba8`), produced by greeter-http `bin/slo-report`, downloaded with gh 2.106.0 | `c4f6590d7628366f6b4c2f74ac39e4e1052504aaa939bf8c57cdcadf2a7361c1` |

Task 1.1 takes both files from a one-off download into a temp directory
outside the repo (`gh api` for `slos.yaml` at that commit, `gh run download`
for the artifact), not from `tmp/repos` or `bin/fetch-sources`. The artifact
expires at 2027-03-05T10:02:10Z; after that, the committed fixture is the only
copy.

The captured report:

```json
{
  "schema": "greeterhq.slo-report.v1",
  "generated_at": "2026-12-05T10:02:18Z",
  "stack": "greeter-http-prod",
  "slos": [
    { "name": "availability", "objective": 0.999, "window_days": 28,
      "sli": null, "budget_remaining": null, "burn_rate_1h": null, "burn_rate_6h": null },
    { "name": "latency_p95", "objective": 300, "window_days": 28,
      "sli": 170.07274096581054, "budget_remaining": null, "burn_rate_1h": null, "burn_rate_6h": null }
  ]
}
```

Derived, each an edit of a copy of a captured fixture, differing only in the
fields listed, all in `spec/fixtures/slo/`:

| Fixture | Change from the capture |
|---|---|
| `slos-wrong-schema.yaml` | `schema: greeterhq.slos.v0` |
| `slo-report-healthy.json` | `availability`: `sli` 0.9996, `budget_remaining` 0.6, `burn_rate_1h` 0.4, `burn_rate_6h` 0.5 |
| `slo-report-budget-exhausted.json` | `availability`: `sli` 0.998, `budget_remaining` -1.0, `burn_rate_1h` 2.5, `burn_rate_6h` 1.8 |
| `slo-report-wrong-schema.json` | `schema: greeterhq.slo-report.v0` |
| `slo-report-invalid.json` | the capture truncated after its first line (not valid JSON) |

"No report" is the absence of `tmp/reports/greeter-http/` in the temp
workspace, not a fixture. The missing-field, wrong-type, missing-SLO,
latency-with-figures, three-decimal SLI, script and unknown-record cases are built in the
examples from copies of these fixtures, since each varies one value.

### D7. Page

New `templates/slo.erb`, rendered by `ErbHtmlPublisher` with locals from a new
`Adapters::SloPage.locals(view)` (like `ContractsPage`). `placeholder.erb` is
removed. Every sourced value goes through `h` and appears only as element text.
The only attributes are fixed: section ids, if any, come from the definition
index, not the name; the dashboard link is the constant
`SloPage::DASHBOARD_URL` with `rel="noopener noreferrer"`.

Page layout: a heading, a line naming greeter-http and the report's `stack`
and `generated_at` (only when `:reported`), the "SLO report unavailable (not
fetched)" line (only when `:not_fetched`), the dashboard link, then one
`<section>` per entry with name, description, a definition list for
objective and window, and a definition list for SLI, error budget remaining,
1h burn rate and 6h burn rate.

### D8. Figure text

Per figure, the first matching row wins:

| Case | Figure text |
|---|---|
| `latency_p95`, and the figure is budget remaining, 1h or 6h burn rate | "not applicable (latency has no error budget)", in every state and whatever the report holds |
| state `:not_fetched` | "SLO report unavailable (not fetched)" |
| state `:no_report`, or the entry has no figures | "no report yet" |
| figure nil | "no data in the window" |
| figure present | formatted (D9) |

The first row is keyed on the SLO name `latency_p95`, as the requirement
states, so `SloPage` holds `NO_BUDGET = %w[latency_p95]`. The report's latency
budget and burn-rate values are still validated (D5) but never shown. A null
SLI on either SLO, and any null availability figure, reads "no data in the
window".

*Alternative considered:* key the row on the definition having a `percentile`,
which is how greeter-http's `BuildSloReport` decides. Not chosen: the
requirement names `latency_p95`, and a second percentile SLO would need its own
decision.

### D9. Formatting

- Percentage: `value * 100` rounded to 3 decimals, trailing zeros and point
  dropped, plus `%`: 0.999 → `99.9%`, 0.9996 → `99.96%`, 0.99996 → `99.996%`,
  0.6 → `60%`, -1.0 → `-100%`. The docs-site scenario "Percentages keep up to
  three decimals" checks the 0.99996 case.
- Objective: with `unit`, `<objective> <unit> p<percentile>` (`300 ms p95`);
  without, a percentage (`99.9%`).
- SLI: with `unit`, rounded to a whole number plus the unit (`170 ms`);
  without, a percentage.
- Budget remaining: a percentage of the budget. Not clamped. Burn rates and
  budget are formatted for availability only (D8).
- Burn rate: rounded to 2 decimals, trailing zeros dropped (`0.4`, `14.4`).
- Window: `<window_days> days`.
- `generated_at`: as UTC ISO 8601 (`2026-12-05T10:02:18Z`).

## Risks / Trade-offs

- [Existing specs change] `null_sources_spec.rb`, the SLO placeholder publisher
  example, `build_spec.rb` (wires `NullSloSource`), `helpers.rb` (default
  `slos: :not_yet_available`) and the `bin/fetch-sources` order examples must
  change because the behaviour they pin is removed or extended. → All edits
  happen in group 1 with the guard open, before any implementation, and are
  shown red for the right reason; none is edited later to make code pass.
- [The report is weekly] Figures can be up to a week old. → The page shows
  `generated_at`.
- [Stale local clone] The current `tmp/repos/greeter-http` predates
  `slos.yaml`, so a local `bin/build-docs` fails until `bin/fetch-sources` is
  re-run. → No task depends on it: tests use committed fixtures, and the live
  fetch and build are checked by the pull request's docs workflow run (see
  tasks.md, Workflow follow-up).
- [Name-keyed rule] If greeter-http renames `latency_p95` or adds another
  latency SLO, its budget and burn rates show as reported (or "no data in the
  window") until `NO_BUDGET` is updated. → The page shows nothing wrong for
  availability-style SLOs; the rule is one constant.
- [Artifact retention] If no `slo-report.yml` run succeeds within the artifact
  retention period, the page falls back to "no report yet". → Accepted; not an
  error by design.

## Migration Plan

No data migration. Deploy is the normal docs workflow run; rollback is a revert
of the change commits. No repo setting changes.

## Open Questions

- On a fork pull request, `actions/create-github-app-token` has no private key,
  so today the job may stop before `bin/fetch-sources` runs, and with an empty
  `GH_TOKEN` `FetchSources` fails at the first clone before `SloReportFetch` is
  reached. The "not fetched" path is specified and tested at the
  `SloReportFetch` level only; making it reachable end to end on a fork pull
  request is outside this change.
