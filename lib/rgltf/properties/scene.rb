# frozen_string_literal: true

module Rgltf
  class Scene < Properties::Base
    attr_reader :nodes

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :scene)
      @nodes = json.fetch('nodes', []).each_with_index.map do |node_index, node_position|
        document.fetch_reference(:nodes, node_index, "scenes/#{index}/nodes/#{node_position}")
      end.freeze
    end
  end
end
