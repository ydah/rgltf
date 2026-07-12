# frozen_string_literal: true

module Rgltf
  module Validation
    class RootAssetExtensions < Rule
      ROOT_ARRAYS = %w[accessors animations buffers bufferViews cameras images materials meshes nodes
                       samplers scenes skins textures extensionsUsed extensionsRequired].freeze

      def validate
        validate_root_arrays
        validate_asset
        validate_extensions
        validate_extension_shapes(@json)
        reference('scenes', @json['scene'], 'scene') if @json.key?('scene')
      end

      private

      def validate_root_arrays
        ROOT_ARRAYS.each do |key|
          next unless @json.key?(key)

          if @json[key].is_a?(Array)
            error(:empty_root_collection, key, 'must not be empty when present') if @json[key].empty?
            next
          end

          error(:invalid_type, key, 'must be an array')
        end
        return unless @json.key?('extensions') && !@json['extensions'].is_a?(Hash)

        error(:invalid_type, 'extensions',
              'must be an object')
      end

      def validate_asset
        unless @json.key?('asset')
          error(:asset_missing, 'asset', 'is required')
          return
        end
        asset = object(@json['asset'], 'asset')
        version = asset['version']
        unless version.is_a?(String) && version.match?(/\A2\.\d+\z/)
          error(:invalid_asset_version, 'asset/version', 'must identify glTF 2.x')
        end
        min = asset['minVersion']
        %w[copyright generator].each do |key|
          error(:invalid_type, "asset/#{key}", 'must be a string') if asset.key?(key) && !asset[key].is_a?(String)
        end
        return if min.nil?

        unless min.is_a?(String) && min.match?(/\A2\.\d+\z/)
          error(:invalid_min_version, 'asset/minVersion', 'must identify glTF 2.x')
          return
        end
        return unless version.is_a?(String) && version.match?(/\A2\.\d+\z/)

        comparison = min.split('.').map(&:to_i) <=> version.split('.').map(&:to_i)
        return if comparison && comparison <= 0

        error(:invalid_min_version, 'asset/minVersion', 'must not exceed asset version')
      end

      def validate_extensions
        used = string_set('extensionsUsed')
        required = string_set('extensionsRequired')
        (required - used).each do |name|
          error(:required_extension_not_used, 'extensionsRequired', "#{name} must also appear in extensionsUsed")
        end
        collect_extension_names(@json).uniq.each do |name|
          unless used.include?(name)
            warning(:undeclared_extension, 'extensionsUsed',
                    "#{name} is used but not declared")
          end
        end
        registry = context.document&.extension_registry
        return unless registry

        required.reject { |name| registry.known?(name) }.each do |name|
          warning(:unsupported_required_extension, 'extensionsRequired', "#{name} is not registered")
        end
      end

      def string_set(key)
        values = array(key)
        values.each_with_index do |value, index|
          error(:invalid_extension_name, "#{key}/#{index}", 'must be a string') unless value.is_a?(String)
        end
        duplicates = values.select { |value| values.count(value) > 1 }.uniq
        duplicates.each { |value| error(:duplicate_extension, key, "contains duplicate #{value.inspect}") }
        values.grep(String)
      end

      def collect_extension_names(value, names = [])
        case value
        when Hash
          names.concat(value['extensions'].keys.grep(String)) if value['extensions'].is_a?(Hash)
          value.each_value { |child| collect_extension_names(child, names) }
        when Array
          value.each { |child| collect_extension_names(child, names) }
        end
        names
      end

      def validate_extension_shapes(value, path = '')
        case value
        when Hash
          extensions = value['extensions']
          if value.key?('extensions') && !extensions.is_a?(Hash)
            error(:invalid_extensions, join(path, 'extensions'), 'must be an object')
          elsif extensions
            extensions.each do |name, payload|
              unless name.is_a?(String) && !name.empty?
                error(:invalid_extension_name, join(path, 'extensions'),
                      'extension names must be non-empty strings')
              end
              unless payload.is_a?(Hash)
                error(:invalid_extension_payload, join(path, "extensions/#{name}"),
                      'must be an object')
              end
            end
          end
          value.each { |key, child| validate_extension_shapes(child, join(path, key)) }
        when Array
          value.each_with_index { |child, index| validate_extension_shapes(child, join(path, index)) }
        end
      end

      def join(path, segment)
        path.empty? ? segment.to_s : "#{path}/#{segment}"
      end
    end
  end
end
