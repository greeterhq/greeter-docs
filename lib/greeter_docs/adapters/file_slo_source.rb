# frozen_string_literal: true

require 'json'
require 'time'

module GreeterDocs
  module Adapters
    # Reads greeter-http's SLO definitions and, when bin/fetch-sources left
    # one, its latest prod SLO report (add-slo-pages design D4, D5):
    #
    # - tmp/repos/greeter-http/docs/slos.yaml (greeterhq.slos.v1), plain YAML;
    # - tmp/reports/greeter-http/slo-report.json (greeterhq.slo-report.v1), or
    # - tmp/reports/greeter-http/fetch.json recording that it was not fetched.
    #
    # Every failure is a SourceError naming the repo-relative file and, where
    # there is one, the field path. Sourced values are echoed only through
    # LogSafe.value.
    class FileSloSource
      include Ports::SloSource

      DEFINITIONS = 'tmp/repos/greeter-http/docs/slos.yaml'
      REPORT = 'tmp/reports/greeter-http/slo-report.json'
      RECORD = 'tmp/reports/greeter-http/fetch.json'
      DEFINITIONS_SCHEMA = 'greeterhq.slos.v1'
      REPORT_SCHEMA = 'greeterhq.slo-report.v1'
      RECORD_SCHEMA = 'greeterhq.slo-report-fetch.v1'
      FIGURES = %w[sli budget_remaining burn_rate_1h burn_rate_6h].freeze
      # Report fields that must be a number or null; only FIGURES are shown.
      NUMBERS = (%w[objective window_days] + FIGURES).freeze

      # Field checks shared by the three files. Each raises SourceError as
      # "<file>: <field> <problem>".
      module Fields
        TYPE_NAMES = { String => 'a string', Numeric => 'a number', Integer => 'an integer' }.freeze

        module_function

        def schema(label, document, expected)
          return if document['schema'] == expected

          fail_at(label, nil, "schema is #{LogSafe.value(document['schema'])}, expected #{expected}")
        end

        def list(label, value)
          fail_at(label, 'slos', value.nil? ? 'is missing' : 'is not a list') unless value.is_a?(Array)

          value
        end

        def typed(label, parent, key, at, type)
          value = parent[key]
          problem = value.nil? ? 'is missing' : "is not #{TYPE_NAMES.fetch(type)}"
          fail_at(label, [at, key].compact.join('.'), problem) unless value.is_a?(type)

          value
        end

        def optional(label, parent, key, at, type)
          parent[key].nil? ? nil : typed(label, parent, key, at, type)
        end

        def number_or_null(label, entry, key, at)
          fail_at(label, "#{at}.#{key}", 'is missing') unless entry.key?(key)
          value = entry[key]
          fail_at(label, "#{at}.#{key}", 'is not a number or null') unless value.nil? || value.is_a?(Numeric)
        end

        def fail_at(label, field, problem)
          raise SourceError, "#{label}: #{[field, problem].compact.join(' ')}"
        end
      end
      private_constant :Fields

      def initialize(workspace_root:)
        @workspace_root = workspace_root
      end

      def slos
        definitions = read_definitions
        state, report = report_state
        Domain::SloView.build(definitions: definitions, report: report, state: state)
      end

      private

      def path(label)
        File.join(@workspace_root, label)
      end

      def report_state
        return [:reported, read_report] if File.file?(path(REPORT))
        return [check_record, nil] if File.file?(path(RECORD))

        [:no_report, nil]
      end

      def read_definitions
        document = Limits.yaml(Limits.read(path(DEFINITIONS), DEFINITIONS), DEFINITIONS)
        Fields.fail_at(DEFINITIONS, nil, 'is not a mapping') unless document.is_a?(Hash)
        Fields.schema(DEFINITIONS, document, DEFINITIONS_SCHEMA)
        Fields.list(DEFINITIONS, document['slos']).each_with_index.map do |entry, index|
          definition(entry, "slos[#{index}]")
        end
      end

      def definition(entry, at)
        Fields.fail_at(DEFINITIONS, at, 'is not a mapping') unless entry.is_a?(Hash)
        required = { name: String, description: String, objective: Numeric, window_days: Integer }
        Domain::SloDefinition.new(
          **required.to_h { |key, type| [key, Fields.typed(DEFINITIONS, entry, key.to_s, at, type)] },
          unit: Fields.optional(DEFINITIONS, entry, 'unit', at, String),
          percentile: Fields.optional(DEFINITIONS, entry, 'percentile', at, Integer)
        )
      end

      def read_report
        document = read_json(REPORT)
        Fields.schema(REPORT, document, REPORT_SCHEMA)
        figures = Fields.list(REPORT, document['slos']).each_with_index.to_h do |entry, index|
          figures(entry, "slos[#{index}]")
        end
        Domain::SloReport.new(generated_at: generated_at(document),
                              stack: Fields.typed(REPORT, document, 'stack', nil, String), figures: figures)
      end

      def generated_at(document)
        Time.iso8601(Fields.typed(REPORT, document, 'generated_at', nil, String)).utc
      rescue ArgumentError
        Fields.fail_at(REPORT, 'generated_at', 'is not an ISO 8601 time')
      end

      def figures(entry, at)
        Fields.fail_at(REPORT, at, 'is not an object') unless entry.is_a?(Hash)
        name = Fields.typed(REPORT, entry, 'name', at, String)
        NUMBERS.each { |key| Fields.number_or_null(REPORT, entry, key, at) }
        [name, Domain::SloFigures.new(**FIGURES.to_h { |key| [key.to_sym, entry[key]] })]
      end

      def check_record
        record = read_json(RECORD)
        Fields.schema(RECORD, record, RECORD_SCHEMA)
        return :not_fetched if record['state'] == 'not_fetched'

        Fields.fail_at(RECORD, nil, "state is #{LogSafe.value(record['state'])}, expected not_fetched")
      end

      def read_json(label)
        document = JSON.parse(Limits.read(path(label), label))
        Fields.fail_at(label, nil, 'is not a JSON object') unless document.is_a?(Hash)

        document
      rescue JSON::ParserError
        Fields.fail_at(label, nil, 'is not valid JSON')
      end
    end
  end
end
