# Tasks

## 1. Red tests

- [x] 1.1 Update `spec/support/wave_1_expectations.rb` (README row has 1 link; add `README_LABEL` and `README_PR`), `spec/adapters/file_evidence_source_spec.rb` and `spec/adapters/wave_1_page_spec.rb` so the README row's evidence is the PR link.
- [x] 1.2 Run `bundle exec rspec`; confirm exactly 3 examples fail, all on the README row.

## 2. Evidence data

- [ ] 2.1 Replace the README row's `pending` text in `docs/wave-1-evidence.yaml` with the PR #1 link; `bundle exec rspec` and `bundle exec rubocop` pass.

## 3. Verify

- [ ] 3.1 After the main docs run, the live `wave-1-review.html` README row links `https://github.com/greeterhq/.github/pull/1`.
