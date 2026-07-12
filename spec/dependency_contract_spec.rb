# frozen_string_literal: true

require 'bundler'

RSpec.describe 'dependency contract' do
  subject(:specification) { Gem::Specification.load(File.expand_path('../rgltf.gemspec', __dir__)) }

  it 'keeps the shipped library free of runtime gem dependencies' do
    expect(specification.runtime_dependencies).to be_empty
  end

  it 'keeps development tools out of the published gem metadata' do
    expect(specification.development_dependencies).to be_empty
  end

  it 'pins the shrinking property-test library in the bundle' do
    gemfile = File.expand_path('../Gemfile', __dir__)
    dependency = Bundler::Dsl.evaluate(gemfile, nil, {}).dependencies.find { |item| item.name == 'prop_check' }
    expect(dependency&.requirement&.to_s).to eq('= 1.0.2')
  end
end
