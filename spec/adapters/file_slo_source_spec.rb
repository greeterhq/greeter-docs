# frozen_string_literal: true

RSpec.describe 'GreeterDocs::Adapters::FileSloSource' do
  # The SLO source reads only inside this temp workspace (add-slo-pages design D6).
  def slos(**files)
    slos_from(**files)
  end

  def source_error(**files)
    slos(**files)
    raise 'expected a SourceError'
  rescue GreeterDocs::SourceError => e
    e.message
  end

  def definitions_of(view)
    view.entries.map(&:definition)
  end

  def figures_by_name(view)
    view.entries.to_h { |entry| [entry.definition.name, entry.figures] }
  end

  def fixture_descriptions
    slo_fixture_data('slos.yaml').fetch('slos').to_h { |slo| [slo['name'], slo['description']] }
  end

  context 'when reading the definitions', requirement: 'slo-definitions-are-read-from-greeter-http' do
    context 'with the captured slos.yaml', scenario: 'the-real-slo-definitions-are-read' do
      it 'returns availability then latency_p95 with objectives, units, windows and descriptions' do
        availability, latency = definitions_of(slos)

        expect([availability.name, availability.objective, availability.unit, availability.percentile,
                availability.window_days]).to eq(['availability', 0.999, nil, nil, 28])
        expect([latency.name, latency.objective, latency.unit, latency.percentile, latency.window_days])
          .to eq(['latency_p95', 300, 'ms', 95, 28])
        expect(availability.description).to eq(fixture_descriptions.fetch('availability'))
        expect(latency.description).to eq(fixture_descriptions.fetch('latency_p95'))
      end
    end

    context 'with the wrong schema', scenario: 'slo-definitions-with-the-wrong-schema-fail-the-build-and-are-named' do
      it 'raises a SourceError naming slos.yaml and schema' do
        expect(source_error(definitions: 'slos-wrong-schema.yaml')).to include(SpecHelpers::SLO_DEFINITIONS, 'schema')
      end
    end

    context 'with a file that cannot be parsed',
            scenario: 'slo-definitions-that-cannot-be-parsed-fail-the-build-and-are-named' do
      it 'raises a SourceError naming slos.yaml for invalid YAML and for a custom tag, creating no object' do
        tagged = <<~YAML
          schema: greeterhq.slos.v1
          slos: !ruby/object:OpenStruct
            name: pwned
        YAML

        # A refused tag raises before any object is loaded, as for openapi.yaml.
        ["schema: greeterhq.slos.v1\nslos: [\n", tagged].each do |text|
          expect(source_error(definitions: text)).to include(SpecHelpers::SLO_DEFINITIONS), text
        end
      end
    end

    context 'with a definition missing a field',
            scenario: 'an-slo-definition-with-a-missing-field-fails-the-build-and-is-named' do
      it 'raises a SourceError naming slos.yaml and slos[1].objective' do
        data = slo_fixture_data('slos.yaml')
        data['slos'][1].delete('objective')

        expect(source_error(definitions: data)).to include(SpecHelpers::SLO_DEFINITIONS, 'slos[1].objective')
      end
    end
  end

  context 'when reading the report', requirement: 'the-slo-report-is-validated-before-use' do
    context 'with the captured report', scenario: 'the-real-slo-report-is-read' do
      it 'returns generated_at, stack, null availability figures and the latency SLI' do
        view = slos(report: 'slo-report-null-figures.json')

        expect(view.state).to eq(:reported)
        expect(view.generated_at).to eq(Time.utc(2026, 12, 5, 10, 2, 18))
        expect(view.stack).to eq('greeter-http-prod')
        expect(figures_by_name(view)).to eq('availability' => slo_figures,
                                            'latency_p95' => slo_figures(sli: 170.07274096581054))
      end
    end

    context 'with a healthy report', scenario: 'a-healthy-slo-report-is-read' do
      it 'returns every availability figure and the latency SLI as numbers' do
        figures = figures_by_name(slos(report: 'slo-report-healthy.json'))

        expect(figures.fetch('availability').to_h.values).to all(be_a(Numeric))
        expect(figures.fetch('availability'))
          .to eq(slo_figures(sli: 0.9996, budget_remaining: 0.6, burn_rate_1h: 0.4, burn_rate_6h: 0.5))
        expect(figures.fetch('latency_p95').sli).to be_a(Numeric)
      end
    end

    context 'with the wrong schema', scenario: 'an-slo-report-with-the-wrong-schema-fails-the-build-and-is-named' do
      it 'raises a SourceError naming slo-report.json and schema' do
        expect(source_error(report: 'slo-report-wrong-schema.json')).to include(SpecHelpers::SLO_REPORT, 'schema')
      end
    end

    context 'with a report that is not JSON', scenario: 'an-slo-report-that-is-not-json-fails-the-build-and-is-named' do
      it 'raises a SourceError naming slo-report.json' do
        expect(source_error(report: 'slo-report-invalid.json')).to include(SpecHelpers::SLO_REPORT)
      end
    end

    context 'with a figure of the wrong type',
            scenario: 'an-slo-report-figure-of-the-wrong-type-fails-the-build-and-is-named' do
      it 'raises a SourceError naming slo-report.json and slos[0].sli' do
        data = slo_fixture_data('slo-report-healthy.json')
        data['slos'][0]['sli'] = '0.9996'

        expect(source_error(report: data)).to include(SpecHelpers::SLO_REPORT, 'slos[0].sli')
      end
    end
  end

  context 'when there is no report', requirement: 'a-missing-slo-report-is-not-an-error' do
    context 'with no report directory', scenario: 'no-report-returns-the-definitions-without-figures' do
      it 'returns both definitions in the no report state' do
        view = slos

        expect(view.state).to eq(:no_report)
        expect(view.entries.map { |entry| [entry.definition.name, entry.figures] })
          .to eq([['availability', nil], ['latency_p95', nil]])
      end
    end

    context 'with a not fetched record', scenario: 'a-not-fetched-record-returns-not-fetched' do
      it 'returns both definitions in the not fetched state' do
        view = slos(record: {})

        expect(view.state).to eq(:not_fetched)
        expect(definitions_of(view).map(&:name)).to eq(%w[availability latency_p95])
      end
    end

    context 'with an unknown record', scenario: 'an-unknown-fetch-record-fails-the-build-and-is-named' do
      it 'raises a SourceError naming fetch.json and state' do
        expect(source_error(record: { 'state' => 'fetched-ish' })).to include(SpecHelpers::SLO_FETCH_RECORD, 'state')
      end
    end
  end
end
