# frozen_string_literal: true

module Rgltf
  module Extensions
    class KHRLightsPunctual < Extension
      class Collection
        attr_reader :lights

        def initialize(json)
          @lights = json.fetch('lights', []).each_with_index.map { |light, index| Light.new(light, index:) }.freeze
        end
      end

      class NodeLight
        attr_reader :light

        def initialize(light)
          @light = light
        end
      end

      class Light
        attr_reader :index, :name, :type, :color, :intensity, :range, :spot, :source_json

        def initialize(json, index:)
          @source_json = json
          @index = index
          @name = json['name']
          @type = json.fetch('type').to_sym
          raise FormatError, "invalid punctual light type #{@type.inspect}" unless %i[directional point
                                                                                      spot].include?(@type)

          @color = json.fetch('color', [1.0, 1.0, 1.0]).freeze
          @intensity = json.fetch('intensity', 1.0)
          @range = json['range']
          @spot = Spot.new(json.fetch('spot', {})) if @type == :spot
        end
      end

      class Spot
        attr_reader :inner_cone_angle, :outer_cone_angle, :source_json

        def initialize(json)
          @source_json = json
          @inner_cone_angle = json.fetch('innerConeAngle', 0.0)
          @outer_cone_angle = json.fetch('outerConeAngle', Math::PI / 4.0)
        end
      end

      def self.parse(json, owner:, doc:)
        return Collection.new(json) if owner.is_a?(Document)

        collection = doc.extension('KHR_lights_punctual')
        index = json.fetch('light')
        light = collection&.lights&.fetch(index)
        raise FormatError, "node references missing punctual light #{index}" unless light

        NodeLight.new(light)
      rescue IndexError, KeyError => e
        raise FormatError, "invalid KHR_lights_punctual: #{e.message}"
      end

      def self.serialize(object, doc:)
        if object.is_a?(Collection)
          value = { 'lights' => object.lights.map { |light| serialize_light(light) } }
          return serialize_properties(value, handled_keys: %w[lights])
        end

        serialize_properties({ 'light' => object.light.index }, handled_keys: %w[light])
      end

      def self.serialize_light(light)
        copy_hash(light.source_json).tap do |json|
          %w[name type color intensity range spot].each { |key| json.delete(key) }
          json['type'] = light.type.to_s
          json['name'] = light.name if light.name
          json['color'] = light.color unless light.color == [1.0, 1.0, 1.0]
          json['intensity'] = light.intensity unless light.intensity == 1.0
          json['range'] = light.range if light.range
          if light.spot
            spot = copy_hash(light.spot.source_json)
            %w[innerConeAngle outerConeAngle].each { |key| spot.delete(key) }
            spot['innerConeAngle'] = light.spot.inner_cone_angle unless light.spot.inner_cone_angle == 0.0
            spot['outerConeAngle'] = light.spot.outer_cone_angle unless light.spot.outer_cone_angle == Math::PI / 4.0
            json['spot'] = spot unless spot.empty?
          end
        end
      end

      def self.copy_hash(value)
        value.to_h { |key, child| [key, child] }
      end
    end
  end
end

Rgltf.default_extensions.add(
  'KHR_lights_punctual',
  Rgltf::Extensions::KHRLightsPunctual,
  on: %i[document node]
)
