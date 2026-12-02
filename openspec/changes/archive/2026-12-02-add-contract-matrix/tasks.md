# Tasks

## 1. Red tests

- [x] 1.1 With the spec/ guard open, copy `tmp/captured/matrix-greeter-http-main.json` and `tmp/captured/matrix-401.json` unchanged into `spec/fixtures/contracts/`, and verify with `cmp` that both are byte-identical to the captures
- [x] 1.2 Add the derived fixtures from design D10 (`matrix-empty.json`, `matrix-not-verified.json`, `matrix-missing-field.json`, `matrix-wrong-type.json`, `matrix-script.json`), each an edit of a copy of the captured matrix, and verify each parses with `ruby -rjson -e 'JSON.parse(File.read(ARGV[0]))'` and differs from the capture only in the fields D10 lists
- [x] 1.3 Domain spec: `spec/domain/contract_matrix_spec.rb` builds `Domain::ContractMatrix` in memory (recorded with rows, recorded empty, unavailable, not fetched); verify it fails with `NameError` for `ContractMatrix`
- [x] 1.4 Adapter spec: `spec/adapters/pact_broker_contract_source_spec.rb`, one example per docs-sources scenario of "The contract matrix is validated before use", "A matrix row without a verification is not verified" and "An empty matrix is valid", against the fixtures under a temp `tmp/contracts/`; verify each fails for the missing class, not a syntax error
- [x] 1.5 Fetch spec: `spec/bin/contract_fetch_spec.rb` with a stubbed fetcher and env, one example per scenario of "The contract matrix is fetched from the Pact Broker", "A broker outage is recorded and does not fail the build", "A rejected or misdirected broker request fails the fetch", "Broker settings are checked before fetching" and "The broker token is never echoed", except the scenarios owned by 1.13 and 1.14, so no scenario gets two tagged examples; verify each fails for the missing class
- [x] 1.6 Workflow spec: in `spec/workflows/docs_workflow_spec.rb`, add the example for "The broker token and URL reach only the fetch step"; verify it fails on the missing `env` keys
- [x] 1.7 Publisher snapshot spec: in `spec/adapters/erb_html_publisher_spec.rb`, one example per docs-site scenario of the three Contracts page requirements, and retag the SLO placeholder example to "The SLO page is a placeholder" / "The SLO page says not yet available"; verify the new examples fail on the missing matrix table and texts
- [x] 1.8 Retag `spec/adapters/null_sources_spec.rb` to "SLOs are not yet available" / "The null SLO source returns not yet available", covering `NullSloSource` only; add the build example for "An outage renders contract status unavailable" in `spec/build_spec.rb`; update `spec/support/helpers.rb` so the default model's `contracts` is a `ContractMatrix`; run `bundle exec rspec` and verify the only failures are the new examples, for the right reasons. Note: existing examples fail only through the ContractMatrix and PactBrokerContractSource NameErrors; green at 2.1 and 4.1
- [x] 1.9 SC1, tagged `broker-url-is-validated-before-any-request` / `userinfo-is-rejected` in `spec/bin/contract_fetch_spec.rb`: `https://reader:s3cret@greeterhq.pactflow.io` fails without calling the fetcher, the message contains `PACT_BROKER_BASE_URL` and `userinfo`, and no output contains `s3cret`; verify it fails for the missing class
- [x] 1.10 SC1, tagged `broker-url-is-validated-before-any-request` / `query-or-fragment-is-rejected` in `spec/bin/contract_fetch_spec.rb`: `?x=1` and `#top` base URLs each fail without calling the fetcher, with messages containing `PACT_BROKER_BASE_URL` and `query` or `fragment`; verify it fails for the missing class
- [x] 1.11 SC1, tagged `broker-url-is-validated-before-any-request` / `matrix-url-is-built-from-fixed-parts` in `spec/bin/contract_fetch_spec.rb`: base URLs `https://greeterhq.pactflow.io/` and `https://greeterhq.pactflow.io/broker` produce exactly `.../matrix?<fixed query>` and `.../broker/matrix?<fixed query>` with no `//` after the host; verify it fails for the missing class
- [x] 1.12 SC1, tagged `broker-url-is-validated-before-any-request` / `build-rechecks-the-broker-url` in `spec/adapters/pact_broker_contract_source_spec.rb` (or `spec/build_spec.rb`): a `fetch.json` with `broker_url` `https://reader:s3cret@greeterhq.pactflow.io` fails the build with a message containing `tmp/contracts/fetch.json`, `broker_url` and `userinfo`, not `s3cret`, and nothing is published; verify it fails for the missing class
- [x] 1.13 SC2, tagged `a-broker-outage-is-recorded-and-does-not-fail-the-build` / `tls-error-fails-the-build` in `spec/bin/contract_fetch_spec.rb`: an `OpenSSL::SSL::SSLError` (`certificate verify failed`) exits non-zero with `TLS verification failed` and `OpenSSL::SSL::SSLError`, not the exception message, prints no `::warning::` and writes nothing under `tmp/contracts/`; verify it fails for the missing class
- [x] 1.14 SC5, tagged `a-broker-outage-is-recorded-and-does-not-fail-the-build` / `outage-reason-must-match-the-allowed-pattern` in `spec/bin/contract_fetch_spec.rb`: an anonymous `SocketError` subclass exits non-zero with `outage reason`, prints no line starting `::warning::` and writes nothing under `tmp/contracts/`; verify it fails for the missing class
- [x] 1.15 SC4, tagged `broker-values-render-only-as-text` / `broker-values-appear-only-as-element-text` in `spec/adapters/erb_html_publisher_spec.rb`: with the script fixture, no attribute value on `contracts.html` contains `script` or `alert`, and every `data-status` is `passed`, `failed` or `not-verified`; verify it fails on the missing matrix table
- [x] 1.16 SC4, tagged `broker-values-render-only-as-text` / `broker-link-has-noopener-noreferrer` in `spec/adapters/erb_html_publisher_spec.rb`: the content link to `https://greeterhq.pactflow.io` has `rel="noopener noreferrer"`; verify it fails on the missing link
- [x] 1.17 SC3, untagged hardening example in `spec/bin/fetch_sources_spec.rb`: the stubbed runner receives an env with `PACT_BROKER_READ_TOKEN` and `PACT_BROKER_BASE_URL` set to nil for every `gh` command; verify it fails because the env is not passed
- [x] 1.18 Delta-aware coverage (design D11), tagged `greeter-docs-records-its-own-trace` / `a-requirement-an-in-flight-change-removes-is-not-counted` in `spec/coverage_of_self_spec.rb`: against a temporary openspec tree, the expected pairs are the main specs with the change's ADDED, MODIFIED and REMOVED requirements applied; shown red (`NameError SpecHelpers::ExpectedScenarios`), then `spec/support/expected_scenarios.rb` added and the coverage check switched to it; verify the example passes and the coverage check no longer lists the two removed requirements
- [x] 1.19 In the app-token example of `spec/workflows/docs_workflow_spec.rb`, require the "Fetch sources" env keys to be exactly `GH_TOKEN`, `PACT_BROKER_BASE_URL` and `PACT_BROKER_READ_TOKEN`, with none of the three on any other step; verify it fails until 6.1
- [x] 1.20 Untagged order examples in `spec/bin/contract_fetch_spec.rb` (design D2): `bin/fetch-sources` runs `ContractFetch` after `FetchSources`, only when it returned 0, and exits with the first non-zero status; verify they fail for the missing `ContractFetch`
- [x] 1.21 Commit the red tests (`test:`) and the planning changes (`docs:`) as two commits, not pushed

