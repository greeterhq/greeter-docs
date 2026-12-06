# frozen_string_literal: true

RSpec.describe 'GreeterDocs::Domain::SloView' do
  context 'when matching report figures to definitions',
          requirement: 'slo-report-figures-are-matched-to-definitions-by-name' do
    context 'with a report SLO that is not defined', scenario: 'a-report-slo-not-in-the-definitions-is-ignored' do
      it 'has one entry per definition, in definition order, and none for the extra report SLO' do
        report = slo_report({ 'availability' => slo_figures(sli: 0.9996), 'latency_p95' => slo_figures(sli: 170.0),
                              'error_rate' => slo_figures(sli: 0.01) })

        view = slo_view(report: report, state: :reported)

        expect(view.entries.map { |entry| entry.definition.name }).to eq(%w[availability latency_p95])
        expect(view.entries.map(&:figures)).to eq([slo_figures(sli: 0.9996), slo_figures(sli: 170.0)])
        expect(view.state).to eq(:reported)
        expect(view.stack).to eq('greeter-http-prod')
        expect(view.generated_at).to eq(Time.utc(2026, 12, 5, 10, 2, 18))
      end
    end

    context 'with a defined SLO missing from the report',
            scenario: 'a-defined-slo-missing-from-the-report-has-no-figures' do
      it 'gives the reported SLO its figures and the missing one none' do
        figures = slo_figures(sli: 0.9996, budget_remaining: 0.6, burn_rate_1h: 0.4, burn_rate_6h: 0.5)

        view = slo_view(report: slo_report({ 'availability' => figures }), state: :reported)

        expect(view.entries.map { |entry| [entry.definition.name, entry.figures] })
          .to eq([['availability', figures], ['latency_p95', nil]])
      end
    end
  end
end
