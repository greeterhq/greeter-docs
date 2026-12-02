# frozen_string_literal: true

require_relative 'support/expected_scenarios'

# Checks greeter-docs' own tagging rule against the loaded suite: every
# scenario in this repo's main specs, with each in-flight change applied, has
# exactly one example tagged with its requirement and scenario slugs, and no
# example is tagged with a pair that is not expected.
RSpec.describe 'greeter-docs scenario coverage' do
  # [requirement-slug, scenario-slug] pairs (see SpecHelpers::ExpectedScenarios).
  def heading_pairs
    SpecHelpers::ExpectedScenarios.pairs(SpecHelpers::ROOT)
  end

  def tagged_pairs
    RSpec.world.example_groups.flat_map(&:descendants).flat_map(&:examples)
         .map { |example| example.metadata.values_at(:requirement, :scenario) }
         .select { |(req, scen)| req && scen }
  end

  def full_run?
    loaded = RSpec.configuration.files_to_run.map { |path| File.expand_path(path) }
    Dir[File.join(SpecHelpers::ROOT, 'spec', '**', '*_spec.rb')].all? { |path| loaded.include?(path) }
  end

  context 'with an in-flight change', requirement: 'greeter-docs-records-its-own-trace',
                                      scenario: 'a-requirement-an-in-flight-change-removes-is-not-counted' do
    it 'applies ADDED, MODIFIED and REMOVED requirements to the main specs' do
      Dir.mktmpdir('greeter-docs-openspec') do |root|
        write_file(File.join(root, 'openspec', 'specs', 'cap', 'spec.md'), <<~MD)
          # cap Specification

          ## Requirements

          ### Requirement: Kept
          Text.

          #### Scenario: Kept old
          - **WHEN** a
          - **THEN** b

          ### Requirement: Dropped
          Text.

          #### Scenario: Dropped one
          - **WHEN** a
          - **THEN** b
        MD
        write_file(File.join(root, 'openspec', 'changes', 'some-change', 'specs', 'cap', 'spec.md'), <<~MD)
          # cap delta

          ## ADDED Requirements

          ### Requirement: New
          Text.

          #### Scenario: New one
          - **WHEN** a
          - **THEN** b

          ## MODIFIED Requirements

          ### Requirement: Kept
          Text.

          #### Scenario: Kept new
          - **WHEN** a
          - **THEN** b

          ```
          #### Scenario: Fenced is not a heading
          ```

          ## REMOVED Requirements

          ### Requirement: Dropped
          **Reason**: Gone.
          **Migration**: None.
        MD
        write_file(File.join(root, 'openspec', 'changes', 'archive', '2026-01-01-old', 'specs', 'cap', 'spec.md'),
                   "## ADDED Requirements\n\n### Requirement: Archived\n\n#### Scenario: Archived one\n")

        expect(SpecHelpers::ExpectedScenarios.pairs(root))
          .to contain_exactly(%w[kept kept-new], %w[new new-one])
      end
    end
  end

  context 'when the whole suite is loaded', requirement: 'greeter-docs-records-its-own-trace',
                                            scenario: 'every-greeter-docs-scenario-has-exactly-one-tagged-example' do
    it 'has exactly one tagged example per scenario and no tag outside the headings' do
      skip 'partial run: only a full suite run can check scenario coverage' unless full_run?

      counts = tagged_pairs.tally
      missing = heading_pairs.reject { |pair| counts.key?(pair) }
      repeated = heading_pairs.select { |pair| counts.fetch(pair, 0) > 1 }
      unknown = counts.keys - heading_pairs

      expect([missing, repeated, unknown]).to eq([[], [], []]),
                                              "missing: #{missing.map { |p| p.join(' / ') }}\n" \
                                              "repeated: #{repeated.map { |p| p.join(' / ') }}\n" \
                                              "unknown: #{unknown.map { |p| p.join(' / ') }}"
    end
  end
end
