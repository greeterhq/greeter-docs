# Tasks

## 1. Red tests and fixtures

- [x] 1.1 Capture `spec/fixtures/traces/greeter-infra-modules/repo-trace.json` from the latest successful main `ci.yml` run with `gh run download`, and record run ID, SHA and date in a README beside it. Verify the file has schema `greeterhq.repo-trace.v1` and repo `greeter-infra-modules`.
- [x] 1.2 Add the fixture clone `spec/fixtures/repos/greeter-infra-modules` (`openspec/specs/**/spec.md`, at least two `modules/<name>/README.md` with marked sections and text outside them). Verify its requirement slugs match the trace results.
- [x] 1.3 Add failing examples for docs-sources, tagged `requirement:` and `scenario:` with the slugs of the two new scenarios, in `spec/adapters/git_spec_source_spec.rb` and the build spec. Verify they fail on an expectation, not a syntax error.
- [x] 1.4 Update the four-repo expectations in `spec/bin/fetch_sources_spec.rb` and `spec/workflows/docs_workflow_spec.rb`, and add failing examples for the new fetch, token `repositories` and dispatch scenarios. Verify each fails for the right reason.
- [x] 1.5 Add failing examples for the five docs-site scenarios (listing, navigation link, missing BEGIN_TF_DOCS or README, missing END_TF_DOCS, escaped script) against the fixture clone. Verify each fails for the right reason.
- [x] 1.6 Add failing untagged security examples (design S1 to S4): a symlinked module directory, a symlinked module `README.md` and a symlinked `spec.md` that point outside the clone; a module directory name with HTML, a newline and a leading `::`; a README with a `javascript:` link, a `java&#x09;script:` link and `<img onerror>`; a relative link that does not exist on the site. Verify each fails for the right reason.
- [x] 1.7 Run `bundle exec rspec` and confirm only the new and updated examples fail. The stop hook's check failure for this change's scenarios is expected until group 2.
- [x] 1.8 Add a failing example for the pipe-table scenario, tagged with its slug, using the fixture clone's real `modules/kms-key/README.md` and checking the Inputs table header and one input row. Verify it fails on an expectation or a NameError.

## 2. Implementation

- [x] 2.1 Add `greeter-infra-modules` to the producer repo list in `lib/greeter_docs/fetch_sources.rb`. Verify the fetch examples from 1.4 pass.
- [x] 2.2 Read the fifth clone and trace through the existing spec and trace sources, and show it on the index and repo pages. Verify the coverage examples from 1.3 pass.
- [x] 2.3 Add the module README source (port and file adapter) with marker extraction and the named build errors. Verify the missing-marker examples pass.
- [x] 2.4 Add the Infrastructure modules page and navigation link to the publisher. Verify the listing, navigation and escaping examples pass.
- [x] 2.5 Add `greeter-infra-modules` to the token step's `repositories` in `.github/workflows/docs.yml`, changing nothing else in the workflow. Verify the workflow examples pass.
- [x] 2.6 Render Markdown pipe tables in module sections as HTML tables with escaped `th` and `td` cells, and drop raw `<a name="..."></a>` anchors. Verify the pipe-table example from 1.8 passes and the escaping examples still pass.

## 3. Security

- [x] 3.1 Confirm the token step still has only `permission-contents: read` and `permission-actions: read`, and that no secret, variable or App setting file was touched (design S5). Verify with the workflow example and `git diff --stat`.
- [x] 3.2 Resolve the real path of every module directory, module `README.md` and `spec.md` read from a clone, and fail naming the repo and relative path (not the target) when it leaves the clone (design S1). Verify the symlink examples from 1.6 pass.
- [x] 3.3 Escape module names in headings and anchor ids, pass every new error message through `LogSafe.line`, and render README text only through the existing Markdown renderer (design S2, S3). Verify the module-name and link-scheme examples from 1.6 pass and no output echoes README content or `GH_TOKEN`.
- [x] 3.4 Render README links that are not `http` or `https` as plain text on the Infrastructure modules page (design S4). Verify the relative-link example from 1.6 passes and `lychee --offline _site` reports no error.
- [x] 3.5 Confirm `docs.yml` still has no `client_payload` and no payload-based `if:` (design S6). Verify with the dispatch examples.

## 4. Verification

- [ ] 4.1 Run `bundle exec rspec` and verify it passes with every new scenario covered by exactly one tagged example.
- [ ] 4.2 Run `bundle exec rubocop` and verify no offenses.
- [ ] 4.3 Run `openspec validate --all --strict` and verify it passes.
