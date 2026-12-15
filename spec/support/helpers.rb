# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'tmpdir'
require 'yaml'

# Shared helpers for fixtures, temp directories and in-memory domain models.
# Domain constants are referenced only inside methods, so a missing
# implementation fails the calling example with NameError.
module SpecHelpers
  ROOT = File.expand_path('../..', __dir__)
  FIXTURES = File.join(ROOT, 'spec', 'fixtures')
  PRODUCERS = %w[greeter-core greeter-cli greeter-http greeter-acceptance greeter-infra-modules].freeze
  LEDGER_URL = 'https://raw.githubusercontent.com/greeterhq/greeter-acceptance/ledger-%s/ledger.json'
  SCRIPT = '<script>alert(1)</script>'
  ESCAPED_SCRIPT = '&lt;script&gt;alert(1)&lt;/script&gt;'

  # A stub for the Open3 argv runner: records each argv and answers from a
  # block returning [stdout, stderr, success], or nil for a silent success.
  class StubRunner
    attr_reader :calls

    def initialize(&responder)
      @responder = responder
      @calls = []
    end

    def call(*argv)
      @calls << argv
      @responder.call(argv) || ['', '', true]
    end
  end

  # The single item of a list; fails loudly unless there is exactly one.
  def only_item(list)
    raise ArgumentError, "expected exactly one item, got #{list.size}" unless list.size == 1

    list.first
  end

  def fixture(*parts)
    File.join(FIXTURES, *parts)
  end

  def read_fixture(*parts)
    File.read(fixture(*parts))
  end

  def fixture_json(*parts)
    JSON.parse(read_fixture(*parts))
  end

  def write_file(path, content)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    path
  end

  def write_json(path, document)
    write_file(path, JSON.pretty_generate(document))
  end

  # A temp workspace laid out the way bin/fetch-sources leaves it:
  # <root>/tmp/repos/<repo> and <root>/tmp/traces/<repo>/repo-trace.json,
  # copied from the captured fixtures. Yields the workspace root.
  def with_fetched_workspace
    Dir.mktmpdir('greeter-docs-ws') do |root|
      PRODUCERS.each do |repo|
        FileUtils.mkdir_p(File.join(root, 'tmp', 'repos'))
        FileUtils.cp_r(fixture('repos', repo), File.join(root, 'tmp', 'repos', repo))
        FileUtils.mkdir_p(File.join(root, 'tmp', 'traces', repo))
        FileUtils.cp(fixture('traces', repo, 'repo-trace.json'), File.join(root, 'tmp', 'traces', repo))
      end
      yield root
    end
  end

  # Adds a passed result for a requirement to a workspace trace, so a fixture
  # workspace can be made fully covered.
  def add_passed_result(root, repo, requirement, scenario, location = 'spec/added_spec.rb:1')
    path = File.join(root, 'tmp', 'traces', repo, 'repo-trace.json')
    document = JSON.parse(File.read(path))
    document['results'] << { 'requirement' => requirement, 'scenario' => scenario, 'status' => 'passed',
                             'source' => 'rspec', 'location' => location }
    write_json(path, document)
  end

  # A ledger fetcher: maps environment -> [status, body]. Records every URL it
  # is asked for in #urls.
  def ledger_fetcher(responses)
    urls = []
    fetcher = lambda do |url|
      urls << url
      environment = responses.keys.find { |env| url == format(LEDGER_URL, env) }
      raise "unexpected URL #{url}" unless environment

      response = responses.fetch(environment)
      raise response if response.is_a?(Exception)

      response
    end
    fetcher.define_singleton_method(:urls) { urls }
    fetcher
  end

  def prod_ledger_body
    read_fixture('ledgers', 'prod.json')
  end

  def stage_ledger_body
    document = JSON.parse(prod_ledger_body)
    document['environment'] = 'stage'
    JSON.generate(document)
  end

  # ---- in-memory domain builders ----

  def domain
    GreeterDocs::Domain
  end

  def scenario(slug, title = slug)
    domain::Scenario.new(slug: slug, title: title)
  end

  def requirement(slug, capability: 'cap', scenarios: ['scenario-one'], title: slug,
                  spec_path: "openspec/specs/#{capability}/spec.md")
    domain::Requirement.new(slug: slug, title: title, capability: capability, spec_path: spec_path,
                            scenarios: scenarios.map { |name| scenario(name) })
  end

  def repo(name, requirements, requirement_tags: {})
    domain::Repo.new(name: name, requirements: requirements, requirement_tags: requirement_tags)
  end

  def result(requirement, scenario, status, location: 'spec/x_spec.rb:1')
    domain::Result.new(requirement: requirement, scenario: scenario, status: status, source: 'rspec',
                       location: location)
  end

  def trace(repo_name, results, run_id: '123', sha: 'a' * 40)
    domain::Trace.new(repo: repo_name, sha: sha, run_id: run_id, recorded_at: '2026-11-21T00:00:00Z',
                      results: results)
  end

  def ledger(environment, requirements, channels: { 'cli' => 'verified', 'http' => 'verified' })
    domain::LedgerView.recorded(
      environment: environment, suite_version: 'v0.3.0',
      channels: channels.to_h do |name, verification|
        [name, domain::LedgerView::Channel.new(name: name, verification: verification, version: 'v1.0.0',
                                               run_id: '44886860348')]
      end,
      requirements: requirements
    )
  end

  def not_recorded(environment)
    domain::LedgerView.not_recorded(environment)
  end

  # deployed_traces is passed only when given, so models without prod smoke
  # traces are built exactly as before. contracts defaults to a "not fetched"
  # contract matrix (add-contract-matrix design D7).
  # slos defaults to the in-memory definitions with no report (add-slo-pages
  # design D3).
  def model(repos:, traces: [], ledgers: [], api: nil, adrs: [], diagrams: [], deployed_traces: [], contracts: nil,
            slos: nil)
    deployed = deployed_traces.empty? ? {} : { deployed_traces: deployed_traces.to_h { |t| [t.repo, t] } }
    domain::DocsModel.new(
      repos: repos,
      **deployed,
      traces: traces.to_h { |t| [t.repo, t] },
      ledgers: ledgers.to_h { |l| [l.environment, l] },
      api: api, adrs: adrs, diagrams: diagrams,
      contracts: contracts || contract_matrix(state: :not_fetched), slos: slos || slo_view,
      built_at: Time.utc(2026, 11, 21, 12, 0, 0)
    )
  end

  # ---- contract matrix (add-contract-matrix) ----

  BROKER_URL = 'https://greeterhq.pactflow.io'
  CONTRACT_FETCH_SCHEMA = 'greeterhq.contract-fetch.v1'
  CAPTURED_MATRIX = 'matrix-greeter-http-main.json'
  MATRIX_QUERY = 'q[][pacticipant]=greeter-acceptance&q[][pacticipant]=greeter-http&q[][branch]=main' \
                 '&latestby=cvp&limit=100'

  def contract_matrix(state: :recorded, rows: [], broker_url: BROKER_URL)
    domain::ContractMatrix.new(state: state, broker_url: broker_url, rows: rows)
  end

  def contract_row(consumer_version: 'c' * 40, provider_version: 'a' * 40, verification: :passed,
                   verified_at: Time.utc(2026, 12, 1, 15, 17, 35), consumer_environments: [],
                   provider_environments: [])
    domain::ContractMatrix::Row.new(consumer: 'greeter-acceptance', consumer_version: consumer_version,
                                    consumer_environments: consumer_environments,
                                    provider_version: provider_version, provider_environments: provider_environments,
                                    verification: verification, verified_at: verified_at)
  end

  # Writes what bin/fetch-sources leaves in <root>/tmp/contracts/: fetch.json
  # (record merged over a "fetched" record) and, when matrix is given,
  # matrix.json (a fixture name under spec/fixtures/contracts/, or raw text).
  def write_contract_files(root, matrix: CAPTURED_MATRIX, record: {})
    dir = File.join(root, 'tmp', 'contracts')
    FileUtils.rm_rf(dir)
    unless record.nil?
      write_json(File.join(dir, 'fetch.json'),
                 { 'schema' => CONTRACT_FETCH_SCHEMA, 'state' => 'fetched', 'reason' => nil,
                   'broker_url' => BROKER_URL }.merge(record))
    end
    return dir unless matrix

    body = matrix.end_with?('.json') ? read_fixture('contracts', matrix) : matrix
    write_file(File.join(dir, 'matrix.json'), body)
    dir
  end

  def contract_source(root)
    GreeterDocs::Adapters::PactBrokerContractSource.new(workspace_root: root)
  end

  # The contract matrix read from a fixture through the real source.
  def contracts_from(matrix, record: {})
    Dir.mktmpdir('greeter-docs-contracts') do |root|
      write_contract_files(root, matrix: matrix, record: record)
      contract_source(root).contracts
    end
  end

  # ---- SLOs (add-slo-pages) ----

  SLO_DEFINITIONS = 'tmp/repos/greeter-http/docs/slos.yaml'
  SLO_REPORT = 'tmp/reports/greeter-http/slo-report.json'
  SLO_FETCH_RECORD = 'tmp/reports/greeter-http/fetch.json'
  SLO_FETCH_SCHEMA = 'greeterhq.slo-report-fetch.v1'
  SLO_DASHBOARD_URL = 'https://eu-west-2.console.aws.amazon.com/cloudwatch/home?region=eu-west-2' \
                      '#dashboards/dashboard/greeter-http-prod-slo'
  NOT_APPLICABLE = 'not applicable (latency has no error budget)'

  def slo_fixture_text(name)
    read_fixture('slo', name)
  end

  # A fixture under spec/fixtures/slo/, parsed, for examples that vary a copy.
  def slo_fixture_data(name)
    name.end_with?('.json') ? JSON.parse(slo_fixture_text(name)) : YAML.safe_load(slo_fixture_text(name))
  end

  # Writes what bin/fetch-sources leaves for the SLO source under <root>:
  # - definitions: a fixture name under spec/fixtures/slo/, a Hash (written as
  #   YAML), raw text, or nil for no slos.yaml;
  # - report: a fixture name, a Hash (written as JSON), raw text, or nil for no
  #   report;
  # - record: nil for no fetch.json, or a Hash merged over a not_fetched record.
  # Only paths inside root are written.
  def write_slo_files(root, definitions: 'slos.yaml', report: nil, record: nil)
    FileUtils.rm_rf(File.join(root, 'tmp', 'reports', 'greeter-http'))
    write_slo_file(File.join(root, SLO_DEFINITIONS), definitions) { |data| YAML.dump(data) }
    write_slo_file(File.join(root, SLO_REPORT), report) { |data| JSON.pretty_generate(data) }
    return if record.nil?

    write_json(File.join(root, SLO_FETCH_RECORD),
               { 'schema' => SLO_FETCH_SCHEMA, 'state' => 'not_fetched' }.merge(record))
  end

  def write_slo_file(path, content)
    case content
    when nil then nil
    when Hash then write_file(path, yield(content))
    when /\A[\w.-]+\.(?:ya?ml|json)\z/ then write_file(path, slo_fixture_text(content))
    else write_file(path, content)
    end
  end

  # Yields the root of a temp workspace laid out by write_slo_files.
  def with_slo_workspace(**files)
    Dir.mktmpdir('greeter-docs-slo') do |root|
      write_slo_files(root, **files)
      yield root
    end
  end

  def slo_source(root)
    GreeterDocs::Adapters::FileSloSource.new(workspace_root: root)
  end

  # The SLO view read from a temp workspace through the real source.
  def slos_from(**files)
    with_slo_workspace(**files) { |root| slo_source(root).slos }
  end

  # ---- in-memory SLO builders ----

  def slo_definition(name, objective:, unit: nil, percentile: nil, window_days: 28, description: "#{name} SLO")
    domain::SloDefinition.new(name: name, description: description, objective: objective, unit: unit,
                              percentile: percentile, window_days: window_days)
  end

  def default_slo_definitions
    [slo_definition('availability', objective: 0.999),
     slo_definition('latency_p95', objective: 300, unit: 'ms', percentile: 95)]
  end

  def slo_figures(sli: nil, budget_remaining: nil, burn_rate_1h: nil, burn_rate_6h: nil)
    domain::SloFigures.new(sli: sli, budget_remaining: budget_remaining, burn_rate_1h: burn_rate_1h,
                           burn_rate_6h: burn_rate_6h)
  end

  def slo_report(figures, generated_at: Time.utc(2026, 12, 5, 10, 2, 18), stack: 'greeter-http-prod')
    domain::SloReport.new(generated_at: generated_at, stack: stack, figures: figures)
  end

  def slo_view(definitions: default_slo_definitions, report: nil, state: :no_report)
    domain::SloView.build(definitions: definitions, report: report, state: state)
  end
end
