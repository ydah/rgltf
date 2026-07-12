# frozen_string_literal: true

module Rgltf
  class Primitive < Properties::Base
    MODES = {
      0 => :points, 1 => :lines, 2 => :line_loop, 3 => :line_strip,
      4 => :triangles, 5 => :triangle_strip, 6 => :triangle_fan
    }.freeze

    attr_reader :attributes, :indices, :material, :mode, :targets

    def initialize(json, document:, mesh_index:, index:)
      super(json, document:, index:, owner_type: :primitive)
      @attributes = json.fetch('attributes').to_h do |semantic, accessor_index|
        [semantic.to_sym, document.fetch_reference(
          :accessors,
          accessor_index,
          "meshes/#{mesh_index}/primitives/#{index}/attributes/#{semantic}"
        )]
      end.freeze
      @indices = optional_reference(document, :accessors, json['indices'],
                                    "meshes/#{mesh_index}/primitives/#{index}/indices")
      @material = optional_reference(document, :materials, json['material'],
                                     "meshes/#{mesh_index}/primitives/#{index}/material")
      @mode = MODES.fetch(json.fetch('mode', 4))
      @targets = json.fetch('targets', []).each_with_index.map do |target, target_index|
        target.to_h do |semantic, accessor_index|
          [semantic.to_sym, document.fetch_reference(
            :accessors,
            accessor_index,
            "meshes/#{mesh_index}/primitives/#{index}/targets/#{target_index}/#{semantic}"
          )]
        end.freeze
      end.freeze
    rescue KeyError => e
      raise FormatError, "invalid mesh primitive: #{e.message}"
    end

    private

    def optional_reference(document, collection, value, path)
      value.nil? ? nil : document.fetch_reference(collection, value, path)
    end
  end

  class Mesh < Properties::Base
    attr_reader :primitives, :weights

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :mesh)
      @primitives = json.fetch('primitives').each_with_index.map do |primitive, primitive_index|
        Primitive.new(primitive, document:, mesh_index: index, index: primitive_index)
      end.freeze
      @weights = json['weights']&.freeze
    rescue KeyError => e
      raise FormatError, "invalid mesh #{index}: #{e.message}"
    end

    def nested_properties
      primitives
    end

    def replace_primitives!(values)
      @primitives = values.freeze
    end
  end
end
