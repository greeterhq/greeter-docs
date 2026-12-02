# frozen_string_literal: true

require 'json'
require 'time'

module GreeterDocs
  module Adapters
    # Reads what bin/fetch-sources left in tmp/contracts/ (add-contract-matrix
    # design D2, D8): fetch.json (greeterhq.contract-fetch.v1) and, when its
    # state is fetched, the raw Pact Broker matrix in matrix.json. Every field
    # read is validated, and a failure names the file and the field path; no
    # broker value is echoed. Unknown fields, including every _links URL, are
    # ignored and never reach the model.
    class PactBrokerContractSource
      include Ports::ContractSource

      SCHEMA = 'greeterhq.contract-fetch.v1'
      RECORD = 'tmp/contracts/fetch.json'
      MATRIX = 'tmp/contracts/matrix.json'
      STATES = { 'fetched' => :recorded, 'unavailable' => :unavailable, 'not_fetched' => :not_fetched }.freeze

      def initialize(workspace_root:)
        @workspace_root = workspace_root
      end

      def contracts
        record = read_json(RECORD, missing: "#{RECORD}: not found; run bin/fetch-sources first (tmp/contracts/)")
        state, broker_url = check_record(record)
        rows = state == :recorded ? matrix_rows : []
        Domain::ContractMatrix.new(state: state, broker_url: broker_url, rows: rows)
      end

      private

      def read_json(label, missing: nil)
        path = File.join(@workspace_root, label)
        raise SourceError, missing if missing && !File.file?(path)

        document = JSON.parse(Limits.read(path, label))
        raise SourceError, "#{label}: not a JSON object" unless document.is_a?(Hash)

        document
      rescue JSON::ParserError
        raise SourceError, "#{label}: not valid JSON"
      end

      def check_record(record)
        unless record['schema'] == SCHEMA
          raise SourceError, "#{RECORD}: schema is #{LogSafe.value(record['schema'])}, expected #{SCHEMA}"
        end

        [record_state(record['state']), BrokerUrl.check(record['broker_url'])]
      rescue BrokerUrl::Invalid => e
        raise SourceError, "#{RECORD}: broker_url #{e.message}"
      end

      def record_state(value)
        STATES.fetch(value) do
          raise SourceError, "#{RECORD}: state is #{LogSafe.value(value)}, expected one of #{STATES.keys.join(', ')}"
        end
      end

      def matrix_rows
        entries = read_json(MATRIX)['matrix']
        raise SourceError, "#{MATRIX}: matrix is missing or not a list" unless entries.is_a?(Array)

        entries.each_with_index.map { |entry, index| MatrixRow.new(entry, "matrix[#{index}]").to_row }
      end

      # One matrix[] entry, validated field by field (design D8).
      class MatrixRow
        def initialize(entry, path)
          @entry = entry
          @path = path
        end

        def to_row
          entry = object(@entry, @path)
          Domain::ContractMatrix::Row.new(**consumer_fields(entry), **provider_fields(entry),
                                          **verified(optional_object(entry['verificationResult'],
                                                                     "#{@path}.verificationResult")))
        end

        private

        def consumer_fields(entry)
          consumer = object(entry['consumer'], "#{@path}.consumer")
          path = "#{@path}.consumer.version"
          version = object(consumer['version'], path)
          { consumer: string(consumer, 'name', "#{@path}.consumer"), consumer_version: string(version, 'number', path),
            consumer_environments: environments(version, path) }
        end

        # provider.version may be null: no provider version, no environments.
        def provider_fields(entry)
          path = "#{@path}.provider.version"
          version = optional_object(object(entry['provider'], "#{@path}.provider")['version'], path)
          return { provider_version: nil, provider_environments: [] } unless version

          { provider_version: string(version, 'number', path), provider_environments: environments(version, path) }
        end

        def verified(result)
          return { verification: :not_verified, verified_at: nil } unless result

          path = "#{@path}.verificationResult"
          success = result['success']
          unless [true, false].include?(success)
            fail_at("#{path}.success", success.nil? ? 'is missing' : 'is not a boolean')
          end

          { verification: success ? :passed : :failed, verified_at: time(string(result, 'verifiedAt', path), path) }
        end

        def time(text, path)
          Time.iso8601(text).utc
        rescue ArgumentError
          fail_at("#{path}.verifiedAt", 'is not an ISO 8601 time')
        end

        def environments(version, path)
          list = version['environments']
          fail_at("#{path}.environments", list.nil? ? 'is missing' : 'is not a list') unless list.is_a?(Array)

          list.each_with_index.map do |environment, index|
            string(object(environment, "#{path}.environments[#{index}]"), 'name', "#{path}.environments[#{index}]")
          end
        end

        def string(parent, key, path)
          value = parent[key]
          fail_at("#{path}.#{key}", value.nil? ? 'is missing' : 'is not a string') unless value.is_a?(String)

          value
        end

        def object(value, path)
          fail_at(path, value.nil? ? 'is missing' : 'is not an object') unless value.is_a?(Hash)

          value
        end

        def optional_object(value, path)
          value.nil? ? nil : object(value, path)
        end

        def fail_at(path, problem)
          raise SourceError, "#{MATRIX}: #{path} #{problem}"
        end
      end
      private_constant :MatrixRow
    end
  end
end
