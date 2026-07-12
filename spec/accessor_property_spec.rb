# frozen_string_literal: true

require 'prop_check'
require_relative 'support/accessor_property_case'

RSpec.describe 'Builder accessor round trips' do
  generators = PropCheck::Generators

  def expect_round_trip(test_case)
    accessor = AccessorPropertyCase.round_trip(test_case)
    expect(accessor.count).to eq(test_case.fetch(:count)), "seed=#{test_case.fetch(:seed)}"
    expect(accessor.packed).to eq(test_case.fetch(:packed)), "seed=#{test_case.fetch(:seed)}"
    expect(accessor.to_a).to eq(AccessorPropertyCase.expected_array(test_case)), "seed=#{test_case.fetch(:seed)}"
  end

  it 'covers every component and SCALAR, VEC, and MAT type' do
    AccessorPropertyCase::COMPONENTS.product(AccessorPropertyCase::TYPES).each_with_index do |(component, type), index|
      seed = index + 1
      cases = AccessorPropertyCase.generator(generators, seed:, component:, type:)
      property = PropCheck.forall(test_case: AccessorPropertyCase.seeded(cases, seed)).with_config(n_runs: 1)
      property.check { |test_case:| expect_round_trip(test_case) }
    end
  end

  it 'round-trips at least 100 shrinkable seeded value and count cases' do
    seed = ENV['PROP_CHECK_SEED']&.then { |value| Integer(value, 10) } || Random.new_seed
    cases = AccessorPropertyCase.generator(generators, seed:)
    property = PropCheck.forall(test_case: AccessorPropertyCase.seeded(cases, seed)).with_config(n_runs: 100)

    property.check { |test_case:| expect_round_trip(test_case) }
  end
end
