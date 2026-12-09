# frozen_string_literal: true

RSpec.describe 'GreeterDocs::Domain::ReleaseNote' do
  def change(repo, date, name, proposal: "# Proposal\n\n## Why\n\nBecause.\n")
    domain::ArchivedChange.new(repo: repo, folder: "#{date}-#{name}", date: date, name: name, proposal: proposal)
  end

  def release_rows(changes, repos: changes.map(&:repo).uniq)
    domain::ReleaseNote.build(domain::ArchiveListing.new(repos: repos, changes: changes, warnings: [])).rows
  end

  context 'with changes in several repos', requirement: 'the-release-note-has-one-row-per-archived-change' do
    context 'with dates and repos out of order', scenario: 'rows-are-sorted-by-date-then-repo' do
      it 'sorts by date, then repo' do
        rows = release_rows([change('greeter-beta', '2026-01-05', 'one'),
                             change('greeter-beta', '2026-01-02', 'two'),
                             change('greeter-alpha', '2026-01-05', 'three')])

        expect(rows.map { |row| [row.date, row.repo] })
          .to eq([%w[2026-01-02 greeter-beta], %w[2026-01-05 greeter-alpha], %w[2026-01-05 greeter-beta]])
      end
    end

    context 'with one change', scenario: 'each-row-links-to-its-archive-folder' do
      it 'links to the archive folder on GitHub' do
        row = only_item(release_rows([change('greeter-alpha', '2026-01-05', 'add-widget')]))

        expect(row.url).to eq('https://github.com/greeterhq/greeter-alpha/tree/main/openspec/changes/archive/' \
                              '2026-01-05-add-widget')
      end
    end
  end

  context 'with a proposal', requirement: 'the-why-text-is-the-first-paragraph-of-the-why-section' do
    context 'with a Why section of two paragraphs', scenario: 'a-why-section-gives-its-first-paragraph-on-one-line' do
      it 'uses the first paragraph with its lines joined by single spaces' do
        proposal = "# Proposal\n\n## Why\n\nFirst line of\nthe first paragraph\nends here.\n\n" \
                   "Second paragraph.\n\n## What Changes\n\n- Something.\n"

        row = only_item(release_rows([change('greeter-alpha', '2026-01-05', 'one', proposal: proposal)]))

        expect(row.why).to eq('First line of the first paragraph ends here.')
      end
    end

    context 'without a Why section', scenario: 'a-proposal-without-a-why-section-uses-its-first-paragraph' do
      it 'uses the first paragraph that is not a heading' do
        proposal = "# Proposal\n\nA paragraph\nover two lines.\n\n## What Changes\n\n- Something.\n"

        row = only_item(release_rows([change('greeter-alpha', '2026-01-05', 'one', proposal: proposal)]))

        expect(row.why).to eq('A paragraph over two lines.')
      end
    end
  end

  context 'with a repo that has no archived change', requirement: 'a-repo-with-no-archived-change-renders-none' do
    context 'with two changes in one repo and none in another', scenario: 'a-repo-with-no-changes-renders-none' do
      it 'ends with one none row for the empty repo and no link' do
        changes = [change('greeter-alpha', '2026-01-05', 'one'), change('greeter-alpha', '2026-01-02', 'two')]

        rows = release_rows(changes, repos: %w[greeter-alpha greeter-beta])

        expect(rows.map(&:repo)).to eq(%w[greeter-alpha greeter-alpha greeter-beta])
        expect(rows.last).to be_none
        expect(rows.last.url).to be_nil
        expect(rows.first(2)).not_to include(be_none)
      end
    end
  end
end
