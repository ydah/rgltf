# frozen_string_literal: true

module Rgltf
  class TextureInfo < Properties::Base
    attr_reader :texture, :tex_coord

    def initialize(json, document:, owner_type: :texture_info)
      super
      @texture = document.fetch_reference(:textures, json.fetch('index'), 'textureInfo/index')
      @tex_coord = json.fetch('texCoord', 0)
    rescue KeyError => e
      raise FormatError, "invalid textureInfo: #{e.message}"
    end

    def transform
      extension('KHR_texture_transform')
    end
  end

  class NormalTextureInfo < TextureInfo
    attr_reader :scale

    def initialize(json, document:)
      super
      @scale = json.fetch('scale', 1.0)
    end
  end

  class OcclusionTextureInfo < TextureInfo
    attr_reader :strength

    def initialize(json, document:)
      super
      @strength = json.fetch('strength', 1.0)
    end
  end

  class PbrMetallicRoughness < Properties::Base
    attr_reader :base_color_factor, :base_color_texture, :metallic_factor,
                :roughness_factor, :metallic_roughness_texture

    def initialize(json, document:)
      super(json, document:, owner_type: :pbr_metallic_roughness)
      @base_color_factor = json.fetch('baseColorFactor', [1.0, 1.0, 1.0, 1.0]).freeze
      @base_color_texture = texture_info(json['baseColorTexture'], document)
      @metallic_factor = json.fetch('metallicFactor', 1.0)
      @roughness_factor = json.fetch('roughnessFactor', 1.0)
      @metallic_roughness_texture = texture_info(json['metallicRoughnessTexture'], document)
    end

    def nested_properties
      [base_color_texture, metallic_roughness_texture].compact
    end

    private

    def texture_info(value, document)
      TextureInfo.new(value, document:) if value
    end
  end

  class Material < Properties::Base
    ALPHA_MODES = { 'OPAQUE' => :opaque, 'MASK' => :mask, 'BLEND' => :blend }.freeze

    attr_reader :pbr, :normal_texture, :occlusion_texture, :emissive_texture,
                :emissive_factor, :alpha_mode, :alpha_cutoff, :double_sided

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :material)
      @pbr = PbrMetallicRoughness.new(json.fetch('pbrMetallicRoughness', {}), document:)
      @normal_texture = NormalTextureInfo.new(json['normalTexture'], document:) if json['normalTexture']
      @occlusion_texture = OcclusionTextureInfo.new(json['occlusionTexture'], document:) if json['occlusionTexture']
      @emissive_texture = TextureInfo.new(json['emissiveTexture'], document:) if json['emissiveTexture']
      @emissive_factor = json.fetch('emissiveFactor', [0.0, 0.0, 0.0]).freeze
      @alpha_mode = ALPHA_MODES.fetch(json.fetch('alphaMode', 'OPAQUE'))
      @alpha_cutoff = json.fetch('alphaCutoff', 0.5)
      @alpha_cutoff_explicit = json.key?('alphaCutoff')
      @double_sided = json.fetch('doubleSided', false)
    rescue KeyError => e
      raise FormatError, "invalid material #{index}: #{e.message}"
    end

    def unlit?
      extensions.key?('KHR_materials_unlit')
    end

    def alpha_cutoff_explicit?
      @alpha_cutoff_explicit
    end

    def nested_properties
      [pbr, normal_texture, occlusion_texture, emissive_texture].compact
    end
  end
end
