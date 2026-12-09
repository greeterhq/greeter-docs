# frozen_string_literal: true

require_relative '../support/wave_1_expectations'

RSpec.describe 'GreeterDocs::Adapters::FileEvidenceSource' do
  def evidence_source(root)
    GreeterDocs::Adapters::FileEvidenceSource.new(workspace_root: root)
  end

  # A temp workspace whose docs/wave-1-evidence.yaml holds the given document.
  def with_evidence_file(document)
    Dir.mktmpdir('greeter-docs-evidence') do |root|
      write_file(File.join(root, 'docs', 'wave-1-evidence.yaml'), YAML.dump(document))
      yield root
    end
  end

  def evidence_document(schema: 'greeterhq.wave-1-evidence.v1', url: 'https://example.test/run')
    { 'schema' => schema,
      'rows' => [
        { 'id' => 'first', 'area' => 'Acceptance', 'check' => 'One.',
          'evidence' => [{ 'label' => 'run', 'url' => 'https://example.test/1' }] },
        { 'id' => 'second', 'area' => 'Acceptance', 'check' => 'Two.',
          'evidence' => [{ 'label' => 'run', 'url' => url }, { 'text' => 'note' }] }
      ] }
  end

  context 'with docs/wave-1-evidence.yaml', requirement: 'evidence-is-read-from-docs-wave-1-evidence-yaml' do
    context 'with the real evidence file', scenario: 'the-real-evidence-file-is-read-in-order' do
      it 'returns the eleven rows with the owner\'s checks and at least one evidence item each' do
        rows = evidence_source(SpecHelpers::ROOT).evidence

        expect(rows.map(&:area)).to eq(Wave1Expectations::AREAS)
        expect(rows.map(&:check)).to eq(Wave1Expectations::CHECKS)
        expect(rows.map { |row| row.items.size }).to all(be >= 1)
        expect(rows.map { |row| row.items.grep(domain::EvidenceLink).size }).to eq(Wave1Expectations::LINK_COUNTS)
        expect(rows.last.items).to eq([domain::EvidenceLink.new(label: Wave1Expectations::README_LABEL,
                                                                url: Wave1Expectations::README_PR)])
      end
    end

    context 'with the wrong schema', scenario: 'evidence-with-the-wrong-schema-fails-the-build-and-is-named' do
      it 'raises a source error naming the file and schema' do
        with_evidence_file(evidence_document(schema: 'greeterhq.wave-1-evidence.v0')) do |root|
          source = evidence_source(root)

          expect { source.evidence }.to raise_error(GreeterDocs::SourceError, %r{docs/wave-1-evidence\.yaml.*schema})
        end
      end
    end

    context 'with an http evidence URL', scenario: 'a-non-https-evidence-url-fails-the-build-and-is-named' do
      it 'raises a source error naming the file, the field and https' do
        with_evidence_file(evidence_document(url: 'http://example.test/run')) do |root|
          source = evidence_source(root)

          expect { source.evidence }.to raise_error(
            GreeterDocs::SourceError,
            %r{docs/wave-1-evidence\.yaml.*rows\[1\]\.evidence\[0\]\.url.*https}
          )
        end
      end
    end
  end
end
