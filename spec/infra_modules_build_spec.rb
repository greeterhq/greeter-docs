# frozen_string_literal: true

require 'cgi'

# add-infra-modules-page: greeter-infra-modules as a producer of the coverage
# pages, and the Infrastructure modules page built from its module READMEs.
# The build is wired as bin/build-docs wires it: the producers are
# GreeterDocs::FetchSources::PRODUCERS, and the module README source is
# GreeterDocs::Adapters::FileModuleDocsSource on the greeter-infra-modules
# clone, passed to the build as module_docs_source:.
RSpec.describe 'GreeterDocs::Build' do
  let(:infra) { 'greeter-infra-modules' }
  let(:page_name) { 'infrastructure-modules.html' }
  let(:nav_link) { %(<a href="#{page_name}">Infrastructure modules</a>) }

  around do |example|
    with_fetched_workspace do |root|
      @root = root
      @site = File.join(root, '_site')
      write_contract_files(root)
      write_slo_files(root)
      add_passed_result(root, 'greeter-http', 'deployed-stage-exposes-version-headers',
                        'smoke-check-on-a-deployed-stage')
      example.run
    end
  end

  attr_reader :root, :site

  def clone
    File.join(root, 'tmp', 'repos', infra)
  end

  # Replaces the clone's modules/ with the given name => README text pairs;
  # a nil README leaves the module directory without one.
  def replace_modules(readmes)
    FileUtils.rm_rf(File.join(clone, 'modules'))
    readmes.each do |name, readme|
      dir = File.join(clone, 'modules', name)
      FileUtils.mkdir_p(dir)
      File.write(File.join(dir, 'README.md'), readme) if readme
    end
  end

  def readme(name, section, begin_marker: true, end_marker: true)
    [
      "# #{name}", '', "Before #{name} docs.", '',
      ('<!-- BEGIN_TF_DOCS -->' if begin_marker), section, ('<!-- END_TF_DOCS -->' if end_marker),
      '', "After #{name} docs.", ''
    ].compact.join("\n")
  end

  def module_docs_source
    GreeterDocs::Adapters::FileModuleDocsSource.new(repo: infra, root: clone)
  end

  # with_modules: false builds without the module README source, so the
  # coverage examples depend only on the producer list.
  def build(with_modules: true)
    modules = with_modules ? { module_docs_source: module_docs_source } : {}
    adapters = GreeterDocs::Adapters
    repos_dir = File.join(root, 'tmp', 'repos')
    GreeterDocs::Build.new(
      **modules,
      spec_source: adapters::GitSpecSource.new(clones_root: repos_dir, workspace_root: root,
                                               producers: GreeterDocs::FetchSources::PRODUCERS),
      trace_source: adapters::ArtifactTraceSource.new(workspace_root: root),
      ledger_source: adapters::RawLedgerSource.new(fetcher: ledger_fetcher('prod' => [200, prod_ledger_body],
                                                                           'stage' => [404, ''])),
      api_source: adapters::FileApiSource.new(path: File.join(repos_dir, 'greeter-http', 'openapi.yaml'),
                                              commit: '5b818a2fa3f69d9a8bcc9c44f634c2ee2984670c'),
      adr_source: adapters::FileAdrSource.new(roots: {
                                                'greeter-docs' => File.join(SpecHelpers::ROOT, 'docs', 'adr'),
                                                'greeter-http' => File.join(repos_dir, 'greeter-http', 'docs', 'adr')
                                              }),
      diagram_source: adapters::FileDiagramSource.new(dir: File.join(SpecHelpers::ROOT, 'docs', 'diagrams')),
      contract_source: adapters::PactBrokerContractSource.new(workspace_root: root),
      slo_source: adapters::FileSloSource.new(workspace_root: root),
      publisher: adapters::ErbHtmlPublisher.new(templates_dir: File.join(SpecHelpers::ROOT, 'templates'),
                                                output_dir: site),
      clock: -> { Time.utc(2026, 11, 21, 12, 0, 0) }
    ).call
  end

  def page(name)
    File.read(File.join(site, name))
  end

  def expect_passed(outcome)
    expect(outcome.exit_code).to eq(0), outcome.lines.join("\n")
  end

  def expect_failed_naming(outcome, *parts)
    expect(outcome.exit_code).not_to eq(0)
    expect(outcome.lines).to include(include(*parts)), outcome.lines.join("\n")
    expect(File).not_to exist(site)
  end

  # Requirement and scenario titles from the fixture clone's main spec headings.
  def fixture_headings
    Dir[File.join(fixture('repos', infra), 'openspec', 'specs', '**', 'spec.md')].flat_map do |path|
      File.read(path).scan(/^\#{3,4} (?:Requirement|Scenario): (.+?)\s*$/).flatten
    end
  end

  context 'with greeter-infra-modules as a producer',
          requirement: 'requirements-and-scenarios-are-read-from-main-spec-headings' do
    context 'when every requirement has a passed result',
            scenario: 'a-greeter-infra-modules-requirement-appears-in-the-coverage-pages' do
      it 'lists greeter-infra-modules on the index and its requirements, scenarios and results on its repo page' do
        outcome = build(with_modules: false)

        expect_passed(outcome)
        expect(page('index.html')).to include(%(href="repos/#{infra}.html"))
        repo_page = page("repos/#{infra}.html")
        expect(fixture_headings.size).to be > 100
        fixture_headings.each { |title| expect(repo_page).to include(CGI.escapeHTML(title)) }
        expect(repo_page).to include('data-status="passed"')
        expect(repo_page).not_to include('data-status="none"')
      end
    end

    context 'when a requirement is uncovered',
            scenario: 'an-uncovered-greeter-infra-modules-requirement-fails-the-build' do
      let(:violation) do
        'greeter-infra-modules kms-key-module key-rotation-and-key-policy openspec/specs/kms-key-module/spec.md'
      end

      it 'fails and names it when its results are not passed, and again when the repo has no trace' do
        trace_path = File.join(root, 'tmp', 'traces', infra, 'repo-trace.json')
        document = JSON.parse(File.read(trace_path))
        document['results'].each do |entry|
          entry['status'] = 'failed' if entry['requirement'] == 'key-rotation-and-key-policy'
        end
        write_json(trace_path, document)

        failed = build(with_modules: false)

        expect(failed.exit_code).not_to eq(0)
        expect(failed.lines).to eq([violation])

        FileUtils.rm_rf(File.dirname(trace_path))
        untraced = build(with_modules: false)

        expect(untraced.exit_code).not_to eq(0)
        expect(untraced.lines).to include(violation)
        expect(untraced.lines).to all(start_with("#{infra} "))
        expect(File).not_to exist(site)
      end
    end
  end

  context 'with the Infrastructure modules page',
          requirement: 'the-infrastructure-modules-page-publishes-each-module-s-terraform-docs' do
    context 'with two modules', scenario: 'each-module-s-terraform-docs-section-is-listed' do
      it 'lists the modules in name order with each section rendered and no text outside the markers' do
        replace_modules('queue' => readme('queue', "## Outputs\n\nThe *queue* URL."),
                        'network' => readme('network', "## Inputs\n\nA **bold** network line."))

        outcome = build

        expect_passed(outcome)
        html = page(page_name)
        expect(html.index('network')).to be < html.index('queue')
        expect(html).to include('<h2>Inputs</h2>', '<strong>bold</strong> network line', '<h2>Outputs</h2>')
        expect(html).not_to include('Before network docs', 'After network docs', 'Before queue docs',
                                    'After queue docs', 'BEGIN_TF_DOCS', 'END_TF_DOCS')
      end
    end

    context 'with the site navigation', scenario: 'the-page-is-linked-from-the-navigation' do
      it 'links to the page from the index and from the page itself' do
        outcome = build

        expect_passed(outcome)
        expect(page('index.html')).to include(nav_link)
        expect(page(page_name)).to include(nav_link)
      end
    end

    context 'without BEGIN_TF_DOCS', scenario: 'a-readme-without-begin-tf-docs-fails-the-build-and-names-the-module' do
      it 'fails, names the module and publishes nothing, for a README without the marker and for no README' do
        replace_modules('network' => readme('network', 'ok'), 'queue' => readme('queue', 'x', begin_marker: false))
        expect_failed_naming(build, infra, 'modules/queue', 'BEGIN_TF_DOCS')

        replace_modules('network' => readme('network', 'ok'), 'queue' => nil)
        expect_failed_naming(build, infra, 'modules/queue', 'BEGIN_TF_DOCS')
      end
    end

    context 'without END_TF_DOCS', scenario: 'a-readme-without-end-tf-docs-fails-the-build-and-names-the-module' do
      it 'fails, names the module and publishes nothing' do
        replace_modules('network' => readme('network', 'ok'), 'queue' => readme('queue', 'x', end_marker: false))

        expect_failed_naming(build, infra, 'modules/queue', 'END_TF_DOCS')
      end
    end

    context 'with the real kms-key README', scenario: 'a-pipe-table-renders-as-an-html-table-and-anchors-are-dropped' do
      it 'renders the Inputs table with th header cells and td body cells, and drops the anchors' do
        outcome = build

        expect_passed(outcome)
        html = page(page_name)
        header = %w[Name Description Type Default Required].map { |name| "<th[^>]*>\\s*#{name}\\s*</th>" }
        expect(html).to match(/<table\b.*?#{header.join('\s*')}/m)
        account_row = html[%r{<tr\b[^>]*>(?:(?!</tr>).)*12-digit ID of the AWS account(?:(?!</tr>).)*</tr>}m]
        expect(account_row).not_to be_nil
        cells = account_row.scan(%r{<td\b[^>]*>(.*?)</td>}m).flatten.map(&:strip)
        expect(cells.size).to eq(5)
        expect(cells[0]).to include('account').and include('id')
        expect(cells[1]).to eq('12-digit ID of the AWS account that owns the key. Used for the root principal ' \
                               'and the log-group encryption context.')
        expect(cells[2..]).to eq(['<code>string</code>', 'n/a', 'yes'])
        expect(html).not_to include('<a name=', '&lt;a name=', '&lt;/a&gt;')
      end
    end

    context 'with a script in a section', scenario: 'a-script-in-a-module-s-docs-is-escaped' do
      it 'escapes it' do
        replace_modules('network' => readme('network', SpecHelpers::SCRIPT))

        outcome = build

        expect_passed(outcome)
        expect(page(page_name)).to include(SpecHelpers::ESCAPED_SCRIPT)
        expect(page(page_name)).not_to include(SpecHelpers::SCRIPT)
      end
    end
  end

  # add-infra-modules-page design S2 to S4.
  describe 'module names and README links' do
    it 'escapes HTML in a module name' do
      replace_modules('<i onclick=x>evil' => readme('evil', 'ok'))

      outcome = build

      expect_passed(outcome)
      expect(page(page_name)).to include('&lt;i onclick=x&gt;evil')
      expect(page(page_name)).not_to include('<i onclick')
    end

    it 'prints a failing module name without workflow commands, newlines or README text' do
      replace_modules("::error::evil\nline" => "README-ONLY-TEXT without markers\n")

      outcome = build

      expect(outcome.exit_code).not_to eq(0)
      expect(outcome.lines).not_to be_empty
      expect(outcome.lines).to all(satisfy { |line| !line.start_with?('::') && !line.include?("\n") })
      expect(outcome.lines.join).not_to include('README-ONLY-TEXT')
    end

    it 'never links a javascript: target or passes raw HTML through' do
      replace_modules('network' => readme('network', <<~MD.chomp))
        [one](javascript:alert(1)) and [two](java&#x09;script:alert(2))

        <img src=x onerror=alert(3)>
      MD

      outcome = build

      expect_passed(outcome)
      html = page(page_name)
      expect(html).not_to match(/href="\s*java/i)
      expect(html).not_to include('<img src=x')
      expect(html).to include('one', 'two')
    end

    it 'renders relative README links as text and keeps https links' do
      replace_modules('network' => readme('network',
                                          '[missing](docs/missing.md) and [registry](https://registry.terraform.io/x)'))

      outcome = build

      expect_passed(outcome)
      html = page(page_name)
      expect(html).not_to include('href="docs/missing')
      expect(html).to include('missing', 'href="https://registry.terraform.io/x"')
    end
  end
end
