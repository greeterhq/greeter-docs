# Spec Delta

## MODIFIED Requirements

### Requirement: The deploy job publishes to GitHub Pages except for pull requests
The `deploy` job SHALL need `build` and `security`, run only when
`github.event_name != 'pull_request'`, use environment `github-pages` with its
URL from the deploy step, have `permissions` exactly `pages: write` and
`id-token: write`, and run `actions/deploy-pages`.

#### Scenario: Deploy job is declared
- **WHEN** `.github/workflows/docs.yml` is parsed
- **THEN** `deploy` has `needs: [build, security]`, `if: github.event_name != 'pull_request'`, `environment.name: github-pages`, `permissions` exactly `{pages: write, id-token: write}`, and a step using `actions/deploy-pages`

#### Scenario: A pull request with an uncovered requirement fails before merge
- **WHEN** the workflow is parsed and a pull request run's `bin/build-docs` exits non-zero
- **THEN** the `build` job fails and `deploy` does not run, because it needs `build` and `security` and is skipped for `pull_request`
