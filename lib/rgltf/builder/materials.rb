# frozen_string_literal: true

module Rgltf
  class Builder
    module Materials
      TextureInfoValue = Struct.new(:json, :owner, keyword_init: true)

      def image(bytes: nil, uri: nil, buffer_view: nil, mime_type: nil, name: nil, extensions: nil, extras: nil)
        sources = [bytes, uri, buffer_view].count { |source| !source.nil? }
        raise ArgumentError, 'provide exactly one of image bytes, uri, or buffer_view' unless sources == 1

        value = image_properties(bytes:, uri:, buffer_view:, mime_type:)
        add_common_properties(value, name:, extensions:, extras:)
        handle(:image, append('images', value))
      end

      def sampler(mag_filter: nil, min_filter: nil, wrap_s: nil, wrap_t: nil,
                  name: nil, extensions: nil, extras: nil)
        value = sampler_properties(mag_filter:, min_filter:, wrap_s:, wrap_t:)
        add_common_properties(value, name:, extensions:, extras:)
        handle(:sampler, append('samplers', value))
      end

      def texture(image: nil, source: nil, mime_type: nil, sampler: nil, name: nil,
                  extensions: nil, extras: nil)
        image ||= source
        raise ArgumentError, 'texture requires an image or source' unless image

        image_handle = image.is_a?(Handle) ? verify_handle(image, :image) : self.image(bytes: image, mime_type:, name:)
        texture_json = { 'source' => image_handle.index }
        texture_json['sampler'] = build_sampler(sampler) if sampler
        add_common_properties(texture_json, name:, extensions:, extras:)
        handle(:texture, append('textures', texture_json))
      end

      def material(name: nil, base_color_factor: nil, base_color_texture: nil,
                   metallic_factor: nil, roughness_factor: nil, metallic_roughness_texture: nil,
                   normal_texture: nil, occlusion_texture: nil, emissive_texture: nil,
                   emissive_factor: nil, alpha_mode: nil, alpha_cutoff: nil,
                   double_sided: nil, pbr_extensions: nil, pbr_extras: nil,
                   extensions: nil, extras: nil, **properties)
        pbr = {}
        pbr['baseColorFactor'] = base_color_factor if base_color_factor
        pbr['baseColorTexture'] = texture_info_json(base_color_texture) if base_color_texture
        pbr['metallicFactor'] = metallic_factor unless metallic_factor.nil?
        pbr['roughnessFactor'] = roughness_factor unless roughness_factor.nil?
        pbr['metallicRoughnessTexture'] = texture_info_json(metallic_roughness_texture) if metallic_roughness_texture
        pbr['extensions'] = pbr_extensions if pbr_extensions
        pbr['extras'] = pbr_extras unless pbr_extras.nil?
        value = {}
        add_common_properties(value, name:, extensions:, extras:)
        value['pbrMetallicRoughness'] = pbr unless pbr.empty?
        value['normalTexture'] = texture_info_json(normal_texture) if normal_texture
        value['occlusionTexture'] = texture_info_json(occlusion_texture) if occlusion_texture
        value['emissiveTexture'] = texture_info_json(emissive_texture) if emissive_texture
        value['emissiveFactor'] = emissive_factor if emissive_factor
        value['alphaMode'] = alpha_mode.to_s.upcase if alpha_mode
        value['alphaCutoff'] = alpha_cutoff unless alpha_cutoff.nil?
        value['doubleSided'] = double_sided unless double_sided.nil?
        value.merge!(stringify_properties(properties))
        handle(:material, append('materials', value))
      end

      def texture_info(texture, tex_coord: nil, extensions: nil, extras: nil)
        build_texture_info(texture, tex_coord:, extensions:, extras:)
      end

      def normal_texture_info(texture, tex_coord: nil, scale: nil, extensions: nil, extras: nil)
        build_texture_info(texture, tex_coord:, scale:, extensions:, extras:)
      end

      def occlusion_texture_info(texture, tex_coord: nil, strength: nil, extensions: nil, extras: nil)
        build_texture_info(texture, tex_coord:, strength:, extensions:, extras:)
      end

      private

      def image_properties(bytes:, uri:, buffer_view:, mime_type:)
        return { 'uri' => uri }.tap { |value| value['mimeType'] = mime_type if mime_type } if uri
        if buffer_view
          return {
            'bufferView' => reference(buffer_view, :buffer_view),
            'mimeType' => mime_type || raise(ArgumentError, 'mime_type is required for buffer view images')
          }
        end

        {
          'bufferView' => append_buffer_view(bytes.b, target: nil),
          'mimeType' => mime_type || raise(ArgumentError, 'mime_type is required for image bytes')
        }
      end

      def build_sampler(properties)
        return reference(properties, :sampler) if properties.is_a?(Handle)

        reference(sampler(**properties), :sampler)
      end

      def build_texture_info(texture, **properties)
        json = { 'index' => reference(texture, :texture) }
        properties.each do |key, value|
          next if value.nil?

          json[camelize(key)] = value
        end
        TextureInfoValue.new(json:, owner: @handle_owner).freeze
      end

      def texture_info_json(value)
        return { 'index' => reference(value, :texture) } if value.is_a?(Handle)
        unless value.is_a?(TextureInfoValue) && value.owner.equal?(@handle_owner)
          raise ArgumentError, 'expected a texture or texture-info builder handle'
        end

        value.json.dup
      end

      def sampler_properties(mag_filter: nil, min_filter: nil, wrap_s: nil, wrap_t: nil, **unknown)
        raise ArgumentError, "unknown sampler properties: #{unknown.keys.join(', ')}" unless unknown.empty?

        filters = Sampler::FILTERS.invert
        wraps = Sampler::WRAPS.invert
        value = {}
        value['magFilter'] = filters.fetch(mag_filter) if mag_filter
        value['minFilter'] = filters.fetch(min_filter) if min_filter
        value['wrapS'] = wraps.fetch(wrap_s) if wrap_s && wrap_s != :repeat
        value['wrapT'] = wraps.fetch(wrap_t) if wrap_t && wrap_t != :repeat
        value
      end
    end
  end
end
