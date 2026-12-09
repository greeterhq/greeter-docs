# frozen_string_literal: true

require 'date'

module GreeterDocs
  module Adapters
    # Reads openspec/changes/archive/<yyyy-mm-dd>-<name>/proposal.md in each
    # repo's root (the shallow clones bin/fetch-sources leaves under
    # tmp/repos, and this checkout). An entry that is not a valid
    # <yyyy-mm-dd>-<name> folder is skipped with a warning; a missing clone or
    # proposal is a SourceError.
    class FileArchiveSource
      include Ports::ArchiveSource

      ARCHIVE = File.join('openspec', 'changes', 'archive')
      FOLDER = /\A(\d{4})-(\d{2})-(\d{2})-([a-z0-9]+(?:-[a-z0-9]+)*)\z/

      # @param roots [Hash{String => String}] repo name => repo root directory
      def initialize(roots:)
        @roots = roots
      end

      def archives
        changes = []
        warnings = []
        @roots.each { |repo, root| read_repo(repo, root, changes, warnings) }
        Domain::ArchiveListing.new(repos: @roots.keys, changes: changes, warnings: warnings)
      end

      private

      def read_repo(repo, root, changes, warnings)
        raise SourceError, "#{repo}: clone not found at #{root}" unless File.directory?(root)

        dir = File.join(root, ARCHIVE)
        return unless File.directory?(dir)

        Dir.children(dir).sort.each do |entry|
          found = read_change(repo, dir, entry)
          found ? changes << found : warnings << "#{repo}/#{entry}: not a <yyyy-mm-dd>-<name> folder; skipped"
        end
      end

      # nil when the entry is not a valid archive folder.
      def read_change(repo, dir, entry)
        match = FOLDER.match(entry)
        return unless match && File.directory?(File.join(dir, entry))
        return unless Date.valid_date?(match[1].to_i, match[2].to_i, match[3].to_i)

        label = "#{repo}/#{ARCHIVE}/#{entry}/proposal.md"
        proposal = Limits.read(File.join(dir, entry, 'proposal.md'), label).force_encoding(Encoding::UTF_8)
        Domain::ArchivedChange.new(repo: repo, folder: entry, date: entry[0, 10], name: match[4], proposal: proposal)
      end
    end
  end
end
