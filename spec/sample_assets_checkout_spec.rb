# frozen_string_literal: true

require 'tmpdir'
require 'rake'
load File.expand_path('../tasks/sample_assets.rake', __dir__) unless defined?(SampleAssetsCheckout)

RSpec.describe SampleAssetsCheckout do
  def checkout(path)
    described_class.new(path, 'https://invalid.example/assets.git', '2bac6f8c57bf471df0d2a1e8a8ec023c7801dddf')
  end

  def git(directory, *arguments)
    command = ['git', '-C', directory, *arguments]
    raise "command failed: #{command.join(' ')}" unless system(*command, out: File::NULL, err: File::NULL)
  end

  def git_output(directory, *arguments)
    IO.popen(['git', '-C', directory, *arguments], &:read)
  end

  it 'does not alter a dirty custom checkout' do
    Dir.mktmpdir do |directory|
      git(directory, 'init')
      marker = File.join(directory, 'local-work.txt')
      File.write(marker, 'keep me')

      expect { checkout(directory).verify_custom }.to raise_error(RuntimeError, /must be clean/)
      expect(File.read(marker)).to eq('keep me')
      expect(git_output(directory, 'status', '--porcelain')).to include('local-work.txt')
    end
  end

  it 'does not force-checkout or remove content at a custom revision' do
    Dir.mktmpdir do |directory|
      git(directory, 'init')
      marker = File.join(directory, 'tracked.txt')
      File.write(marker, 'original')
      git(directory, 'add', 'tracked.txt')
      git(directory, '-c', 'user.name=Test', '-c', 'user.email=test@example.com', 'commit', '-m', 'fixture')
      original_head = git_output(directory, 'rev-parse', 'HEAD')

      expect { checkout(directory).verify_custom }.to raise_error(RuntimeError, /must be at/)
      expect(File.read(marker)).to eq('original')
      expect(git_output(directory, 'rev-parse', 'HEAD')).to eq(original_head)
      expect(git_output(directory, 'status', '--porcelain')).to eq('')
    end
  end
end
