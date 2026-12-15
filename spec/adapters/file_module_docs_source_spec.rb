# frozen_string_literal: true

# The module README source of add-infra-modules-page (design D3, D4, S1). It
# reads modules/<name>/README.md in the greeter-infra-modules clone and returns
# each module's name and the text between BEGIN_TF_DOCS and END_TF_DOCS.
RSpec.describe 'GreeterDocs::Adapters::FileModuleDocsSource' do
  let(:repo) { 'greeter-infra-modules' }

  around do |example|
    Dir.mktmpdir('greeter-docs-modules') do |workspace|
      copy = File.join(workspace, 'tmp', 'repos', repo)
      FileUtils.mkdir_p(File.dirname(copy))
      FileUtils.cp_r(fixture('repos', repo), copy)
      @clone = copy
      Dir.mktmpdir('greeter-docs-outside') do |outside|
        @outside = outside
        example.run
      end
    end
  end

  attr_reader :clone, :outside

  def source
    GreeterDocs::Adapters::FileModuleDocsSource.new(repo: repo, root: clone)
  end

  def outside_readme
    write_file(File.join(outside, 'evil', 'README.md'),
               "<!-- BEGIN_TF_DOCS -->\nOUTSIDE-THE-CLONE\n<!-- END_TF_DOCS -->\n")
  end

  def expect_refused(module_docs, path)
    expect { module_docs.modules }.to raise_error(GreeterDocs::SourceError) { |error|
      expect(error.message).to include(repo, path)
      expect(error.message).not_to include(outside, 'OUTSIDE-THE-CLONE')
    }
  end

  it 'reads every captured module in name order with its terraform-docs section' do
    modules = source.modules

    expect(modules.map(&:name)).to eq(%w[dynamodb-counter github-oidc-role kms-key lambda-http-api observability])
    kms = modules.find { |mod| mod.name == 'kms-key' }
    expect(kms.docs).to include('## Inputs', '[aws_kms_key.this]')
    expect(kms.docs).not_to include('BEGIN_TF_DOCS', 'END_TF_DOCS', 'One customer-managed KMS key')
  end

  describe 'symlinks out of the clone (design S1)' do
    it 'refuses a module directory that links outside the clone' do
      module_docs = source
      File.symlink(File.dirname(outside_readme), File.join(clone, 'modules', 'evil'))

      expect_refused(module_docs, 'modules/evil')
    end

    it 'refuses a module README.md that links outside the clone' do
      module_docs = source
      target = outside_readme
      dir = File.join(clone, 'modules', 'evil')
      FileUtils.mkdir_p(dir)
      File.symlink(target, File.join(dir, 'README.md'))

      expect_refused(module_docs, 'modules/evil')
    end
  end
end
