# frozen_string_literal: true

module Rgltf
  class Builder
    module AccessorData
      private

      def add_matrix_padding(source, type, component_size, count)
        dimension = AccessorReader::MATRIX_DIMENSIONS[type]
        return source unless dimension && component_size < 4

        column_size = dimension * component_size
        column_padding = (4 - (column_size % 4)) % 4
        output = String.new(encoding: Encoding::BINARY)
        offset = 0
        count.times do
          dimension.times do
            output << source.byteslice(offset, column_size) << ("\0" * column_padding)
            offset += column_size
          end
        end
        output
      end

      def add_min_max(value, source, info, component_count)
        elements = source.unpack("#{info.fetch(:pack)}*").each_slice(component_count).to_a
        return if elements.empty?

        value['min'] = extrema(elements, component_count, &:min)
        value['max'] = extrema(elements, component_count, &:max)
      end

      def extrema(elements, component_count)
        Array.new(component_count) do |component|
          yield elements.map { |element| element[component] }
        end
      end
    end
  end
end
