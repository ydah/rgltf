# frozen_string_literal: true

require 'open3'
require 'rbconfig'

RSpec.describe 'optional Larb integration' do
  def run_stub(code)
    Open3.capture3(RbConfig.ruby, "-I#{File.expand_path('../lib', __dir__)}", '-e', code)
  end

  it 'installs to_larb lazily through respond_to?' do
    code = <<~RUBY
      require "rgltf"
      node = Rgltf.load_json({"asset" => {"version" => "2.0"}, "nodes" => [{}]}).nodes.first
      abort "premature response" if node.respond_to?(:to_larb)
      begin
        node.to_larb
        abort "premature call"
      rescue NoMethodError
      end
      module Larb
        class Mat4
          attr_reader :values
          def initialize(values) = @values = values
        end
      end
      abort "late response missing" unless node.respond_to?(:to_larb)
      abort "method not public" unless Rgltf::Node.public_instance_methods(false).include?(:to_larb)
      abort "incorrect matrix" unless node.to_larb.values == Rgltf::Matrix4::IDENTITY
    RUBY
    _stdout, stderr, status = run_stub(code)

    expect(status).to be_success, stderr
  end

  it 'installs to_larb lazily through a direct call' do
    code = <<~RUBY
      require "rgltf"
      node = Rgltf.load_json({"asset" => {"version" => "2.0"}, "nodes" => [{}]}).nodes.first
      module Larb
        class Mat4
          attr_reader :values
          def initialize(values) = @values = values
        end
      end
      abort "direct call failed" unless node.to_larb.values == Rgltf::Matrix4::IDENTITY
      abort "method not installed" unless Rgltf::Node.public_instance_methods(false).include?(:to_larb)
    RUBY
    _stdout, stderr, status = run_stub(code)

    expect(status).to be_success, stderr
  end
end
