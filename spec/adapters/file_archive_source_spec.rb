# frozen_string_literal: true

RSpec.describe 'GreeterDocs::Adapters::FileArchiveSource' do
  let(:tree) { fixture('archives', 'repos') }
  let(:fixture_roots) { %w[greeter-alpha greeter-beta].to_h { |name| [name, File.join(tree, name)] } }

  def archive_source(roots)
    GreeterDocs::Adapters::FileArchiveSource.new(roots: roots)
  end

  context 'with a fixture tree of two repos',
          requirement: 'archived-changes-are-read-from-each-repo-s-archive-folder' do
    context 'when a repo has two archived changes',
            scenario: 'archived-changes-are-returned-with-date-name-and-proposal' do
      it 'returns each with its repo, folder, date, name and proposal text' do
        listing = archive_source(fixture_roots).archives
        changes = listing.changes.select { |change| change.repo == 'greeter-alpha' }.sort_by(&:folder)

        expect(changes.map { |c| [c.folder, c.date, c.name] })
          .to eq([%w[2026-01-02-add-gadget 2026-01-02 add-gadget], %w[2026-01-05-add-widget 2026-01-05 add-widget]])
        expect(changes.map(&:proposal)).to eq(changes.map do |c|
          File.read(File.join(tree, 'greeter-alpha', 'openspec', 'changes', 'archive', c.folder, 'proposal.md'))
        end)
      end
    end

    context 'when a repo has no archive directory', scenario: 'a-repo-without-an-archive-folder-has-no-changes' do
      it 'lists the repo, returns no change for it and gives no warning about it' do
        listing = archive_source(fixture_roots).archives

        expect(listing.repos).to eq(%w[greeter-alpha greeter-beta])
        expect(listing.changes.map(&:repo)).not_to include('greeter-beta')
        expect(listing.warnings.grep(/greeter-beta/)).to be_empty
      end
    end
  end

  context 'with an archive that cannot be read', requirement: 'an-unreadable-archive-fails-the-build' do
    context 'when a listed repo has no clone', scenario: 'a-missing-clone-fails-the-build-and-is-named' do
      it 'raises a source error naming the repo and tmp/repos' do
        Dir.mktmpdir('greeter-docs-archive') do |root|
          source = archive_source('greeter-gamma' => File.join(root, 'tmp', 'repos', 'greeter-gamma'))

          expect { source.archives }.to raise_error(GreeterDocs::SourceError, %r{greeter-gamma.*tmp/repos})
        end
      end
    end

    context 'when a valid folder has no proposal',
            scenario: 'a-valid-folder-without-a-proposal-fails-the-build-and-is-named' do
      it 'raises a source error naming the proposal path' do
        Dir.mktmpdir('greeter-docs-archive') do |root|
          FileUtils.mkdir_p(File.join(root, 'openspec', 'changes', 'archive', '2026-01-09-no-proposal'))
          source = archive_source('greeter-alpha' => root)

          expect { source.archives }.to raise_error(
            GreeterDocs::SourceError,
            %r{greeter-alpha/openspec/changes/archive/2026-01-09-no-proposal/proposal\.md}
          )
        end
      end
    end
  end
end
