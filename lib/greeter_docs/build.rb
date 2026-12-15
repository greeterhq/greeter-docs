# frozen_string_literal: true

module GreeterDocs
  # The build use case: read every source through its port, apply the coverage
  # rule, and publish only when there is no source error and no violation.
  # Returns the exit code and the lines to print; it prints nothing itself.
  class Build
    Result = Data.define(:exit_code, :lines)

    PORTS = %i[spec_source trace_source ledger_source api_source adr_source diagram_source contract_source
               slo_source publisher].freeze
    # Optional: the prod smoke trace source (design D12), and the archive and
    # evidence sources of the Wave 1 review page, and the module README source
    # of the Infrastructure modules page. Without them the model has no
    # deployed traces, no release note rows, no evidence rows and no modules.
    OPTIONAL_PORTS = %i[deployed_trace_source archive_source evidence_source module_docs_source].freeze
    ENVIRONMENTS = %w[prod stage].freeze

    # Takes each port listed in PORTS, any in OPTIONAL_PORTS, plus clock: (a
    # callable returning a Time).
    def initialize(clock:, **ports)
      missing = PORTS - ports.keys
      extra = ports.keys - PORTS - OPTIONAL_PORTS
      raise ArgumentError, "missing #{missing.join(', ')}" if missing.any?
      raise ArgumentError, "unknown #{extra.join(', ')}" if extra.any?

      @ports = ports
      @clock = clock
    end

    def call
      errors = []
      warnings = []
      model = gather(errors, warnings)
      return failure(errors) if errors.any?

      violations = Domain::CoverageRule.new.violations(model)
      return failure(violations.map(&:to_s)) if violations.any?

      @ports.fetch(:publisher).publish(model)
      Result.new(exit_code: 0, lines: warnings.map { |line| LogSafe.line(line) })
    end

    private

    def gather(errors, warnings)
      repos = attempt(errors, []) { port(:spec_source).repos }
      Domain::DocsModel.new(repos: repos, traces: traces(repos, errors, :trace_source),
                            deployed_traces: traces(repos, errors, :deployed_trace_source),
                            ledgers: ledgers(errors), **documents(errors), **review_data(errors, warnings),
                            built_at: @clock.call)
    end

    # The Wave 1 review page's data; each part is empty when its port is absent.
    # Archive warnings are returned, not raised, so they never fail the build.
    def review_data(errors, warnings)
      listing = optional(:archive_source, errors, &:archives)
      warnings.concat(listing.warnings) if listing
      { release_note: (Domain::ReleaseNote.build(listing) if listing),
        evidence: optional(:evidence_source, errors, &:evidence) || [],
        modules: optional(:module_docs_source, errors, &:modules) || [] }
    end

    def optional(name, errors, &)
      source = @ports[name]
      attempt(errors) { yield source } if source
    end

    def documents(errors)
      { api: attempt(errors) { port(:api_source).api },
        adrs: attempt(errors, []) { port(:adr_source).adrs },
        diagrams: attempt(errors, []) { port(:diagram_source).diagrams },
        contracts: attempt(errors) { port(:contract_source).contracts },
        slos: attempt(errors) { port(:slo_source).slos } }
    end

    # Repo name to Trace from the given port; empty when an optional port is absent.
    def traces(repos, errors, name)
      source = @ports[name]
      return {} unless source

      repos.filter_map { |repo| attempt(errors) { source.trace(repo.name) } }.to_h { |trace| [trace.repo, trace] }
    end

    def ledgers(errors)
      ENVIRONMENTS.filter_map { |env| attempt(errors) { port(:ledger_source).ledger(env) } }
                  .to_h { |ledger| [ledger.environment, ledger] }
    end

    def attempt(errors, fallback = nil)
      yield
    rescue SourceError => e
      errors << e.message
      fallback
    end

    def port(name)
      @ports.fetch(name)
    end

    def failure(lines)
      Result.new(exit_code: 1, lines: lines.map { |line| LogSafe.line(line) })
    end
  end
end
