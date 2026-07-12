# frozen_string_literal: true

RSpec.describe Rgltf::Accessor do
  def load_accessor(json, bytes)
    document = {
      'asset' => { 'version' => '2.0' },
      'buffers' => [{ 'byteLength' => bytes.bytesize }],
      'bufferViews' => json.delete('bufferViews') || [{ 'buffer' => 0, 'byteLength' => bytes.bytesize }],
      'accessors' => [json]
    }
    Rgltf.load_json(document, buffers: [bytes]).accessors.first
  end

  it 'returns packed interleaved vertex data' do
    bytes = [1.0, 2.0, 99.0, 3.0, 4.0, 99.0].pack('e*')
    accessor = load_accessor(
      {
        'bufferView' => 0, 'componentType' => 5126, 'count' => 2, 'type' => 'VEC2',
        'bufferViews' => [{ 'buffer' => 0, 'byteLength' => bytes.bytesize, 'byteStride' => 12 }]
      },
      bytes
    )

    expect(accessor.packed).to eq([1.0, 2.0, 3.0, 4.0].pack('e*'))
    expect(accessor.to_a).to eq([[1.0, 2.0], [3.0, 4.0]])
    expect(accessor.vertex_format).to eq(:float32x2)
  end

  it 'normalizes signed integers only in the object API' do
    accessor = load_accessor(
      { 'bufferView' => 0, 'componentType' => 5120, 'normalized' => true, 'count' => 3, 'type' => 'SCALAR' },
      [-128, 0, 127].pack('c*')
    )

    expect(accessor.packed).to eq([-128, 0, 127].pack('c*'))
    expect(accessor.to_a).to eq([-1.0, 0.0, 1.0])
    expect(accessor.vertex_format).to be_nil
  end

  it 'applies sparse values to an implicit zero base' do
    bytes = [1, 3].pack('C*') + [10.0, 20.0].pack('e*')
    accessor = load_accessor(
      {
        'componentType' => 5126,
        'count' => 4,
        'type' => 'SCALAR',
        'sparse' => {
          'count' => 2,
          'indices' => { 'bufferView' => 0, 'componentType' => 5121 },
          'values' => { 'bufferView' => 1 }
        },
        'bufferViews' => [
          { 'buffer' => 0, 'byteLength' => 2 },
          { 'buffer' => 0, 'byteOffset' => 2, 'byteLength' => 8 }
        ]
      },
      bytes
    )

    expect(accessor.to_a).to eq([0.0, 10.0, 0.0, 20.0])
  end

  it 'removes matrix column padding for small component types' do
    bytes = [1, 2, 0, 0, 3, 4, 0, 0].pack('C*')
    accessor = load_accessor(
      { 'bufferView' => 0, 'componentType' => 5121, 'count' => 1, 'type' => 'MAT2' },
      bytes
    )

    expect(accessor.packed).to eq([1, 2, 3, 4].pack('C*'))
    expect(accessor.to_a).to eq([[1, 2, 3, 4]])
  end
end
