# frozen_string_literal: true

module GreeterDocs
  module Domain
    # The Wave 1 release note: one row per archived change, then one "none" row
    # per repo without any. Pure: it reads only the listing it is given.
    ReleaseNote = Data.define(:rows)

    # A row with no date is a repo that has no archived change.
    ReleaseNote::Row = Data.define(:date, :repo, :name, :why, :url) do
      def none? = date.nil?
    end

    class ReleaseNote
      FOLDER = /\A\d{4}-\d{2}-\d{2}-[a-z0-9]+(?:-[a-z0-9]+)*\z/
      WHY_HEADING = /\A##\s+Why\s*\z/
      FENCE = /\A\s*(```|~~~)/
      ARCHIVE_URL = 'https://github.com/greeterhq/%<repo>s/tree/main/openspec/changes/archive/%<folder>s'

      # @param listing [ArchiveListing]
      # @return [ReleaseNote] dated rows by date, then repo; none rows after
      def self.build(listing)
        changes = listing.changes.sort_by { |change| [change.date, change.repo, change.folder] }
        empty = listing.repos - listing.changes.map(&:repo)
        new(rows: changes.map { |change| dated_row(change) } + empty.map { |repo| none_row(repo) })
      end

      def self.dated_row(change)
        Row.new(date: change.date, repo: change.repo, name: change.name, why: why(change.proposal),
                url: archive_url(change.repo, change.folder))
      end

      def self.none_row(repo)
        Row.new(date: nil, repo: repo, name: nil, why: nil, url: nil)
      end

      # A link only for values that cannot break out of the URL.
      def self.archive_url(repo, folder)
        return nil unless Slug.slug?(repo) && FOLDER.match?(folder)

        format(ARCHIVE_URL, repo: repo, folder: folder)
      end

      # The first paragraph of the Why section, else the first paragraph that
      # is not a heading, on one line.
      def self.why(proposal)
        lines = outside_fences(proposal)
        start = lines.index { |line| WHY_HEADING.match?(line.strip) }
        section = start && paragraph(lines.drop(start + 1), skip_headings: false)
        section.to_s.empty? ? paragraph(lines, skip_headings: true) : section
      end

      def self.outside_fences(text)
        fenced = false
        text.each_line.map(&:chomp).reject do |line|
          toggle = FENCE.match?(line)
          fenced = !fenced if toggle
          toggle || fenced
        end
      end

      def self.paragraph(lines, skip_headings:)
        lines = lines.drop_while { |line| line.strip.empty? || (skip_headings && heading?(line)) }
        lines.take_while { |line| !line.strip.empty? && !heading?(line) }.map(&:strip).join(' ')
      end

      def self.heading?(line)
        line.start_with?('#')
      end

      private_class_method :dated_row, :none_row, :archive_url, :why, :outside_fences, :paragraph, :heading?
    end
  end
end
