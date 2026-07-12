# frozen_string_literal: true

module Rgltf
  module Validation
    class Accessors < Rule
      COMPONENTS = AccessorReader::COMPONENT_TYPES.freeze
      TYPES = AccessorReader::ELEMENT_COUNTS.freeze
      UNSIGNED = [5121, 5123, 5125].freeze

      def validate
        array('accessors').each_with_index { |raw, index| validate_accessor(object(raw, "accessors/#{index}"), index) }
      end

      private

      def validate_accessor(accessor, index)
        path = "accessors/#{index}"
        component = accessor['componentType']
        type = accessor['type']
        count = accessor['count']
        validate_enum(COMPONENTS, component, "#{path}/componentType", :invalid_component_type)
        validate_enum(TYPES, type, "#{path}/type", :invalid_accessor_type)
        context.non_negative_integer(count, "#{path}/count", minimum: 1)
        offset = accessor.fetch('byteOffset', 0)
        context.non_negative_integer(offset, "#{path}/byteOffset")
        if !accessor.key?('bufferView') && accessor.key?('byteOffset') && offset != 0
          error(:accessor_offset_without_buffer_view, "#{path}/byteOffset", 'must be zero without bufferView')
        end
        validate_normalized(accessor, path, component)
        validate_min_max(accessor, path, type)
        has_view = reference('bufferViews', accessor['bufferView'], "#{path}/bufferView") if accessor.key?('bufferView')
        unless accessor.key?('bufferView') || accessor.key?('sparse') || draco_accessor?(index)
          error(:accessor_data_missing, path, 'must define bufferView or sparse')
        end
        validate_view(accessor, path, component, type, count, offset) if has_view
        validate_sparse(accessor['sparse'], path, component, type, count) if accessor.key?('sparse')
      end

      def validate_enum(table, value, path, code)
        error(code, path, 'contains an unsupported value') unless table.key?(value)
      end

      def validate_normalized(accessor, path, component)
        value = accessor['normalized']
        error(:invalid_normalized, "#{path}/normalized", 'must be boolean') if accessor.key?('normalized') && ![true,
                                                                                                                false].include?(value)
        return unless value && ![5120, 5121, 5122, 5123].include?(component)

        error(:invalid_normalized_type, "#{path}/normalized", 'is only valid for 8-bit and 16-bit integers')
      end

      def validate_min_max(accessor, path, type)
        size = TYPES[type]
        %w[min max].each do |key|
          next unless accessor.key?(key) && size

          context.numeric_array(accessor[key], size, "#{path}/#{key}")
        end
        return unless size && accessor['min'].is_a?(Array) && accessor['max'].is_a?(Array)
        return unless accessor['min'].length == size && accessor['max'].length == size

        accessor['min'].zip(accessor['max']).each_with_index do |(minimum, maximum), component_index|
          next unless finite?(minimum) && finite?(maximum) && minimum > maximum

          error(:invalid_accessor_bounds, "#{path}/min/#{component_index}", 'must not exceed max')
        end
      end

      def validate_view(accessor, path, component, type, count, offset)
        unless COMPONENTS.key?(component) && TYPES.key?(type) && count.is_a?(Integer) && count >= 1 && offset.is_a?(Integer) && offset >= 0
          return
        end

        view = array('bufferViews')[accessor['bufferView']]
        return unless view.is_a?(Hash)

        info = COMPONENTS[component]
        absolute = view.fetch('byteOffset', 0).to_i + offset
        unless (absolute % info[:size]).zero?
          error(:accessor_misaligned, "#{path}/byteOffset",
                'absolute offset must align to component size')
        end
        storage_size = AccessorReader.storage_element_size(type, info[:size])
        stride = view['byteStride'] || storage_size
        if stride.is_a?(Integer) && stride < storage_size
          error(:invalid_byte_stride, "bufferViews/#{accessor['bufferView']}/byteStride",
                'must not be smaller than an accessor element')
        end
        return unless view['byteLength'].is_a?(Integer) && stride.is_a?(Integer)

        required = offset + (stride * (count - 1)) + storage_size
        error(:accessor_out_of_bounds, path, 'data exceeds bufferView byteLength') if required > view['byteLength']
      end

      def validate_sparse(raw, path, component, type, accessor_count)
        sparse = object(raw, "#{path}/sparse")
        count = sparse['count']
        context.non_negative_integer(count, "#{path}/sparse/count", minimum: 1)
        if count.is_a?(Integer) && accessor_count.is_a?(Integer) && count > accessor_count
          error(:invalid_sparse_count, "#{path}/sparse/count", 'must not exceed accessor count')
        end
        indices = object(sparse['indices'], "#{path}/sparse/indices")
        values = object(sparse['values'], "#{path}/sparse/values")
        validate_sparse_indices(indices, path, count, accessor_count)
        validate_sparse_values(values, path, count, component, type)
      end

      def validate_sparse_indices(indices, path, count, accessor_count)
        view_ok = reference('bufferViews', indices['bufferView'], "#{path}/sparse/indices/bufferView", required: true)
        type = indices['componentType']
        unless UNSIGNED.include?(type)
          error(:invalid_sparse_index_type, "#{path}/sparse/indices/componentType",
                'must be an unsigned integer type')
        end
        offset = indices.fetch('byteOffset', 0)
        context.non_negative_integer(offset, "#{path}/sparse/indices/byteOffset")
        unless view_ok && UNSIGNED.include?(type) && offset.is_a?(Integer) && offset >= 0 && count.is_a?(Integer) && count >= 1
          return
        end

        view = array('bufferViews')[indices['bufferView']]
        if view.is_a?(Hash) && view.key?('byteStride')
          error(:sparse_buffer_view_stride, "#{path}/sparse/indices/bufferView",
                'bufferView must not define byteStride')
        end
        size = COMPONENTS[type][:size]
        check_sparse_range(view, offset, count * size, "#{path}/sparse/indices")
        absolute = view.fetch('byteOffset', 0).to_i + offset
        unless (absolute % size).zero?
          error(:sparse_indices_misaligned, "#{path}/sparse/indices/byteOffset",
                'absolute offset must align to component size')
        end
        validate_sparse_order(indices['bufferView'], view, offset, count, type, accessor_count, path)
      end

      def validate_sparse_values(values, path, count, component, type)
        view_ok = reference('bufferViews', values['bufferView'], "#{path}/sparse/values/bufferView", required: true)
        offset = values.fetch('byteOffset', 0)
        context.non_negative_integer(offset, "#{path}/sparse/values/byteOffset")
        unless view_ok && COMPONENTS.key?(component) && TYPES.key?(type) && offset.is_a?(Integer) && offset >= 0 && count.is_a?(Integer) && count >= 1
          return
        end

        view = array('bufferViews')[values['bufferView']]
        if view.is_a?(Hash) && view.key?('byteStride')
          error(:sparse_buffer_view_stride, "#{path}/sparse/values/bufferView",
                'bufferView must not define byteStride')
        end
        size = COMPONENTS[component][:size]
        element_size = AccessorReader.storage_element_size(type, size)
        check_sparse_range(view, offset, count * element_size, "#{path}/sparse/values")
        absolute = view.fetch('byteOffset', 0).to_i + offset
        return if (absolute % size).zero?

        error(:sparse_values_misaligned, "#{path}/sparse/values/byteOffset",
              'absolute offset must align to component size')
      end

      def check_sparse_range(view, offset, length, path)
        return unless view.is_a?(Hash) && view['byteLength'].is_a?(Integer)

        error(:sparse_out_of_bounds, path, 'data exceeds bufferView byteLength') if offset + length > view['byteLength']
      end

      def validate_sparse_order(view_index, view, offset, count, type, accessor_count, path)
        bytes = buffer_view_bytes(view_index, view)
        return unless bytes && bytes.bytesize >= offset + (count * COMPONENTS[type][:size])

        values = bytes.byteslice(offset, count * COMPONENTS[type][:size]).unpack("#{COMPONENTS[type][:pack]}*")
        values.each_with_index do |value, index|
          if accessor_count.is_a?(Integer) && value >= accessor_count
            error(:sparse_index_out_of_range, "#{path}/sparse/indices/#{index}",
                  'must be less than accessor count')
          end
          next if index.zero? || value > values[index - 1]

          error(:sparse_indices_not_strictly_increasing, "#{path}/sparse/indices/#{index}",
                'indices must be strictly increasing')
        end
      end

      def buffer_view_bytes(_view_index, view)
        buffer_index = view['buffer']
        bytes = context.bytes_for_buffer(buffer_index) if buffer_index.is_a?(Integer)
        bytes&.byteslice(view.fetch('byteOffset', 0), view['byteLength'])
      rescue TypeError
        nil
      end

      def draco_accessor?(accessor_index)
        return false unless array('extensionsUsed').include?('KHR_draco_mesh_compression')

        array('meshes').any? do |mesh|
          next false unless mesh.is_a?(Hash) && mesh['primitives'].is_a?(Array)

          mesh['primitives'].any? do |primitive|
            next false unless primitive.is_a?(Hash) && primitive.dig('extensions', 'KHR_draco_mesh_compression')

            primitive['indices'] == accessor_index || primitive.fetch('attributes', {}).value?(accessor_index)
          end
        end
      end
    end
  end
end
