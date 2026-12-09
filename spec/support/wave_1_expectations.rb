# frozen_string_literal: true

# What docs/wave-1-evidence.yaml must hold (add-wave-1-review): the eleven
# areas and the owner's Check wording, in order.
module Wave1Expectations
  AREAS = %w[Acceptance Acceptance Acceptance Docs Docs Contracts Telemetry SLOs Security Process README].freeze

  CHECKS = [
    'One feature set runs against CLI and HTTP. Counting shows n/a on CLI.',
    'The shared suite gates the CLI release and the HTTP dev-to-prod promotion. A failing candidate is refused.',
    'Releases are recorded on the ledgers automatically, and only the ledger writer can change them.',
    'Every requirement in every repo has a passing scenario on main, or the docs build fails and names it.',
    'OpenAPI validated against every Rack response; breaking changes blocked; ADRs and C4 diagrams published.',
    'can-i-deploy gates dev and prod; renaming count fails verification.',
    'greeting.create span with outcome and core version; no raw names.',
    '99.9% over 28 days and p95 < 300 ms defined once in docs/slos.yaml; burn-rate alarms live; ' \
    'k6 breach restores dev.',
    'ZAP Medium or higher blocks prod; bundler-audit, Dependabot and checkov in every applicable repo; ' \
    'actions SHA-pinned.',
    'Every change has a spec, test: red, feat and spec: archive history.',
    "The organisation profile's roadmap rows are done, with links to the docs site."
  ].freeze

  # Evidence links per row (the Telemetry and Process rows have none).
  LINK_COUNTS = [2, 4, 2, 1, 1, 2, 0, 1, 1, 0, 1].freeze

  # The README row's evidence (update-wave-1-readme-evidence).
  README_LABEL = 'profile README update (.github PR #1)'
  README_PR = 'https://github.com/greeterhq/.github/pull/1'

  RECORD_RUN = 'https://github.com/greeterhq/greeter-acceptance/actions/runs/48322849082'
  LEDGER_PROD = 'https://github.com/greeterhq/greeter-acceptance/blob/ledger-prod/LEDGER.md'
  GATE_REFUSED = 'https://github.com/greeterhq/greeter-cli/actions/runs/43421386538'
end
