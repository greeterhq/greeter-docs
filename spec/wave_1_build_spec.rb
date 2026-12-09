# frozen_string_literal: true

RSpec.describe 'GreeterDocs::Build' do
  around do |example|
    with_fetched_workspace do |root|
      @root = root
      write_contract_files(root)
      write_slo_files(root)
      add_passed_result(root, 'greeter-http', 'deployed-stage-exposes-version-headers',
                        'smoke-check-on-a-deployed-stage')
      example.run
    end
  end

  attr_reader :root

  def site
    File.join(root, '_site')
  end

  def archive_source
    roots = %w[greeter-alpha greeter-beta].to_h { |name| [name, fixture('archives', 'repos', name)] }
    GreeterDocs::Adapters::FileArchiveSource.new(roots: roots)
  end

  def build
    adapters = GreeterDocs::Adapters
    repos_dir = File.join(root, 'tmp', 'repos')
    GreeterDocs::Build.new(
      archive_source: archive_source,
      spec_source: adapters::GitSpecSource.new(clones_root: repos_dir, workspace_root: root,
                                               producers: SpecHelpers::PRODUCERS),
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

  context 'with a malformed archive folder', requirement: 'a-malformed-archive-folder-is-skipped-with-a-warning' do
    context 'when every requirement is otherwise covered',
            scenario: 'a-malformed-folder-name-is-skipped-named-and-does-not-fail-the-build' do
      it 'returns two changes and two warnings, then publishes, exits zero and prints both warnings' do
        listing = archive_source.archives

        outcome = build

        expect(listing.changes.map(&:folder)).to match_array(%w[2026-01-02-add-gadget 2026-01-05-add-widget])
        expect(listing.warnings.size).to eq(2)
        expect(outcome.exit_code).to eq(0), outcome.lines.join("\n")
        expect(File).to exist(File.join(site, 'index.html'))
        expect(outcome.lines).to include(a_string_including('greeter-alpha/notes'),
                                         a_string_including('greeter-alpha/2026-13-40-bad-date'))
      end
    end
  end
end
