# frozen_string_literal: true

module GreeterDocs
  module Domain
    Scenario = Data.define(:slug, :title)

    # One `### Requirement:` heading on main, with the scenarios below it.
    # spec_path is relative to the repo root.
    Requirement = Data.define(:slug, :title, :capability, :spec_path, :scenarios)

    # requirement_tags maps a requirement slug to the prod ledger key that
    # covers it (openspec/requirement-tags.yml).
    Repo = Data.define(:name, :requirements, :requirement_tags) do
      def initialize(name:, requirements:, requirement_tags: {})
        super
      end
    end

    Result = Data.define(:requirement, :scenario, :status, :source, :location)

    # A repo's greeterhq.repo-trace.v1 file.
    Trace = Data.define(:repo, :sha, :run_id, :recorded_at, :results)

    Adr = Data.define(:repo, :file_name, :title, :body) do
      def slug
        file_name.delete_suffix('.md')
      end
    end

    Diagram = Data.define(:name, :source)

    ApiDescription = Data.define(:title, :version, :description, :commit, :raw, :operations)
    ApiDescription::Operation = Data.define(:http_method, :path, :summary, :parameters, :request_body, :responses)

    # traces and deployed_traces map a repo name to its Trace. deployed_traces
    # holds prod smoke traces (design D12) and defaults to none.
    # One archived OpenSpec change: date is `yyyy-mm-dd`, folder is
    # `<date>-<name>`, proposal is the raw proposal.md text.
    ArchivedChange = Data.define(:repo, :folder, :date, :name, :proposal)

    # What the ArchiveSource port returns: every repo read (including those with
    # no archived change), the valid changes, and one warning per skipped entry.
    ArchiveListing = Data.define(:repos, :changes, :warnings)

    # A row of docs/wave-1-evidence.yaml; items are EvidenceLink or EvidenceText.
    EvidenceRow = Data.define(:id, :area, :check, :items)
    EvidenceLink = Data.define(:label, :url)
    EvidenceText = Data.define(:text)

    # One greeter-infra-modules module: its directory name and the raw
    # Markdown between BEGIN_TF_DOCS and END_TF_DOCS in its README.md.
    ModuleDoc = Data.define(:name, :docs)

    # traces and deployed_traces map a repo name to its Trace. deployed_traces
    # holds prod smoke traces (design D12) and defaults to none. evidence and
    # release_note feed the Wave 1 review page and default to empty. modules
    # feeds the Infrastructure modules page and defaults to none.
    DocsModel = Data.define(:repos, :traces, :deployed_traces, :ledgers, :api, :adrs, :diagrams, :contracts, :slos,
                            :evidence, :release_note, :modules, :built_at) do
      def initialize(deployed_traces: {}, evidence: [], release_note: nil, modules: [], **members)
        super(deployed_traces: deployed_traces, evidence: evidence,
              release_note: release_note || ReleaseNote.new(rows: []), modules: modules, **members)
      end
    end
  end
end
