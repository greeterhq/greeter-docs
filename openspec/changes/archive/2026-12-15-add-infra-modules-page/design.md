# Design

## Context

See proposal.md. Producer repos are listed in `GreeterDocs::FetchSources`,
read by `GitSpecSource` and `ArtifactTraceSource`, and named in the `docs.yml`
token step. `CoverageRule` already judges every repo in the model, so no
domain change is needed for requirement 2.

`docs.yml` never reads `client_payload` and the only filter on
`repository_dispatch` is `types: [docs-refresh]`. The repo has no
payload allowlist.

## Goals / Non-Goals

**Goals:**
- One more producer with the same fetch, clone, trace and coverage path as the
  other four.
- A new page built from committed README text only.

**Non-Goals:**
- No new dependency, no terraform-docs run, no Terraform parsing.
- No change to the App, secrets or variables (done by the maintainer).

## Decisions

1. **Producer list.** Add `greeter-infra-modules` to the existing repo list
   rather than a second code path. Rejected: a separate fetch for it, which
   would duplicate the token and log-safety handling.
2. **Dispatch "accepted".** The brief mentions an allowlist, but none exists in
   the code or specs, and `The dispatch payload never steers the build`
   forbids reading the payload. "Accepted" therefore means: the workflow still
   triggers on `docs-refresh` whatever `client_payload.repo` is, and runs the
   same build. No payload check is added. If a real allowlist is wanted, it
   contradicts that requirement and needs its own change.
3. **Marker extraction.** Take the text between the first `BEGIN_TF_DOCS` and
   the next `END_TF_DOCS` line, render it with the existing Markdown renderer,
   and pass it through the same escaping as other sourced text. A missing
   README or either missing marker raises a build error naming the repo, the
   module path and the marker.
4. **Module discovery.** Use directories directly under `modules/`, sorted by
   name. Skip symlinks and refuse any path that resolves outside the clone, so
   a module cannot read files outside `tmp/repos/greeter-infra-modules`. Read
   READMEs through the existing input size limits.
5. **New source.** A small read-only source (port plus file adapter) returns
   modules as name and section text, so the page is testable from a fixture
   directory. The publisher renders it and adds the navigation link to the
   shared layout.
6. **Fixtures.** `spec/fixtures/repos/greeter-infra-modules` is a trimmed copy
   of the real clone (an `openspec/specs/**/spec.md` and two or more
   `modules/*/README.md` with terraform-docs sections).
   `spec/fixtures/traces/greeter-infra-modules/repo-trace.json` is the real
   `repo-trace` artifact of the latest successful `main` `ci.yml` run, as
   downloaded by `gh run download`. Provenance (run ID, commit SHA, date) goes
   in a `README.md` beside each fixture. If the real artifact cannot be
   downloaded with the current credentials, stop and ask rather than
   hand-writing it.

## Risks / Trade-offs

- [Build breaks when greeter-infra-modules adds a module without a marker] →
  Intended, per the spec. The error names the module so the fix is in that repo.
- [The build fails until the App is installed on greeter-infra-modules] →
  Maintainer completes the App setting before merging. This change does not
  touch it.
- [Real module READMEs may contain large tables] → Existing input size limits
  apply to the README read.
- [Updating existing four-repo assertions in group 1] → Limited to examples that
  list the producer repos or token `repositories`.

## Security considerations

Reviewed against the proposal, the three spec deltas and the code the change
reuses (`FetchSources`, `GitSpecSource`, `Limits`, `Markdown`, `Markdown::Inline`).
Findings that need code are tasks in group 3, with their failing examples in
task 1.6.

**S1. Symlinks in the clone can read files outside it (needs code).**
`Dir.glob` and `File.file?` follow symlinks. A `modules/<name>` directory, a
module `README.md`, or an `openspec/specs/**/spec.md` that is a symlink would
make the build read a runner file (for example under `$HOME` or `tmp/`) and
publish part of it. Decision 4 covered only module directories. The same hole
exists today for the four other producers and shares the code, so the fix goes
in the shared read path: resolve the real path and require it to stay inside
the clone, otherwise fail naming the repo and relative path, not the target.
Task 3.2.

**S2. Module names are attacker-controlled text (needs code).** A directory
name can contain HTML, a newline, or a leading `::` that starts a GitHub
Actions workflow command when printed in an error. The module name is
therefore escaped everywhere it renders (heading text, anchor ids) and every
error message goes through `LogSafe.line`. Task 3.3.

**S3. README content reaches a published page (covered, needs tests).** The
existing Markdown renderer escapes all text, allows only `http`, `https` and
relative link targets, and decodes entities and strips control characters
before checking the scheme. The new page must use that renderer and nothing
else. The one scenario covers a `<script>` tag. task 1.6 adds examples for a
`javascript:` link, a `java&#x09;script:` link and raw `<img onerror>`. Task 3.3.

**S4. A README can break the whole build (needs code, low).** Relative links
in a module README are rewritten site-relative and checked by `lychee
--offline`. A link to a path that does not exist on the docs site fails the
build and blocks publishing. The page therefore renders README links that are
not `http` or `https` as plain text. Task 3.4.

**S5. Larger token scope (no code, maintainer action).** The App token now
covers a fifth repo with `contents: read` and `actions: read`. Permissions do
not change and the token stays in the fetch step's `env` only. The maintainer
should install the App on greeter-infra-modules with exactly those two
permissions and no others. This change does not touch App settings. The
token is also minted on same-repo pull requests, so anyone who can push a
branch here can change `bin/fetch-sources`. That exposure is unchanged and out
of scope, but it now includes this repo.

**S6. Dispatch (covered).** A `docs-refresh` dispatch needs a token with write
access to greeter-docs and carries no data into the build, so
`client_payload.repo` cannot select a repo, URL or path. Scenario
`A dispatch naming greeter-infra-modules runs the full build` and the
no-`client_payload` scenario keep this true.

**S7. Trace and README trust (accepted).** Coverage trusts the `repo-trace`
artifact of greeter-infra-modules' latest successful `main` `push` or
`schedule` run, as for the other producers. `ArtifactTraceSource` already
requires `repo` to equal `greeter-infra-modules`. Pull request runs are
excluded by the existing fetch rule. A write to that repo's `main` is a write
to this site, so its branch protection is the control.

**S8. Size limits (accepted).** `Limits.read` caps each file at 5 MiB. The
number of modules and the total size are not capped, because adding a cap adds
a failure mode the specs do not define. The repo is first-party.

**S9. Fetch failure blocks the build (accepted).** `FetchSources#call` stops at
the first failed repo, so a missing App installation fails the build before the
contract and SLO fetches. This fails closed and names the command that failed.
No secret is echoed (`redact`).

## Open Questions

- Navigation placement of the link (same level as Contracts and SLO) can be
  settled during implementation without changing the specs.
