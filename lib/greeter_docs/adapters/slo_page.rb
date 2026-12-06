# frozen_string_literal: true

module GreeterDocs
  module Adapters
    # The locals for templates/slo.erb (add-slo-pages design D7, D8, D9).
    # Values from slos.yaml and the report only ever become element text; the
    # only attribute values are the fixed dashboard URL and rel.
    module SloPage
      DASHBOARD_URL = 'https://eu-west-2.console.aws.amazon.com/cloudwatch/home?region=eu-west-2' \
                      '#dashboards/dashboard/greeter-http-prod-slo'
      # SLOs with no error budget: their budget and burn rates are never shown.
      NO_BUDGET = %w[latency_p95].freeze
      NOT_APPLICABLE = 'not applicable (latency has no error budget)'
      NOT_FETCHED = 'SLO report unavailable (not fetched)'
      NO_REPORT = 'no report yet'
      NO_DATA = 'no data in the window'
      LABELS = { sli: 'SLI', budget_remaining: 'Error budget remaining', burn_rate_1h: '1h burn rate',
                 burn_rate_6h: '6h burn rate' }.freeze

      module_function

      def locals(view)
        { view: view, dashboard_url: DASHBOARD_URL, not_fetched_text: NOT_FETCHED,
          generated_at: view.generated_at&.utc&.strftime('%Y-%m-%dT%H:%M:%SZ'),
          sections: view.entries.map { |entry| section(view.state, entry) } }
      end

      # [name, description, [[label, text], ...]] for one SLO.
      def section(state, entry)
        definition = entry.definition
        terms = [['Objective', objective(definition)], ['Window', "#{definition.window_days} days"]]
        terms += LABELS.map { |key, label| [label, figure_text(state, entry, key)] }
        [definition.name, definition.description, terms]
      end

      def figure_text(state, entry, key)
        return NOT_APPLICABLE if key != :sli && NO_BUDGET.include?(entry.definition.name)
        return NOT_FETCHED if state == :not_fetched
        return NO_REPORT if state == :no_report || entry.figures.nil?

        value = entry.figures.public_send(key)
        value.nil? ? NO_DATA : format_figure(entry.definition, key, value)
      end

      def format_figure(definition, key, value)
        case key
        when :sli then definition.unit ? "#{value.round} #{definition.unit}" : percent(value)
        when :budget_remaining then percent(value)
        else decimal(value, 2)
        end
      end

      def objective(definition)
        return percent(definition.objective) unless definition.unit

        suffix = definition.percentile ? " p#{definition.percentile}" : ''
        "#{decimal(definition.objective, 3)} #{definition.unit}#{suffix}"
      end

      # value * 100, rounded to 3 decimals, trailing zeros and point dropped.
      def percent(value)
        "#{decimal(value * 100, 3)}%"
      end

      def decimal(value, places)
        text = format("%.#{places}f", value.to_f.round(places))
        text = text.sub(/0+\z/, '').sub(/\.\z/, '') if text.include?('.')
        text == '-0' ? '0' : text
      end
    end
  end
end
