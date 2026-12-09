# frozen_string_literal: true

require 'uri'

module GreeterDocs
  module Adapters
    # Reads docs/wave-1-evidence.yaml (greeterhq.wave-1-evidence.v1) from the
    # workspace as plain YAML data. Every failure is a SourceError naming the
    # file and, where there is one, the field path.
    class FileEvidenceSource
      include Ports::EvidenceSource

      LABEL = File.join('docs', 'wave-1-evidence.yaml')
      SCHEMA = 'greeterhq.wave-1-evidence.v1'

      def initialize(workspace_root:)
        @workspace_root = workspace_root
      end

      def evidence
        document = Limits.yaml(Limits.read(File.join(@workspace_root, LABEL), LABEL), LABEL)
        fail_at(nil, 'is not a mapping') unless document.is_a?(Hash)
        unless document['schema'] == SCHEMA
          fail_at(nil, "schema is #{LogSafe.value(document['schema'])}, expected #{SCHEMA}")
        end
        list(document['rows'], 'rows').each_with_index.map { |row, index| row(row, "rows[#{index}]") }
      end

      private

      def row(entry, at)
        fail_at(at, 'is not a mapping') unless entry.is_a?(Hash)
        items = list(entry['evidence'], "#{at}.evidence").each_with_index.map do |item, index|
          item(item, "#{at}.evidence[#{index}]")
        end
        Domain::EvidenceRow.new(id: string(entry, 'id', at), area: string(entry, 'area', at),
                                check: string(entry, 'check', at), items: items)
      end

      def item(entry, at)
        fail_at(at, 'is not a mapping') unless entry.is_a?(Hash)
        return Domain::EvidenceText.new(text: string(entry, 'text', at)) if entry.key?('text')

        fail_at(at, 'has neither text nor url') unless entry.key?('url')

        Domain::EvidenceLink.new(label: string(entry, 'label', at), url: https_url(entry, at))
      end

      def https_url(entry, at)
        url = string(entry, 'url', at)
        uri = begin
          URI.parse(url)
        rescue URI::InvalidURIError
          nil
        end
        fail_at("#{at}.url", 'must be an https URL') unless uri.is_a?(URI::HTTPS) && uri.host && uri.userinfo.nil?

        url
      end

      def list(value, at)
        fail_at(at, 'is not a non-empty list') unless value.is_a?(Array) && !value.empty?

        value
      end

      def string(entry, key, at)
        value = entry[key]
        fail_at("#{at}.#{key}", 'is not a non-empty string') unless value.is_a?(String) && !value.strip.empty?

        value
      end

      def fail_at(field, problem)
        raise SourceError, "#{LABEL}: #{[field, problem].compact.join(' ')}"
      end
    end
  end
end
