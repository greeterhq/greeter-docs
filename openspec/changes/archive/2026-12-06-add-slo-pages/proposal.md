# Proposal

## Why

`slo.html` says "not yet available", but greeter-http now defines its SLOs in
`docs/slos.yaml` and publishes a weekly prod SLO report from
`.github/workflows/slo-report.yml` (artifact `slo-report`). Readers of the live
docs cannot see the objectives or how prod is doing against them without
opening CloudWatch.

## What Changes

- **BREAKING (internal):** `NullSloSource`, the docs-sources requirement "SLOs
  are not yet available" and the docs-site requirement "The SLO page is a
  placeholder" are removed. `templates/placeholder.erb` loses its last user and
  is removed.
- `bin/fetch-sources` gains an SLO report step for greeter-http. It reads the
  latest successful `slo-report.yml` run on main from the REST workflow-runs
  endpoint, re-checks its path, branch and event (`schedule` or
  `workflow_dispatch` only), and downloads the live `slo-report` artifact into
  `tmp/reports/greeter-http/` only if it holds exactly `slo-report.json`. It
  uses the existing docs-reader `GH_TOKEN`. A failed check removes the download
  and fails naming the run ID. No usable run, or a missing or expired artifact,
  downloads nothing and passes. With no token on a pull request it records
  "not fetched" and passes.
- A new `FileSloSource` behind the existing `SloSource` port reads
  `tmp/repos/greeter-http/docs/slos.yaml` (`greeterhq.slos.v1`) and, when
  present, `tmp/reports/greeter-http/slo-report.json`
  (`greeterhq.slo-report.v1`). A wrong schema or an unparsable file fails the
  build and names the file.
- `slo.html` shows one section per SLO in `slos.yaml`: name, description,
  objective (`99.9%`, `300 ms p95`), window (`28 days`), the report's SLI,
  error budget remaining and 1h and 6h burn rates, the report's `generated_at`
  and `stack`, and a link to the `greeter-http-prod-slo` CloudWatch dashboard.
  A null figure reads "no data in the window"; no report reads "no report
  yet"; no token on a pull request reads "SLO report unavailable (not
  fetched)". `latency_p95`'s budget remaining and burn rates always read "not
  applicable (latency has no error budget)".

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `docs-sources`: the null SLO source is replaced by requirements for reading
  and validating the SLO definitions and the SLO report, and for matching
  report figures to definitions.
- `docs-site`: the SLO page placeholder is replaced by the SLO page.
- `docs-deployment`: `bin/fetch-sources` downloads the SLO report and may write
  `tmp/reports/`.

## Source ports, pages and new dependencies

- **Ports touched:** `SloSource` (now returns an SLO view model instead of
  `:not_yet_available`). No other port changes. `Publisher` renders the new
  page.
- **Pages touched:** `slo.html`.
- **New artifact dependencies (greeter-http only):** `docs/slos.yaml` from the
  existing main clone, and the `slo-report` artifact of
  `.github/workflows/slo-report.yml`. No new secret, token or permission: the
  docs-reader app token already has `contents: read` and `actions: read` on
  greeter-http.

## Non-goals

- SLOs for any repo other than greeter-http, or for any stack other than the
  one the report names.
- Computing SLIs, budgets or burn rates in greeter-docs, or reading CloudWatch.
- Alerting, or rendering the alarms in `slos.yaml`.
- Report history or trends; only the latest report is shown.
- Counting SLO results toward the coverage gate.
- Changing how a fork pull request obtains (or fails to obtain) the app token.

## Impact

- Code: new `SloReportFetch` (next to `DeployedTraceFetch`), `bin/fetch-sources`,
  new domain SLO models, new `FileSloSource`, `Build#documents`, a new SLO page
  helper and `templates/slo.erb`, `ErbHtmlPublisher`, `bin/build-docs`,
  `lib/greeter_docs.rb`; removal of `null_slo_source.rb` and `placeholder.erb`.
- Tests: new committed fixtures under `spec/fixtures/slo/`, including the
  real report from run 47507274713 copied in as a file; new domain, adapter,
  fetch and publisher examples. No example calls `gh` or the network. Existing specs that name `NullSloSource` or `:not_yet_available`
  (`null_sources_spec.rb`, the SLO placeholder publisher example,
  `build_spec.rb`, `helpers.rb`) and the `bin/fetch-sources` order examples
  change with the guard open.
- CI: no change to `.github/workflows/docs.yml`.
