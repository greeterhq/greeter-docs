## Context

The site is built by `bin/build-docs` (composition root) through `Build`, which reads ports and hands a `DocsModel` to `ErbHtmlPublisher`. Pages are `templates/*.erb`; nav is `SiteAssets::NAV`. Other repos' data arrives through `bin/fetch-sources`, which shallow-clones greeter-core, greeter-cli, greeter-http and greeter-acceptance at `main` into `tmp/repos/<repo>` (`FetchSources::PRODUCERS`). `GitSpecSource` reads `openspec/specs/**` from those clones, and reads greeter-docs from the checkout. `FileAdrSource` and `FileDiagramSource` read this repo's `docs/` folders.

## Decisions

### D1. Fetch approach: read the existing shallow clones, no new fetch

The archive folders are on `main`, so they are already in the clones. `FileArchiveSource` reads `tmp/repos/<repo>/openspec/changes/archive/*/proposal.md` and, for greeter-docs, the checkout. This is the same shape as `GitSpecSource` (`clones_root:`, `workspace_root:`, `producers:`).

Alternatives rejected:
- `gh api` per repo: one call per archive folder (about 37), needs a new token scope check, and adds a runner to the build.
- A new step in `bin/fetch-sources`: it would fetch data the clone already holds.

Consequences: `bin/fetch-sources`, `docs.yml` and the App token are unchanged. The clone is depth 1, so only the archive as of `main` is visible, which is what the release note wants.

### D2. Ports and the pure builder

- `Ports::ArchiveSource#archives` returns `Domain::ArchiveListing(repos:, changes:, warnings:)`. `repos` is every repo read, in order. Each `ArchivedChange(repo:, folder:, date:, name:, proposal:)` holds the raw proposal text.
- `Ports::EvidenceSource#evidence` returns `Array<Domain::EvidenceRow(id:, area:, check:, items:)>`; an item is `EvidenceLink(label:, url:)` or `EvidenceText(text:)`.
- `Domain::ReleaseNote.build(listing)` is a pure function returning `ReleaseNote(rows:)`. It extracts the why text, sorts, builds links, and appends `none` rows. It holds the URL template and no I/O.

### D3. Folder name parsing is in the adapter

The adapter owns the filesystem, so it decides what is a valid folder: `\A(\d{4}-\d{2}-\d{2})-([a-z0-9]+(?:-[a-z0-9]+)*)\z` plus `Date.valid_date?`. Anything else (including a plain file under `archive/`) is skipped with `"<repo>/<entry>: not <yyyy-mm-dd>-<name>; skipped"`. Because folder and repo go into an `href`, the builder emits the link only for a repo matching `Domain::Slug.slug?` and a folder matching the same pattern, so a hostile value cannot reach a URL.

### D4. Missing things

- A listed repo with no clone fails (`SourceError`), as `GitSpecSource` repos would in practice. A repo with a clone but no `openspec/changes/archive` directory is "none".
- A valid folder without `proposal.md` fails the build naming the path, because it is a damaged archive, not a naming mistake. `Limits.read` supplies the not-found and 5 MiB messages.

### D5. Why extraction

Lines outside code fences. Find `## Why`; the first paragraph is the first run of non-blank lines after it, up to a blank line or the next heading. Join with single spaces. If there is no `## Why` or it is empty, use the first run of non-blank, non-heading lines. If there is none, the why text is empty. No Markdown rendering: the text is escaped as plain text, so backticks show literally.

### D6. Evidence file and page template

`docs/wave-1-evidence.yaml`, `schema: greeterhq.wave-1-evidence.v1`, read with `Limits.yaml` (plain data). The 11 rows and their links and texts are exactly those supplied in the request. The `check` wording is the owner's text, used verbatim. The page is the ERB template `templates/wave_1_review.erb`, because every other page is a template and the release note is generated. There is no `docs/wave-1-review.md`.

### D7. Wiring without breaking existing specs

`archive_source` and `evidence_source` join `Build::OPTIONAL_PORTS`, so existing `Build.new` calls in specs still work. `DocsModel` gains `release_note` and `evidence` with defaults (an empty note, no rows). `Build` computes `ReleaseNote.build(listing)` and puts the listing's warnings in the success result's `lines`; `bin/build-docs` already prints `outcome.lines` for any exit code. The publisher always writes `wave-1-review.html`, so the nav link always resolves.

### D8. Page and nav

`NAV` gets `%w[wave-1-review.html Wave\ 1\ review]` after SLOs. The evidence `href` is emitted only for an `https` URL (the adapter already enforces this, and the template re-checks). Layout, CSP and `h()` escaping are reused. No new CSS is required; the existing table styles apply.

## Fixtures

Under `spec/fixtures/archives/` (new files; no existing fixture changes):

- `greeter-alpha/openspec/changes/archive/2026-01-02-add-gadget/proposal.md`: a verbatim copy of `openspec/changes/archive/2026-12-06-add-slo-pages/proposal.md` as of greeter-docs commit `b0f9a18e261e317912ce68c59a060c0df7d901b8` (a real proposal with a wrapped `## Why`).
- `greeter-alpha/.../2026-01-05-add-widget/proposal.md`: derived from that copy by removing its `## Why` section (the "without a Why" case).
- `greeter-alpha/.../notes/` and `2026-13-40-bad-date/`: derived malformed entries; `2026-01-09-no-proposal/` is created in a temp dir by the spec, not committed.
- `greeter-beta/openspec/config.yaml`: the only file, so the clone exists and has no `archive` directory.
- `wave-1/wave-1-evidence-*.yaml`: derived from `docs/wave-1-evidence.yaml` for the wrong-schema and `http` cases.

The real-data check (37 rows) cannot be an RSpec example because it needs the network; it is a task in "Verify and docs".

## Risks and open points

- Evidence links are external, so `lychee --offline` does not check them. A dead link is not caught by the build.
- The release note counts folders on `main` at build time, so the "37" changes as repos archive more.

## Decisions taken from review

- Check wording is the owner's text, used verbatim and in order (11 rows).
- Link labels: `LEDGER.md (prod)` and `LEDGER.md (stage)`; the bracketed descriptions from the request for the run links (for example `cli v0.1.11 refused`, `http refused, prod skipped`, `record run, suite v1.0.0`, `count rename fails Contract Test`, `k6 breach restored dev`, `v0.5.29, ZAP gate PASS, Low 0`); `Docs site` for `https://greeterhq.github.io/greeter-docs/`; `Contracts page` for `https://greeterhq.github.io/greeter-docs/contracts.html`.
- A valid archive folder without `proposal.md` fails the build and names the folder path.
- `none` rows go after the dated rows.
- The owner opens the test-edit guard for the "Red tests" group.
