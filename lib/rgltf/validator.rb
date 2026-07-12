# frozen_string_literal: true

require_relative 'validation/context'
require_relative 'validation/root_asset_extensions'
require_relative 'validation/buffers'
require_relative 'validation/accessors'
require_relative 'validation/images_materials'
require_relative 'validation/meshes'
require_relative 'validation/scenes_nodes'
require_relative 'validation/skins'
require_relative 'validation/animations'
require_relative 'validation/cameras'

module Rgltf
  class Validator
    Issue = Struct.new(:code, :path, :message, keyword_init: true)
    Result = Struct.new(:errors, :warnings, keyword_init: true) do
      def valid?
        errors.empty?
      end
    end

    RULES = [
      Validation::RootAssetExtensions,
      Validation::Buffers,
      Validation::Accessors,
      Validation::ImagesMaterials,
      Validation::Meshes,
      Validation::ScenesNodes,
      Validation::Skins,
      Validation::Animations,
      Validation::Cameras
    ].freeze

    class << self
      def validate(value)
        document = value if value.respond_to?(:raw_json)
        json = document ? document.raw_json : value
        context = Validation::Context.new(json, document:)
        RULES.each { |rule| run_rule(rule, context) }
        Result.new(errors: context.errors.freeze, warnings: context.warnings.freeze)
      end

      private

      def run_rule(rule, context)
        rule.new(context).validate
      rescue StandardError => e
        context.error(:validation_rule_failure, '', "#{rule.name.split('::').last} could not validate: #{e.message}")
      end
    end
  end
end
