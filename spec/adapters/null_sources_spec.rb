# frozen_string_literal: true

RSpec.describe 'GreeterDocs::Adapters::NullSloSource' do
  context 'when no real SLO source exists yet', requirement: 'slos-are-not-yet-available',
                                                scenario: 'the-null-slo-source-returns-not-yet-available' do
    it 'returns the not yet available state without raising' do
      expect(GreeterDocs::Adapters::NullSloSource.new.slos).to eq(:not_yet_available)
    end
  end
end
