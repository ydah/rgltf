# frozen_string_literal: true

module Rgltf
  module Validation
    class Animations < Rule
      PATHS = %w[translation rotation scale weights].freeze
      INTERPOLATIONS = %w[LINEAR STEP CUBICSPLINE].freeze

      def validate
        array('animations').each_with_index do |raw, index|
          validate_animation(object(raw, "animations/#{index}"), index)
        end
      end

      private

      def validate_animation(animation, animation_index)
        path = "animations/#{animation_index}"
        samplers = animation['samplers']
        channels = animation['channels']
        validate_non_empty_array(samplers, "#{path}/samplers")
        validate_non_empty_array(channels, "#{path}/channels")
        samplers = [] unless samplers.is_a?(Array)
        channels = [] unless channels.is_a?(Array)
        samplers.each_with_index do |raw, index|
          validate_sampler(object(raw, "#{path}/samplers/#{index}"), animation_index, index)
        end
        targets = channels.each_with_index.map do |raw, index|
          validate_channel(object(raw, "#{path}/channels/#{index}"), samplers, animation_index, index)
        end.compact
        duplicates = targets.select { |target| targets.count(target) > 1 }.uniq
        duplicates.each do |target|
          error(:duplicate_animation_target, "#{path}/channels", "contains duplicate target #{target.join('/')}")
        end
      end

      def validate_non_empty_array(value, path)
        return if value.is_a?(Array) && !value.empty?

        error(:invalid_animation_collection, path,
              'must be a non-empty array')
      end

      def validate_sampler(sampler, animation_index, sampler_index)
        path = "animations/#{animation_index}/samplers/#{sampler_index}"
        input_ok = reference('accessors', sampler['input'], "#{path}/input", required: true)
        reference('accessors', sampler['output'], "#{path}/output", required: true)
        interpolation = sampler.fetch('interpolation', 'LINEAR')
        unless INTERPOLATIONS.include?(interpolation)
          error(:invalid_interpolation, "#{path}/interpolation",
                'must be LINEAR, STEP, or CUBICSPLINE')
        end
        validate_input(sampler['input'], path) if input_ok
      end

      def validate_input(index, path)
        accessor = array('accessors')[index]
        return unless accessor.is_a?(Hash)

        valid = accessor['componentType'] == 5126 && accessor['type'] == 'SCALAR' && !accessor.fetch('normalized',
                                                                                                     false)
        error(:invalid_animation_input, "#{path}/input", 'must be a non-normalized SCALAR FLOAT accessor') unless valid
        unless accessor['min'] && accessor['max']
          warning(:animation_input_bounds_missing, "#{path}/input",
                  'input accessor should define min and max')
        end
        if accessor['min'].is_a?(Array) && finite?(accessor['min'].first) && accessor['min'].first.negative?
          error(:negative_animation_time, "#{path}/input", 'time values must be non-negative')
        end
        validate_input_order(index, path)
      end

      def validate_input_order(index, path)
        document = context.document
        return unless document && document.accessors[index]
        return if context.send(:meshopt_decode_target_accessor?, index)

        values = document.accessors[index].to_a
        if values.first&.negative?
          error(:negative_animation_time, "#{path}/input",
                'time values must be non-negative')
        end
        values.each_cons(2) do |previous, current|
          unless current > previous
            error(:animation_input_not_increasing, "#{path}/input", 'time values must be strictly increasing')
            break
          end
        end
      rescue Error => e
        error(:animation_input_unreadable, "#{path}/input", e.message)
      end

      def validate_channel(channel, samplers, animation_index, channel_index)
        path = "animations/#{animation_index}/channels/#{channel_index}"
        sampler_index = channel['sampler']
        unless sampler_index.is_a?(Integer) && sampler_index >= 0 && sampler_index < samplers.length
          error(:invalid_animation_sampler_reference, "#{path}/sampler", 'must reference an animation sampler')
          return
        end
        target = object(channel['target'], "#{path}/target")
        target_path = target['path']
        if animation_pointer?(target)
          validate_pointer(target, path)
          validate_output(samplers[sampler_index], 'pointer', nil, path)
          return nil
        end

        node_ok = reference('nodes', target['node'], "#{path}/target/node", required: true)
        unless PATHS.include?(target_path)
          error(:invalid_animation_path, "#{path}/target/path",
                'contains an unsupported path')
        end
        validate_output(samplers[sampler_index], target_path, target['node'], path) if PATHS.include?(target_path)
        [target['node'], target_path] if node_ok && PATHS.include?(target_path)
      end

      def validate_output(sampler_raw, target_path, node_index, path)
        sampler = sampler_raw.is_a?(Hash) ? sampler_raw : {}
        output = array('accessors')[sampler['output']] if sampler['output'].is_a?(Integer)
        input = array('accessors')[sampler['input']] if sampler['input'].is_a?(Integer)
        return unless output.is_a?(Hash)

        valid = animation_component_valid?(output, target_path) && output_type_valid?(output['type'], target_path)
        unless valid
          error(:invalid_animation_output, "#{path}/sampler/output",
                "accessor type is invalid for #{target_path}")
        end
        return unless input.is_a?(Hash) && input['count'].is_a?(Integer) && output['count'].is_a?(Integer)

        multiplier = sampler.fetch('interpolation', 'LINEAR') == 'CUBICSPLINE' ? 3 : 1
        if target_path == 'weights'
          target_count = morph_target_count(node_index)
          unless target_count
            error(:animation_weights_without_morph_targets, "#{path}/target/path",
                  'weights require a mesh with morph targets')
          end
          multiplier *= target_count || 1
        end
        expected = input['count'] * multiplier
        return unless output['count'] != expected

        error(:animation_output_count_mismatch, "#{path}/sampler/output", "count must be #{expected}")
      end

      def output_type_valid?(type, target_path)
        case target_path
        when 'translation', 'scale' then type == 'VEC3'
        when 'rotation' then type == 'VEC4'
        when 'weights' then type == 'SCALAR'
        when 'pointer' then AccessorReader::ELEMENT_COUNTS.key?(type)
        end
      end

      def animation_component_valid?(accessor, target_path)
        return AccessorReader::COMPONENT_TYPES.key?(accessor['componentType']) if target_path == 'pointer'
        return true if accessor['componentType'] == 5126 && !accessor.fetch('normalized', false)
        return false unless array('extensionsUsed').include?('KHR_mesh_quantization')

        [5120, 5121, 5122, 5123].include?(accessor['componentType']) && accessor['normalized'] == true
      end

      def animation_pointer?(target)
        target['path'] == 'pointer' &&
          array('extensionsUsed').include?('KHR_animation_pointer') &&
          target.dig('extensions', 'KHR_animation_pointer').is_a?(Hash)
      end

      def validate_pointer(target, path)
        pointer = target.dig('extensions', 'KHR_animation_pointer', 'pointer')
        return if pointer.is_a?(String) && pointer.start_with?('/') && pointer.length > 1

        error(:invalid_animation_pointer, "#{path}/target/extensions/KHR_animation_pointer/pointer",
              'must be a non-empty JSON pointer')
      end

      def morph_target_count(node_index)
        node = array('nodes')[node_index] if node_index.is_a?(Integer)
        mesh = array('meshes')[node['mesh']] if node.is_a?(Hash) && node['mesh'].is_a?(Integer)
        targets = mesh&.dig('primitives', 0, 'targets')
        targets.length if targets.is_a?(Array) && !targets.empty?
      end
    end
  end
end
