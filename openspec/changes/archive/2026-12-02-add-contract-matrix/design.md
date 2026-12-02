# Design

## Context

See proposal.md for why. Today `bin/build-docs` wires `NullContractSource`,
whose `contracts` returns `:not_yet_available`; `ErbHtmlPublisher` renders
`contracts.html` from `placeholder.erb`. `RawLedgerSource` is the only source
that does HTTP: it calls an injected fetcher (`RawLedgerSource::HttpFetcher`,
no redirects, body capped at `Limits::MAX_BYTES` = 5 MiB) from `bin/build-docs`
and reads only public URLs, so it needs no token.

The broker needs a token, and the token may be visible only to the "Fetch
sources" step of `docs.yml`. So the broker call has to happen in
`bin/fetch-sources`, and `bin/build-docs` can only read what that step left in
`tmp/`. This is the same split the traces already use: fetch downloads, build
validates.

## Goals / Non-Goals

**Goals:**
- Keep the token inside one process (`bin/fetch-sources`) and one step.
- Keep all parsing and validation in the build, behind the `ContractSource`
  port, so the domain and the publisher are testable with in-memory models.
- Never trust anything in the response beyond the fields we validate.

**Non-Goals:**
- A general Pact Broker client. One query, one consumer list, one provider.
- Retrying on outage. The next scheduled or triggered run is the retry.

## Decisions

### D1. Two-selector matrix query

`GET $PACT_BROKER_BASE_URL/matrix?q[][pacticipant]=greeter-acceptance&q[][pacticipant]=greeter-http&q[][branch]=main&latestby=cvp&limit=100`
with `Authorization: Bearer <token>` and `Accept: application/hal+json`.

The query names both sides. With only `q[][pacticipant]=greeter-http`, the
broker treats greeter-http as the version being deployed and lists only *its*
providers, so it returns an empty matrix: greeter-http has no providers. With
the consumer as a second selector and `q[][branch]=main` on the provider,
`latestby=cvp` gives one row per greeter-acceptance version, paired with the
latest verification by a greeter-http main version.

The consumer side is a constant, `CONSUMERS = %w[greeter-acceptance]`, emitted
as one `q[][pacticipant]=` per consumer before the provider selector. Adding a
consumer is a one-line change plus a fixture refresh.

`limit=100` caps rows; more than 100 consumer versions is a non-goal.

*Alternative considered:* the single-selector form from the original request.
Rejected because it returns an empty matrix for this broker (above).

### D2. Fetch writes the raw body or a record; build validates

New `GreeterDocs::ContractFetch` (next to `DeployedTraceFetch`). It takes
`root:`, `env:`, `fetcher:`, `out:` and `err:`, and `#call` returns an exit
status. `bin/fetch-sources` calls it after `FetchSources`, only if
`FetchSources` returned 0, and exits with the first non-zero status. It is not
called from inside `FetchSources#call`, so the existing fetch examples, which
run without broker settings, are unaffected. At start it removes
`tmp/contracts/` so no stale result survives a failed run. It then writes:

| Outcome | `tmp/contracts/matrix.json` | `tmp/contracts/fetch.json` `state` | Exit |
|---|---|---|---|
| HTTP 200 | raw body, unchanged | `fetched` | 0 |
| outage (closed list below) | none | `unavailable`, `reason` = error class or `HTTP <status>` | 0, `::warning::` |
| TLS error (`OpenSSL::SSL::SSLError`) | nothing written | | non-zero, "TLS verification failed" |
| URL rule broken (SC1) | nothing written | | non-zero, names the rule |
| no token, `GITHUB_EVENT_NAME=pull_request` | none | `not_fetched` | 0 |
| no token, any other event | nothing written | | non-zero |
| base URL missing or not `https` | nothing written | | non-zero |
| 401 / 403 | nothing written | | non-zero, "token was rejected" |
| 404 | nothing written | | non-zero, check `PACT_BROKER_BASE_URL` and pacticipants |
| other non-200 (3xx, 4xx) | nothing written | | non-zero, names status |

`fetch.json` is `{"schema": "greeterhq.contract-fetch.v1", "state": ...,
"reason": ..., "broker_url": ...}`. `broker_url` is the validated base URL,
because the build step does not receive `PACT_BROKER_BASE_URL` and the page
needs it for its link. `reason` is only ever an exception class name or
`HTTP <digits>`; no response body is stored on any path.

The outage list is closed:

| Cause | Exception or status | `reason` |
|---|---|---|
| connection refused | `Errno::ECONNREFUSED` | class name |
| connection reset | `Errno::ECONNRESET` | class name |
| DNS failure | `SocketError` | class name |
| timeout | `Net::OpenTimeout`, `Net::ReadTimeout` | class name |
| HTTP 5xx | status 500–599 | `HTTP <status>` |

