# frozen_string_literal: true

module Rgltf
  class Builder
    module Accessors
      def accessor(type, component_type, packed, min_max: false, target: :array_buffer, **properties)
        type_name = type.to_s.upcase
        info = AccessorReader::COMPONENTS_BY_SYMBOL.fetch(component_type.to_sym)
        component_count = AccessorReader::ELEMENT_COUNTS.fetch(type_name)
        element_size = info[:size] * component_count
        source = packed.b
        unless (source.bytesize % element_size).zero?
          raise ArgumentError,
                'accessor byte length must be divisible by its element size'
        end

        count = source.bytesize / element_size
        stored = add_matrix_padding(source, type_name, info[:size], count)
        view_index = append_buffer_view(stored, target: target && TARGETS.fetch(target.to_sym))
        value = accessor_properties(type, component_type, count:, **properties)
        value['bufferView'] = view_index
        add_min_max(value, source, info, component_count) if min_max
        handle(:accessor, append('accessors', value), buffer_view_index: view_index)
      rescue KeyError => e
        raise ArgumentError, "unsupported accessor type: #{e.message}"
      end

      def buffer_view(bytes, byte_stride: nil, target: nil, name: nil, extensions: nil, extras: nil)
        target_number = target && TARGETS.fetch(target.to_sym)
        index = append_buffer_view(bytes.b, target: target_number, byte_stride:, name:, extensions:, extras:)
        handle(:buffer_view, index)
      rescue KeyError
        raise ArgumentError, "unsupported buffer view target #{target.inspect}"
      end

      def accessor_from_view(type, component_type, buffer_view:, count:, byte_offset: 0,
                             normalized: false, min: nil, max: nil, **properties)
        value = accessor_properties(type, component_type, count:, byte_offset:, normalized:, min:, max:, **properties)
        value['bufferView'] = reference(buffer_view, :buffer_view)
        handle(:accessor, append('accessors', value), buffer_view_index: buffer_view.index)
      end

      def sparse_accessor(type, component_type, count:, indices:, values:, index_component_type: :u16,
                          base: nil, normalized: false, sparse_extensions: nil, sparse_extras: nil,
                          indices_extensions: nil, indices_extras: nil,
                          values_extensions: nil, values_extras: nil, **properties)
        index_info = sparse_index_info(index_component_type)
        index_bytes = indices.is_a?(String) ? indices.b : Array(indices).pack("#{index_info.fetch(:pack)}*")
        unless (index_bytes.bytesize % index_info.fetch(:size)).zero?
          raise ArgumentError, 'sparse index byte length must be divisible by its component size'
        end

        sparse_count = index_bytes.bytesize / index_info.fetch(:size)
        value_info = AccessorReader::COMPONENTS_BY_SYMBOL.fetch(component_type.to_sym)
        type_name = type.to_s.upcase
        component_count = AccessorReader::ELEMENT_COUNTS.fetch(type_name)
        expected_size = sparse_count * component_count * value_info.fetch(:size)
        unless values.bytesize == expected_size
          raise ArgumentError,
                'sparse value byte length does not match its indices'
        end

        value_bytes = add_matrix_padding(values.b, type_name, value_info.fetch(:size), sparse_count)
        sparse = sparse_properties(index_bytes, value_bytes, index_info, sparse_count,
                                   sparse_extensions:, sparse_extras:, indices_extensions:,
                                   indices_extras:, values_extensions:, values_extras:)
        value = accessor_properties(type, component_type, count:, normalized:, **properties)
        view_index = append_sparse_base(value, base, type_name, value_info, count)
        value['sparse'] = sparse
        handle(:accessor, append('accessors', value), buffer_view_index: view_index)
      rescue KeyError => e
        raise ArgumentError, "unsupported sparse accessor type: #{e.message}"
      end

      private

      def sparse_index_info(component_type)
        symbol = component_type.to_sym
        raise ArgumentError, 'sparse indices must use u8, u16, or u32' unless %i[u8 u16 u32].include?(symbol)

        AccessorReader::COMPONENTS_BY_SYMBOL.fetch(symbol)
      end

      def sparse_properties(index_bytes, value_bytes, info, count, sparse_extensions:, sparse_extras:,
                            indices_extensions:, indices_extras:, values_extensions:, values_extras:)
        indices = { 'bufferView' => append_buffer_view(index_bytes, target: nil),
                    'componentType' => info.fetch(:number) }
        add_extension_properties(indices, indices_extensions, indices_extras)
        values = { 'bufferView' => append_buffer_view(value_bytes, target: nil) }
        add_extension_properties(values, values_extensions, values_extras)
        { 'count' => count, 'indices' => indices, 'values' => values }.tap do |sparse|
          add_extension_properties(sparse, sparse_extensions, sparse_extras)
        end
      end

      def add_extension_properties(value, extensions, extras)
        value['extensions'] = extensions if extensions
        value['extras'] = extras unless extras.nil?
      end

      def append_sparse_base(value, base, type_name, info, count)
        return unless base

        component_count = AccessorReader::ELEMENT_COUNTS.fetch(type_name)
        expected_size = count * component_count * info.fetch(:size)
        unless base.bytesize == expected_size
          raise ArgumentError,
                'sparse base byte length does not match accessor count'
        end

        view_index = append_buffer_view(add_matrix_padding(base.b, type_name, info.fetch(:size), count), target: nil)
        value['bufferView'] = view_index
        view_index
      end

      def accessor_properties(type, component_type, count:, byte_offset: 0, normalized: false,
                              min: nil, max: nil, **properties)
        info = AccessorReader::COMPONENTS_BY_SYMBOL.fetch(component_type.to_sym)
        type_name = type.to_s.upcase
        AccessorReader::ELEMENT_COUNTS.fetch(type_name)
        value = { 'componentType' => info.fetch(:number), 'count' => count, 'type' => type_name }
        value['byteOffset'] = byte_offset unless byte_offset.zero?
        value['normalized'] = true if normalized
        value['min'] = min if min
        value['max'] = max if max
        value.merge!(stringify_properties(properties))
      end
    end
  end
end
