# frozen_string_literal: true

RSpec.describe 'glTF extensions' do
  it 'parses the bundled material and texture extensions' do
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'extensionsUsed' => %w[
          KHR_materials_unlit KHR_texture_transform KHR_materials_emissive_strength
        ],
        'images' => [{}],
        'textures' => [{ 'source' => 0 }],
        'materials' => [
          {
            'pbrMetallicRoughness' => {
              'baseColorTexture' => {
                'index' => 0,
                'extensions' => {
                  'KHR_texture_transform' => { 'offset' => [0.25, 0.5], 'scale' => [2.0, 3.0] }
                }
              }
            },
            'extensions' => {
              'KHR_materials_unlit' => {},
              'KHR_materials_emissive_strength' => { 'emissiveStrength' => 4.0 }
            }
          }
        ]
      }
    )

    material = document.materials.first
    transform = material.pbr.base_color_texture.transform
    expect(material).to be_unlit
    expect(material.extension('KHR_materials_emissive_strength').emissive_strength).to eq(4.0)
    expect(transform.uv_matrix.values_at(6, 7)).to eq([0.25, 0.5])
  end

  it 'resolves punctual lights attached to nodes' do
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'extensionsUsed' => ['KHR_lights_punctual'],
        'extensions' => {
          'KHR_lights_punctual' => { 'lights' => [{ 'type' => 'point', 'intensity' => 10.0 }] }
        },
        'nodes' => [{ 'extensions' => { 'KHR_lights_punctual' => { 'light' => 0 } } }]
      }
    )

    expect(document.nodes[0].extension('KHR_lights_punctual').light.intensity).to eq(10.0)
  end

  it 'rejects unknown required extensions in strict mode' do
    json = {
      'asset' => { 'version' => '2.0' },
      'extensionsRequired' => ['VENDOR_unknown']
    }

    expect { Rgltf.load_json(json) }.to raise_error(Rgltf::UnsupportedExtensionError)
    relaxed = Rgltf.load_json(json, strict_extensions: false)
    expect(relaxed.validation_result.warnings.map(&:code)).to include(:unsupported_required_extension)
  end
end
