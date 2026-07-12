# frozen_string_literal: true

module Rgltf
  module Extensions
    class KHRTextureTransform < Extension
      attr_reader :offset, :rotation, :scale, :tex_coord

      def initialize(json)
        @offset = json.fetch('offset', [0.0, 0.0]).freeze
        @rotation = json.fetch('rotation', 0.0)
        @scale = json.fetch('scale', [1.0, 1.0]).freeze
        @tex_coord = json['texCoord']
      end

      def uv_matrix
        cosine = Math.cos(rotation)
        sine = Math.sin(rotation)
        [
          cosine * scale[0], sine * scale[0], 0.0,
          -sine * scale[1], cosine * scale[1], 0.0,
          offset[0], offset[1], 1.0
        ].freeze
      end

      def self.parse(json, owner:, doc:)
        new(json)
      end

      def self.serialize(object, doc:)
        value = {}.tap do |json|
          json['offset'] = object.offset unless object.offset == [0.0, 0.0]
          json['rotation'] = object.rotation unless object.rotation == 0.0
          json['scale'] = object.scale unless object.scale == [1.0, 1.0]
          json['texCoord'] = object.tex_coord unless object.tex_coord.nil?
        end
        serialize_properties(value, handled_keys: %w[offset rotation scale texCoord])
      end
    end
  end
end

Rgltf.default_extensions.add('KHR_texture_transform', Rgltf::Extensions::KHRTextureTransform, on: :texture_info)
