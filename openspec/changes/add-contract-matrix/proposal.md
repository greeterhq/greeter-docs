# Proposal

## Why

`contracts.html` says "not yet available" even though greeter-acceptance now
publishes pacts for greeter-http to the Pact Broker (PactFlow) and greeter-http
main verifies them. Readers of the live docs cannot see which consumer versions
are verified against which provider versions, or where each one is deployed,
without logging in to the broker.

## What Changes

- **BREAKING (internal):** `NullContractSource` and the requirement "Contracts
  and SLOs are not yet available" are removed. The SLO half is kept as its own
  requirement; `NullSloSource` is unchanged.
- `bin/fetch-sources` gains a contract step. It calls the broker matrix for
  consumer greeter-acceptance and provider greeter-http on branch main through
  an injected HTTP fetcher, using `PACT_BROKER_BASE_URL` and the read-only
  `PACT_BROKER_READ_TOKEN`. It writes the raw 200 body, or an outage record
  without any body, under `tmp/contracts/`.
- A new `PactBrokerContractSource` behind the existing `ContractSource` port
  reads, parses and validates `tmp/contracts/` in `bin/build-docs`. A malformed
  matrix fails the build and names the field.
- A broker outage (connection error, timeout, HTTP 5xx) renders "contract
  status unavailable", emits a `::warning::` annotation and passes. A missing
  token on a pull request renders "contract status unavailable (not fetched)"
  and passes. HTTP 401/403, 404, any other non-200, a missing token outside a
  pull request, and a missing or non-https base URL fail the build.
- `contracts.html` replaces its placeholder with one row per consumer version
  x provider version: verification result (passed, failed or not verified),
  verified-at time, the deployed environments of each version, and a link to
  the broker base URL.
- `docs.yml`: only the "Fetch sources" step receives `PACT_BROKER_READ_TOKEN`
  (secret) and `PACT_BROKER_BASE_URL` (variable).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `docs-sources`: contract source requirements replace the null contract
  source; the SLO "not yet available" requirement stands alone.
- `docs-site`: the Contracts page shows the matrix instead of a placeholder;
  the SLO page stays a placeholder; broker values are escaped and no broker
  URL from the response is rendered.
- `docs-deployment`: the fetch step gets the broker variable and secret, and
  `bin/fetch-sources` may write `tmp/contracts/`.

## Source ports, pages and new dependencies

- **Ports touched:** `ContractSource` (now returns a contract matrix model).
  No other port changes. `Publisher` renders the new page.
- **Pages touched:** `contracts.html`. `slo.html` is unchanged.
- **New artifact dependency:** the Pact Broker matrix at
  `$PACT_BROKER_BASE_URL/matrix` for pacticipants greeter-acceptance and
  greeter-http. No new repo artifacts: pacts are published by
  greeter-acceptance and verified by greeter-http, but greeter-docs reads only
  the broker, never those repos' artifacts, for this page.

## Non-goals

- `can-i-deploy` verdicts, deployment gating, or any write to the broker.
- Rendering pact contents (interactions), verification logs, or any URL taken
  from the broker response.
- Consumers other than greeter-acceptance, provider branches other than main,
  or more than 100 matrix rows.
- A real SLO source.
- Counting contract results toward the coverage gate.

## Impact

- Code: `lib/greeter_docs/fetch_sources.rb`, a new contract fetch class, a new
  `PactBrokerContractSource` adapter, a new domain model, the HTTP fetcher
  (request headers), `ErbHtmlPublisher`, a new `contracts.erb`,
  `bin/build-docs`, removal of `null_contract_source.rb`.
- Tests: new fixtures under `spec/fixtures/contracts/`, new adapter, domain,
  fetch, publisher and workflow examples; retagged null-source and placeholder
  examples.
- CI: `.github/workflows/docs.yml` fetch step env; repo variable
  `PACT_BROKER_BASE_URL` and secret `PACT_BROKER_READ_TOKEN` must exist.