`OpenSSL::SSL::SSLError` is not an outage: it fails the fetch with "TLS
verification failed" and its class name, never its message (SC2). Any other
exception from the fetcher, including `Errno::EHOSTUNREACH`, fails the fetch
and names only its class. A `reason` that does not match the SC5 pattern
fails the fetch too.

*Alternative considered:* run the whole source in the fetch step and hand the
build a validated model. Rejected: it moves validation away from the other
sources and the build's error reporting.

### D3. Non-200 paths read only the status

`HttpFetcher#call` returns `[status, body]`. On every non-200 path the fetch
uses `status` only and never stores, parses or prints `body`. The captured 401
body is plain text (`Unauthorized. Please see https://docs.pactflow.io/...`),
not JSON, which confirms there is nothing to parse.

### D4. Fetcher gains request headers; one fetcher for both sources

`RawLedgerSource::HttpFetcher#call(url, headers: {})` sends the given headers.
The ledger source passes none, so its behaviour is unchanged. The class stays
where it is; `ContractFetch.default_fetcher` returns a new instance with the
same timeouts and cap. Redirects are still returned as their status, so a 302
reaches the "other non-200" row of D2.

Added during apply: `HttpFetcher.new(body_statuses: [200])` reads the body
only for the listed statuses and returns nil otherwise, so a non-200 body is
never even read off the socket (D3). `ContractFetch.default_fetcher` uses it;
the ledger source keeps the default (`nil`, read every body). The request and
its failure mapping live in `GreeterDocs::BrokerRequest`, and the URL rule
shared by the fetch and the build (SC1) in `GreeterDocs::BrokerUrl`.

### D5. Token redaction

`ContractFetch` passes every message it prints or raises through the same
redaction `FetchSources#redact` applies to `GH_TOKEN`, extended to
`PACT_BROKER_READ_TOKEN`. Exception messages are never printed; only class
names. The base URL is a variable, not a secret, but messages still name
`PACT_BROKER_BASE_URL` rather than echo its value.

### D6. Warning annotation

`ContractFetch` prints `::warning::contract status unavailable (<reason>)`
to `out`. This is the one deliberate workflow command: the text is fixed and
`<reason>` is a class name or `HTTP <digits>`, so no sourced text can reach it.
Messages built from sourced values keep going through `LogSafe.line`.

### D7. Domain model

`Domain::ContractMatrix = Data.define(:state, :broker_url, :rows)` with
`state` one of `:recorded`, `:unavailable`, `:not_fetched`, and
`ContractMatrix::Row = Data.define(:consumer, :consumer_version,
:consumer_environments, :provider_version, :provider_environments,
:verification, :verified_at)`, `verification` one of `:passed`, `:failed`,
`:not_verified`, `verified_at` a UTC `Time` or nil. Pure Ruby, no I/O.
`DocsModel#contracts` holds it; `ContractSource#contracts` returns it.

### D8. Parsing and validation (`PactBrokerContractSource`)

`PactBrokerContractSource.new(workspace_root:)`, like `ArtifactTraceSource`,
reads `<workspace_root>/tmp/contracts/` and labels every message with the
workspace-relative path (`tmp/contracts/fetch.json`, `tmp/contracts/matrix.json`).
It reads `fetch.json` first
(missing or wrong `schema` / `state` fails, naming `tmp/contracts/fetch.json`
and `bin/fetch-sources`). For `fetched`, it reads `matrix.json` (over 5 MiB,
not JSON, or no `matrix` array fails, naming the file) and validates each row,
raising `SourceError` with the path, for example
`tmp/contracts/matrix.json: matrix[1].consumer.version.number is missing` or
`... matrix[0].verificationResult.success is not a boolean`.

Fields read, and checked against the capture (all present):

| Field | Rule |
|---|---|
| `matrix[i].consumer.name` | string |
| `matrix[i].consumer.version.number` | string |
| `matrix[i].consumer.version.environments[j].name` | array of objects with string `name` |
| `matrix[i].provider.version` | null, or object with string `number` and `environments` as above |
| `matrix[i].verificationResult` | null, or object with boolean `success` and ISO 8601 `verifiedAt` |

Environment names come from `name` (`stage`, `prod`), not `displayName`.
Unknown fields (`branches`, `tags`, `_links`, `pact`, `verificationType`,
`summary`, `notices`) are ignored and never copied into the model.

