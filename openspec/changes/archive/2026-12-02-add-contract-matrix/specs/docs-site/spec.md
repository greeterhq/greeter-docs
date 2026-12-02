# docs-site delta

## ADDED Requirements

### Requirement: The SLO page is a placeholder
`slo.html` SHALL exist and say "not yet available".

#### Scenario: The SLO page says not yet available
- **WHEN** the site is published with the null SLO source
- **THEN** `slo.html` contains "not yet available"

### Requirement: The Contracts page shows the contract matrix
`contracts.html` SHALL show one row per matrix row, in source order, with the consumer, consumer version and its deployed environments, provider version and its deployed environments, the result (`passed`, `failed` or `not verified`) and the verified-at time (UTC, ISO 8601). A row with no provider version or no verification SHALL leave those cells empty.

#### Scenario: The Contracts page renders the captured matrix
- **WHEN** the site is published with the captured matrix
- **THEN** `contracts.html` has four rows; the first shows `greeter-acceptance`, `c177381c6af2a84b0f69abba0cfa9db3d7dc7f38`, `stage` and `prod`, `a72479115e0aba05ba6070fadeb164889e32be18`, `stage` and `prod`, `data-status="passed"` and `2026-12-01T15:17:35Z`; the last two show `data-status="failed"`

#### Scenario: A not verified row has no verified-at time
- **WHEN** the site is published with the derived not-verified matrix
- **THEN** its rows show `data-status="not-verified"` and the text `not verified`, the first row's provider version cell is empty, and neither row shows a verified-at time

#### Scenario: An empty matrix says no verifications are recorded
- **WHEN** the site is published with the derived empty matrix
- **THEN** `contracts.html` says "no contract verifications recorded" and contains no matrix table

### Requirement: The Contracts page says when contract status is unavailable
When the contract source reports an outage, `contracts.html` SHALL say "contract status unavailable". When it reports "not fetched", the page SHALL say "contract status unavailable (not fetched)". Neither page SHALL contain a matrix table.

#### Scenario: An outage renders contract status unavailable
- **WHEN** the site is published with a contract source that reports an outage and every requirement is otherwise covered
- **THEN** the build exits zero and `contracts.html` contains "contract status unavailable" and no matrix table

#### Scenario: A pull request without a token renders not fetched
- **WHEN** the site is published with a contract source that reports "not fetched"
- **THEN** `contracts.html` contains "contract status unavailable (not fetched)" and no matrix table

### Requirement: The Contracts page links only to the configured broker
`contracts.html` SHALL link to the broker base URL recorded by the fetch step, and only when it is `https`. It SHALL NOT render any URL taken from the broker response, including `_links`. Every broker value on the page SHALL be HTML-escaped.

#### Scenario: Only the base URL is linked
- **WHEN** the site is published with the captured matrix and base URL `https://greeterhq.pactflow.io`
- **THEN** `contracts.html` links to `https://greeterhq.pactflow.io` and contains no other `greeterhq.pactflow.io` URL

#### Scenario: A script in a broker value is escaped
- **WHEN** a matrix row's consumer version number and environment name are each `<script>alert(1)</script>`
- **THEN** `contracts.html` does not contain `<script>alert(1)</script>` and contains `&lt;script&gt;alert(1)&lt;/script&gt;`

### Requirement: Broker values render only as text
On `contracts.html`, every value from the broker response SHALL appear only as escaped element text, never in an attribute. The only attribute values on the matrix are `data-status` from the fixed set (`passed`, `failed`, `not-verified`) and the broker link's `href`, which SHALL carry `rel="noopener noreferrer"`.

#### Scenario: Broker values appear only as element text
- **WHEN** the site is published with the derived script matrix, whose first row's consumer version number and first environment name are `<script>alert(1)</script>`
- **THEN** no attribute value in `contracts.html` contains `script` or `alert`, every `data-status` value is `passed`, `failed` or `not-verified`, and the escaped value appears only as element text

#### Scenario: Broker link has noopener noreferrer
- **WHEN** the site is published with the captured matrix and base URL `https://greeterhq.pactflow.io`
- **THEN** the one `<a>` in the page content whose `href` is `https://greeterhq.pactflow.io` has `rel="noopener noreferrer"`

## REMOVED Requirements

### Requirement: Contracts and SLO pages are placeholders
**Reason**: `contracts.html` now renders the contract matrix.
**Migration**: The SLO half moves to "The SLO page is a placeholder". The Contracts page is covered by the contract matrix page requirements above.
