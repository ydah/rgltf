# frozen_string_literal: true

module Rgltf
  module Extensions
    class KHRMaterialsEmissiveStrength < Extension
      attr_reader :emissive_strength

      def initialize(json)
        @emissive_strength = json.fetch('emissiveStrength', 1.0)
      end

      def self.parse(json, owner:, doc:)
        new(json)
      end

      def self.serialize(object, doc:)
        value = object.emissive_strength == 1.0 ? {} : { 'emissiveStrength' => object.emissive_strength }

        serialize_properties(value, handled_keys: %w[emissiveStrength])
      end
    end
  end
end

Rgltf.default_extensions.add(
  'KHR_materials_emissive_strength',
  Rgltf::Extensions::KHRMaterialsEmissiveStrength,
  on: :material
)
