# Spec Delta

## MODIFIED Requirements

### Requirement: The docs workflow runs on main, refresh, schedule, request and pull request
`.github/workflows/docs.yml` SHALL run on push to `main`, on
`repository_dispatch` of type `docs-refresh`, daily on schedule `23 5 * * *`,
on `workflow_dispatch`, and on `pull_request`. The workflow SHALL declare no
workflow-level `concurrency`.

#### Scenario: Triggers and concurrency are declared
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** `on` has `push.branches: [main]`, `repository_dispatch.types: [docs-refresh]`, `schedule` with cron `23 5 * * *`, `workflow_dispatch` and `pull_request`, and the top level has no `concurrency` key

### Requirement: The deploy job publishes to GitHub Pages except for pull requests
The `deploy` job SHALL need `build` and `security`, run only when
`github.event_name != 'pull_request'`, use environment `github-pages` with its
URL from the deploy step, have `permissions` exactly `pages: write` and
`id-token: write`, and run `actions/deploy-pages`. The `deploy` job SHALL
declare `concurrency` with group `pages` and `cancel-in-progress: false`.

#### Scenario: Deploy job is declared
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** `deploy` has `needs: [build, security]`, `if: github.event_name != 'pull_request'`, `environment.name: github-pages`, `permissions` exactly `{pages: write, id-token: write}`, and a step using `actions/deploy-pages`

#### Scenario: A pull request with an uncovered requirement fails before merge
- **WHEN** the workflow is parsed and a pull request run's `bin/build-docs` exits non-zero
- **THEN** the `build` job fails and `deploy` does not run, because it needs `build` and `security` and is skipped for `pull_request`

#### Scenario: A dispatch run does not cancel a pending pull request run
- **WHEN** `.github/workflows/docs.yml` is parsed, and a `repository_dispatch` run starts while a `pull_request` run is pending
- **THEN** the pull request run is not cancelled, because the workflow has no top-level `concurrency`, only `deploy` has `concurrency` group `pages` with `cancel-in-progress: false`, and `pull_request` runs never reach `deploy`
