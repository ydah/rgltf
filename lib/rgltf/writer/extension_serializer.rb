# frozen_string_literal: true

module Rgltf
  class Writer
    class ExtensionSerializer
      def initialize(document, copies)
        @document = document
        @copies = copies
      end

      def apply!(owners)
        serialize_extensions!(@copies.fetch(@document.raw_json.object_id), :document, @document.extensions)
        owners.each do |owner|
          json = @copies[owner.source_json.object_id]
          next unless json

          serialize_extensions!(json, owner.owner_type, owner.extensions)
        end
      end

      private

      def serialize_extensions!(json, owner_type, extensions)
        return unless json['extensions']

        extensions.each do |name, object|
          next unless @document.extension_registry.registered_on?(name, on: owner_type)

          original = json['extensions'][name]
          serialized = @document.extension_registry.serialize(
            name, object, on: owner_type, doc: @document
          )
          json['extensions'][name] = merge_serialized(original, serialized)
        end
      end

      def merge_serialized(original, serialized)
        if serialized.is_a?(Extension::SerializedProperties)
          return replace_handled_properties(original, serialized.value, serialized.handled_keys)
        end
        return deep_copy(serialized) unless original.is_a?(Hash) && serialized.is_a?(Hash)

        deep_copy(original).merge(deep_copy(serialized))
      end

      def replace_handled_properties(original, replacement, handled_keys)
        return deep_copy(replacement) unless original.is_a?(Hash) && replacement.is_a?(Hash)

        output = deep_copy(original)
        handled_keys.each { |key| output.delete(key) }
        output.merge!(deep_copy(replacement))
      end

      def deep_copy(value)
        case value
        when Hash then value.to_h { |key, child| [key, deep_copy(child)] }
        when Array then value.map { |child| deep_copy(child) }
        when String then value.dup
        else value
        end
      end
    end
  end
end
