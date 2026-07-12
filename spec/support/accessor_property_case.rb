# frozen_string_literal: true

module AccessorPropertyCase
  COMPONENTS = %i[i8 u8 i16 u16 u32 f32].freeze
  TYPES = Rgltf::AccessorReader::ELEMENT_COUNTS.keys.freeze
  INTEGER_RANGES = {
    i8: -128..127, u8: 0..255, i16: -32_768..32_767,
    u16: 0..65_535, u32: 0..4_294_967_295
  }.freeze

  module_function

  def generator(generators, seed:, component: nil, type: nil)
    component_generator = choice(generators, COMPONENTS, component)
    type_generator = choice(generators, TYPES, type)
    component_generator.bind do |generated_component|
      type_generator.bind do |generated_type|
        generators.choose(1..8).bind do |count|
          length = count * component_count(generated_type)
          values_generator(generators, generated_component, length).map do |values|
            build_case(seed, generated_component, generated_type, count, values)
          end
        end
      end
    end
  end

  def seeded(generator, seed)
    random = Random.new(seed)
    PropCheck::Generator.new do |**arguments|
      generator.generate(**arguments, rng: random)
    end
  end

  def round_trip(test_case)
    document = Rgltf::Builder.build do |builder|
      accessor = builder.accessor(test_case.fetch(:type), test_case.fetch(:component), test_case.fetch(:packed))
      builder.extras('accessor' => accessor.index)
    end
    Rgltf.load_glb(document.to_glb).accessors.fetch(0)
  end

  def expected_array(test_case)
    values = test_case.fetch(:values)
    return values if test_case.fetch(:type) == 'SCALAR'

    values.each_slice(component_count(test_case.fetch(:type))).to_a
  end

  def component_count(type)
    Rgltf::AccessorReader::ELEMENT_COUNTS.fetch(type)
  end

  def component_info(component)
    Rgltf::AccessorReader::COMPONENTS_BY_SYMBOL.fetch(component)
  end

  def choice(generators, values, fixed)
    return generators.constant(fixed) if fixed

    generators.one_of(*values.map { |value| generators.constant(value) })
  end

  def values_generator(generators, component, length)
    element = if component == :f32
                generators.choose(-100_000..100_000).map { |value| value.to_f / 32.0 }
              else
                generators.choose(INTEGER_RANGES.fetch(component))
              end
    generators.array(element, min: length, max: length)
  end

  def build_case(seed, component, type, count, values)
    packed = values.pack("#{component_info(component).fetch(:pack)}*")
    { seed:, component:, type:, count:, values:, packed: }
  end
end
