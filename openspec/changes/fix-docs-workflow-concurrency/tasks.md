# Tasks

## 1. Red tests

- [x] 1.1 In `spec/workflows/docs_workflow_spec.rb`, change the expectation at line 30 (`expect(workflow['concurrency']).to eq(...)`) to expect no top-level `concurrency` key, update the example title to match, and keep tags `requirement: 'the-docs-workflow-runs-on-main-refresh-schedule-request-and-pull-request'`, `scenario: 'triggers-and-concurrency-are-declared'`. Verify `bundle exec rspec spec/workflows/docs_workflow_spec.rb` fails on this example with an expectation failure.
- [x] 1.2 In the same file, inside the existing `requirement: 'the-deploy-job-publishes-to-github-pages-except-for-pull-requests'` context, add a context tagged `scenario: 'a-dispatch-run-does-not-cancel-a-pending-pull-request-run'` with one example: the workflow has no top-level `concurrency`, `deploy['concurrency']` equals `{ 'group' => 'pages', 'cancel-in-progress' => false }`, `build` and `security` have no `concurrency`, and `deploy['if']` excludes `pull_request`. Verify it fails because `deploy` has no `concurrency`.
- [x] 1.3 Add one example tagged `requirement: 'every-action-is-pinned-to-a-commit-sha'`, `scenario: 'every-setup-ruby-step-uses-the-same-pin'` (in `spec/workflows/docs_workflow_spec.rb`, since it already parses `docs.yml` as text and YAML). It collects every `uses: ruby/setup-ruby@...` line across all jobs and expects at least two, all equal to `uses: ruby/setup-ruby@d04e0ade5751d863a3a446549819cebffb0a6973 # v1.349.0`. Verify it fails because the `build` job still has `be3c7df… # v1.343.0`.
- [x] 1.4 Verify each new or changed example is red for the right reason (expectation failure, not NameError or syntax error), and that `bundle exec rspec spec/workflows` shows no other new failures.

## 2. Workflow change

- [x] 2.1 In `.github/workflows/docs.yml`, delete the top-level `concurrency:` block and add `concurrency: {group: pages, cancel-in-progress: false}` (block style) to the `deploy` job. Verify the examples from 1.1 and 1.2 pass.
- [x] 2.2 In `.github/workflows/docs.yml`, change the `build` job's `ruby/setup-ruby` line to `uses: ruby/setup-ruby@d04e0ade5751d863a3a446549819cebffb0a6973 # v1.349.0`. Verify the example from 1.3 passes and `ruby bin/check-action-pins .github/workflows/*.yml` prints nothing and exits zero.
- [x] 2.3 Do not edit any file under `spec/` in this group. If an example looks wrong, stop and report it.

## 3. Verify and docs

- [x] 3.1 Run `bundle exec rspec` and `bundle exec rubocop` and verify both pass, including the trace check that every scenario in the main specs with this change applied has exactly one tagged example.
- [x] 3.2 Run `openspec validate fix-docs-workflow-concurrency --strict` and verify it passes.
- [ ] 3.3 Run `bin/build-docs` and `lychee --offline --no-progress _site`, and verify both exit zero. `bin/fetch-sources` needs the GitHub App token, so it is not required locally.

## Workflow follow-up

- Archive the change after review so the main `docs-deployment` and `dependency-scanning` specs take the modified requirements.
