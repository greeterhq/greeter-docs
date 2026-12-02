# frozen_string_literal: true

module SpecHelpers
  # The [requirement-slug, scenario-slug] pairs greeter-docs must tag: its
  # main specs with each in-flight change applied (archived changes are
  # already in the main specs). ADDED and MODIFIED requirements take their
  # scenarios from the delta; REMOVED requirements are dropped; RENAMED moves
  # a requirement's scenarios to its new name. Headings inside code fences are
  # ignored.
  module ExpectedScenarios
    SECTION = /\A## (ADDED|MODIFIED|REMOVED|RENAMED) Requirements\s*\z/
    RENAME = /\A-?\s*(FROM|TO):\s*`?### Requirement: (.+?)`?\s*\z/

    module_function

    def pairs(root)
      specs = main_specs(root)
      change_deltas(root).each { |capability, path| apply(specs[capability] ||= {}, File.read(path)) }
      specs.values.flat_map { |requirements| requirements.flat_map { |req, scens| scens.map { |s| [req, s] } } }
           .uniq
    end

    def slug(text)
      text.downcase.gsub(/[^a-z0-9]+/, '-').gsub(/\A-+|-+\z/, '')
    end

    # capability path => { requirement slug => [scenario slugs] }
    def main_specs(root)
      base = File.join(root, 'openspec', 'specs')
      Dir[File.join(base, '**', 'spec.md')].to_h do |path|
        [capability(base, path), blocks(lines(File.read(path))).to_h { |req, scens, _section| [req, scens] }]
      end
    end

    # [capability path, delta path] for every change outside changes/archive/.
    def change_deltas(root)
      Dir[File.join(root, 'openspec', 'changes', '*', 'specs')].flat_map do |base|
        next [] if base.include?('/changes/archive/')

        Dir[File.join(base, '**', 'spec.md')].map { |path| [capability(base, path), path] }
      end
    end

    def capability(base, path)
      File.dirname(path).delete_prefix(base.chomp('/')).delete_prefix('/')
    end

    def apply(requirements, text)
      body = lines(text)
      blocks(body).each do |req, scenarios, section|
        case section
        when 'ADDED', 'MODIFIED' then requirements[req] = scenarios
        when 'REMOVED' then requirements.delete(req)
        end
      end
      renames(body).each { |from, to| requirements[to] = requirements.delete(from) || [] }
    end

    # Lines outside code fences.
    def lines(text)
      fenced = false
      text.lines.map(&:chomp).reject do |line|
        toggle = line.start_with?('```')
        fenced = !fenced if toggle
        toggle || fenced
      end
    end

    # Each line with the delta section it is in (nil outside one); `## `
    # headings themselves are left out.
    def sectioned(body)
      section = nil
      body.filter_map do |line|
        next [section, line] unless line.start_with?('## ')

        section = SECTION.match(line)&.[](1)
        nil
      end
    end

    # [requirement slug, [scenario slugs], section or nil] in file order.
    def blocks(body)
      sectioned(body).each_with_object([]) do |(section, line), acc|
        if (name = line[/\A### Requirement: (.+)$/, 1]) then acc << [slug(name), [], section]
        elsif (name = line[/\A#### Scenario: (.+)$/, 1]) && acc.any? then acc.last[1] << slug(name)
        end
      end
    end

    # [from slug, to slug] pairs from RENAMED sections (FROM line, then TO line).
    def renames(body)
      names = sectioned(body).filter_map { |section, line| RENAME.match(line.strip) if section == 'RENAMED' }
      names.each_cons(2).filter_map do |from, to|
        [slug(from[2]), slug(to[2])] if from[1] == 'FROM' && to[1] == 'TO'
      end
    end
  end
end
