# frozen_string_literal: true

RSpec.describe Rgltf::Validator do
  it 'reports structural errors and semantic warnings' do
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'buffers' => [{ 'byteLength' => 8 }],
        'bufferViews' => [{ 'buffer' => 0, 'byteOffset' => 4, 'byteLength' => 8 }],
        'accessors' => [{ 'bufferView' => 0, 'componentType' => 5126, 'count' => 1, 'type' => 'VEC3' }],
        'meshes' => [{ 'primitives' => [{ 'attributes' => { 'POSITION' => 0 } }] }]
      },
      buffers: ["\0" * 12]
    )

    result = described_class.validate(document)
    expect(result.errors.map(&:code)).to include(:buffer_view_out_of_bounds, :accessor_out_of_bounds)
    expect(result.warnings.map(&:code)).to include(:position_min_max_missing)
    expect(result).not_to be_valid
  end

  it 'raises ValidationError when load validation is enabled' do
    json = {
      'asset' => { 'version' => '2.0' },
      'buffers' => [{ 'byteLength' => 1 }],
      'bufferViews' => [{ 'buffer' => 0, 'byteLength' => 2 }]
    }

    expect { Rgltf.load_json(json, buffers: ["\0\0"], validate: true) }
      .to raise_error(Rgltf::ValidationError)
  end
end
