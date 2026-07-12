# frozen_string_literal: true

module Rgltf
  class Writer
    def initialize(document, validate: true)
      @document = document
      @validate = validate
      return unless validate

      result = Validator.validate(document)
      return if result.errors.empty?

      raise ValidationError, result.errors.map { |issue| "#{issue.path}: #{issue.message}" }.join('; ')
    end

    def to_glb
      json, binary = serialized_payload
      json.fetch('buffers', []).each { |buffer| buffer.delete('uri') }
      GLB.write(JSON.generate(json), binary.empty? ? nil : binary)
    end

    def write_glb(path)
      File.binwrite(path, to_glb)
      path
    rescue Errno::EACCES, Errno::ENOENT => e
      raise MissingResourceError, e.message
    end

    def write_gltf(path, embed: false)
      json, binary = serialized_payload
      unless binary.empty?
        if embed
          json.fetch('buffers').first['uri'] = data_uri(binary)
        else
          extension = File.extname(path)
          basename = File.basename(path, extension)
          bin_path = File.join(File.dirname(path), "#{basename}.bin")
          File.binwrite(bin_path, binary)
          json.fetch('buffers').first['uri'] = File.basename(bin_path)
        end
      end
      File.write(path, JSON.pretty_generate(json) << "\n")
      path
    rescue Errno::EACCES, Errno::ENOENT => e
      raise MissingResourceError, e.message
    end

    private

    def serialized_payload
      copies = {}
      json = deep_copy(@document.raw_json, copies)
      owners = property_owners
      ExtensionSerializer.new(@document, copies).apply!(owners)
      DefaultOmitter.apply!(owners, copies)
      binary = BufferMerger.new(@document).merge!(json)
      validate_serialized!(json) if @validate
      [json, binary]
    end

    def property_owners
      roots = [@document.asset, *@document.class::COLLECTIONS.keys.flat_map do |key|
        @document.public_send(key == 'bufferViews' ? :buffer_views : key)
      end]
      roots.flat_map { |owner| collect_owners(owner) }
    end

    def collect_owners(owner)
      [owner, *owner.nested_properties.flat_map { |child| collect_owners(child) }]
    end

    def deep_copy(value, copies)
      copy = case value
             when Hash then value.to_h { |key, child| [key, deep_copy(child, copies)] }
             when Array then value.map { |child| deep_copy(child, copies) }
             when String then value.dup
             else value
             end
      copies[value.object_id] = copy if value.is_a?(Hash)
      copy
    end

    def data_uri(binary)
      "data:application/octet-stream;base64,#{[binary].pack('m0')}"
    end

    def validate_serialized!(json)
      result = Validator.validate(json)
      return if result.errors.empty?

      message = result.errors.map { |issue| "#{issue.path}: #{issue.message}" }.join('; ')
      raise ValidationError, message
    end
  end
end
