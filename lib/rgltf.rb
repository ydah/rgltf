# frozen_string_literal: true

require 'json'

require_relative 'rgltf/version'
require_relative 'rgltf/errors'
require_relative 'rgltf/glb'
require_relative 'rgltf/extension'
require_relative 'rgltf/buffer_resolver'
require_relative 'rgltf/accessor_reader'
require_relative 'rgltf/properties'
require_relative 'rgltf/document'
require_relative 'rgltf/extensions/khr_materials_unlit'
require_relative 'rgltf/extensions/khr_texture_transform'
require_relative 'rgltf/extensions/khr_lights_punctual'
require_relative 'rgltf/extensions/khr_materials_emissive_strength'
require_relative 'rgltf/validator'
require_relative 'rgltf/writer/default_omitter'
require_relative 'rgltf/writer/extension_serializer'
require_relative 'rgltf/writer/buffer_merger'
require_relative 'rgltf/writer'
require_relative 'rgltf/builder'

module Rgltf
  class << self
    def load(source, base_dir: nil, **options)
      data, inferred_base_dir, inferred_format = read_source(source)
      base_dir ||= inferred_base_dir

      if inferred_format == :glb
        raise FormatError, 'not a GLB (bad magic)' unless glb?(data)

        load_glb(data, base_dir:, **options)
      elsif glb?(data)
        load_glb(data, base_dir:, **options)
      else
        load_json(data, base_dir:, **options)
      end
    rescue Errno::ENOENT, Errno::EACCES => e
      raise MissingResourceError, e.message
    rescue Error
      raise
    rescue StandardError => e
      raise FormatError, "could not load glTF: #{e.message}"
    end

    def load_glb(data, base_dir: nil, **options)
      json, bin = GLB.read(binary_string(data))
      load_json(json, base_dir:, glb_bin: bin, **options)
    rescue Error
      raise
    rescue StandardError => e
      raise FormatError, "could not load GLB: #{e.message}"
    end

    def load_json(json, base_dir: nil, buffers: nil, glb_bin: nil, lazy: true,
                  extensions: default_extensions, validate: false,
                  strict_extensions: true)
      parsed = json.is_a?(Hash) ? deep_copy(json) : JSON.parse(string_data(json))
      validate_before_build!(parsed, supplied_buffers: buffers) if validate
      Document.new(
        parsed,
        base_dir:,
        supplied_buffers: buffers,
        glb_bin:,
        lazy:,
        extension_registry: extensions,
        validate:,
        strict_extensions:
      )
    rescue JSON::ParserError => e
      raise FormatError, "invalid glTF JSON: #{e.message}"
    rescue FormatError => e
      raise ValidationError, e.message if validate

      raise
    rescue Error
      raise
    rescue StandardError => e
      raise FormatError, "could not load glTF JSON: #{e.message}"
    end

    private

    def read_source(source)
      return [source.read, nil, nil] if source.respond_to?(:read)

      value = string_data(source)
      stripped = value.lstrip
      return [value, nil, nil] if glb?(value.b) || stripped.start_with?('{', '[')

      format = :glb if File.extname(value).casecmp?('.glb')
      [File.binread(value), File.dirname(File.expand_path(value)), format]
    end

    def string_data(value)
      return value.to_str if value.respond_to?(:to_str)

      raise ArgumentError, 'expected a path, String, or IO-like object'
    end

    def binary_string(value)
      string_data(value).b
    end

    def glb?(data)
      data.bytesize >= 4 && data.byteslice(0, 4).unpack1('L<') == GLB::MAGIC
    end

    def deep_copy(value)
      Marshal.load(Marshal.dump(value))
    end

    def validate_before_build!(json, supplied_buffers: nil)
      result = Validator.validate(json)
      errors = filter_supplied_buffer_errors(result.errors, supplied_buffers)
      return if errors.empty?

      message = errors.map { |issue| "#{issue.path}: #{issue.message}" }.join('; ')
      raise ValidationError, message
    end

    def filter_supplied_buffer_errors(errors, supplied_buffers)
      return errors unless supplied_buffers

      resolver = BufferResolver.new(base_dir: nil, supplied_buffers:)
      errors.reject do |issue|
        match = %r{\Abuffers/(\d+)\z}.match(issue.path) if issue.code == :missing_buffer
        match && resolver.send(:supplied?, match[1].to_i)
      end
    end
  end
end
