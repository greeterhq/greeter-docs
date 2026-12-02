# frozen_string_literal: true

RSpec.describe 'GreeterDocs::Adapters::PactBrokerContractSource' do
  let(:matrix_file) { 'tmp/contracts/matrix.json' }

  around do |example|
    Dir.mktmpdir('greeter-docs-contracts') do |root|
      @root = root
      example.run
    end
  end

  attr_reader :root

  def contracts(matrix: SpecHelpers::CAPTURED_MATRIX, record: {})
    write_contract_files(root, matrix: matrix, record: record)
    contract_source(root).contracts
  end

  def source_error(**files)
    contracts(**files)
    raise 'expected a SourceError'
  rescue GreeterDocs::SourceError => e
    e.message
  end

  context 'when validating the matrix', requirement: 'the-contract-matrix-is-validated-before-use' do
    context 'with the captured matrix', scenario: 'the-captured-matrix-is-read' do
      it 'returns the four rows in response order with versions, environments, results and times' do
        matrix = contracts
        first, second, third, fourth = matrix.rows

        expect(matrix).to be_recorded
        expect(matrix.rows.size).to eq(4)
        expect(first.to_h).to eq(consumer: 'greeter-acceptance',
                                 consumer_version: 'c177381c6af2a84b0f69abba0cfa9db3d7dc7f38',
                                 consumer_environments: %w[stage prod],
                                 provider_version: 'a72479115e0aba05ba6070fadeb164889e32be18',
                                 provider_environments: %w[stage prod],
                                 verification: :passed, verified_at: Time.utc(2026, 12, 1, 15, 17, 35))
        expect(second.consumer_version).to eq('12e9206a2087c653c77da0ab930a4ddd2823a9e7')
        expect(second.verification).to eq(:passed)
        [third, fourth].each do |row|
          expect(row.verification).to eq(:failed)
          expect(row.provider_version).to eq('7dc4371a910f26f70838ad2b98112c414ddb1565')
          expect(row.provider_environments).to eq([])
          expect(row.consumer_environments).to eq([])
        end
        expect(fourth.consumer_version).to eq('2d0586a10c77f6428600a919c02d3a8dccf0d592')
      end
    end

    context 'with a missing field', scenario: 'a-missing-field-fails-the-build-and-is-named' do
      it 'raises a SourceError naming the file and the field path' do
        expect(source_error(matrix: 'matrix-missing-field.json'))
          .to include(matrix_file, 'matrix[1].consumer.version.number')
      end
    end

    context 'with a field of the wrong type', scenario: 'a-field-of-the-wrong-type-fails-the-build-and-is-named' do
      it 'raises a SourceError naming the file and the field path' do
        expect(source_error(matrix: 'matrix-wrong-type.json'))
          .to include(matrix_file, 'matrix[0].verificationResult.success')
      end
    end

    context 'with a matrix that is not JSON or has no matrix array',
            scenario: 'a-matrix-that-is-not-json-fails-the-build' do
      it 'raises a SourceError naming the file, and the matrix field when the array is missing' do
        expect(source_error(matrix: 'not json')).to include(matrix_file)
        expect(source_error(matrix: '{"summary":{"deployable":true}}')).to include(matrix_file, 'matrix')
      end
    end

    context 'without a fetch record', scenario: 'a-build-without-a-fetch-record-fails' do
      it 'raises a SourceError naming tmp/contracts/ and bin/fetch-sources' do
        expect(source_error(matrix: nil, record: nil)).to include('tmp/contracts/', 'bin/fetch-sources')
      end
    end
  end

  context 'with a null verification', requirement: 'a-matrix-row-without-a-verification-is-not-verified',
                                      scenario: 'null-verification-rows-are-not-verified' do
    it 'returns both rows as not verified, with and without a provider version' do
      first, second = contracts(matrix: 'matrix-not-verified.json').rows

      expect([first.verification, second.verification]).to eq(%i[not_verified not_verified])
      expect(first.provider_version).to be_nil
      expect(first.provider_environments).to eq([])
      expect(first.verified_at).to be_nil
      expect(second.provider_version).to eq('a72479115e0aba05ba6070fadeb164889e32be18')
      expect(second.verified_at).to be_nil
    end
  end

  context 'with an empty matrix', requirement: 'an-empty-matrix-is-valid', scenario: 'an-empty-matrix-is-read' do
    it 'returns a recorded matrix with no rows' do
      matrix = contracts(matrix: 'matrix-empty.json')

      expect(matrix).to be_recorded
      expect(matrix.rows).to eq([])
    end
  end

  context 'with a broker URL with userinfo in the fetch record',
          requirement: 'broker-url-is-validated-before-any-request', scenario: 'build-rechecks-the-broker-url' do
    # This is the tagged example. The build-level half (non-zero exit, nothing
    # published) is an untagged example under "contract source errors" in
    # spec/build_spec.rb.
    it 'raises a SourceError naming fetch.json, broker_url and userinfo, without the password' do
      message = source_error(record: { 'broker_url' => 'https://reader:s3cret@greeterhq.pactflow.io' })

      expect(message).to include('tmp/contracts/fetch.json', 'broker_url', 'userinfo')
      expect(message).not_to include('s3cret')
    end
  end

  describe 'fetch records' do
    it 'returns an unavailable matrix for an outage record, without reading a matrix' do
      matrix = contracts(matrix: nil, record: { 'state' => 'unavailable', 'reason' => 'Net::ReadTimeout' })

      expect(matrix).to be_unavailable
      expect(matrix.broker_url).to eq(SpecHelpers::BROKER_URL)
    end

    it 'returns a not fetched matrix for a not fetched record' do
      expect(contracts(matrix: nil, record: { 'state' => 'not_fetched' })).to be_not_fetched
    end

    it 'refuses a record with another schema or an unknown state, naming fetch.json' do
      expect(source_error(record: { 'schema' => 'greeterhq.contract-fetch.v0' }))
        .to include('tmp/contracts/fetch.json', 'schema')
      expect(source_error(record: { 'state' => 'maybe' })).to include('tmp/contracts/fetch.json', 'state')
    end

    it 'refuses a fetched record with no matrix.json, naming the file' do
      expect(source_error(matrix: nil)).to include(matrix_file)
    end

    it 'refuses a broker_url that is not https' do
      expect(source_error(record: { 'broker_url' => 'javascript:alert(1)' }))
        .to include('tmp/contracts/fetch.json', 'broker_url')
    end
  end

  describe 'other matrix rules' do
    it 'refuses a matrix.json larger than 5 MiB, naming the file' do
      expect(source_error(matrix: "#{' ' * (GreeterDocs::Adapters::Limits::MAX_BYTES + 1)}{}"))
        .to include(matrix_file, '5 MiB')
    end

    it 'refuses a verifiedAt that is not ISO 8601, naming the field' do
      document = fixture_json('contracts', SpecHelpers::CAPTURED_MATRIX)
      document['matrix'][2]['verificationResult']['verifiedAt'] = 'yesterday'

      expect(source_error(matrix: JSON.generate(document)))
        .to include(matrix_file, 'matrix[2].verificationResult.verifiedAt')
    end

    it 'refuses an environment without a string name, naming the field' do
      document = fixture_json('contracts', SpecHelpers::CAPTURED_MATRIX)
      document['matrix'][0]['provider']['version']['environments'][1] = { 'displayName' => 'Production' }

      expect(source_error(matrix: JSON.generate(document)))
        .to include(matrix_file, 'matrix[0].provider.version.environments[1].name')
    end

    it 'ignores unknown fields and never copies a URL from the response' do
      matrix = contracts
      values = matrix.rows.flat_map { |row| row.to_h.values }.flatten.map(&:to_s)

      expect(values.grep(/pactflow|https?:/)).to be_empty
    end
  end
end
