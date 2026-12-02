# frozen_string_literal: true

# In-memory examples for the contract matrix model (add-contract-matrix design
# D7). No I/O: every value is built here.
RSpec.describe 'GreeterDocs::Domain::ContractMatrix' do
  describe 'states' do
    it 'is recorded with its rows in the order given' do
      rows = [contract_row(consumer_version: '1' * 40), contract_row(consumer_version: '2' * 40)]
      matrix = contract_matrix(rows: rows)

      expect(matrix).to be_recorded
      expect(matrix).not_to be_unavailable
      expect(matrix).not_to be_not_fetched
      expect(matrix.rows.map(&:consumer_version)).to eq(['1' * 40, '2' * 40])
      expect(matrix.broker_url).to eq(SpecHelpers::BROKER_URL)
    end

    it 'can be recorded with no rows' do
      matrix = contract_matrix(rows: [])

      expect(matrix).to be_recorded
      expect(matrix).to be_empty
    end

    it 'is unavailable with no rows' do
      matrix = contract_matrix(state: :unavailable)

      expect(matrix).to be_unavailable
      expect(matrix).not_to be_recorded
      expect(matrix.rows).to eq([])
    end

    it 'is not fetched with no rows' do
      matrix = contract_matrix(state: :not_fetched)

      expect(matrix).to be_not_fetched
      expect(matrix).not_to be_recorded
      expect(matrix.rows).to eq([])
    end

    it 'refuses an unknown state' do
      expect { contract_matrix(state: :not_yet_available) }.to raise_error(ArgumentError, /state/)
    end

    it 'refuses rows on a matrix that is not recorded' do
      expect { contract_matrix(state: :unavailable, rows: [contract_row]) }.to raise_error(ArgumentError, /rows/)
    end
  end

  describe 'rows' do
    it 'holds the consumer and provider versions, their environments, the verification and its time' do
      row = contract_row(consumer_environments: %w[stage prod], provider_environments: ['stage'])

      expect(row.to_h).to eq(consumer: 'greeter-acceptance', consumer_version: 'c' * 40,
                             consumer_environments: %w[stage prod], provider_version: 'a' * 40,
                             provider_environments: ['stage'], verification: :passed,
                             verified_at: Time.utc(2026, 12, 1, 15, 17, 35))
    end

    it 'allows a not verified row with no provider version and no time' do
      row = contract_row(verification: :not_verified, provider_version: nil, verified_at: nil)

      expect(row.verification).to eq(:not_verified)
      expect(row.provider_version).to be_nil
      expect(row.verified_at).to be_nil
    end

    it 'refuses a verification outside passed, failed and not verified' do
      expect { contract_row(verification: :ignored) }.to raise_error(ArgumentError, /verification/)
    end

    it 'is immutable' do
      expect(contract_row).to be_frozen
      expect(contract_matrix(rows: [contract_row])).to be_frozen
    end
  end
end
