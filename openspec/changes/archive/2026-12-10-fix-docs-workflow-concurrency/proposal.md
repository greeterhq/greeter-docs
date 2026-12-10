# Proposal

## Why

Two defects in `.github/workflows/docs.yml` (greeter-docs issues #12 and #13).

- #12: The workflow declares `concurrency: {group: pages, cancel-in-progress: false}` at the top level, so every run, including `pull_request` runs, shares one group. GitHub keeps at most one pending run per group and cancels an older pending run when a newer one queues. A pending `pull_request` run can therefore be cancelled by a later `repository_dispatch` run (and the reverse). Pull request runs never reach the `deploy` job, so only the deploy needs serialising.
- #13: The `build` job pins `ruby/setup-ruby` to `be3c7df…` (`# v1.343.0`) while the `security` job pins `d04e0ad…` (`# v1.349.0`). Two versions of one action in one workflow drift apart and are hard to review. Both pass the existing pin check, because it only checks the shape of the pin.

## What Changes

- Remove the workflow-level `concurrency` block from `docs.yml`.
- Add `concurrency: {group: pages, cancel-in-progress: false}` to the `deploy` job.
- Pin every `ruby/setup-ruby` step in `docs.yml` to `d04e0ade5751d863a3a446549819cebffb0a6973` with the comment `# v1.349.0`, so all pins are identical. This changes the `build` job's pin.
- Update the specs and the RSpec examples that describe both behaviours.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `docs-deployment`: the requirement "The docs workflow runs on main, refresh, schedule, request and pull request" no longer puts runs in a shared concurrency group. The requirement "The deploy job publishes to GitHub Pages except for pull requests" gains the `pages` concurrency group on the `deploy` job and a scenario for the dispatch-versus-pull-request case.
- `dependency-scanning`: the requirement "Every action is pinned to a commit SHA" gains a rule that all `ruby/setup-ruby` pins in `docs.yml` are identical and equal to the `v1.349.0` SHA, with a scenario.

## Impact

- Code: `.github/workflows/docs.yml` only.
- Tests: `spec/workflows/docs_workflow_spec.rb` (the expectation at line 30, a new deploy-concurrency example, a new setup-ruby pin example). Existing `spec/workflows/security_ci_spec.rb` is unchanged.
- Source ports and pages: none touched. No producer repo's artifacts are newly depended on.
- Dependencies: the `build` job moves from setup-ruby v1.343.0 to v1.349.0, already used by the `security` job.

## Non-goals

- No new capability and no new requirement. Only existing requirements are modified.
- No change to `bin/check-action-pins`, `.github/dependabot.yml`, or the pinact step.
- No change to triggers, permissions, the build steps, or the Ruby version (`"3.3"`).
- No change to any other action's pin.
