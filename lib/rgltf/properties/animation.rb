# frozen_string_literal: true

module Rgltf
  class Animation < Properties::Base
    attr_reader :channels, :samplers

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :animation)
      @samplers = json.fetch('samplers').each_with_index.map do |sampler, sampler_index|
        AnimationSampler.new(sampler, document:, animation_index: index, index: sampler_index)
      end.freeze
      @channels = json.fetch('channels').each_with_index.map do |channel, channel_index|
        Channel.new(channel, document:, animation: self, animation_index: index, index: channel_index)
      end.freeze
    rescue KeyError => e
      raise FormatError, "invalid animation #{index}: #{e.message}"
    end

    def nested_properties
      [*channels, *samplers]
    end

    class Channel < Properties::Base
      TARGET_PATHS = %w[translation rotation scale weights].freeze
      attr_reader :sampler, :target

      def initialize(json, document:, animation:, animation_index:, index:)
        super(json, document:, index:, owner_type: :animation_channel)
        @sampler = animation.samplers.fetch(json.fetch('sampler'))
        @target = Target.new(json.fetch('target'), document:, animation_index:, channel_index: index)
      rescue IndexError, KeyError => e
        raise FormatError, "invalid animation channel: #{e.message}"
      end

      def target_node
        target.node
      end

      def target_path
        target.path
      end

      def nested_properties
        [target]
      end

      class Target < Properties::Base
        attr_reader :node, :path

        def initialize(json, document:, animation_index:, channel_index:)
          super(json, document:, owner_type: :animation_target)
          @node = optional_node(json['node'], document, animation_index, channel_index)
          @path = json.fetch('path').to_sym
          return if Channel::TARGET_PATHS.include?(json['path']) && node
          return if animation_pointer?(json)

          raise FormatError, "invalid animation target #{json.inspect}"
        end

        private

        def optional_node(value, document, animation_index, channel_index)
          return if value.nil?

          document.fetch_reference(
            :nodes, value, "animations/#{animation_index}/channels/#{channel_index}/target/node"
          )
        end

        def animation_pointer?(json)
          json['path'] == 'pointer' && json.dig('extensions', 'KHR_animation_pointer').is_a?(Hash)
        end
      end
    end

    class AnimationSampler < Properties::Base
      INTERPOLATIONS = { 'LINEAR' => :linear, 'STEP' => :step, 'CUBICSPLINE' => :cubicspline }.freeze
      attr_reader :input, :output, :interpolation

      def initialize(json, document:, animation_index:, index:)
        super(json, document:, index:, owner_type: :animation_sampler)
        @input = document.fetch_reference(:accessors, json.fetch('input'),
                                          "animations/#{animation_index}/samplers/#{index}/input")
        @output = document.fetch_reference(:accessors, json.fetch('output'),
                                           "animations/#{animation_index}/samplers/#{index}/output")
        @interpolation = INTERPOLATIONS.fetch(json.fetch('interpolation', 'LINEAR'))
      rescue KeyError => e
        raise FormatError, "invalid animation sampler: #{e.message}"
      end

      def duration
        input.max&.first || 0.0
      end
    end
  end
end
