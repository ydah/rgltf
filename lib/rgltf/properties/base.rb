# frozen_string_literal: true

module Rgltf
  module Properties
    class Base
      attr_reader :name, :extensions, :extras, :index, :owner_type, :source_json

      def initialize(json, document:, index: nil, owner_type: nil)
        @document = document
        @source_json = json
        @index = index
        @name = json['name']
        @extras = json['extras']
        @raw_extensions = json.fetch('extensions', {})
        @extensions = {}
        @owner_type = owner_type
      end

      def extension(name)
        extensions[name]
      end

      def parse_extensions!
        return self if @extensions_parsed

        @extensions = @raw_extensions.each_with_object({}) do |(name, value), parsed|
          parsed[name] = @document.extension_registry.parse(
            name,
            value,
            on: @owner_type,
            owner: self,
            doc: @document
          )
        end.freeze
        @extensions_parsed = true
        nested_properties.each(&:parse_extensions!)
        self
      end

      def nested_properties
        []
      end
    end
  end
end
