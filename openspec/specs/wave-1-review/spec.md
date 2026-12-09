# wave-1-review Specification

## Purpose
Publishes the Wave 1 review page: an exit criteria table that links each Wave 1 check to its evidence, and a release note with one row per archived OpenSpec change in the five greeterHQ repos.

## Requirements

### Requirement: Archived changes are read from each repo's archive folder
The source SHALL read each `openspec/changes/archive/<yyyy-mm-dd>-<name>/proposal.md` in the shallow clones of greeter-core, greeter-cli, greeter-http and greeter-acceptance and in the greeter-docs checkout. It SHALL return the repo, folder, date, name and proposal text, and list every repo, including one with no archive folder.

#### Scenario: Archived changes are returned with date, name and proposal
- **WHEN** the source reads the fixture tree where repo `greeter-alpha` has archive folders `2026-01-05-add-widget` and `2026-01-02-add-gadget`
- **THEN** it returns two changes for `greeter-alpha`, each with its repo, folder name, date, name and the unmodified text of its `proposal.md`

#### Scenario: A repo without an archive folder has no changes
- **WHEN** the source reads the fixture tree where repo `greeter-beta` has no `openspec/changes/archive` directory
- **THEN** it lists `greeter-beta` among the repos and returns no change for it, without a warning

### Requirement: A malformed archive folder is skipped with a warning
An entry under `archive/` whose name is not a valid `<yyyy-mm-dd>-<name>` (a real calendar date, then a lowercase kebab-case name) SHALL be skipped, and the source SHALL return a warning naming the repo and the entry. The build SHALL print each warning as an output line, and still publish and exit zero when there is no other error.

#### Scenario: A malformed folder name is skipped, named and does not fail the build
- **WHEN** the build runs over the fixture tree where `greeter-alpha` also has the folders `notes` and `2026-13-40-bad-date`, and every requirement is otherwise covered
- **THEN** the source returns only the two valid changes and two warnings naming `greeter-alpha/notes` and `greeter-alpha/2026-13-40-bad-date`, and the build exits zero, publishes the site and prints both warnings

### Requirement: An unreadable archive fails the build
A missing clone for a listed repo, or a valid archive folder without a readable `proposal.md`, SHALL fail the build with a message naming the repo-relative path. A `proposal.md` over 5 MiB SHALL fail the same way.

#### Scenario: A missing clone fails the build and is named
- **WHEN** the source is asked to read a repo whose clone directory does not exist
- **THEN** it raises a source error whose message contains the repo name and `tmp/repos`

#### Scenario: A valid folder without a proposal fails the build and is named
- **WHEN** the fixture folder `2026-01-09-no-proposal` has no `proposal.md`
- **THEN** it raises a source error whose message contains `greeter-alpha/openspec/changes/archive/2026-01-09-no-proposal/proposal.md`

### Requirement: The release note has one row per archived change
`Domain::ReleaseNote.build` SHALL return one row per change with its date, repo, name, why text and an archive link `https://github.com/greeterhq/<repo>/tree/main/openspec/changes/archive/<folder>`. Rows SHALL be sorted by date, then repo. It SHALL use no I/O.

#### Scenario: Rows are sorted by date then repo
- **WHEN** it is built in memory from changes dated `2026-01-05` in `greeter-beta`, `2026-01-02` in `greeter-beta`, and `2026-01-05` in `greeter-alpha`
- **THEN** the rows are, in order, `2026-01-02` `greeter-beta`, `2026-01-05` `greeter-alpha`, `2026-01-05` `greeter-beta`

#### Scenario: Each row links to its archive folder
- **WHEN** it is built in memory from the change `2026-01-05-add-widget` in `greeter-alpha`
- **THEN** its row link is `https://github.com/greeterhq/greeter-alpha/tree/main/openspec/changes/archive/2026-01-05-add-widget`

### Requirement: The why text is the first paragraph of the Why section
The row's why text SHALL be the first paragraph of the proposal's `## Why` section, with its lines joined by single spaces. A proposal with no `## Why` heading, or an empty one, SHALL use its first paragraph that is not a heading. Headings inside code fences are ignored.

#### Scenario: A Why section gives its first paragraph on one line
- **WHEN** a proposal has a `## Why` section of two paragraphs, the first wrapped over three lines
- **THEN** the why text is the first paragraph only, with its three lines joined by single spaces

#### Scenario: A proposal without a Why section uses its first paragraph
- **WHEN** a proposal has `# Proposal`, then a paragraph, then `## What Changes`, and no `## Why`
- **THEN** the why text is that paragraph, not the `# Proposal` heading

