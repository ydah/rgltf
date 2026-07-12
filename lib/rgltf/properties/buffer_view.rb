# frozen_string_literal: true

module Rgltf
  class BufferView < Properties::Base
    TARGETS = { 34_962 => :array_buffer, 34_963 => :element_array_buffer }.freeze

    attr_reader :buffer, :byte_offset, :byte_length, :byte_stride, :target

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :buffer_view)
      @buffer = document.fetch_reference(:buffers, json.fetch('buffer'), "bufferViews/#{index}/buffer")
      @byte_offset = json.fetch('byteOffset', 0)
      @byte_length = json.fetch('byteLength')
      @byte_stride = json['byteStride']
      @target = TARGETS.fetch(json['target'], json['target'])
    end
  end
end
