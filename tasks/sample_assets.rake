# frozen_string_literal: true

require 'fileutils'
require 'rake'

namespace :sample_assets do
  SHA = '2bac6f8c57bf471df0d2a1e8a8ec023c7801dddf'
  URL = 'https://github.com/KhronosGroup/glTF-Sample-Assets.git'
  DEFAULT_PATH = File.expand_path('../tmp/gltf-sample-assets', __dir__)

  desc 'Clone and verify the pinned Khronos glTF-Sample-Assets revision'
  task :fetch do
    destination = ENV.fetch('GLTF_SAMPLE_ASSETS', DEFAULT_PATH)
    managed = File.expand_path(destination) == DEFAULT_PATH
    checkout = SampleAssetsCheckout.new(destination, URL, SHA)
    managed ? checkout.prepare_managed : checkout.verify_custom
    puts "glTF-Sample-Assets ready at #{destination} (#{SHA})"
  end

  desc 'Run the explicit and full pinned sample-asset acceptance suites'
  task :verify do
    root = ENV.fetch('GLTF_SAMPLE_ASSETS', nil)
    abort 'GLTF_SAMPLE_ASSETS must point to a pinned checkout' if root.nil? || root.empty?

    sh({ 'GLTF_SAMPLE_ASSETS' => File.expand_path(root) }, 'bundle', 'exec', 'rspec',
       'spec/sample_assets_spec.rb', 'spec/sample_assets_full_spec.rb')
  end

  class SampleAssetsCheckout
    def initialize(destination, url, sha)
      @destination = destination
      @url = url
      @sha = sha
    end

    def prepare_managed
      clone_fresh unless usable_repository?
      refresh unless commit_available?
      return checkout if checkout_successful?

      clone_fresh
      checkout
    end

    def verify_custom
      raise "custom sample-assets path is not a git repository: #{@destination}" unless usable_repository?

      dirty = capture('git', '-C', @destination, 'status', '--porcelain').strip
      raise "custom sample-assets checkout must be clean: #{@destination}" unless dirty.empty?

      actual = capture('git', '-C', @destination, 'rev-parse', 'HEAD').strip
      raise "custom sample-assets checkout must be at #{@sha}, got #{actual}" unless actual == @sha
    end

    private

    def usable_repository?
      return false unless File.directory?(File.join(@destination, '.git'))

      system('git', '-C', @destination, 'rev-parse', '--is-inside-work-tree',
             out: File::NULL, err: File::NULL)
    end

    def commit_available?
      system('git', '-C', @destination, 'cat-file', '-e', "#{@sha}^{commit}",
             out: File::NULL, err: File::NULL)
    end

    def refresh
      remove_stale_locks
      run 'git', '-C', @destination, 'fetch', '--depth', '1', '--force', 'origin', @sha
    end

    def checkout
      run 'git', '-C', @destination, 'checkout', '--detach', '--force', @sha
      actual = capture('git', '-C', @destination, 'rev-parse', 'HEAD').strip
      raise "sample-assets revision mismatch: #{actual}" unless actual == @sha

      run 'git', '-C', @destination, 'submodule', 'update', '--init', '--recursive', '--depth', '1'
    end

    def checkout_successful?
      remove_stale_locks
      system('git', '-C', @destination, 'checkout', '--detach', '--force', @sha,
             out: File::NULL, err: File::NULL)
    end

    def clone_fresh
      temporary = "#{@destination}.new-#{Process.pid}"
      FileUtils.rm_rf(temporary)
      FileUtils.mkdir_p(File.dirname(@destination))
      run 'git', 'clone', '--filter=blob:none', '--no-checkout', @url, temporary
      run 'git', '-C', temporary, 'fetch', '--depth', '1', '--force', 'origin', @sha
      FileUtils.rm_rf(@destination)
      FileUtils.mv(temporary, @destination)
    ensure
      FileUtils.rm_rf(temporary) if temporary && File.exist?(temporary)
    end

    def remove_stale_locks
      Dir[File.join(@destination, '.git', '**', '*.lock')].each { |path| FileUtils.rm_f(path) }
    end

    def run(*command)
      raise "command failed: #{command.join(' ')}" unless system(*command)
    end

    def capture(*command)
      IO.popen(command, &:read)
    end
  end
end

desc 'Clone and verify the pinned Khronos glTF sample assets'
task sample_assets: 'sample_assets:fetch'
