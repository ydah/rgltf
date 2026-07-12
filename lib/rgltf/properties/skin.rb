# frozen_string_literal: true

module Rgltf
  class Skin < Properties::Base
    attr_reader :joints, :inverse_bind_matrices, :skeleton

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :skin)
      @joints = json.fetch('joints').each_with_index.map do |node_index, joint_index|
        document.fetch_reference(:nodes, node_index, "skins/#{index}/joints/#{joint_index}")
      end.freeze
      @inverse_bind_matrices = optional_reference(document, :accessors, json['inverseBindMatrices'],
                                                  "skins/#{index}/inverseBindMatrices")
      @skeleton = optional_reference(document, :nodes, json['skeleton'], "skins/#{index}/skeleton")
    rescue KeyError => e
      raise FormatError, "invalid skin #{index}: #{e.message}"
    end

    private

    def optional_reference(document, collection, value, path)
      value.nil? ? nil : document.fetch_reference(collection, value, path)
    end
  end
end
