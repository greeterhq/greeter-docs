# Proposal

## Why

The Wave 1 review page's README row still reads "pending", although the organisation profile README update has merged (greeterhq/.github PR #1, 85c5bc4). The page should link that evidence like the other rows.

## What Changes

- In `docs/wave-1-evidence.yaml`, replace the README row's `pending` text with a link labelled `profile README update (.github PR #1)` to `https://github.com/greeterhq/.github/pull/1`.
- Update the scenario "The exit criteria table renders every row" so the README row's evidence is that link, not `pending`.

## Capabilities

### New Capabilities
<!-- None. -->

### Modified Capabilities
- `wave-1-review`: the README row's expected evidence changes from text to a link.

## Impact

- Data only: `docs/wave-1-evidence.yaml`. No code, template, port, workflow or gem changes.
- Tests: `spec/support/wave_1_expectations.rb` (link counts and the README link), `spec/adapters/file_evidence_source_spec.rb` and `spec/adapters/wave_1_page_spec.rb`.