## 2. Domain model

- [x] 2.1 Add `Domain::ContractMatrix` and `ContractMatrix::Row` (design D7) to `lib/greeter_docs/domain/`, with no I/O, and update the `ContractSource` port doc; verify `spec/domain/contract_matrix_spec.rb` passes

## 3. Fetch step

- [x] 3.1 Add `headers:` to `RawLedgerSource::HttpFetcher#call` (design D4); verify `spec/adapters/raw_ledger_source_spec.rb` and `spec/adapters/input_limits_spec.rb` still pass
- [x] 3.2 Add `GreeterDocs::ContractFetch` (design D1, D2, D3, D6): settings checks, the two-selector URL from `CONSUMERS`, status classification, `fetch.json` and `matrix.json` writing, and cleaning `tmp/contracts/` at start; verify the settings, fetch, outage and rejection examples in `spec/bin/contract_fetch_spec.rb` pass
- [x] 3.3 Extend redaction to `PACT_BROKER_READ_TOKEN` (design D5), and call `ContractFetch` from `bin/fetch-sources` after `FetchSources`, only if it returned 0, exiting with the first non-zero status (design D2); verify the token example, the 1.20 order examples and all of `spec/bin/fetch_sources_spec.rb` pass
- [x] 3.4 Harden `ContractFetch` (design SC1, SC2, SC5): parse the base URL with `URI` and reject userinfo, query, fragment or a missing host; build the matrix URL from fixed parts; fail on `OpenSSL::SSL::SSLError` with "TLS verification failed"; fail when `reason` does not match the SC5 pattern; verify the examples from 1.9–1.11, 1.13 and 1.14 pass
- [x] 3.5 Run `gh` child commands with `PACT_BROKER_READ_TOKEN` and `PACT_BROKER_BASE_URL` unset (design SC3); verify the 1.17 example and all of `spec/bin/fetch_sources_spec.rb` pass

