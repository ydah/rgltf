# frozen_string_literal: true

module Rgltf
  class Texture < Properties::Base
    attr_reader :sampler, :source

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :texture)
      @sampler = optional_reference(document, :samplers, json['sampler'], "textures/#{index}/sampler")
      @source = optional_reference(document, :images, json['source'], "textures/#{index}/source")
    end

    private

    def optional_reference(document, collection, value, path)
      value.nil? ? nil : document.fetch_reference(collection, value, path)
    end
  end
end
