# Tasks

## 1. Red tests

All of group 1 is done with the spec/ guard open; no file under spec/ is edited after 1.12. No example calls `gh` or the network, and none reads the real `tmp/`: fixtures come from `spec/fixtures/slo/`, copied into a temp workspace (design D6).

- [x] 1.1 Copy the captured fixtures into `spec/fixtures/slo/` (design D6): greeter-http `docs/slos.yaml` at `c91e4ae895de1a399111dac85fc0da192128f977` as `slos.yaml`, and the `slo-report.json` of run 47507274713 as `slo-report-null-figures.json`, each taken from a one-off download into a temp directory outside the repo, not from `tmp/repos` or `bin/fetch-sources`; verify each file's SHA-256 matches D6
- [x] 1.2 Add the derived fixtures from design D6 to `spec/fixtures/slo/` (`slos-wrong-schema.yaml`, `slo-report-healthy.json`, `slo-report-budget-exhausted.json`, `slo-report-wrong-schema.json`, `slo-report-invalid.json`); verify the YAML and the three JSON files that should parse do, `slo-report-invalid.json` does not, and each differs from its capture only in the fields D6 lists
- [x] 1.3 Add a spec helper that lays out a temp workspace from `spec/fixtures/slo/` (definitions at `tmp/repos/greeter-http/docs/slos.yaml`, an optional report at `tmp/reports/greeter-http/slo-report.json`, an optional `fetch.json`); verify it is used by 1.5, 1.6 and 1.10 and touches nothing outside the temp directory
- [x] 1.4 Domain spec `spec/domain/slo_spec.rb`, tagged for "SLO report figures are matched to definitions by name" (both scenarios), building `SloView` in memory; verify each fails with `NameError` for the SLO domain constants
- [x] 1.5 Adapter spec `spec/adapters/file_slo_source_spec.rb`, one example per scenario of "SLO definitions are read from greeter-http", "The SLO report is validated before use" and "A missing SLO report is not an error", against the 1.3 workspace; verify each fails with `NameError` for `FileSloSource`
- [x] 1.6 Build examples in `spec/build_spec.rb`: switch the wired SLO source from `NullSloSource` to `FileSloSource` over the 1.3 workspace, and add an untagged example that a wrong-schema report makes `Build#call` exit 1 with a line naming `tmp/reports/greeter-http/slo-report.json`; verify they fail for the missing class
- [x] 1.7 Fetch spec `spec/bin/slo_report_fetch_spec.rb` with `SpecHelpers::StubRunner`, as the prod smoke examples in `spec/bin/fetch_sources_spec.rb` do, one example per scenario of the five docs-deployment SLO report requirements; verify each fails with `NameError` for `SloReportFetch` and no example reaches `Open3`
- [x] 1.8 Untagged example in `spec/bin/slo_report_fetch_spec.rb`: with `Open3.capture3` stubbed, the default runner passes `FetchSources::CHILD_ENV` for every `gh` command (as the SC3 example in `fetch_sources_spec.rb`); verify it fails for the missing class
- [x] 1.9 In the "bin/fetch-sources order" examples of `spec/bin/contract_fetch_spec.rb`, stub `SloReportFetch` too, and add untagged examples that it runs after `ContractFetch` only when both earlier steps returned 0 and that its non-zero status is the script's exit status (design D1); verify the new examples fail for the missing class and the existing ones fail only on the `SloReportFetch` stub
- [x] 1.10 Publisher spec in `spec/adapters/erb_html_publisher_spec.rb`: replace the SLO placeholder example with one example per scenario of the five docs-site SLO requirements, using models built through `FileSloSource` from the 1.3 workspace; include "not applicable (latency has no error budget)" for `latency_p95`'s budget and burn rates in the healthy, null-figures, latency-with-figures, no-report and missing-SLO examples; verify they fail on the missing SLO sections, texts and link
- [x] 1.11 Remove `spec/adapters/null_sources_spec.rb` (its requirement is removed) and change `spec/support/helpers.rb` so the default model's `slos` is an `SloView` in the `:no_report` state built from in-memory definitions; run `bundle exec rspec` and verify the only failures are the new examples and those that reach the SLO domain or `FileSloSource`, each for a missing constant
- [x] 1.12 Stop and report the rspec result; the owner closes the guard and commits the red tests. The planning change is committed by the owner before group 1.

## 2. Domain model

- [x] 2.1 Add `lib/greeter_docs/domain/slo.rb` (design D3) with no I/O, require it from `lib/greeter_docs.rb`, and update the `SloSource` port doc; verify `spec/domain/slo_spec.rb` passes

## 3. SLO source

- [x] 3.1 Add `Adapters::FileSloSource` reading and validating `slos.yaml` (design D4); verify the definition examples in `spec/adapters/file_slo_source_spec.rb` pass
- [x] 3.2 Extend `FileSloSource` to read and validate `slo-report.json` and `fetch.json` (design D5); verify all of `spec/adapters/file_slo_source_spec.rb` passes
- [x] 3.3 Read `slos` through `attempt` in `Build#documents`, wire `FileSloSource.new(workspace_root: root)` in `bin/build-docs`, delete `lib/greeter_docs/adapters/null_slo_source.rb` and its require; verify `spec/build_spec.rb` passes and `grep -rn NullSloSource lib bin` is empty

## 4. Fetch step

- [x] 4.1 Add `GreeterDocs::SloReportFetch` (design D1, D2) with the token check, run and artifact checks, download, file-shape check and log-safe, redacted output; verify `spec/bin/slo_report_fetch_spec.rb` passes
- [x] 4.2 Call `SloReportFetch` from `bin/fetch-sources` after `ContractFetch`, only when both returned 0, exiting with the first non-zero status, and update the script's header comment; verify `spec/bin/contract_fetch_spec.rb` and `spec/bin/fetch_sources_spec.rb` pass

## 5. SLO page

- [x] 5.1 Add `Adapters::SloPage` (design D8, D9, including `NO_BUDGET`) and `templates/slo.erb` (design D7), render `slo.html` from them in `ErbHtmlPublisher`, and remove `templates/placeholder.erb`; verify the SLO examples in `spec/adapters/erb_html_publisher_spec.rb` pass and `grep -rn placeholder lib templates` is empty

## 6. Verify and docs

- [x] 6.1 Run `bundle exec rubocop` and `bundle exec rspec --format progress --format RepoTraceFormatter` with `REPO_TRACE_PATH=tmp/traces/greeter-docs/repo-trace.json`; verify both pass and the coverage-of-self example finds exactly one tagged example per scenario
- [x] 6.2 Run the "The published site has no broken internal links" example (`bundle exec rspec spec/adapters/erb_html_publisher_spec.rb`), whose fixture site now includes `slo.html` built from `spec/fixtures/slo/`; verify it passes, so lychee checks `slo.html` offline
- [x] 6.3 Update the README's list of sources (greeter-http `docs/slos.yaml` and the `slo-report` artifact, no new repo setting); verify the README names both
- [x] 6.4 Run `openspec validate add-slo-pages --strict`; verify it passes

## Workflow follow-up

- The pull request's docs workflow run does the live `bin/fetch-sources`, `bin/build-docs` and lychee check; check that its `_site/slo.html` shows `availability` and `latency_p95` with `99.9%`, `300 ms p95` and `28 days`, the report's `generated_at` and `stack`, and the dashboard link.
- Archive the change in the change PR, as its last commit, because greeter-docs' build gates its own main specs.