## 4. Contract source

- [x] 4.1 Add `Adapters::PactBrokerContractSource` (design D8) reading `fetch.json` and `matrix.json`, re-checking `broker_url` with the SC1 rule, and raising `SourceError` with the file and field path; verify `spec/adapters/pact_broker_contract_source_spec.rb` passes, including the 1.12 example
- [x] 4.2 In `Build#documents`, read contracts through `attempt` so a contract `SourceError` fails the build with its message; wire `PactBrokerContractSource.new(workspace_root: root)` in `bin/build-docs`; delete `lib/greeter_docs/adapters/null_contract_source.rb`; verify `spec/build_spec.rb` passes and `grep -rn NullContractSource lib bin` is empty

## 5. Contracts page

- [x] 5.1 Add `templates/contracts.erb` and render `contracts.html` from it in `ErbHtmlPublisher` (design D9), keeping `placeholder.erb` for `slo.html`; verify the Contracts and SLO examples in `spec/adapters/erb_html_publisher_spec.rb` pass
- [x] 5.2 Keep broker values out of attributes and add `rel="noopener noreferrer"` to the broker link (design SC4); verify the 1.15 and 1.16 examples pass

## 6. Workflow

- [x] 6.1 Add `PACT_BROKER_READ_TOKEN: ${{ secrets.PACT_BROKER_READ_TOKEN }}` and `PACT_BROKER_BASE_URL: ${{ vars.PACT_BROKER_BASE_URL }}` to the "Fetch sources" step's `env` in `.github/workflows/docs.yml`, and to no other step; verify `spec/workflows/docs_workflow_spec.rb` passes

## 7. Verify and docs

- [x] 7.1 Run `bundle exec rubocop` and `bundle exec rspec --format progress --format RepoTraceFormatter` with `REPO_TRACE_PATH=tmp/traces/greeter-docs/repo-trace.json`; verify both pass and the coverage-of-self example finds exactly one tagged example per scenario
- [x] 7.2 Run `bin/fetch-sources` with `GH_TOKEN`, `PACT_BROKER_BASE_URL` and `PACT_BROKER_READ_TOKEN` set; verify it exits zero and writes `tmp/contracts/fetch.json` (`state` `fetched`) and `tmp/contracts/matrix.json`. Evidence: run by the maintainer with the broker token, 2026-12-02 15:35, live fetch exit 0 and `tmp/contracts/matrix.json` written; with a bad token the broker returned HTTP 401 and the fetch exited 1. Re-run 2026-12-02 21:47 exit 0, `fetch.json` `state` `fetched`
- [x] 7.3 Run `bin/build-docs`; verify it exits zero and `_site/contracts.html` shows the live matrix with a link to the broker base URL. Evidence: run by the maintainer 2026-12-02 15:35 and again 21:48, exit 0; `_site/contracts.html` (21:48:48) has 4 matrix rows and links `https://greeterhq.pactflow.io` with `rel="noopener noreferrer"`
- [x] 7.4 Run `GITHUB_EVENT_NAME=pull_request bin/fetch-sources` without the broker token, then `bin/build-docs`; verify `_site/contracts.html` says "contract status unavailable (not fetched)". Evidence: run by the maintainer 2026-12-02 with no `PACT_BROKER_READ_TOKEN` and `GITHUB_EVENT_NAME=pull_request`: `bin/fetch-sources` exit 0 with a `not_fetched` record, `bin/build-docs` exit 0, and `_site/contracts.html` says "not fetched". With no token and `GITHUB_EVENT_NAME=push` the fetch exited non-zero
- [x] 7.5 Run `lychee --offline --no-progress _site`; verify it exits zero. Evidence: run locally 2026-12-02 on the `_site/` built at 21:48:48 (7.3's build), exit 0: 157 links, 147 OK, 0 errors, 10 excluded (external links, which `--offline` excludes)
- [x] 7.6 Update the README's list of sources and required repo settings (`PACT_BROKER_BASE_URL` variable, `PACT_BROKER_READ_TOKEN` secret); verify the README names both
- [x] 7.7 Run `openspec validate add-contract-matrix --strict`; verify it passes

## Workflow follow-up

- Add the `PACT_BROKER_BASE_URL` variable and `PACT_BROKER_READ_TOKEN` secret to the repo before merging.
- Archive the change in the change PR, as its last commit, because greeter-docs' build gates its own main specs.
