## 1. Red tests

Each new spec is a new file under `spec/` (no existing spec or fixture is edited), tagged `requirement:` and `scenario:` with the slugs of `specs/wave-1-review/spec.md`. Show each red for the right reason (NameError or expectation failure).

- [x] 1.1 Add the fixture tree under `spec/fixtures/archives/` (README.txt records the greeter-docs commit) and `spec/support/wave_1_expectations.rb`. Evidence-file variants are written to temp dirs by the specs, so there is no `spec/fixtures/wave-1/`.
- [x] 1.2 Domain spec `spec/domain/release_note_spec.rb`: scenarios of requirements "one row per archived change", "first paragraph of the Why section" and "none" (5 examples), in-memory only.
- [x] 1.3 Adapter spec `spec/adapters/file_archive_source_spec.rb`: scenarios of "read from each repo's archive folder" and "unreadable archive fails" (4 examples).
- [x] 1.4 Adapter spec `spec/adapters/file_evidence_source_spec.rb`: the three "Evidence is read" scenarios.
- [x] 1.5 Build spec `spec/wave_1_build_spec.rb`: "A malformed folder name is skipped, named and does not fail the build" (source and build output together).
- [x] 1.6 Publisher snapshot spec `spec/adapters/wave_1_page_spec.rb`: the table, link `rel`, release note, nav, CSP and escaping scenarios (6 examples).
- [x] 1.7 Run `bundle exec rspec`; confirm every new example is red for the right reason and `coverage_of_self_spec` passes (all 19 pairs tagged once).

## 2. Domain

- [x] 2.1 `Domain::ArchivedChange`, `ArchiveListing`, `EvidenceRow`, `EvidenceLink`, `EvidenceText` in `domain/models.rb`; `DocsModel` gains `release_note` and `evidence` with defaults.
- [x] 2.2 `Domain::ReleaseNote.build` (`domain/release_note.rb`): why extraction, sort, link, `none` rows. No I/O.

## 3. Ports and adapters

- [x] 3.1 `ports/archive_source.rb` and `ports/evidence_source.rb`; require them in `lib/greeter_docs.rb`.
- [x] 3.2 `adapters/file_archive_source.rb`: folder pattern, `Date.valid_date?`, `Limits.read`, warnings, missing clone error.
- [x] 3.3 `adapters/file_evidence_source.rb`: schema, field and `https` checks, errors as `<file>: <field> <problem>`.
- [x] 3.4 `docs/wave-1-evidence.yaml` with the 11 rows and exactly the links and texts from the request; Check wording verbatim from the owner, link labels as in design "Decisions taken from review".

## 4. Build, page and nav

- [x] 4.1 `Build`: add `archive_source` and `evidence_source` to `OPTIONAL_PORTS`; build the release note; return archive warnings in the success `lines`.
- [x] 4.2 `templates/wave_1_review.erb`, `publish_architecture_contracts_slos_and_review` in `ErbHtmlPublisher`, `NAV` entry `wave-1-review.html`.
- [x] 4.3 `bin/build-docs`: wire `FileArchiveSource` (repos `FetchSources::PRODUCERS` plus `greeter-docs`) and `FileEvidenceSource`.
- [x] 4.4 Run the new specs green; run RuboCop.

## 5. Verify and docs

- [ ] 5.1 `bin/fetch-sources` (needs `GH_TOKEN`), then `bundle exec rspec --format progress --format RepoTraceFormatter`, then `bin/build-docs`.
- [ ] 5.2 Check `_site/wave-1-review.html` has 37 release note rows (core 3, cli 6, http 15, acceptance 9, docs 4) and 11 exit criteria rows.
- [ ] 5.3 `lychee --offline --no-progress _site`.
- [x] 5.4 `bundle exec rubocop`.
- [x] 5.5 Add a line for the page to `README.md` if it lists the pages.
- [x] 5.6 `openspec validate add-wave-1-review --strict --no-interactive`.
