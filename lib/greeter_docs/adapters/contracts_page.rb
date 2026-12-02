# frozen_string_literal: true

module GreeterDocs
  module Adapters
    # The locals for templates/contracts.erb (add-contract-matrix design D9,
    # SC4). Broker values only ever become element text; the only attribute
    # values are data-status from STATUS and the broker base URL, which is
    # linked only when it is https.
    module ContractsPage
      BROKER_LINK = %r{\Ahttps://[^\s"'<>]+\z}
      STATUS = { passed: 'passed', failed: 'failed', not_verified: 'not-verified' }.freeze
      RESULT = { passed: 'passed', failed: 'failed', not_verified: 'not verified' }.freeze

      module_function

      def locals(contracts)
        { contracts: contracts, broker_url: broker_link(contracts.broker_url),
          rows: contracts.rows.map { |row| [STATUS.fetch(row.verification), cells(row)] } }
      end

      # Consumer, consumer version, its environments, provider version, its
      # environments, result, verified-at (UTC, ISO 8601).
      def cells(row)
        [row.consumer, row.consumer_version, row.consumer_environments.join(', '), row.provider_version.to_s,
         row.provider_environments.join(', '), RESULT.fetch(row.verification),
         row.verified_at ? row.verified_at.utc.strftime('%Y-%m-%dT%H:%M:%SZ') : '']
      end

      def broker_link(url)
        url.is_a?(String) && BROKER_LINK.match?(url) ? url : nil
      end
    end
  end
end