**No `ignored` rule.** In pact_broker 2.125.0, `MatrixDecorator#matrix` adds
`ignored: true` only to `ignored_rows`, which come from `ignore[]` selectors.
This query sends none, so no row can be ignored; the capture has no `ignored`
key. The parser does not look for it, and an `ignored` key would be treated
like any other unknown field.

**Not verified.** `MatrixDecorator#verification_hash` returns nil when the
row has no verification, and `provider_hash` sets `version: nil` when there is
no provider version. Either way the row is `:not_verified`. This happens when
greeter-acceptance publishes a new pact before greeter-http main has verified
it. The capture has no such row, so the not-verified fixture is derived from
the decorator code, not observed. Replace it with a real capture in a later
fixture-refresh change if one is seen.

### D9. Page

New `templates/contracts.erb`; `placeholder.erb` stays for `slo.html`. Its
locals come from `Adapters::ContractsPage`, which turns each row into a fixed
`data-status` value and plain cell texts, so the template never sees a raw
broker value it could put into an attribute. The
table has one `<tr data-status="passed|failed|not-verified">` per row in
source order. Every value goes through `h`. The only link is
`fetch.json`'s `broker_url`, rendered only if it still matches `https://`
(D2 already checked it; the publisher checks again because it is a URL).
No `_links` value is read, so none can be rendered.

### D10. Fixtures and provenance

Captured with the read-only token, and copied unchanged from `tmp/captured/`
into `spec/fixtures/contracts/`:

- `matrix-greeter-http-main.json`: HTTP/2 200, `x-pact-broker-version:
  2.125.0`, captured `2026-12-02T09:15:52Z`, query
  `matrix?q[][pacticipant]=greeter-acceptance&q[][pacticipant]=greeter-http&q[][branch]=main&latestby=cvp&limit=100`.
  Four rows: two passed against greeter-http `a72479115e0a…` (deployed to
  `stage` and `prod`), two failed against `7dc4371a910f…` (not deployed).
- `matrix-401.json`: a real 401 body from the same broker (plain text).

Derived by editing a copy of the captured matrix, not observed:

- `matrix-empty.json`: `"matrix": []`.
- `matrix-not-verified.json`: row 0 with `verificationResult` and
  `provider.version` null; row 1 with only `verificationResult` null.
- `matrix-missing-field.json`: row 1 without `consumer.version.number`.
- `matrix-wrong-type.json`: row 0 `verificationResult.success` `"true"`.
- `matrix-script.json`: row 0 consumer version number and first environment
  name set to `<script>alert(1)</script>`.

The capture covers both "verified" and "failed", so no derived fixture is
needed for those.

### D11. Delta-aware scenario coverage

`spec/coverage_of_self_spec.rb` used to count every heading in the main
specs plus every heading in in-flight deltas. This change removes two
requirements, which stay in the main specs until archive, so their scenarios
could never be tagged and the check could never pass. The check now takes its
expected pairs from `SpecHelpers::ExpectedScenarios`
(`spec/support/expected_scenarios.rb`): the main specs with each in-flight
change applied. ADDED and MODIFIED requirements take their scenarios from the
delta, REMOVED requirements are dropped, and RENAMED moves scenarios to the
new name. Archived changes are skipped because they are already in the main
specs. Specified as the MODIFIED "greeter-docs records its own trace" in the
docs-deployment delta.

## Security considerations

Review of this design against the trust boundaries it adds: the broker token
(secret), `PACT_BROKER_BASE_URL` (repo variable), the broker response
(untrusted data), `tmp/contracts/` (written by the fetch step, read by the
build step), the Actions log, and the public site. Each finding needing code
has a task in tasks.md.

**SC1. Base URL is checked by prefix only (medium; spec: docs-sources
"Broker URL is validated before any request"; tasks 1.9–1.12, 3.4, 4.1).**
D2 only requires that the URL "is `https`". A value such as
`https://user:pass@host`, `https://host/?x=` or `https://host#frag` passes a
prefix check, sends the Bearer token to the URL as built by string
concatenation, and publishes any userinfo on `contracts.html` through
`broker_url`. Fix: parse with `URI`, require scheme `https`, a host, no
userinfo, no query and no fragment; strip one trailing `/`; build the matrix
URL by appending `/matrix` and a query string encoded from fixed parts only.
`PactBrokerContractSource` applies the same check to `fetch.json`'s
`broker_url` before the publisher sees it.

