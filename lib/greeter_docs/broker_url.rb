# frozen_string_literal: true

require 'uri'

module GreeterDocs
  # The Pact Broker base URL rule (add-contract-matrix design SC1), shared by
  # the fetch step (PACT_BROKER_BASE_URL) and the build step (fetch.json's
  # broker_url): an absolute https URL with a host and no userinfo, query or
  # fragment. The value itself is never put into a message.
  module BrokerUrl
    class Invalid < StandardError; end

    module_function

    # The URL without a trailing slash, or Invalid naming the rule broken.
    def check(value)
      raise Invalid, 'is not set; an https URL is required' if value.nil? || value.to_s.strip.empty?

      uri = parse(value.to_s)
      check_origin(uri)
      { 'userinfo' => uri.userinfo, 'query' => uri.query, 'fragment' => uri.fragment }.each do |part, present|
        raise Invalid, "must not contain #{part}" unless present.nil?
      end
      normalize(uri)
    end

    def check_origin(uri)
      raise Invalid, 'must be an https URL' unless uri.scheme&.downcase == 'https'
      raise Invalid, 'must have a host (an https URL is required)' if uri.host.to_s.empty?
    end

    def parse(text)
      URI.parse(text)
    rescue URI::InvalidURIError
      raise Invalid, 'is not a valid https URL'
    end

    def normalize(uri)
      port = uri.port == 443 ? '' : ":#{uri.port}"
      "https://#{uri.host.downcase}#{port}#{uri.path.chomp('/')}"
    end
  end
end
