## MODIFIED Requirements

### Requirement: The Wave 1 review page shows the exit criteria table
`wave-1-review.html` SHALL show a table with one row per evidence row, with Area, Check and Evidence cells. A `url` item SHALL render as a link with `rel="noopener noreferrer"`; a `text` item as text. The page SHALL show no inline script.

#### Scenario: The exit criteria table renders every row
- **WHEN** the site is published with the real evidence file
- **THEN** `wave-1-review.html` has a table of 11 rows in file order, each with a Check cell and an Evidence cell, and the `README` row's evidence is a link to `https://github.com/greeterhq/.github/pull/1`

#### Scenario: Evidence links carry noopener noreferrer
- **WHEN** the site is published with the real evidence file
- **THEN** every evidence `<a>` has an `https` `href` and `rel="noopener noreferrer"`, and the `Telemetry` row's evidence contains no `<a>`