**SC2. TLS verification failures were classed as outages (medium, confirmed;
spec: docs-sources outage requirement, "TLS error fails the build"; tasks
1.13, 3.4).** The first draft of D2 listed `OpenSSL::SSL::SSLError` as a
connection error, so a certificate that fails verification (interception,
misissued certificate, wrong host) would render "contract status unavailable"
and pass with only a warning. The token is not sent, because the handshake
fails first, but the failure would be masked. Fix (now in D2): an
`OpenSSL::SSL::SSLError` fails the fetch with "TLS verification failed" and
the class name, never the exception message. `Net::HTTP` already verifies
peers by default (`VERIFY_PEER`); the fetcher must not set `verify_mode`.

**SC3. Child processes inherit the broker token (low; untagged hardening
test, no spec scenario; tasks 1.17, 3.5).**
`FetchSources#capture` runs `gh` through `Open3.capture3` with the parent
environment, so every `gh repo clone`, `gh run list` and `gh run download`
receives `PACT_BROKER_READ_TOKEN` although none needs it. Fix: run child
commands with `PACT_BROKER_READ_TOKEN` and `PACT_BROKER_BASE_URL` unset (pass
`{ 'PACT_BROKER_READ_TOKEN' => nil, 'PACT_BROKER_BASE_URL' => nil }` as the
env hash).

**SC4. Broker values in attributes (low; spec: docs-site "Broker values
render only as text"; tasks 1.15, 1.16, 5.2).** D9 escapes
every value with `h`, which is safe in text and quoted attributes, but an
`id`, `href`, `class` or `data-*` value built from a version number or
environment name could still break page structure or anchors. Fix: broker
strings appear only as element text. The only attribute values are
`data-status` from the fixed enum and the SC1-checked `broker_url` in `href`,
with `rel="noopener noreferrer"`.

**SC5. The warning line bypasses `LogSafe.line` (low; spec: docs-sources
outage requirement, "Outage reason must match the allowed pattern"; tasks
1.14, 3.4).** D6 prints a deliberate `::warning::` command. If `reason` ever
carried sourced text (a future edit that includes an exception message or a
status line), it would allow workflow-command injection. Fix: build the line
from a constant and a `reason` that must match
`\A(?:HTTP \d{3}|[A-Z]\w*(?:::[A-Z]\w*)*)\z`; otherwise fail the fetch with a
message containing "outage reason", print no warning and write nothing. An
anonymous exception class (`name` nil) is the test case. Every other line still goes through `LogSafe.line`
and redaction.

**SC6. Same-repo pull requests receive the token (accepted risk, no code).**
`pull_request` runs from branches in this repo get secrets, and the PR's own
`bin/fetch-sources` runs with the token, so anyone with write access could
change the script to send the token elsewhere. This is the same exposure the
existing GitHub App token has. Fork and Dependabot pull requests get no
secrets and take the "not fetched" path. Mitigations: the token is read-only;
`pull_request_target` is not used; PR runs never deploy. Rotating the token if
it may have leaked is a broker-side action.

**SC7. Checked and found sound (no code).**
- Redirects are returned, not followed (D4), so the token never reaches a
  second host.
- Bodies are capped at 5 MiB, and `JSON.parse` keeps its default nesting limit
  of 100.
- No response body is stored or printed on a non-200 path (D3), and exception
  messages are never printed (D5).
- `tmp/` is gitignored, so `tmp/captured/` is never committed. The committed
  fixtures hold the broker host name and pact-version SHAs, which the public
  page reveals anyway through its broker link.
- The site CSP (`default-src 'none'`, `base-uri 'none'`, `form-action 'none'`)
  limits the impact of any escaping mistake.
- `tmp/contracts/` paths are fixed, and the directory is removed at the start
  of each fetch, so no stale or partial result survives.
- A 200 response that is not JSON fails the build rather than rendering
  anything (fail closed).

## Risks / Trade-offs

- [The token is mis-scoped (write, not read)] → The docs only ever GET; the
  scenario in docs-deployment keeps the token in one step. Token scope is a
  broker setting outside this repo.
- [The broker changes the matrix shape] → The build fails and names the field
  (D8), so the site never shows a misread matrix.
- [A long outage hides contract status] → The `::warning::` annotation appears
  on every affected run; the page says unavailable instead of showing stale
  data.
- [Local runs have no token] → Without `GITHUB_EVENT_NAME=pull_request` the
  fetch fails. Developers set it locally to skip the broker; this is the same
  behaviour as a fork pull request.
- [More than 100 consumer versions] → Rows beyond 100 are not shown. Non-goal
  today; raise `limit` in a later change if needed.

## Migration Plan

1. Add repo variable `PACT_BROKER_BASE_URL` and secret
   `PACT_BROKER_READ_TOKEN` before merging; otherwise the first push run fails
   on the missing token, by design.
2. Merge. Rollback is a revert: nothing outside this repo changes.
