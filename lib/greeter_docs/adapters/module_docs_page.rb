# frozen_string_literal: true

module GreeterDocs
  module Adapters
    # Renders the terraform-docs sections of the Infrastructure modules page
    # (add-infra-modules-page). Raw `<a name="..."></a>` anchors are dropped,
    # pipe tables become HTML tables whose cells are rendered by
    # Markdown::Inline, and everything else goes through Markdown, so every text
    # run is escaped (design S3). Only http and https links are kept; any other
    # link is rendered as its text, so a README cannot add an internal link that
    # breaks the site's link check (design S4).
    module ModuleDocsPage
      ANCHOR = %r{<a name="[^"<>]*">\s*</a>[ \t]*}
      SEPARATOR_CELL = /\A:?-+:?\z/
      ABSOLUTE = %r{\Ahttps?://}i
      # Output path, template and title of the page.
      PAGE = ['infrastructure-modules.html', 'infrastructure_modules', 'Infrastructure modules'].freeze

      module_function

      # Locals for templates/infrastructure_modules.erb: [name, html] pairs.
      def locals(modules)
        { modules: modules.map { |mod| [mod.name, render(mod.docs)] } }
      end

      def render(docs)
        text = absolute_links_only(docs.to_s.gsub(ANCHOR, ''))
        blocks(text.lines.map(&:chomp)).join("\n")
      end

      # Replaces every link whose target is not http or https with its text.
      # Code spans are matched first, as in Markdown::Inline, and left alone.
      def absolute_links_only(text)
        text.gsub(Markdown::Inline::TOKEN) do
          match = Regexp.last_match
          next match[0] unless match[2]

          ABSOLUTE.match?(Markdown::Inline.safe_url(match[3]).to_s) ? match[0] : match[2]
        end
      end

      # Splits lines into Markdown runs and pipe tables outside code fences,
      # and renders each.
      def blocks(lines)
        out = []
        run = []
        fenced = fence_flags(lines)
        resume = 0 # index of the first line after the last table
        lines.each_with_index do |line, index|
          next if index < resume
          next run << line if fenced[index] || !table_start?(lines, index)

          resume = table(lines, index, flush(run, out))
        end
        flush(run, out).reject(&:empty?)
      end

      # Per line: true when the line opens or is inside a code fence.
      def fence_flags(lines)
        fenced = false
        lines.map do |line|
          fenced = !fenced if Markdown::FENCE.match?(line)
          fenced
        end
      end

      def flush(run, out)
        out << Markdown.render(run.join("\n"))
        run.clear
        out
      end

      # Renders the table starting at lines[index] into out and returns the
      # index of the first line after it.
      def table(lines, index, out)
        finish = index + 2
        finish += 1 while finish < lines.size && row?(lines[finish])
        body = lines[(index + 2)...finish].map { |row| "<tr>#{row_cells(row, 'td')}</tr>" }
        out << "<table>\n<thead><tr>#{row_cells(lines[index], 'th')}</tr></thead>\n<tbody>\n" \
               "#{body.join("\n")}\n</tbody>\n</table>"
        finish
      end

      def row_cells(line, tag)
        cells(line).map { |cell| "<#{tag}>#{Markdown::Inline.render(cell)}</#{tag}>" }.join
      end

      def table_start?(lines, index)
        row?(lines[index]) && index + 1 < lines.size && separator?(lines[index + 1])
      end

      def row?(line)
        line.strip.start_with?('|')
      end

      def separator?(line)
        row?(line) && cells(line).all? { |cell| SEPARATOR_CELL.match?(cell) }
      end

      # The cells of a pipe-table row; `\|` is a literal pipe inside a cell.
      def cells(line)
        inner = line.strip.delete_prefix('|')
        inner = inner.delete_suffix('|') unless inner.end_with?('\|')
        inner.split(/(?<!\\)\|/, -1).map { |cell| cell.strip.gsub('\|', '|') }
      end
    end
  end
end
