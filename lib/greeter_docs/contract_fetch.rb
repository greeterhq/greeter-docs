# frozen_string_literal: true

require 'fileutils'
require 'json'

module GreeterDocs
  # The contract step of bin/fetch-sources (add-contract-matrix design D1-D6,
  # SC1, SC2, SC5). It asks the Pact Broker for the greeter-acceptance x
  # greeter-http main matrix and leaves tmp/contracts/ for the build:
  #
  # - fetch.json always on success: state fetched, unavailable (outage) or
  #   not_fetched (no token on a pull request), with the validated broker_url;
  # - matrix.json, the raw 200 body, only when fetched.
  #
  # Only this process sees PACT_BROKER_READ_TOKEN. No response body other than
  # a 200's is read, stored or printed, no exception message is printed, and
  # the token is redacted from every line. #call returns the exit status.
  class ContractFetch
    CONSUMERS = %w[greeter-acceptance].freeze
    PROVIDER = 'greeter-http'
    BRANCH = 'main'
    LIMIT = 100
    SCHEMA = 'greeterhq.contract-fetch.v1'
    DIR = File.join('tmp', 'contracts')
    # The only reasons allowed into the ::warning:: workflow command (SC5).
    REASON = /\A(?:HTTP \d{3}|[A-Z]\w*(?:::[A-Z]\w*)*)\z/

    class Failed < StandardError; end

    def self.default_fetcher
      Adapters::RawLedgerSource::HttpFetcher.new(body_statuses: [200])
    end

    # The fixed matrix query: one pacticipant selector per consumer, then the
    # provider on main (design D1).
    def self.query
      selectors = (CONSUMERS + [PROVIDER]).map { |name| "q[][pacticipant]=#{name}" }
      (selectors + ["q[][branch]=#{BRANCH}", 'latestby=cvp', "limit=#{LIMIT}"]).join('&')
    end

    def initialize(root:, env:, fetcher:, out:, err:)
      @root = root
      @env = env
      @fetcher = fetcher
      @out = out
      @err = err
    end

    def call
      FileUtils.rm_rf(dir)
      base_url = broker_url
      token = @env['PACT_BROKER_READ_TOKEN'].to_s
      token.empty? ? without_token(base_url) : fetch(base_url, token)
    rescue Failed, BrokerRequest::Error => e
      @err.puts(LogSafe.line(redact("contract fetch: #{e.message}")))
      1
    end

    private

    def dir
      File.join(@root, DIR)
    end

    def broker_url
      BrokerUrl.check(@env['PACT_BROKER_BASE_URL'])
    rescue BrokerUrl::Invalid => e
      raise Failed, "PACT_BROKER_BASE_URL #{e.message}"
    end

    def without_token(base_url)
      event = @env['GITHUB_EVENT_NAME'].to_s
      unless event == 'pull_request'
        named = event.empty? ? 'no GITHUB_EVENT_NAME' : LogSafe.value(event)
        raise Failed, "PACT_BROKER_READ_TOKEN is not set; it is required on #{named} (only pull_request may skip it)"
      end

      record('not_fetched', nil, base_url)
      say('contract status not fetched: no PACT_BROKER_READ_TOKEN on a pull request')
      0
    end

    def fetch(base_url, token)
      kind, status_or_reason, body = BrokerRequest.call(@fetcher, "#{base_url}/matrix?#{self.class.query}", token)
      return outage(status_or_reason, base_url) if kind == :outage
      raise Failed, 'the broker returned no HTTP status' unless status_or_reason.is_a?(Integer)

      case status_or_reason
      when 200 then fetched(body, base_url)
      when 500..599 then outage("HTTP #{status_or_reason}", base_url)
      else raise Failed, BrokerRequest.rejection(status_or_reason, CONSUMERS + [PROVIDER])
      end
    end

    def fetched(body, base_url)
      FileUtils.mkdir_p(dir)
      File.binwrite(File.join(dir, 'matrix.json'), body.to_s)
      record('fetched', nil, base_url)
      say("contract matrix fetched: #{CONSUMERS.join(', ')} x #{PROVIDER} #{BRANCH}")
      0
    end

    def outage(reason, base_url)
      unless reason.is_a?(String) && REASON.match?(reason)
        raise Failed, 'the outage reason is neither HTTP <status> nor a named error class; not recording it'
      end

      record('unavailable', reason, base_url)
      @out.puts("::warning::contract status unavailable (#{reason})")
      0
    end

    def record(state, reason, base_url)
      FileUtils.mkdir_p(dir)
      document = { 'schema' => SCHEMA, 'state' => state, 'reason' => reason, 'broker_url' => base_url }
      File.write(File.join(dir, 'fetch.json'), "#{JSON.pretty_generate(document)}\n")
    end

    def say(message)
      @out.puts(LogSafe.line(redact(message)))
    end

    def redact(text)
      token = @env['PACT_BROKER_READ_TOKEN'].to_s
      token.empty? ? text : text.gsub(token, '***')
    end
  end
end
