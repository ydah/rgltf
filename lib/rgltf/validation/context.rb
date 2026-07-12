# frozen_string_literal: true

module Rgltf
  module Validation
    class Context
      attr_reader :json, :document, :errors, :warnings

      def initialize(json, document: nil)
        @json = json.is_a?(Hash) ? json : {}
        @document = document
        @errors = []
        @warnings = []
        error(:invalid_document, '', 'glTF root must be an object') unless json.is_a?(Hash)
      end

      def array(key)
        value = json[key]
        return [] if value.nil?
        return value if value.is_a?(Array)

        error(:invalid_type, key, 'must be an array')
        []
      end

      def object(value, path)
        return value if value.is_a?(Hash)

        error(:invalid_type, path, 'must be an object')
        {}
      end

      def reference(collection, value, path, required: false)
        if value.nil?
          error(:missing_reference, path, 'is required') if required
          return false
        end
        return true if value.is_a?(Integer) && value >= 0 && value < array(collection).length

        error(:invalid_reference, path, "must reference an existing #{collection} entry")
        false
      end

      def non_negative_integer(value, path, minimum: 0)
        return true if value.is_a?(Integer) && value >= minimum

        error(:invalid_integer, path, "must be an integer greater than or equal to #{minimum}")
        false
      end

      def finite_number?(value)
        value.is_a?(Numeric) && (!value.respond_to?(:finite?) || value.finite?)
      rescue StandardError
        false
      end

      def numeric_array(value, length, path)
        unless value.is_a?(Array) && value.length == length && value.all? { |entry| finite_number?(entry) }
          error(:invalid_numeric_array, path, "must contain exactly #{length} finite numbers")
          return false
        end
        true
      end

      def error(code, path, message)
        issue = Validator::Issue.new(code:, path:, message:)
        errors << issue unless errors.include?(issue)
      end

      def warning(code, path, message)
        issue = Validator::Issue.new(code:, path:, message:)
        warnings << issue unless warnings.include?(issue)
      end

      def bytes_for_buffer(index)
        return unless document

        buffer = document.buffers[index]
        return if buffer&.send(:meshopt_decode_target?)

        buffer&.bytes
      rescue Error => e
        error(:missing_buffer, "buffers/#{index}", e.message)
        nil
      end

      def bytes_for_image(index)
        return unless document

        document.images[index]&.bytes
      rescue Error => e
        error(:missing_image, "images/#{index}", e.message)
        nil
      end

      def meshopt_decode_target_accessor?(index)
        accessors = json['accessors']
        accessor = accessors[index] if accessors.is_a?(Array) && index.is_a?(Integer)
        return false unless accessor.is_a?(Hash)

        views = json['bufferViews']
        view = views[accessor['bufferView']] if views.is_a?(Array) && accessor['bufferView'].is_a?(Integer)
        return false unless view.is_a?(Hash) && view['buffer'].is_a?(Integer)

        extensions = view['extensions']
        meshopt_extensions = Buffer.const_get(:MESHOPT_EXTENSIONS, false)
        required_extensions = document ? document.extensions_required : json.fetch('extensionsRequired', [])
        required_extensions = [] unless required_extensions.is_a?(Array)
        required = meshopt_extensions & required_extensions
        extensions.is_a?(Hash) && required.any? { |name| extensions[name].is_a?(Hash) }
      end

      private :meshopt_decode_target_accessor?
    end

    class Rule
      def initialize(context)
        @context = context
        @json = context.json
      end

      private

      attr_reader :context

      def array(key) = context.array(key)
      def object(value, path) = context.object(value, path)
      def error(code, path, message) = context.error(code, path, message)
      def warning(code, path, message) = context.warning(code, path, message)
      def reference(collection, value, path, required: false) = context.reference(collection, value, path, required:)
      def finite?(value) = context.finite_number?(value)
    end
  end
end
