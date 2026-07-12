# frozen_string_literal: true

module Rgltf
  module Extensions
    class KHRMaterialsUnlit < Extension
      INSTANCE = new.freeze

      def self.parse(_json, owner:, doc:)
        INSTANCE
      end

      def self.serialize(_object, doc:)
        serialize_properties({}, handled_keys: [])
      end
    end
  end
end

Rgltf.default_extensions.add('KHR_materials_unlit', Rgltf::Extensions::KHRMaterialsUnlit, on: :material)
