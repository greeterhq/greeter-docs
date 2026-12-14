# Proposal

## Why

greeter-infra-modules holds the reusable Terraform modules, each with a
terraform-docs section in its README, and it already has OpenSpec requirements
and a `ci.yml` repo trace. The live docs site does not read it, so its
requirements are missing from the coverage pages and its module documentation
is not published.

## What Changes

- Add greeter-infra-modules as a fifth producer repo: `bin/fetch-sources`
  clones it at `main` and downloads its latest successful `main` `ci.yml`
  `repo-trace` artifact.
- Add greeter-infra-modules to the `docs.yml` reader App token's `repositories`
  input. The App installation and repository settings are changed by the
  maintainer, not by this change.
- Read its `openspec/specs/**/spec.md` and trace like the other producers, so
  its requirements appear in the coverage pages and the existing
  uncovered-requirement build failure applies to them.
- Add an "Infrastructure modules" page, linked from the site navigation. For
  each directory under `modules/` in the clone it shows the README content
  between `BEGIN_TF_DOCS` and `END_TF_DOCS`, rendered as HTML.
- Fail the build, naming the module, when a module README has no
  `BEGIN_TF_DOCS` marker.
- Specify that a `repository_dispatch` `docs-refresh` with
  `client_payload.repo` `greeter-infra-modules` is accepted and runs the same
  full build.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `docs-sources`: the repos whose spec headings are read now include greeter-infra-modules, and its requirements count for coverage.
- `docs-deployment`: the fetched producer repos and the App token's `repositories` include greeter-infra-modules; the dispatch requirement states that a `docs-refresh` naming it is accepted.
- `docs-site`: adds the "Infrastructure modules" page and its build failure.

## Non-goals

- No change to any repository secret, variable or GitHub App setting.
- No terraform-docs execution and no Terraform parsing. Only the committed
  README section is read.
- No per-module pages, search or version history.
- No payload-driven behaviour: the dispatch payload is still never read.
- No write to, or PR against, greeter-infra-modules.

## Impact

- Ports and adapters touched: `SpecSource` (GitSpecSource reads a fifth clone),
  `TraceSource` (ArtifactTraceSource reads a fifth trace), a new source for the
  module READMEs, and `Publisher` (ErbHtmlPublisher gains the page and a
  navigation link).
- Code: `lib/greeter_docs/fetch_sources.rb`, `lib/greeter_docs/build.rb`,
  `.github/workflows/docs.yml`.
- Newly depends on greeter-infra-modules' `main` clone and its `ci.yml`
  `repo-trace` artifact. The build fails closed on a missing marker, so that
  repo's READMEs become a build input.
- Prerequisite done by the maintainer: the reader App is installed on
  greeter-infra-modules with contents and actions read.
- Existing examples that assert the four-repo list will need updating in
  group 1.
