# frozen_string_literal: true

RSpec.describe 'complete Builder and Writer behavior' do
  def glb_json(document, validate: false)
    JSON.parse(Rgltf::GLB.read(document.to_glb(validate:))[0])
  end

  it 'omits defaults only in their typed core contexts' do
    marker = {
      'byteOffset' => 0, 'mode' => 4, 'translation' => [0.0, 0.0, 0.0],
      'alphaMode' => 'OPAQUE', 'custom' => { 'normalized' => false }
    }
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0', 'extras' => marker },
        'materials' => [{ 'alphaMode' => 'OPAQUE', 'extras' => marker,
                          'extensions' => { 'VENDOR_test' => marker } }],
        'extensions' => { 'VENDOR_root' => marker },
        'extras' => marker
      }
    )

    json = glb_json(document)
    expect(json.dig('materials', 0)).not_to have_key('alphaMode')
    expect(json.dig('materials', 0, 'extras')).to eq(marker)
    expect(json.dig('materials', 0, 'extensions', 'VENDOR_test')).to eq(marker)
    expect(json.dig('asset', 'extras')).to eq(marker)
    expect(json.dig('extensions', 'VENDOR_root')).to eq(marker)
    expect(json['extras']).to eq(marker)
  end

  it 'calls custom extension serialization with the owner type' do
    value_class = Struct.new(:number)
    handler = Class.new(Rgltf::Extension) do
      define_singleton_method(:parse) { |json, owner:, doc:| value_class.new(json.fetch('number')) }
      define_singleton_method(:serialize) { |object, doc:| { 'number' => object.number + 1 } }
    end
    registry = Rgltf::ExtensionRegistry.new.add('VENDOR_serialized', handler, on: :material)
    document = Rgltf.load_json(
      { 'asset' => { 'version' => '2.0' }, 'materials' => [
        { 'extensions' => { 'VENDOR_serialized' => { 'number' => 4 } } }
      ] },
      extensions: registry
    )

    json = glb_json(document)
    expect(json.dig('materials', 0, 'extensions', 'VENDOR_serialized', 'number')).to eq(5)
    reloaded = Rgltf.load_glb(document.to_glb(validate: false), extensions: registry)
    expect(reloaded.materials[0].extension('VENDOR_serialized').number).to eq(5)
  end

  it 'validates the serialized extension payload before output' do
    handler = Class.new(Rgltf::Extension) do
      define_singleton_method(:serialize) { |_object, doc:| [] }
    end
    registry = Rgltf::ExtensionRegistry.new.add('VENDOR_invalid_output', handler, on: :material)
    document = Rgltf.load_json(
      { 'asset' => { 'version' => '2.0' }, 'materials' => [
        { 'extensions' => { 'VENDOR_invalid_output' => {} } }
      ] }, extensions: registry
    )

    expect { document.to_glb }.to raise_error(Rgltf::ValidationError, /must be an object/)
    expect { document.to_glb(validate: false) }.not_to raise_error
  end

  it 'serializes and reloads all bundled extensions' do
    source = {
      'asset' => { 'version' => '2.0' },
      'extensionsUsed' => %w[KHR_lights_punctual KHR_materials_unlit KHR_materials_emissive_strength KHR_texture_transform],
      'extensions' => { 'KHR_lights_punctual' => { 'lights' => [
        { 'type' => 'spot', 'name' => 'key', 'color' => [0.5, 0.6, 0.7], 'intensity' => 3.0,
          'range' => 8.0, 'spot' => { 'innerConeAngle' => 0.1, 'outerConeAngle' => 0.5 } }
      ] } },
      'images' => [{ 'uri' => 'data:image/png;base64,iVBORw0KGgo=' }],
      'textures' => [{ 'source' => 0 }],
      'materials' => [{
        'pbrMetallicRoughness' => { 'baseColorTexture' => { 'index' => 0, 'extensions' => {
          'KHR_texture_transform' => { 'offset' => [0.2, 0.3], 'rotation' => 0.4, 'scale' => [2.0, 3.0], 'texCoord' => 1 }
        } } },
        'extensions' => {
          'KHR_materials_unlit' => {},
          'KHR_materials_emissive_strength' => { 'emissiveStrength' => 2.5 }
        }
      }],
      'nodes' => [{ 'extensions' => { 'KHR_lights_punctual' => { 'light' => 0 } } }],
      'scenes' => [{ 'nodes' => [0] }], 'scene' => 0
    }
    document = Rgltf.load_json(source)
    reloaded = Rgltf.load_glb(document.to_glb(validate: false))

    expect(reloaded.materials[0]).to be_unlit
    expect(reloaded.materials[0].extension('KHR_materials_emissive_strength').emissive_strength).to eq(2.5)
    transform = reloaded.materials[0].pbr.base_color_texture.transform
    expect([transform.offset, transform.rotation, transform.scale,
            transform.tex_coord]).to eq([[0.2, 0.3], 0.4, [2.0, 3.0], 1])
    expect(reloaded.nodes[0].extension('KHR_lights_punctual').light.name).to eq('key')
  end

  it 'preserves future properties throughout bundled extension payloads' do
    metadata = { 'future' => { 'enabled' => true }, 'extras' => { 'tag' => 'kept' },
                 'extensions' => { 'VENDOR_nested' => { 'revision' => 1 } } }
    source = {
      'asset' => { 'version' => '2.0' },
      'extensionsUsed' => %w[KHR_lights_punctual KHR_materials_unlit KHR_materials_emissive_strength
                             KHR_texture_transform],
      'extensions' => { 'KHR_lights_punctual' => metadata.merge('lights' => [
                                                                  metadata.merge('type' => 'spot', 'color' => [1.0, 1.0, 1.0], 'intensity' => 1.0,
                                                                                 'spot' => metadata.merge('innerConeAngle' => 0.0, 'outerConeAngle' => 0.6))
                                                                ]) },
      'images' => [{ 'uri' => 'data:image/png;base64,iVBORw0KGgo=' }],
      'textures' => [{ 'source' => 0 }],
      'materials' => [{
        'pbrMetallicRoughness' => { 'baseColorTexture' => { 'index' => 0, 'extensions' => {
          'KHR_texture_transform' => metadata.merge('offset' => [0.0, 0.0], 'scale' => [2.0, 2.0])
        } } },
        'extensions' => {
          'KHR_materials_unlit' => metadata,
          'KHR_materials_emissive_strength' => metadata.merge('emissiveStrength' => 1.0)
        }
      }],
      'nodes' => [{ 'extensions' => { 'KHR_lights_punctual' => metadata.merge('light' => 0) } }]
    }
    document = Rgltf.load_json(source)
    before_json = Marshal.load(Marshal.dump(document.raw_json))
    json = glb_json(document)

    transform = json.dig('materials', 0, 'pbrMetallicRoughness', 'baseColorTexture', 'extensions',
                         'KHR_texture_transform')
    expect(transform).to include('future' => { 'enabled' => true }, 'extras' => { 'tag' => 'kept' },
                                 'scale' => [2.0, 2.0])
    expect(transform).not_to have_key('offset')
    expect(json.dig('materials', 0, 'extensions', 'KHR_materials_unlit')).to include(metadata)
    emissive = json.dig('materials', 0, 'extensions', 'KHR_materials_emissive_strength')
    expect(emissive).to include(metadata)
    expect(emissive).not_to have_key('emissiveStrength')
    collection = json.dig('extensions', 'KHR_lights_punctual')
    expect(collection).to include(metadata)
    light = collection.fetch('lights').first
    expect(light).to include(metadata.merge('type' => 'spot'))
    expect(light).not_to have_key('color')
    expect(light).not_to have_key('intensity')
    expect(light.fetch('spot')).to include(metadata.merge('outerConeAngle' => 0.6))
    expect(light.fetch('spot')).not_to have_key('innerConeAngle')
    expect(json.dig('nodes', 0, 'extensions', 'KHR_lights_punctual')).to include(metadata.merge('light' => 0))
    expect(document.raw_json).to eq(before_json)

    reloaded = Rgltf.load_glb(document.to_glb)
    expect(reloaded.nodes[0].extension('KHR_lights_punctual').light.type).to eq(:spot)
  end

  it 'remaps extension buffer references while merging odd-sized buffers' do
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'buffers' => [{ 'byteLength' => 3 }, { 'byteLength' => 5 }],
        'bufferViews' => [{
          'buffer' => 0, 'byteLength' => 3,
          'extensions' => { 'EXT_meshopt_compression' => {
            'buffer' => 1, 'byteOffset' => 1, 'byteLength' => 4, 'byteStride' => 1,
            'count' => 4, 'mode' => 'ATTRIBUTES', 'filter' => 'NONE'
          } }
        }]
      },
      buffers: ['abc'.b, '12345'.b]
    )

    before_json = Marshal.load(Marshal.dump(document.raw_json))
    parsed_extension = document.buffer_views[0].extension('EXT_meshopt_compression')
    before_extension = Marshal.load(Marshal.dump(parsed_extension))
    glb = document.to_glb(validate: false)
    json_string, binary = Rgltf::GLB.read(glb)
    json = JSON.parse(json_string)
    expect(json.dig('bufferViews', 0, 'extensions', 'EXT_meshopt_compression'))
      .to include('buffer' => 0, 'byteOffset' => 5)
    expect(binary.byteslice(0, 9)).to eq("abc\0".b + '12345'.b)
    expect(json.dig('buffers', 0, 'byteLength')).to eq(9)
    expect(document.raw_json).to eq(before_json)
    expect(parsed_extension).to eq(before_extension)
    expect(document.to_glb(validate: false)).to eq(glb)
  end

  it 'builds interleaved and sparse accessors with odd-sized image data' do
    document = Rgltf::Builder.build do |builder|
      records = [0.0, 0.0, 0.0].pack('e*') + [255, 0, 0, 255].pack('C*') +
                [1.0, 2.0, 3.0].pack('e*') + [0, 255, 0, 255].pack('C*')
      view = builder.buffer_view(records, byte_stride: 16, target: :array_buffer)
      positions = builder.accessor_from_view(:VEC3, :f32, buffer_view: view, count: 2)
      colors = builder.accessor_from_view(:VEC4, :u8, buffer_view: view, count: 2, byte_offset: 12, normalized: true)
      sparse = builder.sparse_accessor(:SCALAR, :f32, count: 3, indices: [1], values: [9.0].pack('e*'),
                                                      index_component_type: :u8)
      image = builder.image(bytes: "\x89PNG\r\n\x1A\nX".b, mime_type: 'image/png')
      builder.texture(image: image)
      mesh = builder.mesh { |part| part.primitive(attributes: { POSITION: positions, COLOR_0: colors }) }
      node = builder.node(mesh: mesh)
      builder.scene(nodes: [node], default: true)
      builder.extras('sparseAccessor' => sparse.index)
    end
    reloaded = Rgltf.load_glb(document.to_glb(validate: false))

    expect(reloaded.accessors[0].to_a).to eq([[0.0, 0.0, 0.0], [1.0, 2.0, 3.0]])
    expect(reloaded.accessors[1].packed.bytes).to eq([255, 0, 0, 255, 0, 255, 0, 255])
    expect(reloaded.accessors[2].to_a).to eq([0.0, 9.0, 0.0])
    expect(reloaded.buffer_views[0].byte_stride).to eq(16)
    expect(reloaded.images[0].bytes.bytesize).to eq(9)
  end

  it 'rejects handles created by another builder' do
    first = Rgltf::Builder.new
    second = Rgltf::Builder.new
    foreign = first.node

    expect { second.scene(nodes: [foreign]) }.to raise_error(ArgumentError, /node builder handle/)
  end

  it 'generates top-level metadata and full material texture fields' do
    document = Rgltf::Builder.build do |builder|
      builder.extensions_used('VENDOR_optional')
      builder.extension('VENDOR_root', { 'enabled' => true }, required: true)
      builder.extras('root' => true)
      image = builder.image(uri: 'image.png', mime_type: 'image/png', extensions: { 'VENDOR_image' => {} },
                            extras: { 'i' => 1 })
      sampler = builder.sampler(mag_filter: :nearest, min_filter: :linear_mipmap_linear,
                                wrap_s: :clamp_to_edge, wrap_t: :mirrored_repeat, extras: { 's' => 1 })
      texture = builder.texture(image:, sampler:, extensions: { 'VENDOR_texture' => {} }, extras: { 't' => 1 })
      info = builder.texture_info(texture, tex_coord: 1, extensions: { 'VENDOR_info' => {} }, extras: { 'ti' => 1 })
      normal = builder.normal_texture_info(texture, scale: 0.75)
      occlusion = builder.occlusion_texture_info(texture, strength: 0.25)
      builder.material(
        name: 'complete', base_color_factor: [0.1, 0.2, 0.3, 0.4], base_color_texture: info,
        metallic_factor: 0.2, roughness_factor: 0.3, metallic_roughness_texture: texture,
        normal_texture: normal, occlusion_texture: occlusion, emissive_texture: texture,
        emissive_factor: [0.4, 0.5, 0.6], alpha_mode: :blend, alpha_cutoff: 0.7,
        double_sided: true, pbr_extensions: { 'VENDOR_pbr' => {} }, pbr_extras: { 'p' => 1 },
        extensions: { 'VENDOR_material' => {} }, extras: { 'm' => 1 }
      )
    end

    json = document.raw_json
    expect(json['extensionsUsed']).to contain_exactly('VENDOR_optional', 'VENDOR_root')
    expect(json['extensionsRequired']).to eq(['VENDOR_root'])
    expect(json.dig('materials', 0, 'normalTexture', 'scale')).to eq(0.75)
    expect(json.dig('materials', 0, 'occlusionTexture', 'strength')).to eq(0.25)
    expect(json.dig('materials', 0, 'pbrMetallicRoughness', 'baseColorTexture', 'texCoord')).to eq(1)
    expect(json.dig('materials', 0, 'alphaMode')).to eq('BLEND')
  end

  it 'generates separate camera and projection extension properties' do
    document = Rgltf::Builder.build do |builder|
      camera = builder.camera(
        type: :perspective, yfov: 0.8, znear: 0.1,
        extensions: { 'VENDOR_camera' => { 'scope' => 'camera' } }, extras: { 'camera' => true },
        projection_extensions: { 'VENDOR_projection' => { 'scope' => 'projection' } },
        projection_extras: { 'projection' => true }
      )
      node = builder.node(camera:)
      builder.scene(nodes: [node], default: true)
    end

    raw = document.raw_json.fetch('cameras').first
    expect(raw.dig('extensions', 'VENDOR_camera', 'scope')).to eq('camera')
    expect(raw.dig('perspective', 'extensions', 'VENDOR_projection', 'scope')).to eq('projection')
    expect(raw.dig('perspective', 'extras')).to eq('projection' => true)
    reloaded = Rgltf.load_glb(document.to_glb)
    expect(reloaded.cameras[0].extras).to eq('camera' => true)
    expect(reloaded.cameras[0].perspective.extras).to eq('projection' => true)
    expect(reloaded.cameras[0].perspective.extension('VENDOR_projection')).to eq('scope' => 'projection')
  end
end
