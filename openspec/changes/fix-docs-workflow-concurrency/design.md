# Design

## Context

`docs.yml` has a top-level `concurrency: {group: pages, cancel-in-progress: false}`. GitHub allows one running and one pending run per group, and a newly queued run replaces an older pending one even with `cancel-in-progress: false`. All triggers, including `pull_request`, therefore compete for the same slot. Only the `deploy` job publishes, and it is skipped for `pull_request`. The build job pins `ruby/setup-ruby` at v1.343.0 and the `security` job at v1.349.0. See proposal.md for motivation.

## Goals / Non-Goals

**Goals:**
- Pull request runs never take part in the `pages` group.
- Deploys stay serialised and are never cancelled mid-run.
- One `ruby/setup-ruby` pin in `docs.yml`, enforced by a test.

**Non-Goals:**
- No change to `bin/check-action-pins` or pinact. Neither can detect two different valid pins of the same action, so the identical-pin rule is tested in RSpec.
- No change to Ruby version selection (`"3.3"` and the comment about `.ruby-version`).

## Decisions

**D1. Move `concurrency` to the `deploy` job, not to a job-level `if` expression on the group.** The deploy job already only runs for non-`pull_request` events, so a static `group: pages` is enough. Alternative: keep the workflow-level block and give pull requests a different group (`pages-${{ github.ref }}`). Rejected: it needs a `${{ }}` expression and keeps a workflow-level key that the spec forbids.

**D2. Job-level `concurrency` on `deploy` only.** `build` and `security` have no shared state (they read the repo and fetch sources into the runner's workspace), so they can run in parallel across runs. `deploy` is the only job that mutates shared state (the Pages site). A pending `deploy` can still be replaced by a newer pending `deploy`. That is acceptable because every run rebuilds the whole site from `main` and the payload is ignored.

**D3. Pin setup-ruby to the `security` job's existing SHA.** `d04e0ad…` (`# v1.349.0`) is already in the file and passes `bin/check-action-pins` and pinact, so the `build` job adopts it rather than introducing a third value.

**D4. Tests.** Group 1 changes the existing expectation at `spec/workflows/docs_workflow_spec.rb:30` (now: the top level has no `concurrency`). It adds one example per new scenario: deploy concurrency in `docs_workflow_spec.rb` under the deploy requirement tag, and the identical setup-ruby pin under `requirement: 'every-action-is-pinned-to-a-commit-sha'`. Each example carries `requirement:` and `scenario:` metadata, using the slugs `a-dispatch-run-does-not-cancel-a-pending-pull-request-run` and `every-setup-ruby-step-uses-the-same-pin`. No spec file changes during apply (group 2).

## Security considerations

- **Supply chain.** The `build` job runs setup-ruby with `contents: read` and, later in the same job, a GitHub App token for the producer repos. Moving it to the SHA the `security` job already uses removes one divergent third-party pin. Security review result: the GitHub API (`git/ref/tags/v1.349.0` on `ruby/setup-ruby`) returns commit `d04e0ade5751d863a3a446549819cebffb0a6973` for tag `v1.349.0`, a commit object rather than an annotated tag, so the SHA and comment match. The old `be3c7df…` is `v1.343.0`, also consistent. `bin/check-action-pins` only checks pin shape, so this match is a one-time manual check; the new RSpec example pins the literal SHA and comment, so a later drift in either fails the suite.
- **Concurrency and deploy integrity.** Fork `pull_request` runs no longer share a group with deploys, so they cannot cancel or delay a pending deploy. They still cannot deploy, since `deploy` is skipped for `pull_request`. `cancel-in-progress: false` on `deploy` ensures a running deploy is never killed halfway.
- **No new permissions or secrets.** `permissions: {}` at the top level, per-job permissions and secret scoping are unchanged.
- **Pending-run replacement.** A newer pending `deploy` replaces an older pending one. Because the site is rebuilt from `main` each run, an older skipped deploy loses no content.

- **Accepted risk: deploy ordering.** Today the workflow-level group runs whole runs in start order, so an older run's deploy cannot land after a newer run's. With the group on `deploy` only, order is set by when each `build` and `security` finish. An older `main` run can therefore deploy after a newer one, but only when two `main` runs overlap. Accepted because the site holds public, regenerated content, so a stale deploy exposes nothing and gains no privilege. The next `main` push, `repository_dispatch` or scheduled run (daily, cron `23 5 * * *`) rebuilds and redeploys current content. There is one maintainer, so overlapping `main` runs are rare. No requirement, task or test covers this. If it stops being acceptable, the option is a later change that skips `deploy` when `github.sha` is not the tip of `main`. Whether `actions/deploy-pages` itself refuses an older deployment is unverified.
- **No finding: secrets and token exposure.** The App token and Pact Broker secrets stay in the `build` job's existing steps. Fork `pull_request` runs receive no secrets, as before. `deploy` has no `contents` permission and no checkout.
- **No finding: expression injection.** The change adds no `${{ }}` expression and no `run:` step.
- **Test hardening (included in task 1.3).** The pin example must match the full `uses:` line, comment included, and require at least two setup-ruby steps, so deleting a step or leaving a mismatched comment does not pass.

## Risks / Trade-offs

- [Two concurrent `build` runs for the same ref now run in parallel instead of queueing] → They only write to the runner's own workspace and upload run-scoped artifacts, so there is no shared state.
- [A pull request run can no longer be serialised behind a deploy] → Intended. It never deploys.
- [The new setup-ruby version changes the build toolchain] → The `security` job already runs it with `ruby-version: "3.3"`, and the build job's test, lint and link steps cover regressions.
