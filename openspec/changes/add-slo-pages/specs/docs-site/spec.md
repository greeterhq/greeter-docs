# Spec Delta

## ADDED Requirements

### Requirement: The SLO page shows each defined SLO
`slo.html` SHALL have one section per SLO in `slos.yaml`, in file order, showing its name, description, objective and window. An objective with a `unit` SHALL read as `<objective> <unit> p<percentile>`; one without SHALL read as a percentage. The window SHALL read as `<window_days> days`.

#### Scenario: The SLO page shows the real definitions
- **WHEN** the site is published with the fixture `slo/slos.yaml` and the fixture `slo/slo-report-healthy.json`
- **THEN** `slo.html` has two SLO sections, `availability` then `latency_p95`, each with its description; `availability` shows `99.9%` and `latency_p95` shows `300 ms p95`, and both show `28 days`

### Requirement: The SLO page shows the report's figures
Each SLO section SHALL show the report's SLI, error budget remaining, and 1h and 6h burn rates, and the page SHALL show the report's `generated_at` and `stack`. A null figure SHALL read "no data in the window", never `0`. For `latency_p95`, budget remaining and both burn rates SHALL always read "not applicable (latency has no error budget)", whatever the report holds and whether or not there is a report.

#### Scenario: A healthy report shows every figure
- **WHEN** the site is published with the fixture `slo/slos.yaml` and the fixture `slo/slo-report-healthy.json`
- **THEN** the `availability` section shows SLI `99.96%`, budget remaining `60%`, 1h burn rate `0.4` and 6h burn rate `0.5`; the `latency_p95` section shows SLI `170 ms` and "not applicable (latency has no error budget)" for budget remaining and both burn rates; and the page shows `2026-12-05T10:02:18Z` and `greeter-http-prod`

#### Scenario: An exhausted budget is shown as reported
- **WHEN** the site is published with the fixture `slo/slo-report-budget-exhausted.json`, whose `availability` has `sli` `0.998`, `budget_remaining` `-1.0`, `burn_rate_1h` `2.5` and `burn_rate_6h` `1.8`
- **THEN** the `availability` section shows SLI `99.8%`, budget remaining `-100%`, 1h burn rate `2.5` and 6h burn rate `1.8`, not clamped to 0

#### Scenario: Percentages keep up to three decimals
- **WHEN** the site is published with a copy of `slo/slo-report-healthy.json` whose `availability` has `sli` `0.99996`
- **THEN** the `availability` section shows SLI `99.996%`, and shows neither `100%` nor `99.99%` for it

#### Scenario: Null figures say no data in the window
- **WHEN** the site is published with the fixture `slo/slos.yaml` and the captured fixture `slo/slo-report-null-figures.json`
- **THEN** the `availability` section shows "no data in the window" for its SLI, budget remaining and both burn rates; the `latency_p95` section shows SLI `170 ms` and "not applicable (latency has no error budget)" for the other three; and no figure cell reads `0`

#### Scenario: Latency budget and burn rates are not applicable even when reported
- **WHEN** the site is published with a copy of `slo/slo-report-healthy.json` whose `latency_p95` has `sli` null, `budget_remaining` `0.5`, `burn_rate_1h` `1.2` and `burn_rate_6h` `0.8`
- **THEN** the `latency_p95` section shows "no data in the window" for its SLI and "not applicable (latency has no error budget)" for budget remaining and both burn rates, and shows neither `50%`, `1.2` nor `0.8`

### Requirement: The SLO page says when there is no report
With no report, every SLO section SHALL still show its definition, and its report figures SHALL read "no report yet". When the report was not fetched, the page SHALL say "SLO report unavailable (not fetched)". A defined SLO missing from the report SHALL show "no report yet" for its report figures. Figures marked not applicable keep that text.

#### Scenario: No report shows the definitions and no report yet
- **WHEN** the site is published with the fixture `slo/slos.yaml` and no report
- **THEN** `slo.html` shows both definitions; `availability`'s four figures and `latency_p95`'s SLI read "no report yet"; `latency_p95`'s budget remaining and both burn rates read "not applicable (latency has no error budget)"; and the page shows no `generated_at`

#### Scenario: A pull request without a token says not fetched
- **WHEN** the site is published with the fixture `slo/slos.yaml` and an SLO source in the "not fetched" state
- **THEN** `slo.html` contains "SLO report unavailable (not fetched)" and shows both definitions

#### Scenario: A defined SLO missing from the report says no report yet
- **WHEN** the site is published with the fixture `slo/slos.yaml` and a copy of `slo/slo-report-healthy.json` without `latency_p95`
- **THEN** the `availability` section shows its figures, and the `latency_p95` section's SLI reads "no report yet" and its other three figures read "not applicable (latency has no error budget)"

### Requirement: The SLO page links to the CloudWatch dashboard
`slo.html` SHALL link to `https://eu-west-2.console.aws.amazon.com/cloudwatch/home?region=eu-west-2#dashboards/dashboard/greeter-http-prod-slo` with `rel="noopener noreferrer"`, whether or not a report was downloaded. It SHALL render no other URL from the definitions or the report.

#### Scenario: The dashboard link is shown with and without a report
- **WHEN** the site is published with the fixture `slo/slo-report-healthy.json`, and again with no report
- **THEN** both `slo.html` pages have one `<a>` whose `href` is the dashboard URL and whose `rel` is `noopener noreferrer`

### Requirement: SLO values render escaped
Every value on `slo.html` taken from `slos.yaml` or the report SHALL be HTML-escaped and SHALL appear only as element text, never in an attribute.

#### Scenario: A script in an SLO value is escaped
- **WHEN** a copy of `slo/slos.yaml` has `description` `<script>alert(1)</script>` and a copy of `slo/slo-report-healthy.json` has `stack` `<script>alert(1)</script>`
- **THEN** `slo.html` does not contain `<script>alert(1)</script>`, contains `&lt;script&gt;alert(1)&lt;/script&gt;` as element text, and no attribute value contains `script` or `alert`

## REMOVED Requirements

### Requirement: The SLO page is a placeholder
**Reason**: `slo.html` now renders greeter-http's SLO definitions and latest prod SLO report.
**Migration**: See "The SLO page shows each defined SLO", "The SLO page shows the report's figures" and "The SLO page says when there is no report".
