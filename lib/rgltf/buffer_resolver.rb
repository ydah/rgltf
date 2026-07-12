# frozen_string_literal: true

require 'uri'

module Rgltf
  class BufferResolver
    DATA_URI_PATTERN = /\Adata:([^,]*?),(.*)\z/m

    def initialize(base_dir:, glb_bin: nil, supplied_buffers: nil)
      @base_dir = base_dir && File.expand_path(base_dir)
      @glb_bin = glb_bin&.b
      @supplied_buffers = supplied_buffers
      @cache = {}
    end

    def resolve(buffer)
      return @cache[buffer.index] if @cache.key?(buffer.index)

      bytes = supplied(buffer.index) || resolve_uri(buffer)
      if bytes.bytesize < buffer.byte_length
        raise FormatError,
              "buffer #{buffer.index} is shorter than byteLength (#{bytes.bytesize} < #{buffer.byte_length})"
      end

      @cache[buffer.index] = bytes.b.freeze
    end

    def release!
      @cache.clear
      @glb_bin = nil
      @supplied_buffers = nil
    end

    def resolve_resource(uri)
      return decode_data_uri(uri) if uri.start_with?('data:')

      resolve_external(uri)
    end

    def supplied?(index)
      return index.zero? if @supplied_buffers.is_a?(String)
      return false unless @supplied_buffers.respond_to?(:[])
      return false if @supplied_buffers.respond_to?(:key?) && !@supplied_buffers.key?(index)

      !@supplied_buffers[index].nil?
    rescue StandardError
      false
    end

    private :supplied?

    private

    def supplied(index)
      return unless supplied?(index)

      value = @supplied_buffers.is_a?(String) ? @supplied_buffers : @supplied_buffers[index]
      value&.b
    end

    def resolve_uri(buffer)
      return @glb_bin if buffer.uri.nil? && buffer.index.zero? && @glb_bin
      return decode_data_uri(buffer.uri) if buffer.uri&.start_with?('data:')
      return resolve_external(buffer.uri) if buffer.uri

      raise MissingResourceError, "buffer #{buffer.index} has no URI or GLB BIN chunk"
    end

    def decode_data_uri(uri)
      match = DATA_URI_PATTERN.match(uri)
      raise FormatError, 'invalid data URI' unless match

      metadata, payload = match.captures
      decoded_payload = URI::DEFAULT_PARSER.unescape(payload)
      metadata.split(';').include?('base64') ? decoded_payload.unpack1('m0') : decoded_payload
    rescue ArgumentError => e
      raise FormatError, "invalid data URI: #{e.message}"
    end

    def resolve_external(uri)
      raise MissingResourceError, 'cannot resolve external resource without base_dir' unless @base_dir

      decoded = URI.decode_www_form_component(uri)
      path = File.expand_path(decoded, @base_dir)
      base_prefix = @base_dir.end_with?(File::SEPARATOR) ? @base_dir : "#{@base_dir}#{File::SEPARATOR}"
      unless path == @base_dir || path.start_with?(base_prefix)
        raise MissingResourceError, "external resource escapes base_dir: #{uri}"
      end

      File.binread(path)
    rescue Errno::ENOENT, Errno::EACCES => e
      raise MissingResourceError, e.message
    end
  end
end
