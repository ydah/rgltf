# frozen_string_literal: true

module Rgltf
  class Buffer < Properties::Base
    MESHOPT_EXTENSIONS = %w[EXT_meshopt_compression KHR_meshopt_compression].freeze
    private_constant :MESHOPT_EXTENSIONS

    attr_reader :uri, :byte_length

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :buffer)
      @uri = json['uri']
      @byte_length = json.fetch('byteLength')
    end

    def bytes
      @document.buffer_resolver.resolve(self)
    end

    def meshopt_decode_target?
      return false if uri || !index&.positive?
      return false if @document.buffer_resolver.send(:supplied?, index)

      meshopt_fallback? || referenced_as_meshopt_target?
    end

    def meshopt_fallback?
      required_meshopt_extensions.any? do |name|
        source_json.dig('extensions', name, 'fallback') == true
      end
    end

    def referenced_as_meshopt_target?
      @document.raw_json.fetch('bufferViews', []).any? do |view|
        next false unless view.is_a?(Hash) && view['buffer'] == index

        extensions = view['extensions']
        extensions.is_a?(Hash) && required_meshopt_extensions.any? { |name| extensions[name].is_a?(Hash) }
      end
    end

    def required_meshopt_extensions
      required = @document.extensions_required
      required.is_a?(Array) ? MESHOPT_EXTENSIONS & required : []
    end

    private :meshopt_decode_target?, :meshopt_fallback?, :referenced_as_meshopt_target?,
            :required_meshopt_extensions
  end
end