### Requirement: A repo with no archived change renders none
The release note SHALL include, after the dated rows, one row per repo that has no change, showing the repo and the text `none` in place of the date, name, why text and link.

#### Scenario: A repo with no changes renders none
- **WHEN** it is built in memory from repos `greeter-alpha` (two changes) and `greeter-beta` (none)
- **THEN** the rows are the two `greeter-alpha` rows, then one row for `greeter-beta` reading `none`, and no empty link

### Requirement: Evidence is read from docs/wave-1-evidence.yaml
The source SHALL read `docs/wave-1-evidence.yaml` as plain YAML with `schema` `greeterhq.wave-1-evidence.v1` and a `rows` list. Each row has a string `id`, `area` and `check`, and an `evidence` list of `{label, url}` items or `{text}` items. A `url` SHALL be `https`. Anything else fails the build, naming the file and field.

#### Scenario: The real evidence file is read in order
- **WHEN** the source reads `docs/wave-1-evidence.yaml` from this repo
- **THEN** it returns 11 rows in order: three `Acceptance`, two `Docs`, then `Contracts`, `Telemetry`, `SLOs`, `Security`, `Process`, `README`, each with a check and at least one evidence item

#### Scenario: Evidence with the wrong schema fails the build and is named
- **WHEN** a copy of the evidence file has `schema` `greeterhq.wave-1-evidence.v0`
- **THEN** it raises a source error whose message contains `docs/wave-1-evidence.yaml` and `schema`

#### Scenario: A non-https evidence URL fails the build and is named
- **WHEN** a copy of the evidence file has `rows[1].evidence[0].url` set to `http://example.test/run`
- **THEN** it raises a source error whose message contains `docs/wave-1-evidence.yaml`, `rows[1].evidence[0].url` and `https`

### Requirement: The Wave 1 review page shows the exit criteria table
`wave-1-review.html` SHALL show a table with one row per evidence row, with Area, Check and Evidence cells. A `url` item SHALL render as a link with `rel="noopener noreferrer"`; a `text` item as text. The page SHALL show no inline script.

#### Scenario: The exit criteria table renders every row
- **WHEN** the site is published with the real evidence file
- **THEN** `wave-1-review.html` has a table of 11 rows in file order, each with a Check cell and an Evidence cell, and the `README` row's evidence is a link to `https://github.com/greeterhq/.github/pull/1`

#### Scenario: Evidence links carry noopener noreferrer
- **WHEN** the site is published with the real evidence file
- **THEN** every evidence `<a>` has an `https` `href` and `rel="noopener noreferrer"`, and the `Telemetry` row's evidence contains no `<a>`

### Requirement: The Wave 1 review page shows the release note
`wave-1-review.html` SHALL show a "Wave 1 release note" section with one table row per release note row, in order, giving date, repo, change name, why text and a link to the archive folder. A row for a repo with no change SHALL read `none`.

#### Scenario: The release note renders the fixture rows
- **WHEN** the site is published with a release note built from the fixture tree
- **THEN** the "Wave 1 release note" table has the two `greeter-alpha` rows in date order, each with its why text and archive link, then a `greeter-beta` row reading `none`

### Requirement: The page is in the navigation and passes the site checks
Every page SHALL link to `wave-1-review.html` from the navigation. The site, including the new page, SHALL pass the offline internal link check and keep the existing Content Security Policy meta tag.

#### Scenario: Every page links to the Wave 1 review
- **WHEN** the site is published from the fixture sources
- **THEN** every page's navigation has a link to `wave-1-review.html` labelled `Wave 1 review`, the page exists, and the link check exits zero

#### Scenario: The page keeps the site Content Security Policy
- **WHEN** the site is published from the fixture sources
- **THEN** `wave-1-review.html` has the same CSP meta tag as `index.html` and contains no `<script>` element

### Requirement: Wave 1 values render escaped
Every value from the evidence file or a proposal, including a why text, repo, folder, label, check and text, SHALL be HTML-escaped and SHALL NOT appear in an attribute except a validated `https` `href`.

#### Scenario: A script in a proposal or evidence value is escaped
- **WHEN** a fixture proposal's Why paragraph and an evidence row's `check` and `label` each contain `<script>alert(1)</script>`
- **THEN** `wave-1-review.html` does not contain `<script>alert(1)</script>` and contains `&lt;script&gt;alert(1)&lt;/script&gt;`
