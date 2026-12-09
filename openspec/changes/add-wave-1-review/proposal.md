# Proposal

## Why

Wave 1 is done when a list of exit criteria (acceptance, docs, contracts, telemetry, SLOs, security, process, README) each has evidence, but that evidence is scattered across workflow runs, ledger branches and pages in five repos. A reviewer cannot check the wave without hunting for it. The history of what Wave 1 delivered also sits in 37 archived OpenSpec changes that nobody can read as one list.

## What Changes

- Add a "Wave 1 review" page, `wave-1-review.html`, linked from the site navigation, with two parts.
- Part 1, "Exit criteria": a table of 11 rows (Acceptance 3, Docs 2, Contracts, Telemetry, SLOs, Security, Process, README), each with a Check and an Evidence cell. The evidence links and texts are static data in `docs/wave-1-evidence.yaml`, not in a template.
- Part 2, "Wave 1 release note": one row per archived OpenSpec change in greeter-core, greeter-cli, greeter-http, greeter-acceptance and greeter-docs (37 expected today: core 3, cli 6, http 15, acceptance 9, docs 4). Each row has the date, repo, change name, the first paragraph of the proposal's "Why" (or its first paragraph when there is no "Why"), and a link to the archive folder on GitHub. Rows are sorted by date, then repo. A repo with no archived change renders "none".
- Add an `ArchiveSource` port with a `FileArchiveSource` adapter that reads `openspec/changes/archive/` from the shallow clones `bin/fetch-sources` already makes (and from this checkout for greeter-docs). `bin/fetch-sources` does not change.
- Add an `EvidenceSource` port with a `FileEvidenceSource` adapter for `docs/wave-1-evidence.yaml`.
- Add a pure `Domain::ReleaseNote.build` over the archive port's output.
- A folder under `archive/` whose name is not `<yyyy-mm-dd>-<name>` is skipped with a warning; the build still succeeds and prints the warning.

## Capabilities

### New Capabilities
- `wave-1-review`: the Wave 1 review page, its evidence data, the archive reading and the generated release note.

### Modified Capabilities
<!-- None. No existing requirement changes; the new page is additive. -->

## Impact

- Ports touched: two new optional ports on `Build` (`archive_source`, `evidence_source`), so existing `Build` callers and specs are unaffected. `DocsModel` gains two members with defaults.
- Pages touched: new `wave-1-review.html` and a new `NAV` entry in `SiteAssets`. Every other page gains one nav link.
- New artifacts depended on: `openspec/changes/archive/*/proposal.md` on `main` in greeter-core, greeter-cli, greeter-http and greeter-acceptance. These are already in the shallow clones; no new token permission, API call or workflow change.
- No new gems. CSP is unchanged: the page has no script, and evidence links are plain `<a>` elements.
- Evidence links point to external `https` URLs, which `lychee --offline` does not check.

## Non-goals

- Verifying that an evidence link is live or still shows what the Check says.
- Rendering the full proposal, design or tasks of an archived change.
- Reading active (non-archived) changes.
- Changing `bin/fetch-sources`, the App token scope or `docs.yml`.
- Filling in the README evidence (the owner does that after the profile README PR).
