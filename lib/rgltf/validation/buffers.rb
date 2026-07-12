# frozen_string_literal: true

module Rgltf
  module Validation
    class Buffers < Rule
      TARGETS = [34_962, 34_963].freeze

      def validate
        validate_buffers
        validate_views
      end

      private

      def validate_buffers
        array('buffers').each_with_index do |raw, index|
          buffer = object(raw, "buffers/#{index}")
          if buffer.key?('uri') && (!buffer['uri'].is_a?(String) || buffer['uri'].empty?)
            error(:invalid_buffer_uri, "buffers/#{index}/uri", 'must be a non-empty string')
          end
          length = buffer['byteLength']
          context.non_negative_integer(length, "buffers/#{index}/byteLength", minimum: 1)
          validate_raw_resource(buffer, index)
          next unless length.is_a?(Integer) && length.positive?

          bytes = context.bytes_for_buffer(index)
          if bytes && bytes.bytesize < length
            error(:buffer_too_short, "buffers/#{index}", 'resolved bytes are shorter than byteLength')
          end
        end
      end

      def validate_raw_resource(buffer, index)
        return if context.document || index.zero? || buffer['uri'].is_a?(String)
        return if required_meshopt_target?(buffer, index)

        error(:missing_buffer, "buffers/#{index}", "buffer #{index} has no URI or GLB BIN chunk")
      end

      def required_meshopt_target?(buffer, index)
        names = Buffer.const_get(:MESHOPT_EXTENSIONS, false)
        required = @json['extensionsRequired']
        return false unless required.is_a?(Array)

        required_names = names & required
        return true if required_names.any? { |name| buffer.dig('extensions', name, 'fallback') == true }

        array('bufferViews').any? do |view|
          next false unless view.is_a?(Hash) && view['buffer'] == index

          extensions = view['extensions']
          extensions.is_a?(Hash) && required_names.any? { |name| extensions[name].is_a?(Hash) }
        end
      end

      def validate_views
        array('bufferViews').each_with_index do |raw, index|
          view = object(raw, "bufferViews/#{index}")
          path = "bufferViews/#{index}"
          reference('buffers', view['buffer'], "#{path}/buffer", required: true)
          offset = view.fetch('byteOffset', 0)
          length = view['byteLength']
          context.non_negative_integer(offset, "#{path}/byteOffset")
          context.non_negative_integer(length, "#{path}/byteLength", minimum: 1)
          validate_stride(view['byteStride'], "#{path}/byteStride") if view.key?('byteStride')
          validate_target(view['target'], "#{path}/target") if view.key?('target')
          validate_range(view, offset, length, path)
        end
      end

      def validate_stride(stride, path)
        return if stride.is_a?(Integer) && stride.between?(4, 252) && (stride % 4).zero?

        error(:invalid_byte_stride, path, 'must be 4..252 and divisible by 4')
      end

      def validate_target(target, path)
        return if TARGETS.include?(target)

        error(:invalid_buffer_view_target, path, 'must be ARRAY_BUFFER or ELEMENT_ARRAY_BUFFER')
      end

      def validate_range(view, offset, length, path)
        return unless offset.is_a?(Integer) && offset >= 0 && length.is_a?(Integer) && length >= 1
        return unless view['buffer'].is_a?(Integer)

        buffer = array('buffers')[view['buffer']]
        return unless buffer.is_a?(Hash) && buffer['byteLength'].is_a?(Integer)
        return if offset + length <= buffer['byteLength']

        error(:buffer_view_out_of_bounds, path, 'byte range exceeds buffer byteLength')
      end
    end
  end
end
