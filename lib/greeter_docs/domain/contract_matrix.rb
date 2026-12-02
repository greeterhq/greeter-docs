# frozen_string_literal: true

module GreeterDocs
  module Domain
    # The Pact Broker matrix for greeter-http as the docs show it
    # (add-contract-matrix design D7): recorded with its rows, or unavailable
    # (broker outage), or not fetched (no token on a pull request). broker_url
    # is the validated base URL the fetch step used.
    ContractMatrix = Data.define(:state, :broker_url, :rows) do
      def initialize(state:, broker_url:, rows: [])
        raise ArgumentError, "unknown contract matrix state #{state.inspect}" unless self.class::STATES.include?(state)
        raise ArgumentError, 'rows are only allowed on a recorded contract matrix' if state != :recorded && rows.any?

        super(state: state, broker_url: broker_url, rows: rows.dup.freeze)
      end

      def recorded? = state == :recorded
      def unavailable? = state == :unavailable
      def not_fetched? = state == :not_fetched
      def empty? = rows.empty?
    end
    ContractMatrix::STATES = %i[recorded unavailable not_fetched].freeze

    # One consumer version x provider version. provider_version is nil when
    # the broker reports none; verified_at is a UTC Time, or nil when the row
    # is not verified.
    ContractMatrix::Row = Data.define(:consumer, :consumer_version, :consumer_environments, :provider_version,
                                      :provider_environments, :verification, :verified_at) do
      def initialize(consumer:, consumer_version:, consumer_environments:, provider_version:, provider_environments:,
                     verification:, verified_at:)
        unless self.class::VERIFICATIONS.include?(verification)
          raise ArgumentError, "unknown contract verification #{verification.inspect}"
        end

        super(consumer: consumer, consumer_version: consumer_version,
              consumer_environments: consumer_environments.dup.freeze, provider_version: provider_version,
              provider_environments: provider_environments.dup.freeze, verification: verification,
              verified_at: verified_at)
      end
    end
    ContractMatrix::Row::VERIFICATIONS = %i[passed failed not_verified].freeze
  end
end
