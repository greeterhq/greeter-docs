# frozen_string_literal: true

require 'open3'
require 'stringio'

# The SLO report step of bin/fetch-sources (add-slo-pages design D1, D2). Every
# command goes through SpecHelpers::StubRunner; no example runs gh or reaches
# the network.
RSpec.describe 'GreeterDocs::SloReportFetch' do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }
  let(:runs_path) do
    'repos/greeterhq/greeter-http/actions/workflows/slo-report.yml/runs?branch=main&status=success&per_page=1'
  end
  let(:artifacts_path) { 'repos/greeterhq/greeter-http/actions/runs/4000/artifacts' }
  let(:download) do
    ['gh', 'run', 'download', '4000', '-R', 'greeterhq/greeter-http', '-n', 'slo-report', '-D',
     'tmp/reports/greeter-http']
  end
  let(:report_dir) { File.join(root, 'tmp', 'reports', 'greeter-http') }
  let(:report) { slo_fixture_text('slo-report-null-figures.json') }
  let(:live_artifact) { [{ 'name' => 'slo-report', 'expired' => false }] }

  around do |example|
    Dir.mktmpdir('greeter-docs-slo-fetch') do |root|
      @root = root
      example.run
    end
  end

  # A real command would mean a test reached gh; fail loudly instead.
  before do
    allow(Open3).to receive(:capture3).and_raise('SloReportFetch spec reached Open3')
  end

  attr_reader :root

  # An slo-report.yml run as the REST runs endpoint returns it.
  def slo_run(overrides = {})
    { 'id' => 4000, 'created_at' => '2026-12-05T10:02:09Z', 'head_branch' => 'main',
      'head_sha' => '420e3eb575f41941dcb11f461ef23a90f703eba8', 'event' => 'schedule',
      'path' => '.github/workflows/slo-report.yml' }.merge(overrides)
  end

  # Answers the runs lookup, the artifact list and the download, which writes
  # `files` (name => content) into the -D directory.
  def stub_runner(runs: [slo_run], artifacts: live_artifact, files: { 'slo-report.json' => report })
    SpecHelpers::StubRunner.new do |argv|
      if argv == ['gh', 'api', runs_path]
        [JSON.generate('workflow_runs' => runs), '', true]
      elsif argv.first(2) == %w[gh api] && argv[2].to_s.match?(%r{/actions/runs/\d+/artifacts\z})
        [JSON.generate('artifacts' => artifacts), '', true]
      elsif argv.first(3) == %w[gh run download]
        files.each { |name, content| write_file(File.join(root, argv.last, name), content) }
        ['', '', true]
      else
        raise "unexpected command #{argv.inspect}"
      end
    end
  end

  def fetch(runner, env: {})
    GreeterDocs::SloReportFetch.new(root: root, env: env, runner: runner, out: out, err: err).call
  end

  def expect_no_report(runner, status)
    expect(status).to eq(0)
    expect(runner.calls).to eq([['gh', 'api', runs_path]])
    expect(out.string).to include('no SLO report')
    expect(File).not_to exist(report_dir)
  end

  def expect_refused(status)
    expect(status).not_to eq(0)
    expect(err.string).to include('4000')
    expect(File).not_to exist(report_dir)
  end

  context 'when finding the run', requirement: 'the-slo-report-comes-from-the-latest-successful-slo-report-run' do
    context 'with a usable run and a live artifact', scenario: 'the-slo-report-is-fetched-from-slo-report-yml' do
      it 'runs the three calls in order and leaves only slo-report.json, byte-identical' do
        runner = stub_runner

        expect(fetch(runner)).to eq(0)
        expect(runner.calls).to eq([['gh', 'api', runs_path], ['gh', 'api', artifacts_path], download])
        expect(Dir.children(report_dir)).to eq(['slo-report.json'])
        expect(File.binread(File.join(report_dir, 'slo-report.json'))).to eq(report)
      end
    end

    context 'with a run of a workflow at another path',
            scenario: 'a-run-of-a-workflow-at-another-path-is-not-used-for-the-slo-report' do
      it 'looks up no artifact, downloads nothing, says so and exits zero' do
        runner = stub_runner(runs: [slo_run('path' => '.github/workflows/other/slo-report.yml')])

        expect_no_report(runner, fetch(runner))
      end
    end

    context 'with a run from another branch or event',
            scenario: 'a-run-from-another-branch-or-another-event-is-not-used-for-the-slo-report' do
      it 'looks up no artifact for any of them, downloads nothing, says so and exits zero' do
        [{ 'head_branch' => 'feature/x' }, { 'event' => 'pull_request' }, { 'event' => 'push' }].each do |overrides|
          out.string = +''
          runner = stub_runner(runs: [slo_run(overrides)])

          expect_no_report(runner, fetch(runner))
        end
      end
    end

    context 'with no successful run', scenario: 'no-successful-slo-report-run-downloads-nothing' do
      it 'looks up no artifact, downloads nothing, says so and exits zero' do
        runner = stub_runner(runs: [])

        expect_no_report(runner, fetch(runner))
      end
    end
  end

  context 'when the artifact is not live', requirement: 'the-slo-report-artifact-is-downloaded-only-when-live',
                                           scenario: 'an-slo-report-run-without-a-live-artifact-downloads-nothing' do
    it 'downloads nothing for a missing or an expired artifact, says so and exits zero' do
      [[], [{ 'name' => 'slo-report', 'expired' => true }]].each do |artifacts|
        out.string = +''
        runner = stub_runner(artifacts: artifacts)

        expect(fetch(runner)).to eq(0), artifacts.inspect
        expect(runner.calls).to eq([['gh', 'api', runs_path], ['gh', 'api', artifacts_path]]), artifacts.inspect
        expect(out.string).to include('no SLO report'), artifacts.inspect
        expect(File).not_to exist(report_dir)
      end
    end
  end

  context 'when the artifact has the wrong shape',
          requirement: 'the-slo-report-artifact-must-hold-only-slo-report-json' do
    context 'with no file', scenario: 'an-slo-report-artifact-with-no-file-fails-the-fetch' do
      it 'exits non-zero, names the run ID and leaves no report directory' do
        expect_refused(fetch(stub_runner(files: {})))
      end
    end

    context 'with two files', scenario: 'an-slo-report-artifact-with-two-files-fails-the-fetch' do
      it 'exits non-zero, names the run ID and leaves no report directory' do
        expect_refused(fetch(stub_runner(files: { 'slo-report.json' => report, 'extra.json' => '{}' })))
      end
    end

    context 'with one file of another name',
            scenario: 'an-slo-report-artifact-file-with-another-name-fails-the-fetch' do
      it 'exits non-zero, names the run ID and leaves no report directory' do
        expect_refused(fetch(stub_runner(files: { 'report.json' => report })))
      end
    end
  end

  context 'without a token on a pull request',
          requirement: 'the-slo-report-is-not-fetched-without-a-token-on-a-pull-request',
          scenario: 'a-pull-request-without-a-token-does-not-fetch-the-slo-report' do
    it 'runs no command, records not fetched and exits zero' do
      runner = stub_runner

      status = fetch(runner, env: { 'GITHUB_EVENT_NAME' => 'pull_request' })

      expect(status).to eq(0)
      expect(runner.calls).to be_empty
      expect(Dir.children(report_dir)).to eq(['fetch.json'])
      expect(JSON.parse(File.read(File.join(report_dir, 'fetch.json'))))
        .to include('schema' => SpecHelpers::SLO_FETCH_SCHEMA, 'state' => 'not_fetched')
    end
  end

  context 'with a failing command', requirement: 'slo-report-fetch-output-is-log-safe',
                                    scenario: 'a-failing-command-s-output-is-redacted-and-neutralised' do
    it 'exits non-zero with no line starting a workflow command and no token' do
      token = 'ghs_s3cr3tT0kenValue'
      runner = SpecHelpers::StubRunner.new { |_argv| ['', "::error::#{token}", false] }

      status = fetch(runner, env: { 'GH_TOKEN' => token, 'GITHUB_EVENT_NAME' => 'push' })

      expect(status).not_to eq(0)
      expect((out.string + err.string).lines).to all(satisfy { |line| !line.lstrip.start_with?('::') })
      expect(out.string + err.string).not_to include(token)
    end
  end

  describe 'child process environment (add-slo-pages design D1)' do
    it 'runs every gh command through Open3 with FetchSources::CHILD_ENV, from the workspace root' do
      calls = []
      success = instance_double(Process::Status, success?: true)
      allow(Open3).to receive(:capture3) do |*args, **options|
        calls << [args, options]
        ['{"workflow_runs":[]}', '', success]
      end

      GreeterDocs::SloReportFetch.new(root: root, env: {}, out: out, err: err).call

      expect(calls).not_to be_empty
      expect(calls.map { |(args, _options)| args.first }).to all(eq(GreeterDocs::FetchSources::CHILD_ENV))
      expect(calls.map { |(args, _options)| args[1] }).to all(eq('gh'))
      expect(calls.map { |(_args, options)| options[:chdir] }).to all(eq(root))
    end
  end
end
