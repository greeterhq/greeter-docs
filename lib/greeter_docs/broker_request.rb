# frozen_string_literal: true

require 'net/http'
require 'openssl'

module GreeterDocs
  # One Pact Broker matrix request for ContractFetch, with its failures
  # mapped (add-contract-matrix design D2, D3, SC2). No exception message and
  # no non-200 body ever reaches an Error message.
  module BrokerRequest
    class Error < StandardError; end

    # The closed outage list (design D2). Anything else fails the fetch.
    OUTAGES = [Errno::ECONNREFUSED, Errno::ECONNRESET, SocketError, Net::OpenTimeout, Net::ReadTimeout].freeze

    module_function

    # [:response, status, body], or [:outage, reason] for an error in OUTAGES.
    def call(fetcher, url, token)
      status, body = fetcher.call(url, headers: { 'Authorization' => "Bearer #{token}",
                                                  'Accept' => 'application/hal+json' })
      [:response, status, body]
    rescue OpenSSL::SSL::SSLError => e
      raise Error, "TLS verification failed (#{e.class.name})"
    rescue *OUTAGES => e
      [:outage, e.class.name]
    rescue StandardError => e
      raise Error, "request to the broker failed (#{e.class.name || 'an unnamed error'})"
    end

    # The failure message for a non-200, non-5xx status.
    def rejection(status, pacticipants)
      case status
      when 401, 403 then "HTTP #{status}: the broker read token was rejected"
      when 404 then "HTTP 404: check PACT_BROKER_BASE_URL and the pacticipants #{pacticipants.join(' and ')}"
      else "HTTP #{status}: expected 200 (redirects are not followed)"
      end
    end
  end
end
