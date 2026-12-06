# frozen_string_literal: true

require 'net/http'
require 'openssl'
require 'stringio'

RSpec.describe 'GreeterDocs::ContractFetch' do
  let(:token) { 'pb-read-token-123' }
  let(:base_url) { SpecHelpers::BROKER_URL }
  let(:matrix_url) { "#{base_url}/matrix?#{SpecHelpers::MATRIX_QUERY}" }
  let(:captured) { read_fixture('contracts', SpecHelpers::CAPTURED_MATRIX) }

  # One fetch: its exit status, stdout, stderr and the fetcher's calls.
  let(:run_result) { Struct.new(:status, :out, :err, :calls) }

  around do |example|
    Dir.mktmpdir('greeter-docs-contract-fetch') do |root|
      @root = root
      example.run
    end
  end

  attr_reader :root

  def contracts_dir
    File.join(root, 'tmp', 'contracts')
  end

  def written_files
    Dir[File.join(contracts_dir, '**', '*')].select { |path| File.file?(path) }
  end

  def fetch_record
    JSON.parse(File.read(File.join(contracts_dir, 'fetch.json')))
  end

  # A fetcher taking exactly (url, headers:), so any other option (for
  # example a redirect flag) is an ArgumentError. response is [status, body]
  # or an exception to raise.
  def broker_fetcher(response, calls)
    lambda do |url, headers:|
      calls << [url, headers]
      raise response if response.is_a?(Exception)

      response
    end
  end

  # env overrides are merged over a push run with a base URL and token; a nil
  # value removes the variable.
  def run_fetch(response = [200, captured], **env_overrides)
    env = { 'PACT_BROKER_BASE_URL' => base_url, 'PACT_BROKER_READ_TOKEN' => token, 'GITHUB_EVENT_NAME' => 'push' }
          .merge(env_overrides.transform_keys(&:to_s)).compact
    out = StringIO.new
    err = StringIO.new
    calls = []
    status = GreeterDocs::ContractFetch.new(root: root, env: env, fetcher: broker_fetcher(response, calls),
                                            out: out, err: err).call
    run_result.new(status, out.string, err.string, calls)
  end

  def warning_lines(run)
    run.out.lines.select { |line| line.start_with?('::warning::') }
  end

  def expect_failed_without_request_or_files(run)
    expect(run.status).not_to eq(0)
    expect(run.calls).to be_empty
    expect(written_files).to be_empty
  end

  context 'when fetching the matrix', requirement: 'the-contract-matrix-is-fetched-from-the-pact-broker',
                                      scenario: 'the-fetch-requests-the-two-sided-main-matrix' do
    it 'sends the two-sided main query with the two headers, writes the body unchanged and exits zero' do
      run = run_fetch

      expect(run.status).to eq(0), run.err
      expect(run.calls).to eq([[matrix_url, { 'Authorization' => "Bearer #{token}",
                                              'Accept' => 'application/hal+json' }]])
      expected_body = File.binread(fixture('contracts', SpecHelpers::CAPTURED_MATRIX))
      expect(File.binread(File.join(contracts_dir, 'matrix.json'))).to eq(expected_body)
      expect(fetch_record).to include('schema' => SpecHelpers::CONTRACT_FETCH_SCHEMA, 'state' => 'fetched',
                                      'broker_url' => base_url)
      expect(GreeterDocs::ContractFetch.default_fetcher.follows_redirects?).to be(false)
    end
  end

  context 'when the broker is down', requirement: 'a-broker-outage-is-recorded-and-does-not-fail-the-build' do
    context 'with a timeout', scenario: 'a-timeout-is-recorded-as-an-outage' do
      it 'warns that contract status is unavailable, records the outage, writes no matrix and exits zero' do
        run = run_fetch(Net::ReadTimeout.new)

        expect(run.status).to eq(0), run.err
        expect(warning_lines(run)).to include(include('contract status unavailable'))
        expect(fetch_record).to include('state' => 'unavailable', 'reason' => 'Net::ReadTimeout')
        expect(File).not_to exist(File.join(contracts_dir, 'matrix.json'))
      end
    end

    context 'with HTTP 503', scenario: 'a-broker-5xx-is-recorded-without-its-body' do
      it 'warns with the status, exits zero and stores no part of the body' do
        run = run_fetch([503, 'upstream down'])

        expect(run.status).to eq(0), run.err
        expect(warning_lines(run)).to include(include('503'))
        expect(fetch_record).to include('state' => 'unavailable', 'reason' => 'HTTP 503')
        expect(written_files.map { |path| File.read(path) }).to all(satisfy { |text| !text.include?('upstream down') })
        expect(run.out + run.err).not_to include('upstream down')
      end
    end

    context 'with a TLS error', scenario: 'tls-error-fails-the-build' do
      it 'fails with TLS verification failed and the class, without the message, a warning or any file' do
        run = run_fetch(OpenSSL::SSL::SSLError.new('certificate verify failed'))

        expect(run.status).not_to eq(0)
        expect(run.err).to include('TLS verification failed', 'OpenSSL::SSL::SSLError')
        expect(run.out + run.err).not_to include('certificate verify failed')
        expect(warning_lines(run)).to be_empty
        expect(written_files).to be_empty
      end
    end

    context 'with a reason that does not match the allowed pattern',
            scenario: 'outage-reason-must-match-the-allowed-pattern' do
      it 'fails naming the outage reason, prints no warning and writes nothing' do
        anonymous = Class.new(SocketError)

        run = run_fetch(anonymous.new('getaddrinfo failed'))

        expect(run.status).not_to eq(0)
        expect(run.err).to include('outage reason')
        expect(warning_lines(run)).to be_empty
        expect(written_files).to be_empty
      end
    end
  end

  context 'when the broker refuses the request',
          requirement: 'a-rejected-or-misdirected-broker-request-fails-the-fetch' do
    context 'with HTTP 401', scenario: 'a-401-says-the-token-was-rejected' do
      it 'fails saying the token was rejected, never echoes the body and writes nothing' do
        run = run_fetch([401, read_fixture('contracts', 'matrix-401.json')])

        expect(run.status).not_to eq(0)
        expect(run.err).to include('401', 'token was rejected')
        expect(run.out + run.err).not_to include('Unauthorized')
        expect(written_files).to be_empty
      end
    end

    context 'with HTTP 404', scenario: 'a-404-points-at-the-base-url-and-pacticipants' do
      it 'fails pointing at the base URL variable and both pacticipants' do
        run = run_fetch([404, '{"error":"not found"}'])

        expect(run.status).not_to eq(0)
        expect(run.err).to include('404', 'PACT_BROKER_BASE_URL', 'greeter-acceptance', 'greeter-http')
        expect(written_files).to be_empty
      end
    end

    context 'with a redirect', scenario: 'a-redirect-is-not-followed-and-fails' do
      it 'fails naming the status after exactly one request' do
        run = run_fetch([302, ''])

        expect(run.status).not_to eq(0)
        expect(run.err).to include('302')
        expect(run.calls.size).to eq(1)
        expect(written_files).to be_empty
      end
    end
  end

  context 'when checking the broker settings', requirement: 'broker-settings-are-checked-before-fetching' do
    context 'with a pull request and no token', scenario: 'a-pull-request-without-a-token-is-not-fetched' do
      it 'records not fetched without a request and exits zero' do
        run = run_fetch(GITHUB_EVENT_NAME: 'pull_request', PACT_BROKER_READ_TOKEN: nil)

        expect(run.status).to eq(0), run.err
        expect(run.calls).to be_empty
        expect(fetch_record).to include('state' => 'not_fetched', 'broker_url' => base_url)
        expect(File).not_to exist(File.join(contracts_dir, 'matrix.json'))
      end
    end

    context 'with a push and no token', scenario: 'a-push-without-a-token-fails' do
      it 'fails naming the token variable and the event, without a request' do
        run = run_fetch(PACT_BROKER_READ_TOKEN: nil)

        expect_failed_without_request_or_files(run)
        expect(run.err).to include('PACT_BROKER_READ_TOKEN', 'push')
      end
    end

    context 'with a missing or http base URL', scenario: 'a-missing-or-http-base-url-fails' do
      it 'fails naming the base URL variable and https, without a request' do
        [nil, 'http://greeterhq.pactflow.io'].each do |value|
          run = run_fetch(PACT_BROKER_BASE_URL: value)

          expect_failed_without_request_or_files(run)
          expect(run.err).to include('PACT_BROKER_BASE_URL', 'https'), value.inspect
        end
      end
    end
  end

  context 'when validating the base URL', requirement: 'broker-url-is-validated-before-any-request' do
    context 'with userinfo', scenario: 'userinfo-is-rejected' do
      it 'fails naming the variable and userinfo, without a request or the password' do
        run = run_fetch(PACT_BROKER_BASE_URL: 'https://reader:s3cret@greeterhq.pactflow.io')

        expect_failed_without_request_or_files(run)
        expect(run.err).to include('PACT_BROKER_BASE_URL', 'userinfo')
        expect(run.out + run.err).not_to include('s3cret')
      end
    end

    context 'with a query or a fragment', scenario: 'query-or-fragment-is-rejected' do
      it 'fails naming the variable and the part, without a request' do
        { 'https://greeterhq.pactflow.io/?x=1' => 'query', 'https://greeterhq.pactflow.io/#top' => 'fragment' }
          .each do |value, part|
            run = run_fetch(PACT_BROKER_BASE_URL: value)

            expect_failed_without_request_or_files(run)
            expect(run.err).to include('PACT_BROKER_BASE_URL', part), value
          end
      end
    end

    context 'with a trailing slash or a path prefix', scenario: 'matrix-url-is-built-from-fixed-parts' do
      it 'appends /matrix and the fixed query with no double slash after the host' do
        {
          'https://greeterhq.pactflow.io/' => "https://greeterhq.pactflow.io/matrix?#{SpecHelpers::MATRIX_QUERY}",
          'https://greeterhq.pactflow.io/broker' =>
            "https://greeterhq.pactflow.io/broker/matrix?#{SpecHelpers::MATRIX_QUERY}"
        }.each do |value, expected|
          run = run_fetch(PACT_BROKER_BASE_URL: value)

          expect(run.calls.map(&:first)).to eq([expected]), value
          expect(run.calls.first.first.delete_prefix('https://')).not_to include('//')
        end
      end
    end
  end

  context 'with the token in an error', requirement: 'the-broker-token-is-never-echoed',
                                        scenario: 'the-broker-token-is-not-echoed-on-failure' do
    it 'never prints or stores the token, for a raised error or a 500' do
      secret = 'pb-secret-123'
      [RuntimeError.new("request to broker with Bearer #{secret} failed"), [500, "trace: #{secret}"]]
        .each do |response|
          run = run_fetch(response, PACT_BROKER_READ_TOKEN: secret)

          expect(run.out + run.err).not_to include(secret), response.inspect
          expect(written_files.map { |path| File.read(path) }).to all(satisfy { |text| !text.include?(secret) })
        end
    end
  end

  describe 'bin/fetch-sources order' do
    let(:script) { File.join(SpecHelpers::ROOT, 'bin', 'fetch-sources') }

    # Loads bin/fetch-sources with all three fetches stubbed (the SLO report
    # step from add-slo-pages design D1); returns its exit status and the doubles.
    def run_script(sources_status, contracts_status = 0, slo_status = 0)
      sources = instance_double(GreeterDocs::FetchSources, call: sources_status)
      contracts = instance_double(GreeterDocs::ContractFetch, call: contracts_status)
      slo = instance_double(GreeterDocs::SloReportFetch, call: slo_status)
      allow(GreeterDocs::FetchSources).to receive(:new).and_return(sources)
      allow(GreeterDocs::ContractFetch).to receive_messages(new: contracts, default_fetcher: :fetcher)
      allow(GreeterDocs::SloReportFetch).to receive(:new).and_return(slo)
      load script
      raise 'bin/fetch-sources did not exit'
    rescue SystemExit => e
      [e.status, sources, contracts, slo]
    end

    it 'runs the contract fetch after the source fetch and exits zero when both succeed' do
      status, sources, contracts = run_script(0, 0)

      expect(status).to eq(0)
      expect(sources).to have_received(:call).ordered
      expect(contracts).to have_received(:call).ordered
    end

    it 'skips the contract fetch when the source fetch fails, exiting with its status' do
      status, _sources, contracts = run_script(1)

      expect(status).to eq(1)
      expect(contracts).not_to have_received(:call)
      expect(GreeterDocs::ContractFetch).not_to have_received(:new)
    end

    it 'exits with the contract fetch status when only it fails' do
      status, = run_script(0, 1)

      expect(status).to eq(1)
    end

    it 'runs the SLO report fetch after the contract fetch when both earlier steps succeed' do
      status, sources, contracts, slo = run_script(0, 0, 0)

      expect(status).to eq(0)
      expect(sources).to have_received(:call).ordered
      expect(contracts).to have_received(:call).ordered
      expect(slo).to have_received(:call).ordered
    end

    it 'skips the SLO report fetch when the source fetch fails' do
      status, _sources, _contracts, slo = run_script(1)

      expect(status).to eq(1)
      expect(slo).not_to have_received(:call)
      expect(GreeterDocs::SloReportFetch).not_to have_received(:new)
    end

    it 'skips the SLO report fetch when the contract fetch fails' do
      status, _sources, _contracts, slo = run_script(0, 1)

      expect(status).to eq(1)
      expect(slo).not_to have_received(:call)
      expect(GreeterDocs::SloReportFetch).not_to have_received(:new)
    end

    it 'exits with the SLO report fetch status when only it fails' do
      status, = run_script(0, 0, 1)

      expect(status).to eq(1)
    end
  end

  describe 'workspace hygiene' do
    it 'removes a stale tmp/contracts/ before anything else, even when the fetch then fails' do
      stale = write_file(File.join(contracts_dir, 'matrix.json'), captured)

      run = run_fetch(PACT_BROKER_READ_TOKEN: nil)

      expect(run.status).not_to eq(0)
      expect(File).not_to exist(stale)
    end

    it 'writes the recorded broker URL without a trailing slash' do
      run_fetch(PACT_BROKER_BASE_URL: 'https://greeterhq.pactflow.io/')

      expect(fetch_record['broker_url']).to eq('https://greeterhq.pactflow.io')
    end

    it 'treats a refused connection and a DNS failure as outages' do
      [Errno::ECONNREFUSED.new, SocketError.new('getaddrinfo failed')].each do |error|
        run = run_fetch(error)

        expect(run.status).to eq(0), error.inspect
        expect(fetch_record).to include('state' => 'unavailable', 'reason' => error.class.name)
      end
    end

    it 'fails on an error outside the outage list, naming only its class' do
      run = run_fetch(Errno::EHOSTUNREACH.new('no route to 10.0.0.1'))

      expect(run.status).not_to eq(0)
      expect(run.err).to include('Errno::EHOSTUNREACH')
      expect(run.err).not_to include('10.0.0.1')
    end
  end
end
