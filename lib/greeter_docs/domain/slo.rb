# frozen_string_literal: true

module GreeterDocs
  module Domain
    # One SLO from greeter-http's docs/slos.yaml (add-slo-pages design D3).
    # unit and percentile are nil for a ratio SLO such as availability.
    SloDefinition = Data.define(:name, :description, :objective, :unit, :percentile, :window_days)

    # The reported figures of one SLO; each is a Numeric or nil (no data in the
    # window).
    SloFigures = Data.define(:sli, :budget_remaining, :burn_rate_1h, :burn_rate_6h)

    # A greeterhq.slo-report.v1 report: generated_at is a UTC Time, figures maps
    # an SLO name to its SloFigures.
    SloReport = Data.define(:generated_at, :stack, :figures)

    # What the SLO page shows: one entry per definition, in definition order,
    # with the report's figures for that name (nil when the report has none).
    # state is :reported, :no_report or :not_fetched.
    SloView = Data.define(:state, :generated_at, :stack, :entries) do
      def self.build(definitions:, report:, state:)
        raise ArgumentError, "unknown SLO view state #{state.inspect}" unless self::STATES.include?(state)
        raise ArgumentError, 'a report is required in the reported state' if (state == :reported) != !report.nil?

        figures = report ? report.figures : {}
        entries = definitions.map do |definition|
          self::Entry.new(definition: definition, figures: figures[definition.name])
        end
        new(state: state, generated_at: report&.generated_at, stack: report&.stack, entries: entries.freeze)
      end
    end
    SloView::STATES = %i[reported no_report not_fetched].freeze
    SloView::Entry = Data.define(:definition, :figures)
  end
end
