# frozen_string_literal: true

RSpec.describe Rgltf::Document do
  let(:document) do
    Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0', 'generator' => 'spec' },
        'buffers' => [{ 'byteLength' => 36 }],
        'bufferViews' => [{ 'buffer' => 0, 'byteLength' => 36, 'target' => 34_962 }],
        'accessors' => [
          {
            'bufferView' => 0, 'componentType' => 5126, 'count' => 3, 'type' => 'VEC3',
            'min' => [0.0, 0.0, 0.0], 'max' => [1.0, 1.0, 0.0]
          }
        ],
        'images' => [{ 'uri' => 'data:image/png;base64,iVBORw0KGgo=', 'mimeType' => 'image/png' }],
        'samplers' => [{ 'magFilter' => 9729, 'wrapS' => 33_071 }],
        'textures' => [{ 'sampler' => 0, 'source' => 0 }],
        'materials' => [
          {
            'name' => 'paint',
            'pbrMetallicRoughness' => {
              'baseColorTexture' => { 'index' => 0 },
              'metallicFactor' => 0.25
            },
            'alphaMode' => 'BLEND'
          }
        ],
        'meshes' => [{ 'primitives' => [{ 'attributes' => { 'POSITION' => 0 }, 'material' => 0 }] }],
        'cameras' => [{ 'type' => 'perspective', 'perspective' => { 'yfov' => 1.0, 'znear' => 0.1 } }],
        'nodes' => [
          { 'name' => 'root', 'children' => [1], 'translation' => [1.0, 0.0, 0.0] },
          { 'name' => 'mesh', 'mesh' => 0, 'camera' => 0, 'translation' => [0.0, 2.0, 0.0] }
        ],
        'skins' => [{ 'joints' => [1], 'skeleton' => 0 }],
        'animations' => [
          {
            'samplers' => [{ 'input' => 0, 'output' => 0 }],
            'channels' => [{ 'sampler' => 0, 'target' => { 'node' => 1, 'path' => 'translation' } }]
          }
        ],
        'scenes' => [{ 'nodes' => [0] }],
        'scene' => 0
      },
      buffers: ["\0" * 36]
    )
  end

  it 'resolves all core object references' do
    expect(document.default_scene.nodes).to contain_exactly(document.nodes[0])
    expect(document.nodes[0].children).to contain_exactly(document.nodes[1])
    expect(document.nodes[1].mesh).to eq(document.meshes[0])
    expect(document.meshes[0].primitives[0].material).to eq(document.materials[0])
    expect(document.materials[0].pbr.base_color_texture.texture).to eq(document.textures[0])
    expect(document.textures[0].source).to eq(document.images[0])
    expect(document.skins[0].joints).to contain_exactly(document.nodes[1])
    expect(document.animations[0].channels[0].target_path).to eq(:translation)
    expect(document.cameras[0].perspective.znear).to eq(0.1)
  end

  it 'traverses mesh instances with column-major world matrices' do
    node, mesh, matrix = document.each_mesh_instance.first

    expect(node).to eq(document.nodes[1])
    expect(mesh).to eq(document.meshes[0])
    expect(matrix.values_at(12, 13, 14)).to eq([1.0, 2.0, 0.0])
  end

  it 'exposes image bytes and sampler symbols' do
    expect(document.images[0].bytes).to start_with("\x89PNG".b)
    expect(document.samplers[0].mag_filter).to eq(:linear)
    expect(document.samplers[0].wrap_s).to eq(:clamp_to_edge)
    expect(document.samplers[0].wrap_t).to eq(:repeat)
  end
end
