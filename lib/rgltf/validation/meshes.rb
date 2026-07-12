# frozen_string_literal: true

module Rgltf
  module Validation
    class Meshes < Rule
      BUILTIN = /\A(?:POSITION|NORMAL|TANGENT|TEXCOORD_\d+|COLOR_\d+|JOINTS_\d+|WEIGHTS_\d+)\z/
      CUSTOM = /\A_[A-Z0-9_]+\z/
      MORPH = %w[POSITION NORMAL TANGENT].freeze

      def validate
        array('meshes').each_with_index { |raw, index| validate_mesh(object(raw, "meshes/#{index}"), index) }
      end

      private

      def validate_mesh(mesh, mesh_index)
        primitives = mesh['primitives']
        unless primitives.is_a?(Array) && !primitives.empty?
          error(:mesh_primitives_missing, "meshes/#{mesh_index}/primitives", 'must be a non-empty array')
          return
        end
        target_counts = primitives.each_with_index.map do |raw, primitive_index|
          validate_primitive(object(raw, "meshes/#{mesh_index}/primitives/#{primitive_index}"), mesh_index,
                             primitive_index)
        end
        if target_counts.uniq.length > 1
          error(:inconsistent_morph_targets, "meshes/#{mesh_index}/primitives",
                'all primitives must have the same target count')
        end
        validate_weights(mesh['weights'], target_counts.first, "meshes/#{mesh_index}/weights") if mesh.key?('weights')
      end

      def validate_primitive(primitive, mesh_index, primitive_index)
        path = "meshes/#{mesh_index}/primitives/#{primitive_index}"
        mode = primitive.fetch('mode', 4)
        unless mode.is_a?(Integer) && mode.between?(
          0, 6
        )
          error(:invalid_primitive_mode, "#{path}/mode",
                'must be between 0 and 6')
        end
        reference('materials', primitive['material'], "#{path}/material") if primitive.key?('material')
        attributes = primitive['attributes']
        unless attributes.is_a?(Hash) && !attributes.empty?
          error(:primitive_attributes_missing, "#{path}/attributes", 'must be a non-empty object')
          attributes = {}
        end
        counts = attributes.filter_map do |semantic, accessor_index|
          validate_attribute(semantic, accessor_index, "#{path}/attributes/#{semantic}")
        end
        if counts.uniq.length > 1
          error(:attribute_count_mismatch, "#{path}/attributes",
                'all attribute accessors must have equal count')
        end
        vertex_count = counts.first
        if primitive.key?('indices')
          compressed = primitive.dig('extensions', 'KHR_draco_mesh_compression').is_a?(Hash)
          validate_indices(primitive['indices'], vertex_count, "#{path}/indices", compressed:)
        end
        targets = primitive.fetch('targets', [])
        unless targets.is_a?(Array)
          error(:invalid_type, "#{path}/targets", 'must be an array')
          return 0
        end
        targets.each_with_index do |target, index|
          validate_target(object(target, "#{path}/targets/#{index}"), vertex_count, "#{path}/targets/#{index}")
        end
        targets.length
      end

      def validate_attribute(semantic, accessor_index, path)
        unless semantic.is_a?(String) && (BUILTIN.match?(semantic) || CUSTOM.match?(semantic))
          error(:invalid_attribute_semantic, path, 'is not a valid attribute semantic')
        end
        return unless reference('accessors', accessor_index, path, required: true)

        accessor = array('accessors')[accessor_index]
        validate_semantic_type(semantic, accessor, path) if accessor.is_a?(Hash) && BUILTIN.match?(semantic.to_s)
        validate_view_target(accessor, 34_962, path) if accessor.is_a?(Hash)
        validate_vertex_alignment(accessor, path) if accessor.is_a?(Hash)
        accessor['count'] if accessor.is_a?(Hash)
      end

      def validate_semantic_type(semantic, accessor, path)
        type = accessor['type']
        component = accessor['componentType']
        normalized = accessor.fetch('normalized', false)
        valid = case semantic
                when 'POSITION', 'NORMAL' then type == 'VEC3' && component == 5126
                when 'TANGENT' then type == 'VEC4' && component == 5126
                when /\ATEXCOORD_/ then type == 'VEC2' && (component == 5126 || ([5121,
                                                                                  5123].include?(component) && normalized))
                when /\ACOLOR_/ then %w[VEC3
                                        VEC4].include?(type) && (component == 5126 || ([5121,
                                                                                        5123].include?(component) && normalized))
                when /\AJOINTS_/ then type == 'VEC4' && [5121, 5123].include?(component) && !normalized
                when /\AWEIGHTS_/ then type == 'VEC4' && (component == 5126 || ([5121,
                                                                                 5123].include?(component) && normalized))
                end
        valid ||= quantized_attribute?(semantic, type, component, normalized)
        unless valid
          error(:invalid_attribute_accessor, path,
                "accessor type or componentType is invalid for #{semantic}")
        end
        return unless semantic == 'POSITION' && (!accessor['min'] || !accessor['max'])

        warning(:position_min_max_missing, path, 'POSITION accessor should define min and max')
      end

      def validate_indices(accessor_index, vertex_count, path, compressed: false)
        return unless reference('accessors', accessor_index, path, required: true)

        accessor = array('accessors')[accessor_index]
        return unless accessor.is_a?(Hash)

        unless accessor['type'] == 'SCALAR' && [5121, 5123,
                                                5125].include?(accessor['componentType']) && !accessor.fetch(
                                                  'normalized', false
                                                )
          error(:invalid_indices_accessor, path, 'must be a SCALAR unsigned integer accessor')
        end
        validate_view_target(accessor, 34_963, path)
        return if compressed

        maximum = accessor['max']&.first
        maximum ||= decoded_index_max(accessor_index, path)
        return unless vertex_count.is_a?(Integer) && finite?(maximum) && maximum >= vertex_count

        error(:index_out_of_range, path, 'index maximum must be less than vertex count')
      end

      def decoded_index_max(accessor_index, path)
        document = context.document
        return unless document && document.accessors[accessor_index]
        return if context.send(:meshopt_decode_target_accessor?, accessor_index)

        document.accessors[accessor_index].to_a.max
      rescue Error => e
        error(:indices_unreadable, path, e.message)
        nil
      end

      def validate_target(target, vertex_count, path)
        error(:empty_morph_target, path, 'must contain at least one attribute') if target.empty?
        target.each do |semantic, accessor_index|
          unless MORPH.include?(semantic)
            error(:invalid_morph_semantic, "#{path}/#{semantic}",
                  'must be POSITION, NORMAL, or TANGENT')
          end
          next unless reference('accessors', accessor_index, "#{path}/#{semantic}", required: true)

          accessor = array('accessors')[accessor_index]
          next unless accessor.is_a?(Hash)

          valid = accessor['type'] == 'VEC3' && accessor['componentType'] == 5126
          valid ||= quantized_attribute?(
            semantic,
            accessor['type'],
            accessor['componentType'],
            accessor.fetch('normalized', false),
            morph: true
          )
          error(:invalid_morph_accessor, "#{path}/#{semantic}", 'must be a VEC3 FLOAT accessor') unless valid
          if vertex_count.is_a?(Integer) && accessor['count'] != vertex_count
            error(:morph_count_mismatch, "#{path}/#{semantic}",
                  'count must match primitive attributes')
          end
        end
      end

      def validate_weights(weights, target_count, path)
        unless weights.is_a?(Array) && weights.all? { |weight| finite?(weight) }
          error(:invalid_mesh_weights, path, 'must be an array of finite numbers')
          return
        end
        return unless target_count && weights.length != target_count

        error(:mesh_weights_count_mismatch, path,
              'count must equal morph target count')
      end

      def validate_view_target(accessor, expected, path)
        view = array('bufferViews')[accessor['bufferView']] if accessor['bufferView'].is_a?(Integer)
        return unless view.is_a?(Hash) && view.key?('target') && view['target'] != expected

        error(:buffer_view_target_mismatch, path, 'bufferView target is incompatible with accessor use')
      end

      def validate_vertex_alignment(accessor, path)
        view = array('bufferViews')[accessor['bufferView']] if accessor['bufferView'].is_a?(Integer)
        return unless view.is_a?(Hash)

        absolute = view.fetch('byteOffset', 0)
        offset = accessor.fetch('byteOffset', 0)
        return unless absolute.is_a?(Integer) && offset.is_a?(Integer)
        return if ((absolute + offset) % 4).zero?

        error(:vertex_attribute_misaligned, path, 'vertex attribute absolute offset must be divisible by 4')
      end

      def quantized_attribute?(semantic, type, component, normalized, morph: false)
        return false unless array('extensionsUsed').include?('KHR_mesh_quantization')

        case semantic
        when 'POSITION' then type == 'VEC3' && [5120, 5121, 5122, 5123].include?(component)
        when 'NORMAL' then type == 'VEC3' && [5120, 5122].include?(component) && normalized
        when 'TANGENT' then type == (morph ? 'VEC3' : 'VEC4') && [5120, 5122].include?(component) && normalized
        when /\ATEXCOORD_/ then type == 'VEC2' && [5120, 5121, 5122, 5123].include?(component)
        else false
        end
      end
    end
  end
end
