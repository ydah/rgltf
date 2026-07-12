# frozen_string_literal: true

module Rgltf
  class Image < Properties::Base
    attr_reader :mime_type, :buffer_view

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :image)
      @source_uri = json['uri']
      @mime_type = json['mimeType']
      @buffer_view = if json['bufferView'].nil?
                       nil
                     else
                       document.fetch_reference(:buffer_views, json['bufferView'], "images/#{index}/bufferView")
                     end
    end

    def uri
      @source_uri unless @source_uri&.start_with?('data:')
    end

    def source?
      buffer_view || @source_uri
    end

    def bytes
      @bytes ||= begin
        data = if buffer_view
                 buffer_view.buffer.bytes.byteslice(buffer_view.byte_offset, buffer_view.byte_length)
               elsif @source_uri
                 @document.buffer_resolver.resolve_resource(@source_uri)
               else
                 raise MissingResourceError, "image #{index} has neither uri nor bufferView"
               end
        raise FormatError, "image #{index} could not be read" unless data
        if buffer_view && data.bytesize != buffer_view.byte_length
          raise FormatError, "image #{index} exceeds its buffer"
        end

        data.b.freeze
      end
    end

    def release!
      @bytes = nil
    end
  end
end
