# frozen_string_literal: true

module Rgltf
  class Writer
    class BufferMerger
      attr_reader :binary, :offsets

      def initialize(document)
        @document = document
        @binary = String.new(encoding: Encoding::BINARY)
        @offsets = []
      end

      def merge!(json)
        append_buffers
        remap_buffer_views!(json)
        remap_meshopt!(json)
        replace_buffers!(json)
        binary
      end

      private

      def append_buffers
        @document.buffers.each do |buffer|
          binary << ("\0" * ((4 - (binary.bytesize % 4)) % 4))
          offsets << binary.bytesize
          binary << buffer_payload(buffer)
        end
      end

      def buffer_payload(buffer)
        return "\0" * buffer.byte_length if buffer.send(:meshopt_decode_target?)

        buffer.bytes.byteslice(0, buffer.byte_length)
      end

      def remap_buffer_views!(json)
        json.fetch('bufferViews', []).each do |view|
          source = view.fetch('buffer')
          view['byteOffset'] = view.fetch('byteOffset', 0) + offsets.fetch(source)
          view['buffer'] = 0
          view.delete('byteOffset') if view['byteOffset'].zero?
        end
      end

      def remap_meshopt!(json)
        json.fetch('bufferViews', []).each do |view|
          meshopt_extensions.each { |name| remap_meshopt_extension!(view.dig('extensions', name)) }
        end
      end

      def meshopt_extensions
        Buffer.const_get(:MESHOPT_EXTENSIONS, false)
      end

      def remap_meshopt_extension!(meshopt)
        return unless meshopt.is_a?(Hash) && meshopt['buffer'].is_a?(Integer)

        source = meshopt.fetch('buffer')
        meshopt['byteOffset'] = meshopt.fetch('byteOffset', 0) + offsets.fetch(source)
        meshopt['buffer'] = 0
      end

      def replace_buffers!(json)
        return json.delete('buffers') if binary.empty?

        json['buffers'] = [{ 'byteLength' => binary.bytesize }]
      end
    end
  end
end
