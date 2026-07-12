# frozen_string_literal: true

module Rgltf
  class Builder
    module DocumentProperties
      def extensions_used(*names)
        @json['extensionsUsed'] = names.flatten.map(&:to_s).uniq
        self
      end

      def extensions_required(*names)
        values = names.flatten.map(&:to_s).uniq
        @json['extensionsRequired'] = values
        @json['extensionsUsed'] = (@json.fetch('extensionsUsed', []) | values)
        self
      end

      def extension(name, value, required: false)
        string_name = name.to_s
        (@json['extensions'] ||= {})[string_name] = value
        @json['extensionsUsed'] = (@json.fetch('extensionsUsed', []) | [string_name])
        extensions_required(string_name) if required
        self
      end

      def extras(value)
        @json['extras'] = value
        self
      end
    end
  end
end
