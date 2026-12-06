# frozen_string_literal: true

require 'cgi'
require 'open3'

RSpec.describe 'GreeterDocs::Adapters::ErbHtmlPublisher' do
  let(:mermaid_url) { %r{\Ahttps://cdn\.jsdelivr\.net/npm/mermaid@\d+\.\d+\.\d+/dist/mermaid\.esm\.min\.mjs\z} }
  let(:csp) do
    "default-src 'none'; script-src 'self' https://cdn.jsdelivr.net; style-src 'self' 'unsafe-inline'; " \
      "img-src 'self' data:; font-src 'self'; connect-src 'none'; base-uri 'none'; form-action 'none'"
  end
  let(:site_pages) do
    %w[index.html traceability.html api.html architecture.html contracts.html slo.html adr/index.html]
  end

  around do |example|
    Dir.mktmpdir('greeter-docs-site') do |site|
      @site = site
      example.run
    end
  end

  attr_reader :site

  def publish(docs_model)
    GreeterDocs::Adapters::ErbHtmlPublisher.new(templates_dir: File.join(SpecHelpers::ROOT, 'templates'),
                                                output_dir: site).publish(docs_model)
  end

  def page(name)
    File.read(File.join(site, name))
  end

  def all_pages
    Dir[File.join(site, '**', '*.html')].to_h { |path| [path.delete_prefix("#{site}/"), File.read(path)] }
  end

  # The model built from the captured fixtures through the real adapters, with
  # greeter-docs' ADRs and diagrams read from this repo.
  def fixture_model
    with_fetched_workspace do |root|
      adapters = GreeterDocs::Adapters
      repos = adapters::GitSpecSource.new(clones_root: File.join(root, 'tmp', 'repos'), workspace_root: root,
                                          producers: SpecHelpers::PRODUCERS).repos
      traces = adapters::ArtifactTraceSource.new(workspace_root: root)
      ledgers = adapters::RawLedgerSource.new(fetcher: ledger_fetcher('prod' => [200, prod_ledger_body],
                                                                      'stage' => [404, '']))
      api = adapters::FileApiSource.new(path: File.join(root, 'tmp', 'repos', 'greeter-http', 'openapi.yaml'),
                                        commit: '5b818a2fa3f69d9a8bcc9c44f634c2ee2984670c').api
      adrs = adapters::FileAdrSource.new(roots: {
                                           'greeter-docs' => File.join(SpecHelpers::ROOT, 'docs', 'adr'),
                                           'greeter-http' => File.join(root, 'tmp', 'repos', 'greeter-http',
                                                                       'docs', 'adr')
                                         }).adrs
      diagrams = adapters::FileDiagramSource.new(dir: File.join(SpecHelpers::ROOT, 'docs', 'diagrams')).diagrams
      model(repos: repos, traces: repos.filter_map { |r| traces.trace(r.name) },
            ledgers: [ledgers.ledger('prod'), ledgers.ledger('stage')], api: api, adrs: adrs, diagrams: diagrams)
    end
  end

  def cell(html, key, channel)
    html[%r{<td[^>]*data-key="#{key}"[^>]*data-channel="#{channel}"[^>]*>\s*([^<]*?)\s*</td>}, 1]
  end

  def section(html, id)
    html[%r{<section[^>]*id="#{id}"[^>]*>(.*?)</section>}m, 1] || raise("no section #{id}")
  end

  def module_import_url(html)
    scripts = html.scan(/<script\b[^>]*>/)
    raise "expected one module script, got #{scripts.inspect}" unless scripts.one? do |tag|
      tag.include?('type="module"')
    end

    src = scripts.first[/src="([^"]+)"/, 1]
    return src if src.start_with?('https://')

    only_item(File.read(File.join(site, src)).scan(%r{https://cdn\.jsdelivr\.net/npm/[^"')\s]+}).uniq)
  end

  context 'with the index', requirement: 'the-index-summarises-repos-and-coverage',
                            scenario: 'index-lists-repos-and-coverage' do
    it 'links every repo page and shows the coverage summary and build time' do
      covered = %w[greeter-core greeter-cli greeter-http greeter-docs].map do |name|
        reqs = (1..10).map { |n| requirement("req-#{n}") }
        [repo(name, reqs), trace(name, reqs.map { |r| result(r.slug, 'scenario-one', 'passed') })]
      end
      tags = (1..5).to_h { |n| ["greeting-#{n}", "key-#{n}"] }
      acceptance = repo('greeter-acceptance', tags.keys.map { |slug| requirement(slug) }, requirement_tags: tags)

      publish(model(repos: covered.map(&:first) + [acceptance], traces: covered.map(&:last),
                    ledgers: [not_recorded('prod'), not_recorded('stage')]))
      html = page('index.html')

      %w[greeter-core greeter-cli greeter-http greeter-acceptance greeter-docs].each do |name|
        expect(html).to include(%(href="repos/#{name}.html"))
      end
      expect(html).to match(/data-summary="covered"[^>]*>\s*40\s*</)
      expect(html).to match(/data-summary="uncovered"[^>]*>\s*0\s*</)
      expect(html).to match(/data-summary="not-yet-recorded"[^>]*>\s*5\s*</)
      expect(html).to include('2026-11-21T12:00:00Z')
    end
  end

  context 'with repo pages', requirement: 'each-repo-has-a-page-of-requirements-and-results' do
    context 'with the greeter-core fixture', scenario: 'a-repo-page-shows-its-requirement-rows' do
      it 'has one row per requirement, the scenario statuses and the run link' do
        docs_model = fixture_model
        core = docs_model.repos.find { |r| r.name == 'greeter-core' }
        traced = docs_model.traces.fetch('greeter-core').results.map { |r| [r.requirement, r.scenario] }.uniq
        main_slugs = core.requirements.map(&:slug)
        off_main = traced.map(&:first).uniq - main_slugs

        publish(docs_model)
        html = page('repos/greeter-core.html')

        expect(html.scan(/<tr[^>]*data-requirement="([^"]+)"/).flatten).to match_array(core.requirements.map(&:slug))
        expect(core.requirements.size).to eq(10)
        traced.select { |(req, _scen)| main_slugs.include?(req) }.each do |(req, scen)|
          expect(html).to match(/data-requirement="#{req}"[^>]*data-scenario="#{scen}"[^>]*data-status="passed"/)
        end
        expect(off_main).not_to be_empty
        off_main.each { |slug| expect(html).not_to include(%(data-requirement="#{slug}")) }
        expect(html).to include('href="https://github.com/greeterhq/greeter-core/actions/runs/44297674561"')
      end
    end

    context 'with a scenario passed only in the prod smoke trace',
            requirement: 'a-scenario-verified-only-by-the-prod-smoke-trace-links-to-its-run',
            scenario: 'a-prod-smoke-only-pass-links-to-the-smoke-prod-run' do
      it 'shows it passed, labels it as verified by the prod smoke run and links that smoke-prod.yml run' do
        document = fixture_json('traces', 'greeter-http', 'prod-smoke', 'repo-trace.json')
        smoke = domain::Trace.new(
          repo: document['repo'], sha: document['sha'], run_id: document['run_id'],
          recorded_at: document['recorded_at'],
          results: document['results'].map { |r| domain::Result.new(**r.transform_keys(&:to_sym)) }
        )
        docs_model = domain::DocsModel.new(**fixture_model.to_h, deployed_traces: { 'greeter-http' => smoke })

        publish(docs_model)
        html = page('repos/greeter-http.html')
        item = html[%r{<li[^>]*data-scenario="smoke-check-on-a-deployed-stage"[^>]*>.*?</li>}m]

        expect(item).to include('data-requirement="deployed-stage-exposes-version-headers"', 'data-status="passed"',
                                'verified by the prod smoke run',
                                'href="https://github.com/greeterhq/greeter-http/actions/runs/45088245869"')
      end
    end

    context 'with a null run ID', scenario: 'a-null-run-id-gives-no-run-link' do
      it 'shows the results without a run link' do
        core = repo('greeter-core', [requirement('local-run')])
        publish(model(repos: [core],
                      traces: [trace('greeter-core', [result('local-run', 'scenario-one', 'passed')], run_id: nil)]))
        html = page('repos/greeter-core.html')

        expect(html).to include('data-status="passed"')
        expect(html).not_to include('/actions/runs/')
      end
    end
  end

  context 'with the traceability grid', requirement: 'the-traceability-grid-shows-requirement-by-channel' do
    context 'with the real prod ledger', scenario: 'the-prod-grid-renders-from-the-real-ledger' do
      it 'has a row per key, n/a for not_applicable, statuses, and verification per channel' do
        publish(fixture_model)
        prod = section(page('traceability.html'), 'prod')

        expect(prod.scan(/<tr[^>]*data-key="([^"]+)"/).flatten)
          .to match_array(%w[greeting-count greeting-happy greeting-idempotent greeting-invalid greeting-returning])
        expect(cell(prod, 'greeting-count', 'cli')).to eq('n/a')
        expect(cell(prod, 'greeting-count', 'http')).to eq('passed')
        expect(cell(prod, 'greeting-happy', 'cli')).to eq('passed')
        expect(prod).to match(/<th[^>]*data-channel="cli"[^>]*>.*?verified.*?v0\.1\.12/m)
        expect(prod).to match(/<th[^>]*data-channel="http"[^>]*>.*?verified.*?v0\.5\.22/m)
        expect(prod).to include('a-channel-greets-a-valid-guest')
      end
    end

    context 'with a missing stage ledger', scenario: 'a-missing-ledger-shows-not-yet-recorded' do
      it 'says not yet recorded and shows no grid for stage' do
        publish(fixture_model)
        stage = section(page('traceability.html'), 'stage')

        expect(stage).to include('not yet recorded')
        expect(stage).not_to include('<table')
      end
    end
  end

  context 'with the API page', requirement: 'the-api-page-renders-the-openapi-description' do
    context 'with the fixture description', scenario: 'the-api-page-shows-the-greetings-operation' do
      it 'shows the operation, its parameters, request body, every response status and header, with no script' do
        publish(fixture_model)
        html = page('api.html')

        expect(html).to include('POST', '/greetings', 'Greet a guest and return the running count')
        expect(html).to include('Idempotency-Key', 'X-Greeter-Synthetic')
        expect(html).to match(%r{data-request-body.*application/json.*name}m)
        %w[201 200 400 409 413 422 500 503].each { |code| expect(html).to include(%(data-response="#{code}")) }
        expect(html).to include('X-Greeter-Version', 'X-Greeter-Core-Version', 'Retry-After')
        expect(html).not_to include('<script')
      end
    end

    context 'with the description copy', scenario: 'the-api-page-links-to-a-copy-of-the-description' do
      it 'writes a byte-identical openapi.yaml and links to it' do
        publish(fixture_model)

        expect(File.binread(File.join(site, 'openapi.yaml')))
          .to eq(File.binread(fixture('repos', 'greeter-http', 'openapi.yaml')))
        expect(page('api.html')).to include('href="openapi.yaml"')
      end
    end
  end

  context 'with ADRs', requirement: 'adrs-have-an-index-and-one-page-each',
                       scenario: 'adr-pages-are-published-for-both-repos' do
    it "links greeter-docs' three ADRs and greeter-http's ADRs, and every linked page exists" do
      publish(fixture_model)
      links = page('adr/index.html').scan(/href="([^"]+\.html)"/).flatten

      expect(links).to include('greeter-docs/0001-record-architecture-decisions.html',
                               'greeter-docs/0002-openspec-not-kiro-specs.html',
                               'greeter-docs/0003-shared-acceptance-suite-and-channel-ledger.html',
                               'greeter-http/0001-record-architecture-decisions.html',
                               'greeter-http/0002-openapi-authored-and-validated-not-generated.html')
      links.grep(/\Agreeter-/).each { |link| expect(File).to exist(File.join(site, 'adr', link)) }
    end
  end

  context 'with the architecture page', requirement: 'the-architecture-page-renders-the-c4-diagrams' do
    context 'with the real diagrams', scenario: 'the-architecture-page-loads-one-pinned-mermaid-module' do
      it 'has the two diagrams and loads one exact-version Mermaid module' do
        publish(fixture_model)
        html = page('architecture.html')
        diagrams = html.scan(%r{<pre class="mermaid">\s*(.*?)</pre>}m).flatten

        expect(diagrams.size).to eq(2)
        expect(diagrams.map { |d| d.lines.first.strip }).to contain_exactly('C4Context', 'C4Container')
        expect(module_import_url(html)).to match(mermaid_url)
      end
    end

    context 'with the diagram files', scenario: 'the-diagrams-name-every-system' do
      it 'mentions every system between the context and container diagrams' do
        text = %w[c4-context.mmd c4-container.mmd]
               .map { |name| File.read(File.join(SpecHelpers::ROOT, 'docs', 'diagrams', name)) }.join("\n")

        expect(text).to include('greeter-core', 'greeter-cli', 'greeter-http', 'greeter-acceptance', 'greeter-docs',
                                'ledger-prod', 'ledger-stage', 'GitHub Pages')
      end
    end
  end

  # ---- SLO page (add-slo-pages) ----

  # The page's content, without the shared layout (nav, footer).
  def slo_content
    page('slo.html')[%r{<main>(.*)</main>}m, 1] || raise('no <main> in slo.html')
  end

  # Publishes a site whose SLO view is read through FileSloSource from a temp
  # workspace (see SpecHelpers#write_slo_files for the arguments).
  def publish_slos(**files)
    publish(model(repos: [], slos: slos_from(**files)))
  end

  # SLO name => section HTML, in page order; the name is the section's <h2>.
  def slo_sections
    slo_content.scan(%r{<section\b[^>]*>(.*?)</section>}m).flatten.to_h do |html|
      [html[%r{<h2[^>]*>\s*(.*?)\s*</h2>}m, 1], html]
    end
  end

  def slo_section(name)
    slo_sections.fetch(name) { raise "no SLO section #{name} in #{slo_sections.keys.inspect}" }
  end

  # The text of the <dd> after the <dt> with this label, in one SLO section.
  def slo_term(name, label)
    slo_section(name)[%r{<dt[^>]*>\s*#{Regexp.escape(label)}\s*</dt>\s*<dd[^>]*>\s*(.*?)\s*</dd>}mi, 1] ||
      raise("no #{label} in the #{name} section")
  end

  # SLI, error budget remaining, 1h and 6h burn rates of one SLO section.
  def slo_figure_texts(name)
    ['SLI', 'Error budget remaining', '1h burn rate', '6h burn rate'].map { |label| slo_term(name, label) }
  end

  def healthy_report_with(name, changes)
    data = slo_fixture_data('slo-report-healthy.json')
    data['slos'].find { |slo| slo['name'] == name }.merge!(changes)
    data
  end

  context 'with the SLO definitions', requirement: 'the-slo-page-shows-each-defined-slo',
                                      scenario: 'the-slo-page-shows-the-real-definitions' do
    it 'has a section per SLO in file order with description, objective and window' do
      publish_slos(report: 'slo-report-healthy.json')
      descriptions = slo_fixture_data('slos.yaml').fetch('slos').to_h { |slo| [slo['name'], slo['description']] }

      expect(slo_sections.keys).to eq(%w[availability latency_p95])
      descriptions.each { |name, text| expect(slo_section(name)).to include(CGI.escapeHTML(text)) }
      expect(slo_term('availability', 'Objective')).to eq('99.9%')
      expect(slo_term('latency_p95', 'Objective')).to eq('300 ms p95')
      expect(%w[availability latency_p95].map { |name| slo_term(name, 'Window') }).to eq(['28 days', '28 days'])
    end
  end

  context 'with SLO report figures', requirement: 'the-slo-page-shows-the-report-s-figures' do
    context 'with the healthy report', scenario: 'a-healthy-report-shows-every-figure' do
      it 'shows every availability figure, the latency SLI, not applicable latency budget, and the report' do
        publish_slos(report: 'slo-report-healthy.json')

        expect(slo_figure_texts('availability')).to eq(['99.96%', '60%', '0.4', '0.5'])
        expect(slo_figure_texts('latency_p95')).to eq(['170 ms'] + ([SpecHelpers::NOT_APPLICABLE] * 3))
        expect(slo_content).to include('2026-12-05T10:02:18Z', 'greeter-http-prod')
      end
    end

    context 'with the budget-exhausted report', scenario: 'an-exhausted-budget-is-shown-as-reported' do
      it 'shows the negative budget and burn rates above 1 as reported' do
        publish_slos(report: 'slo-report-budget-exhausted.json')

        expect(slo_figure_texts('availability')).to eq(['99.8%', '-100%', '2.5', '1.8'])
      end
    end

    context 'with an SLI needing three decimals', scenario: 'percentages-keep-up-to-three-decimals' do
      it 'shows 99.996%' do
        publish_slos(report: healthy_report_with('availability', 'sli' => 0.99996))
        sli = slo_term('availability', 'SLI')

        expect(sli).to eq('99.996%')
        expect(sli).not_to eq('100%')
        expect(sli).not_to eq('99.99%')
      end
    end

    context 'with the captured null-figures report', scenario: 'null-figures-say-no-data-in-the-window' do
      it 'says no data in the window for null availability figures and never shows 0' do
        publish_slos(report: 'slo-report-null-figures.json')

        expect(slo_figure_texts('availability')).to eq(['no data in the window'] * 4)
        expect(slo_figure_texts('latency_p95')).to eq(['170 ms'] + ([SpecHelpers::NOT_APPLICABLE] * 3))
        expect(slo_figure_texts('availability') + slo_figure_texts('latency_p95'))
          .to all(satisfy { |text| !text.match?(/\A-?0(?:\.0+)?(?: ?%| ms)?\z/) })
      end
    end

    context 'with latency budget figures in the report',
            scenario: 'latency-budget-and-burn-rates-are-not-applicable-even-when-reported' do
      it 'shows not applicable for the latency budget and burn rates, and no data for its null SLI' do
        publish_slos(report: healthy_report_with('latency_p95', 'sli' => nil, 'budget_remaining' => 0.5,
                                                                'burn_rate_1h' => 1.2, 'burn_rate_6h' => 0.8))

        expect(slo_figure_texts('latency_p95'))
          .to eq(['no data in the window'] + ([SpecHelpers::NOT_APPLICABLE] * 3))
        expect(slo_section('latency_p95')).not_to include('50%', '1.2', '0.8')
      end
    end
  end

  context 'without an SLO report', requirement: 'the-slo-page-says-when-there-is-no-report' do
    context 'with no report', scenario: 'no-report-shows-the-definitions-and-no-report-yet' do
      it 'shows both definitions, no report yet for the report figures and no generated_at' do
        publish_slos

        expect(slo_sections.keys).to eq(%w[availability latency_p95])
        expect(slo_figure_texts('availability')).to eq(['no report yet'] * 4)
        expect(slo_figure_texts('latency_p95')).to eq(['no report yet'] + ([SpecHelpers::NOT_APPLICABLE] * 3))
        expect(slo_content).not_to include('2026-12-05T10:02:18Z')
      end
    end

    context 'with a not fetched record', scenario: 'a-pull-request-without-a-token-says-not-fetched' do
      it 'says the SLO report is unavailable (not fetched) and shows both definitions' do
        publish_slos(record: {})

        expect(slo_content).to include('SLO report unavailable (not fetched)')
        expect(slo_sections.keys).to eq(%w[availability latency_p95])
      end
    end

    context 'with a report missing a defined SLO',
            scenario: 'a-defined-slo-missing-from-the-report-says-no-report-yet' do
      it 'shows the reported SLO and no report yet for the missing one' do
        data = slo_fixture_data('slo-report-healthy.json')
        data['slos'].reject! { |slo| slo['name'] == 'latency_p95' }

        publish_slos(report: data)

        expect(slo_figure_texts('availability')).to eq(['99.96%', '60%', '0.4', '0.5'])
        expect(slo_figure_texts('latency_p95')).to eq(['no report yet'] + ([SpecHelpers::NOT_APPLICABLE] * 3))
      end
    end
  end

  context 'with the CloudWatch dashboard', requirement: 'the-slo-page-links-to-the-cloudwatch-dashboard',
                                           scenario: 'the-dashboard-link-is-shown-with-and-without-a-report' do
    it 'links the dashboard once, noopener noreferrer, with and without a report' do
      [{ report: 'slo-report-healthy.json' }, {}].each do |files|
        publish_slos(**files)
        links = slo_content.scan(/<a\b[^>]*>/)

        expect(links.size).to eq(1), files.inspect
        expect(links.first).to include(%(href="#{SpecHelpers::SLO_DASHBOARD_URL}"), 'rel="noopener noreferrer"')
      end
    end
  end

  context 'with script text in SLO values', requirement: 'slo-values-render-escaped',
                                            scenario: 'a-script-in-an-slo-value-is-escaped' do
    it 'escapes it and keeps it out of every attribute' do
      definitions = slo_fixture_data('slos.yaml')
      definitions['slos'][0]['description'] = SpecHelpers::SCRIPT
      report = slo_fixture_data('slo-report-healthy.json').merge('stack' => SpecHelpers::SCRIPT)

      publish_slos(definitions: definitions, report: report)
      html = page('slo.html')

      expect(html).not_to include(SpecHelpers::SCRIPT)
      expect(slo_content.gsub(/<[^>]*>/, '')).to include(SpecHelpers::ESCAPED_SCRIPT)
      expect(slo_content.scan(/\s[a-z-]+="([^"]*)"/).flatten.grep(/script|alert/i)).to be_empty
    end
  end

  # ---- Contracts page (add-contract-matrix) ----

  # The page's content, without the shared layout (nav, footer).
  def contracts_content
    page('contracts.html')[%r{<main>(.*)</main>}m, 1] || raise('no <main> in contracts.html')
  end

  def matrix_table(html)
    html[%r{<table>.*?</table>}m]
  end

  # Header labels, in order, and each body row as [data-status, [cell texts]].
  def matrix_headers(html)
    matrix_table(html).scan(%r{<th>(.*?)</th>}m).flatten.map(&:strip)
  end

  def matrix_rows(html)
    matrix_table(html).scan(%r{<tr data-status="([^"]*)">(.*?)</tr>}m).map do |status, cells|
      [status, cells.scan(%r{<td>(.*?)</td>}m).flatten.map(&:strip)]
    end
  end

  def column(html, label)
    matrix_headers(html).index(label) || raise("no #{label} column in #{matrix_headers(html).inspect}")
  end

  def publish_contracts(contracts)
    publish(model(repos: [], contracts: contracts))
  end

  context 'with the contract matrix', requirement: 'the-contracts-page-shows-the-contract-matrix' do
    context 'with the captured matrix', scenario: 'the-contracts-page-renders-the-captured-matrix' do
      it 'has one row per matrix row with versions, environments, result and verified-at time' do
        publish_contracts(contracts_from(SpecHelpers::CAPTURED_MATRIX))
        html = contracts_content
        rows = matrix_rows(html)
        first = rows.first.last

        expect(matrix_headers(html)).to eq(['Consumer', 'Consumer version', 'Consumer environments',
                                            'Provider version', 'Provider environments', 'Result', 'Verified at'])
        expect(rows.size).to eq(4)
        expect(rows.first.first).to eq('passed')
        expect(first[column(html, 'Consumer')]).to eq('greeter-acceptance')
        expect(first[column(html, 'Consumer version')]).to eq('c177381c6af2a84b0f69abba0cfa9db3d7dc7f38')
        expect(first[column(html, 'Consumer environments')]).to include('stage', 'prod')
        expect(first[column(html, 'Provider version')]).to eq('a72479115e0aba05ba6070fadeb164889e32be18')
        expect(first[column(html, 'Provider environments')]).to include('stage', 'prod')
        expect(first[column(html, 'Verified at')]).to eq('2026-12-01T15:17:35Z')
        expect(rows.last(2).map(&:first)).to eq(%w[failed failed])
      end
    end

    context 'with not verified rows', scenario: 'a-not-verified-row-has-no-verified-at-time' do
      it 'shows not verified, an empty provider version for the first row and no verified-at time' do
        publish_contracts(contracts_from('matrix-not-verified.json'))
        html = contracts_content
        rows = matrix_rows(html)

        expect(rows.map(&:first)).to eq(%w[not-verified not-verified])
        rows.each { |(_status, cells)| expect(cells[column(html, 'Result')]).to eq('not verified') }
        expect(rows.first.last[column(html, 'Provider version')]).to eq('')
        expect(rows.map { |(_status, cells)| cells[column(html, 'Verified at')] }).to eq(['', ''])
      end
    end

    context 'with an empty matrix', scenario: 'an-empty-matrix-says-no-verifications-are-recorded' do
      it 'says no contract verifications are recorded and has no table' do
        publish_contracts(contracts_from('matrix-empty.json'))

        expect(contracts_content).to include('no contract verifications recorded')
        expect(contracts_content).not_to include('<table')
      end
    end
  end

  context 'when contract status is unavailable',
          requirement: 'the-contracts-page-says-when-contract-status-is-unavailable',
          scenario: 'a-pull-request-without-a-token-renders-not-fetched' do
    it 'says contract status unavailable (not fetched) and has no table' do
      publish_contracts(contract_matrix(state: :not_fetched))

      expect(contracts_content).to include('contract status unavailable (not fetched)')
      expect(contracts_content).not_to include('<table')
    end
  end

  context 'with the broker link', requirement: 'the-contracts-page-links-only-to-the-configured-broker' do
    context 'with the captured matrix', scenario: 'only-the-base-url-is-linked' do
      it 'links the base URL and shows no other broker URL' do
        publish_contracts(contracts_from(SpecHelpers::CAPTURED_MATRIX))
        html = page('contracts.html')

        expect(html).to include(%(href="#{SpecHelpers::BROKER_URL}"))
        expect(html.scan(%r{https?://[^"'<>\s]*pactflow\.io[^"'<>\s]*}).uniq).to eq([SpecHelpers::BROKER_URL])
      end
    end

    context 'with script text in broker values', scenario: 'a-script-in-a-broker-value-is-escaped' do
      it 'escapes it' do
        publish_contracts(contracts_from('matrix-script.json'))
        html = page('contracts.html')

        expect(html).not_to include(SpecHelpers::SCRIPT)
        expect(html).to include(SpecHelpers::ESCAPED_SCRIPT)
      end
    end
  end

  context 'with broker values in markup', requirement: 'broker-values-render-only-as-text' do
    context 'with the script matrix', scenario: 'broker-values-appear-only-as-element-text' do
      it 'puts no broker value in an attribute and uses only the fixed data-status values' do
        publish_contracts(contracts_from('matrix-script.json'))
        html = contracts_content
        attribute_values = html.scan(/\s[a-z-]+="([^"]*)"/).flatten

        expect(attribute_values.grep(/script|alert/i)).to be_empty
        expect(html.scan(/data-status="([^"]*)"/).flatten).to all(match(/\A(?:passed|failed|not-verified)\z/))
        expect(matrix_rows(html).first.last).to include(SpecHelpers::ESCAPED_SCRIPT)
      end
    end

    context 'with the captured matrix', scenario: 'broker-link-has-noopener-noreferrer' do
      it 'marks the broker link noopener noreferrer' do
        publish_contracts(contracts_from(SpecHelpers::CAPTURED_MATRIX))
        links = contracts_content.scan(/<a\b[^>]*>/).select { |tag| tag.include?(%(href="#{SpecHelpers::BROKER_URL}")) }

        expect(links.size).to eq(1)
        expect(links.first).to include('rel="noopener noreferrer"')
      end
    end
  end

  describe 'Contracts page rules (add-contract-matrix design D9, SC4)' do
    it 'shows no broker link when the recorded broker URL is not https' do
      publish_contracts(contract_matrix(rows: [contract_row], broker_url: 'javascript:alert(1)'))

      expect(contracts_content).not_to include('javascript:')
      expect(contracts_content).not_to match(/<a\b/)
    end

    it 'gives the matrix table, its rows and cells no attribute other than data-status' do
      publish_contracts(contracts_from(SpecHelpers::CAPTURED_MATRIX))
      table = matrix_table(contracts_content)

      expect(table.scan(/<(?:table|thead|tbody|tr|th|td)\b([^>]*)>/).flatten.map(&:strip).reject(&:empty?))
        .to all(match(/\Adata-status="(?:passed|failed|not-verified)"\z/))
    end
  end

  context 'with sourced script text', requirement: 'no-page-renders-unescaped-sourced-text',
                                      scenario: 'a-script-heading-is-escaped' do
    it 'escapes it on every page that shows it' do
      script = SpecHelpers::SCRIPT
      core = repo('greeter-core', [requirement('evil', title: "Evil #{script}")])
      api = domain::ApiDescription.new(
        title: 'greeter-http', version: '1.0.0', description: script, commit: 'c' * 40, raw: "openapi: 3.1.0\n",
        operations: [domain::ApiDescription::Operation.new(http_method: 'post', path: '/greetings', summary: script,
                                                           parameters: [], request_body: nil, responses: {})]
      )
      adr = domain::Adr.new(repo: 'greeter-docs', file_name: '0001-x.md', title: 'X', body: "# X\n\n#{script}\n")
      diagram = domain::Diagram.new(name: 'c4-context', source: "C4Context\n  title #{script}\n")
      prod = ledger('prod', { 'greeting-happy' => { script => 'passed' } }, channels: { script => 'verified' })

      publish(model(repos: [core], traces: [trace('greeter-core', [])], ledgers: [prod, not_recorded('stage')],
                    api: api, adrs: [adr], diagrams: [diagram]))

      all_pages.each { |name, html| expect(html).not_to include(script), "#{name} has raw script text" }
      %w[repos/greeter-core.html api.html adr/greeter-docs/0001-x.html architecture.html traceability.html]
        .each { |name| expect(page(name)).to include(SpecHelpers::ESCAPED_SCRIPT), "#{name} lacks escaped text" }
    end
  end

  context 'with internal links', requirement: 'a-broken-internal-link-fails-the-build' do
    def lychee(dir)
      Open3.capture2e('lychee', '--offline', '--no-progress', dir)
    end

    context 'with a broken link', scenario: 'a-broken-internal-link-fails-the-build' do
      it 'fails and names the page and the link' do
        write_file(File.join(site, 'index.html'), '<html><body><a href="repos/missing.html">x</a></body></html>')

        output, status = lychee(site)

        expect(status).not_to be_success
        expect(output).to include('index.html', 'repos/missing.html')
      end
    end

    context 'with the published fixture site', scenario: 'the-published-site-has-no-broken-internal-links' do
      it 'passes the offline link check' do
        publish(fixture_model)

        output, status = lychee(site)

        expect(status).to be_success, output
      end
    end
  end

  describe 'URL safety (design S5)' do
    it 'drops script-scheme ADR link targets and keeps http, https and relative ones' do
      body = <<~MD
        # Links

        [a](JaVaScript:alert(1)) [b]( javascript:alert(1)) [c](java&#x09;script:alert(1)) [d](data:text/html,x)
        [ok](https://example.com/) [rel](../index.html)
      MD
      adr = domain::Adr.new(repo: 'greeter-docs', file_name: '0009-links.md', title: 'Links', body: body)
      publish(model(repos: [], adrs: [adr]))
      hrefs = page('adr/greeter-docs/0009-links.html').scan(/href="([^"]*)"/).flatten

      expect(hrefs).to include('https://example.com/', '../index.html')
      expect(hrefs.grep(/script|data:/i)).to be_empty
    end

    it 'links a ledger run only when its run_id is all digits' do
      prod = domain::LedgerView.recorded(
        environment: 'prod', suite_version: 'v0.3.0',
        channels: { 'cli' => domain::LedgerView::Channel.new(name: 'cli', verification: 'verified', version: 'v1',
                                                             run_id: '12abc') },
        requirements: { 'greeting-happy' => { 'cli' => 'passed' } }
      )
      publish(model(repos: [], ledgers: [prod, not_recorded('stage')]))

      expect(page('traceability.html')).not_to include('12abc"')
      expect(page('traceability.html')).not_to include('/actions/runs/12abc')
    end

    it 'never puts a non-slug channel or key into an id or data attribute' do
      prod = ledger('prod', { 'Bad Key"><' => { 'cli' => 'passed' } }, channels: { 'c li"' => 'verified' })
      publish(model(repos: [], ledgers: [prod, not_recorded('stage')]))
      html = page('traceability.html')

      expect(html.scan(/\s(?:id|data-key|data-channel)="([^"]*)"/).flatten)
        .to all(match(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/))
    end
  end

  describe 'page hardening (design S6, S10)' do
    it 'sets the CSP meta tag on every page and has no inline script' do
      publish(fixture_model)

      all_pages.each do |name, html|
        expect(html).to include(%(<meta http-equiv="Content-Security-Policy" content="#{csp}">)), name
        expect(html.scan(/<script\b[^>]*>/)).to all(include('src=')), name
      end
      site_pages.each { |name| expect(all_pages).to include(name) }
    end

    it 'labels the API page with the greeter-http main commit and version' do
      publish(fixture_model)
      html = page('api.html')

      expect(html).to include('5b818a2fa3f69d9a8bcc9c44f634c2ee2984670c', '0.5.22')
      expect(html).to match(/\bmain\b/)
    end
  end
end
