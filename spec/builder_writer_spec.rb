# frozen_string_literal: true

require 'tmpdir'

RSpec.describe 'Builder and Writer' do
  def build_document
    Rgltf::Builder.build do |builder|
      builder.asset(generator: 'rgltf spec')
      positions = builder.accessor(
        :VEC3,
        :f32,
        [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0].pack('e*'),
        min_max: true
      )
      indices = builder.accessor(:SCALAR, :u16, [0, 1, 2].pack('S<*'), target: :element_array)
      texture = builder.texture(
        image: "\x89PNG\r\n\x1A\nimage".b,
        mime_type: 'image/png',
        sampler: { wrap_s: :repeat, mag_filter: :linear }
      )
      material = builder.material(
        name: 'body',
        base_color_texture: texture,
        metallic_factor: 0.0,
        roughness_factor: 0.8
      )
      mesh = builder.mesh(name: 'triangle') do |mesh_builder|
        mesh_builder.primitive(attributes: { POSITION: positions }, indices:, material:)
      end
      node = builder.node(name: 'root', mesh:, translation: [0.0, 1.0, 0.0])
      builder.scene(nodes: [node], default: true)
    end
  end

  it 'builds a valid document with aligned binary views' do
    document = build_document

    expect(Rgltf::Validator.validate(document)).to be_valid
    expect(document.accessors[0].min).to eq([0.0, 0.0, 0.0])
    expect(document.accessors[0].max).to eq([1.0, 1.0, 0.0])
    expect(document.buffer_views.map(&:byte_offset)).to all(satisfy { |offset| (offset % 4).zero? })
    expect(document.meshes[0].primitives[0].indices.to_a).to eq([0, 1, 2])
  end

  it 'round-trips through GLB' do
    original = build_document
    loaded = Rgltf.load_glb(original.to_glb, validate: true)

    expect(loaded.accessors[0].packed).to eq(original.accessors[0].packed)
    expect(loaded.meshes[0].primitives[0].material.name).to eq('body')
    expect(loaded.images[0].bytes).to eq("\x89PNG\r\n\x1A\nimage".b)
  end

  it 'writes external and embedded glTF files' do
    Dir.mktmpdir do |directory|
      document = build_document
      external_path = File.join(directory, 'scene.gltf')
      embedded_path = File.join(directory, 'embedded.gltf')

      document.write_gltf(external_path)
      document.write_gltf(embedded_path, embed: true)

      expect(File).to exist(File.join(directory, 'scene.bin'))
      expect(Rgltf.load(external_path).accessors[1].to_a).to eq([0, 1, 2])
      expect(Rgltf.load(embedded_path).accessors[0].max).to eq([1.0, 1.0, 0.0])
    end
  end

  it 'merges multiple source buffers when writing GLB' do
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'buffers' => [{ 'byteLength' => 4 }, { 'byteLength' => 4 }],
        'bufferViews' => [
          { 'buffer' => 0, 'byteLength' => 4 },
          { 'buffer' => 1, 'byteLength' => 4 }
        ],
        'accessors' => [
          { 'bufferView' => 0, 'componentType' => 5126, 'count' => 1, 'type' => 'SCALAR' },
          { 'bufferView' => 1, 'componentType' => 5126, 'count' => 1, 'type' => 'SCALAR' }
        ]
      },
      buffers: [[1.0].pack('e'), [2.0].pack('e')]
    )

    loaded = Rgltf.load_glb(document.to_glb)
    expect(loaded.buffers.length).to eq(1)
    expect(loaded.accessors.map(&:to_a)).to eq([[1.0], [2.0]])
  end

  it 'builds cameras, skins, and animations' do
    document = Rgltf::Builder.build do |builder|
      joint = builder.node(name: 'joint')
      camera = builder.camera(type: :perspective, yfov: 1.0, znear: 0.1)
      animated = builder.node(name: 'animated', camera:)
      matrices = builder.accessor(:MAT4, :f32, Rgltf::Matrix4::IDENTITY.pack('e*'), target: nil)
      skin = builder.skin(joints: [joint], inverse_bind_matrices: matrices, skeleton: joint)
      builder.attach_skin(animated, skin)
      times = builder.accessor(:SCALAR, :f32, [0.0, 1.0].pack('e*'), target: nil, max: [1.0])
      translations = builder.accessor(:VEC3, :f32, [0.0, 0.0, 0.0, 1.0, 0.0, 0.0].pack('e*'), target: nil)
      builder.animation(name: 'move') do |animation|
        sampler = animation.sampler(input: times, output: translations)
        animation.channel(sampler:, node: animated, path: :translation)
      end
      builder.scene(nodes: [joint, animated], default: true)
    end

    loaded = Rgltf.load_glb(document.to_glb)
    expect(loaded.nodes[1].skin.joints).to contain_exactly(loaded.nodes[0])
    expect(loaded.nodes[1].camera.type).to eq(:perspective)
    expect(loaded.animations[0].samplers[0].duration).to eq(1.0)
    expect(loaded.animations[0].channels[0].target_node).to eq(loaded.nodes[1])
  end

  it 'omits explicit default properties from writer JSON' do
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'materials' => [
          {
            'alphaMode' => 'OPAQUE',
            'alphaCutoff' => 0.5,
            'doubleSided' => false,
            'pbrMetallicRoughness' => { 'metallicFactor' => 1.0, 'roughnessFactor' => 1.0 }
          }
        ],
        'samplers' => [{ 'wrapS' => 10_497, 'wrapT' => 10_497 }]
      }
    )

    json, = Rgltf::GLB.read(document.to_glb)
    parsed = JSON.parse(json)
    expect(parsed['materials'][0]).to eq('pbrMetallicRoughness' => {})
    expect(parsed['samplers'][0]).to be_empty
  end
end
