# frozen_string_literal: true

module Rgltf
  class Asset < Properties::Base
    attr_reader :copyright, :generator, :version, :min_version

    def initialize(json, document:)
      super(json, document:, owner_type: :asset)
      @copyright = json['copyright']
      @generator = json['generator']
      @version = json['version']
      @min_version = json['minVersion']
    end
  end
end
