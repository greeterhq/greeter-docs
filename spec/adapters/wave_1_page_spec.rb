# frozen_string_literal: true

require 'cgi'
require 'open3'
require_relative '../support/wave_1_expectations'

# The Wave 1 review page (add-wave-1-review). Page contract these examples
# fix: a `table#exit-criteria` and a `table#release-note`, each with its rows
# in <tbody>. Exit criteria cells are Area, Check, Evidence; release note
# cells are Date, Repo, Change, Why, Archive. A none row has the repo cell,
# then one cell reading "none".
RSpec.describe 'GreeterDocs::Adapters::ErbHtmlPublisher' do
  let(:gadget_why) do
    '`slo.html` says "not yet available", but greeter-http now defines its SLOs in `docs/slos.yaml` and ' \
      'publishes a weekly prod SLO report from `.github/workflows/slo-report.yml` (artifact `slo-report`). ' \
      'Readers of the live docs cannot see the objectives or how prod is doing against them without ' \
      'opening CloudWatch.'
  end
  let(:widget_why) { 'Adds a widget list so readers can see every widget without opening each repo.' }

  around do |example|
    Dir.mktmpdir('greeter-docs-wave-1') do |site|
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

  def wave_1_model(evidence: [], archive_roots: {})
    listing = GreeterDocs::Adapters::FileArchiveSource.new(roots: archive_roots).archives
    model(repos: []).with(evidence: evidence, release_note: domain::ReleaseNote.build(listing))
  end

  def fixture_roots
    %w[greeter-alpha greeter-beta].to_h { |name| [name, fixture('archives', 'repos', name)] }
  end

  def real_evidence
    GreeterDocs::Adapters::FileEvidenceSource.new(workspace_root: SpecHelpers::ROOT).evidence
  end

  def table(html, id)
    html[%r{<table[^>]*id="#{id}"[^>]*>(.*?)</table>}m, 1] || raise("no table #{id}")
  end

  # Cell HTML of each <tbody> row.
  def rows(html, id)
    body = table(html, id)[%r{<tbody>(.*?)</tbody>}m, 1] || raise("no tbody in #{id}")
    body.scan(%r{<tr[^>]*>(.*?)</tr>}m).map { |(row)| row.scan(%r{<td[^>]*>(.*?)</td>}m).flatten }
  end

  def text(cell)
    CGI.unescapeHTML(cell.gsub(/<[^>]+>/, '')).gsub(/\s+/, ' ').strip
  end

  def csp_meta(html)
    html[/<meta http-equiv="Content-Security-Policy"[^>]*>/] || raise('no CSP meta tag')
  end

  context 'with the exit criteria', requirement: 'the-wave-1-review-page-shows-the-exit-criteria-table' do
    context 'with the real evidence file', scenario: 'the-exit-criteria-table-renders-every-row' do
      it 'has eleven rows in file order, each with a Check and an Evidence cell' do
        publish(wave_1_model(evidence: real_evidence))
        exit_rows = rows(page('wave-1-review.html'), 'exit-criteria')

        expect(exit_rows.size).to eq(11)
        expect(exit_rows.map { |cells| text(cells[0]) }).to eq(Wave1Expectations::AREAS)
        expect(exit_rows.map { |cells| text(cells[1]) }).to eq(Wave1Expectations::CHECKS)
        expect(exit_rows.map { |cells| text(cells[2]) }).to all(satisfy { |evidence| !evidence.empty? })
        expect(text(exit_rows.last[2])).to eq(Wave1Expectations::README_LABEL)
        expect(exit_rows.last[2]).to include(%(href="#{Wave1Expectations::README_PR}"))
      end
    end

    context 'with evidence links', scenario: 'evidence-links-carry-noopener-noreferrer' do
      it 'gives every evidence link an https href and rel noopener noreferrer, and Telemetry none' do
        publish(wave_1_model(evidence: real_evidence))
        html = page('wave-1-review.html')
        exit_rows = rows(html, 'exit-criteria')
        anchors = table(html, 'exit-criteria').scan(/<a\b[^>]*>/)

        expect(anchors.size).to eq(Wave1Expectations::LINK_COUNTS.sum)
        expect(anchors).to all(match(%r{href="https://[^"]+"}).and(include('rel="noopener noreferrer"')))
        expect(exit_rows[6][2]).not_to include('<a')
        expect(exit_rows[1][2]).to include(%(href="#{Wave1Expectations::GATE_REFUSED}"))
      end
    end
  end

  context 'with the release note', requirement: 'the-wave-1-review-page-shows-the-release-note' do
    context 'with the fixture tree', scenario: 'the-release-note-renders-the-fixture-rows' do
      it 'shows the two greeter-alpha rows in date order with why and link, then greeter-beta as none' do
        publish(wave_1_model(archive_roots: fixture_roots))
        html = page('wave-1-review.html')
        release_rows = rows(html, 'release-note')
        base = 'https://github.com/greeterhq/greeter-alpha/tree/main/openspec/changes/archive'

        expect(html).to include('Wave 1 release note')
        expect(release_rows.size).to eq(3)
        expect(release_rows[0].map { |cell| text(cell) }.first(4))
          .to eq(['2026-01-02', 'greeter-alpha', 'add-gadget', gadget_why])
        expect(release_rows[0][4]).to include(%(href="#{base}/2026-01-02-add-gadget"))
        expect(release_rows[1].map { |cell| text(cell) }.first(4))
          .to eq(['2026-01-05', 'greeter-alpha', 'add-widget', widget_why])
        expect(release_rows[1][4]).to include(%(href="#{base}/2026-01-05-add-widget"))
        expect(release_rows[2].map { |cell| text(cell) }).to eq(%w[greeter-beta none])
        expect(release_rows[2].join).not_to include('<a')
      end
    end
  end

  context 'with the site navigation', requirement: 'the-page-is-in-the-navigation-and-passes-the-site-checks' do
    context 'with the published fixture site', scenario: 'every-page-links-to-the-wave-1-review' do
      it 'links to wave-1-review.html from every page, the page exists and the link check passes' do
        publish(model(repos: []))
        pages = all_pages
        link = %r{<a href="(?:\.\./)*wave-1-review\.html">Wave 1 review</a>}

        expect(pages).to include('wave-1-review.html')
        expect(pages.reject { |_name, html| html.match?(link) }.keys).to be_empty
        output, status = Open3.capture2e('lychee', '--offline', '--no-progress', site)
        expect(status).to be_success, output
      end
    end

    context 'with the CSP meta tag', scenario: 'the-page-keeps-the-site-content-security-policy' do
      it 'has the same CSP meta tag as the index and no script element' do
        publish(model(repos: []))

        expect(csp_meta(page('wave-1-review.html'))).to eq(csp_meta(page('index.html')))
        expect(page('wave-1-review.html')).not_to include('<script')
      end
    end
  end

  context 'with sourced text', requirement: 'wave-1-values-render-escaped' do
    context 'with a script in a proposal and in an evidence row',
            scenario: 'a-script-in-a-proposal-or-evidence-value-is-escaped' do
      it 'escapes it everywhere on the page' do
        Dir.mktmpdir('greeter-docs-wave-1-tree') do |root|
          write_file(File.join(root, 'openspec', 'changes', 'archive', '2026-01-02-xss', 'proposal.md'),
                     "# Proposal\n\n## Why\n\n#{SpecHelpers::SCRIPT}\n")
          link = { 'label' => SpecHelpers::SCRIPT, 'url' => 'https://example.test/x' }
          row = { 'id' => 'x', 'area' => 'Docs', 'check' => SpecHelpers::SCRIPT, 'evidence' => [link] }
          write_file(File.join(root, 'docs', 'wave-1-evidence.yaml'),
                     YAML.dump('schema' => 'greeterhq.wave-1-evidence.v1', 'rows' => [row]))
          evidence = GreeterDocs::Adapters::FileEvidenceSource.new(workspace_root: root).evidence

          publish(wave_1_model(evidence: evidence, archive_roots: { 'greeter-alpha' => root }))
          html = page('wave-1-review.html')

          expect(html).not_to include(SpecHelpers::SCRIPT)
          expect(html.scan(SpecHelpers::ESCAPED_SCRIPT).size).to be >= 3
        end
      end
    end
  end
end
