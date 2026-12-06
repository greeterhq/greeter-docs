# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'

module GreeterDocs
  # The SLO report step of bin/fetch-sources (add-slo-pages design D1, D2). It
  # downloads greeter-http's latest prod SLO report into
  # tmp/reports/greeter-http/ with the docs-reader GH_TOKEN, following
  # DeployedTraceFetch's checks:
  #
  # - the run is read from the REST runs endpoint (main, success) and used only
  #   if its path is the slo-report workflow, its head branch is main and its
  #   event is schedule or workflow_dispatch;
  # - the slo-report artifact must be live and hold exactly slo-report.json.
  #
  # A failed check removes the download and fails naming the run ID. No usable
  # run, or a missing or expired artifact, downloads nothing and passes. With
  # no GH_TOKEN on a pull request it records "not fetched" and passes. The
  # build validates the report's content. #call returns the exit status.
  class SloReportFetch
    REPO = 'greeter-http'
    WORKFLOW = 'slo-report.yml'
    PATH = '.github/workflows/slo-report.yml'
    EVENTS = %w[schedule workflow_dispatch].freeze
    ARTIFACT = 'slo-report'
    FILE = 'slo-report.json'
    DIR = File.join('tmp', 'reports', REPO)
    RECORD_SCHEMA = 'greeterhq.slo-report-fetch.v1'

    class Failed < StandardError; end

    # runner: a callable taking an argv and returning [stdout, stderr, success];
    # by default gh runs with FetchSources::CHILD_ENV from the workspace root.
    def initialize(root:, env:, out:, err:, runner: nil)
      @root = root
      @env = env
      @out = out
      @err = err
      @runner = runner || method(:capture)
    end

    def call
      FileUtils.rm_rf(dir)
      return not_fetched if @env['GH_TOKEN'].to_s.empty? && @env['GITHUB_EVENT_NAME'] == 'pull_request'

      fetch
      0
    rescue Failed => e
      @err.puts(LogSafe.line(redact(e.message)))
      1
    end

    private

    def fetch
      run = usable_run
      return none('no successful run of slo-report.yml on main from a schedule or workflow_dispatch') unless run

      id = run['id'].to_s
      return none("run #{id} has no live #{ARTIFACT} artifact") unless live_artifact?(id)

      run!('gh', 'run', 'download', id, '-R', "greeterhq/#{REPO}", '-n', ARTIFACT, '-D', DIR)
      verify(id)
      say("#{REPO}: downloaded the SLO report from run #{id}")
    end

    def not_fetched
      FileUtils.mkdir_p(dir)
      record = { 'schema' => RECORD_SCHEMA, 'state' => 'not_fetched' }
      File.write(File.join(dir, 'fetch.json'), "#{JSON.pretty_generate(record)}\n")
      say("#{REPO}: SLO report not fetched: no GH_TOKEN on a pull request")
      0
    end

    def usable_run
      listing = run!('gh', 'api', "repos/greeterhq/#{REPO}/actions/workflows/#{WORKFLOW}/runs" \
                                  '?branch=main&status=success&per_page=1')
      run = parse(listing, 'workflow_runs').first
      run if run.is_a?(Hash) && usable?(run)
    end

    def usable?(run)
      run['path'] == PATH && run['head_branch'] == 'main' && EVENTS.include?(run['event']) &&
        run['id'].to_s.match?(/\A\d+\z/)
    end

    def live_artifact?(id)
      listing = run!('gh', 'api', "repos/greeterhq/#{REPO}/actions/runs/#{id}/artifacts")
      parse(listing, 'artifacts').any? do |artifact|
        artifact.is_a?(Hash) && artifact['name'] == ARTIFACT && artifact['expired'] == false
      end
    end

    def verify(id)
      files = Dir.exist?(dir) ? Dir.children(dir) : []
      return if files == [FILE]

      FileUtils.rm_rf(dir)
      raise Failed, "#{REPO}: SLO report from run #{id} refused: the artifact must hold only #{FILE}"
    end

    # Runs one command; raises Failed with its stderr when it fails.
    def run!(*argv)
      stdout, stderr, success = @runner.call(*argv)
      raise Failed, "#{argv.join(' ')} failed: #{stderr}" unless success

      stdout
    end

    def parse(listing, key)
      document = JSON.parse(listing)
      items = document.is_a?(Hash) ? document[key] : nil
      raise Failed, "#{REPO}: unexpected #{key} listing from the GitHub API" unless items.is_a?(Array)

      items
    rescue JSON::ParserError
      raise Failed, "#{REPO}: invalid JSON in the #{key} listing from the GitHub API"
    end

    def none(reason)
      say("#{REPO}: no SLO report (#{reason})")
    end

    def say(message)
      @out.puts(LogSafe.line(redact(message)))
    end

    def redact(text)
      FetchSources::SECRETS.map { |name| @env[name].to_s }.reject(&:empty?)
                           .reduce(text) { |line, token| line.gsub(token, '***') }
    end

    def capture(*argv)
      stdout, stderr, status = Open3.capture3(FetchSources::CHILD_ENV, *argv, chdir: @root)
      [stdout, stderr, status.success?]
    end

    def dir
      File.join(@root, DIR)
    end
  end
end
