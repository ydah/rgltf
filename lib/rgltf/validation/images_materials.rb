# frozen_string_literal: true

module Rgltf
  module Validation
    class ImagesMaterials < Rule
      IMAGE_SIGNATURES = {
        'image/png' => "\x89PNG\r\n\x1A\n".b,
        'image/jpeg' => "\xFF\xD8\xFF".b,
        'image/webp' => 'RIFF'.b,
        'image/ktx2' => "\xABKTX 20\xBB\r\n\x1A\n".b
      }.freeze
      FILTERS = [9728, 9729, 9984, 9985, 9986, 9987].freeze
      WRAPS = [33_071, 33_648, 10_497].freeze

      def validate
        validate_images
        validate_samplers
        validate_textures
        array('materials').each_with_index { |raw, index| validate_material(object(raw, "materials/#{index}"), index) }
      end

      private

      def validate_images
        array('images').each_with_index do |raw, index|
          image = object(raw, "images/#{index}")
          path = "images/#{index}"
          uri = image.key?('uri')
          view = image.key?('bufferView')
          error(:image_source_missing, path, 'must define exactly one of uri or bufferView') unless uri ^ view
          if uri && (!image['uri'].is_a?(String) || image['uri'].empty?)
            error(:invalid_type, "#{path}/uri",
                  'must be a non-empty string')
          end
          reference('bufferViews', image['bufferView'], "#{path}/bufferView") if view
          buffer_view = array('bufferViews')[image['bufferView']] if image['bufferView'].is_a?(Integer)
          if buffer_view.is_a?(Hash) && buffer_view.key?('target')
            error(:image_buffer_view_target, "#{path}/bufferView", 'image bufferView must not define target')
          end
          mime = image['mimeType']
          error(:image_mime_missing, "#{path}/mimeType", 'is required with bufferView images') if view && mime.nil?
          if mime && !allowed_mimes.include?(mime)
            error(:invalid_image_mime, "#{path}/mimeType",
                  'contains a MIME type unavailable to this document')
          end
          validate_image_signature(index, mime, path) if allowed_mimes.include?(mime)
        end
      end

      def validate_image_signature(index, mime, path)
        bytes = context.bytes_for_image(index)
        return unless bytes
        return if bytes.start_with?(IMAGE_SIGNATURES[mime])

        error(:image_mime_mismatch, path, "bytes do not match #{mime}")
      end

      def allowed_mimes
        @allowed_mimes ||= begin
          values = %w[image/png image/jpeg]
          values << 'image/webp' if array('extensionsUsed').include?('EXT_texture_webp')
          values << 'image/ktx2' if array('extensionsUsed').include?('KHR_texture_basisu')
          values
        end
      end

      def validate_samplers
        array('samplers').each_with_index do |raw, index|
          sampler = object(raw, "samplers/#{index}")
          check_enum(sampler, 'magFilter', [9728, 9729], "samplers/#{index}")
          check_enum(sampler, 'minFilter', FILTERS, "samplers/#{index}")
          check_enum(sampler, 'wrapS', WRAPS, "samplers/#{index}")
          check_enum(sampler, 'wrapT', WRAPS, "samplers/#{index}")
        end
      end

      def validate_textures
        array('textures').each_with_index do |raw, index|
          texture = object(raw, "textures/#{index}")
          reference('samplers', texture['sampler'], "textures/#{index}/sampler") if texture.key?('sampler')
          reference('images', texture['source'], "textures/#{index}/source") if texture.key?('source')
        end
      end

      def validate_material(material, index)
        path = "materials/#{index}"
        pbr = object(material.fetch('pbrMetallicRoughness', {}), "#{path}/pbrMetallicRoughness")
        factor(pbr, 'baseColorFactor', 4, "#{path}/pbrMetallicRoughness")
        unit(pbr, 'metallicFactor', "#{path}/pbrMetallicRoughness")
        unit(pbr, 'roughnessFactor', "#{path}/pbrMetallicRoughness")
        factor(material, 'emissiveFactor', 3, path)
        %w[baseColorTexture metallicRoughnessTexture].each do |key|
          texture_info(pbr[key], "#{path}/pbrMetallicRoughness/#{key}") if pbr[key]
        end
        texture_info(material['normalTexture'], "#{path}/normalTexture") if material['normalTexture']
        texture_info(material['occlusionTexture'], "#{path}/occlusionTexture") if material['occlusionTexture']
        texture_info(material['emissiveTexture'], "#{path}/emissiveTexture") if material['emissiveTexture']
        validate_material_options(material, path)
        scale = material.dig('normalTexture', 'scale') if material['normalTexture'].is_a?(Hash)
        return unless !scale.nil? && !finite?(scale)

        error(:invalid_normal_scale, "#{path}/normalTexture/scale",
              'must be a finite number')
      end

      def validate_material_options(material, path)
        alpha = material.fetch('alphaMode', 'OPAQUE')
        error(:invalid_alpha_mode, "#{path}/alphaMode", 'must be OPAQUE, MASK, or BLEND') unless %w[OPAQUE MASK
                                                                                                    BLEND].include?(alpha)
        cutoff = material['alphaCutoff']
        if cutoff && (!finite?(cutoff) || cutoff.negative?)
          error(:invalid_alpha_cutoff, "#{path}/alphaCutoff",
                'must be non-negative')
        end
        if cutoff && alpha != 'MASK'
          warning(:unused_alpha_cutoff, "#{path}/alphaCutoff",
                  'has no effect unless alphaMode is MASK')
        end
        sided = material['doubleSided']
        error(:invalid_boolean, "#{path}/doubleSided", 'must be boolean') if material.key?('doubleSided') && ![true,
                                                                                                               false].include?(sided)
      end

      def texture_info(raw, path)
        info = object(raw, path)
        reference('textures', info['index'], "#{path}/index", required: true)
        tex_coord = info.fetch('texCoord', 0)
        context.non_negative_integer(tex_coord, "#{path}/texCoord")
        unit(info, 'strength', path) if info.key?('strength')
      end

      def factor(owner, key, length, path)
        return unless owner.key?(key)
        return unless context.numeric_array(owner[key], length, "#{path}/#{key}")
        return if owner[key].all? { |value| value.between?(0, 1) }

        error(:factor_out_of_range, "#{path}/#{key}", 'components must be between 0 and 1')
      end

      def unit(owner, key, path)
        return unless owner.key?(key)

        value = owner[key]
        return if finite?(value) && value.between?(0, 1)

        error(:factor_out_of_range, "#{path}/#{key}", 'must be between 0 and 1')
      end

      def check_enum(owner, key, values, path)
        return unless owner.key?(key)

        return if values.include?(owner[key])

        error(:invalid_sampler_value, "#{path}/#{key}",
              'contains an unsupported value')
      end
    end
  end
end
