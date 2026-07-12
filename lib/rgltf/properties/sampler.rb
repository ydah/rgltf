# frozen_string_literal: true

module Rgltf
  class Sampler < Properties::Base
    FILTERS = {
      9728 => :nearest,
      9729 => :linear,
      9984 => :nearest_mipmap_nearest,
      9985 => :linear_mipmap_nearest,
      9986 => :nearest_mipmap_linear,
      9987 => :linear_mipmap_linear
    }.freeze
    WRAPS = { 33_071 => :clamp_to_edge, 33_648 => :mirrored_repeat, 10_497 => :repeat }.freeze

    attr_reader :mag_filter, :min_filter, :wrap_s, :wrap_t

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :sampler)
      @mag_filter = convert(FILTERS, json['magFilter'], 'magFilter')
      @min_filter = convert(FILTERS, json['minFilter'], 'minFilter')
      @wrap_s = convert(WRAPS, json.fetch('wrapS', 10_497), 'wrapS')
      @wrap_t = convert(WRAPS, json.fetch('wrapT', 10_497), 'wrapT')
    end

    private

    def convert(table, value, property)
      return nil if value.nil?

      table.fetch(value)
    rescue KeyError
      raise FormatError, "sampler #{index} has invalid #{property} #{value.inspect}"
    end
  end
end
