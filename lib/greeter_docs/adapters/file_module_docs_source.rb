# frozen_string_literal: true

module GreeterDocs
  module Adapters
    # Reads modules/<name>/README.md in the greeter-infra-modules clone and
    # returns each module's terraform-docs section: the lines between the
    # BEGIN_TF_DOCS and END_TF_DOCS marker lines (add-infra-modules-page design
    # D3, D4). A module directory or README that resolves outside the clone, a
    # missing README and a missing marker each fail the build, naming the repo
    # and the module. Module names are echoed only when log-safe.
    class FileModuleDocsSource
      include Ports::ModuleDocsSource

      BEGIN_MARKER = 'BEGIN_TF_DOCS'
      END_MARKER = 'END_TF_DOCS'

      def initialize(repo:, root:)
        @repo = repo
        @root = root
      end

      def modules
        dir = File.join(@root, 'modules')
        return [] unless File.directory?(dir)

        Limits.inside!(dir, @root, "#{@repo}/modules")
        Dir.children(dir).sort.filter_map { |name| read(dir, name) }
      end

      private

      def read(dir, name)
        path = File.join(dir, name)
        label = "#{@repo}/modules/#{LogSafe.value(name)}"
        Limits.inside!(path, @root, label)
        return nil unless File.directory?(path)

        Domain::ModuleDoc.new(name: name, docs: readme_section(File.join(path, 'README.md'), "#{label}/README.md"))
      end

      def readme_section(readme, label)
        unless File.exist?(readme) || File.symlink?(readme)
          raise SourceError, "#{label}: not found, so it has no #{BEGIN_MARKER} marker"
        end

        Limits.inside!(readme, @root, label)
        section(Limits.read(readme, label).force_encoding(Encoding::UTF_8), label)
      end

      def section(text, label)
        lines = text.lines
        first = lines.index { |line| line.include?(BEGIN_MARKER) }
        raise SourceError, "#{label}: no #{BEGIN_MARKER} marker" unless first

        last = ((first + 1)...lines.size).find { |index| lines[index].include?(END_MARKER) }
        raise SourceError, "#{label}: no #{END_MARKER} marker after #{BEGIN_MARKER}" unless last

        lines[(first + 1)...last].join
      end
    end
  end
end
