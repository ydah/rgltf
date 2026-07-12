# frozen_string_literal: true

module Rgltf
  class Builder
    class MeshBuilder
      attr_reader :primitives

      def initialize(builder)
        @builder = builder
        @primitives = []
      end

      def primitive(attributes:, indices: nil, material: nil, mode: :triangles, targets: nil,
                    extensions: nil, extras: nil, **properties)
        value = { 'attributes' => attributes_json(attributes) }
        if indices
          @builder.mark_accessor_target(indices, :element_array)
          value['indices'] = @builder.reference(indices, :accessor)
        end
        value['material'] = @builder.reference(material, :material) if material
        mode_number = Primitive::MODES.key(mode.to_sym)
        raise ArgumentError, "unsupported primitive mode #{mode.inspect}" unless mode_number

        value['mode'] = mode_number unless mode_number == 4
        value['targets'] = targets.map { |target| attributes_json(target) } if targets
        value['extensions'] = extensions if extensions
        value['extras'] = extras unless extras.nil?
        properties.each { |key, property| value[@builder.send(:camelize, key)] = property }
        @primitives << value
        self
      end

      private

      def attributes_json(attributes)
        attributes.to_h do |semantic, accessor|
          @builder.mark_accessor_target(accessor, :array_buffer)
          [semantic.to_s, @builder.reference(accessor, :accessor)]
        end
      end
    end

    class AnimationBuilder
      attr_reader :samplers, :channels

      def initialize(builder)
        @builder = builder
        @samplers = []
        @channels = []
      end

      def sampler(input:, output:, interpolation: :linear, extensions: nil, extras: nil)
        mode = interpolation.to_s.upcase
        raise ArgumentError, "unsupported interpolation #{interpolation.inspect}" unless %w[LINEAR STEP
                                                                                            CUBICSPLINE].include?(mode)

        value = {
          'input' => @builder.reference(input, :accessor),
          'output' => @builder.reference(output, :accessor)
        }
        value['interpolation'] = mode unless mode == 'LINEAR'
        value['extensions'] = extensions if extensions
        value['extras'] = extras unless extras.nil?
        @samplers << value
        @samplers.length - 1
      end

      def channel(sampler:, node:, path:, extensions: nil, extras: nil,
                  target_extensions: nil, target_extras: nil)
        target_path = path.to_s
        unless Animation::Channel::TARGET_PATHS.include?(target_path)
          raise ArgumentError, "unsupported animation target path #{path.inspect}"
        end

        target = { 'node' => @builder.reference(node, :node), 'path' => target_path }
        target['extensions'] = target_extensions if target_extensions
        target['extras'] = target_extras unless target_extras.nil?
        value = {
          'sampler' => sampler,
          'target' => target
        }
        value['extensions'] = extensions if extensions
        value['extras'] = extras unless extras.nil?
        @channels << value
        self
      end
    end
  end
end
