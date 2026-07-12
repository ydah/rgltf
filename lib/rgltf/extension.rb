# frozen_string_literal: true

module Rgltf
  class ExtensionRegistry
    def initialize
      @entries = {}
    end

    def add(name, handler, on:)
      Array(on).each { |owner_type| @entries[[name, owner_type.to_sym]] = handler }
      self
    end

    def known?(name)
      @entries.any? { |(registered_name, _), _| registered_name == name }
    end

    def parse(name, json, on:, owner:, doc:)
      handler = @entries[[name, on.to_sym]]
      handler ? handler.parse(json, owner:, doc:) : json
    end

    def serialize(name, object, on:, doc:)
      handler = @entries[[name, on.to_sym]]
      handler ? handler.serialize(object, doc:) : object
    end

    def registered_on?(name, on:)
      @entries.key?([name, on.to_sym])
    end

    def names
      @entries.keys.map(&:first).uniq.freeze
    end

    def decode_primitive(primitive, doc:)
      primitive.extensions.reduce(primitive) do |current, (name, _value)|
        handler = @entries[[name, :primitive]]
        if handler.respond_to?(:decode_primitive)
          handler.decode_primitive(current, doc:) || current
        else
          current
        end
      end
    end
  end

  class Extension
    SerializedProperties = Struct.new(:value, :handled_keys, keyword_init: true)

    class << self
      def register(name, on:)
        Rgltf.default_extensions.add(name, self, on:)
      end

      def parse(json, owner:, doc:)
        json
      end

      def serialize(object, doc:)
        object
      end

      def serialize_properties(value, handled_keys:)
        SerializedProperties.new(value:, handled_keys: Array(handled_keys).map(&:to_s).freeze).freeze
      end

      def decode_primitive(primitive, doc:)
        primitive
      end
    end
  end

  class << self
    def default_extensions
      @default_extensions ||= ExtensionRegistry.new
    end
  end
end
