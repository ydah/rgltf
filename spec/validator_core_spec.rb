# frozen_string_literal: true

RSpec.describe Rgltf::Validator do
  def validate(extra)
    described_class.validate({ 'asset' => { 'version' => '2.0' } }.merge(extra))
  end

  it 'returns a result for malformed input instead of raising' do
    [nil, [], { 'asset' => nil, 'accessors' => [nil] }, { 'asset' => { 'version' => 2 } }].each do |value|
      result = described_class.validate(value)
      expect(result).to be_a(Rgltf::Validator::Result)
      expect(result.errors).not_to be_empty
    end
  end

  it 'rejects negative offsets and checks absolute accessor alignment' do
    result = validate(
      'buffers' => [{ 'byteLength' => 4 }],
      'bufferViews' => [{ 'buffer' => 0, 'byteOffset' => 1, 'byteLength' => 2 }],
      'accessors' => [
        { 'bufferView' => 0, 'byteOffset' => 0, 'componentType' => 5123, 'count' => 1, 'type' => 'SCALAR' },
        { 'byteOffset' => -1, 'componentType' => 5126, 'count' => 1, 'type' => 'SCALAR', 'sparse' => {
          'count' => 1,
          'indices' => { 'bufferView' => 0, 'byteOffset' => -1, 'componentType' => 5121 },
          'values' => { 'bufferView' => 0, 'byteOffset' => -1 }
        } }
      ]
    )

    expect(result.errors.map(&:code)).to include(:accessor_misaligned, :invalid_integer)
  end

  it 'checks sparse bounds, absolute alignment, range, and strict ordering' do
    bytes = "#{"\0".b}#{[1, 1, 4].pack('S<*')}\u0000#{[1.0, 2.0, 3.0].pack('e*')}"
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'buffers' => [{ 'byteLength' => bytes.bytesize }],
        'bufferViews' => [
          { 'buffer' => 0, 'byteOffset' => 1, 'byteLength' => 6 },
          { 'buffer' => 0, 'byteOffset' => 8, 'byteLength' => 12 }
        ],
        'accessors' => [{
          'componentType' => 5126, 'count' => 4, 'type' => 'SCALAR',
          'sparse' => {
            'count' => 3,
            'indices' => { 'bufferView' => 0, 'componentType' => 5123 },
            'values' => { 'bufferView' => 1 }
          }
        }]
      },
      buffers: [bytes]
    )

    codes = described_class.validate(document).errors.map(&:code)
    expect(codes).to include(:sparse_indices_misaligned, :sparse_indices_not_strictly_increasing,
                             :sparse_index_out_of_range)
  end

  it 'validates accessor bounds and buffer view constraints' do
    result = validate(
      'buffers' => [{ 'byteLength' => 8 }],
      'bufferViews' => [{ 'buffer' => 0, 'byteLength' => 0, 'byteStride' => 6, 'target' => 1 }],
      'accessors' => [{
        'bufferView' => 0, 'componentType' => 5126, 'count' => 0, 'type' => 'VEC3',
        'min' => [1, 2, 3], 'max' => [0, 2, 3]
      }, {
        'componentType' => 5126, 'count' => 1, 'type' => 'VEC3',
        'min' => [1, 2], 'sparse' => sparse_stub
      }]
    )

    expect(result.errors.map(&:code)).to include(
      :invalid_integer, :invalid_byte_stride, :invalid_buffer_view_target,
      :invalid_numeric_array, :invalid_accessor_bounds
    )
  end

  it 'validates mesh semantics, accessor compatibility, counts, and morph weights' do
    result = validate(
      'accessors' => [
        { 'componentType' => 5123, 'count' => 3, 'type' => 'VEC2', 'sparse' => sparse_stub },
        { 'componentType' => 5126, 'count' => 2, 'type' => 'VEC3', 'sparse' => sparse_stub },
        { 'componentType' => 5126, 'count' => 3, 'type' => 'VEC2', 'sparse' => sparse_stub }
      ],
      'meshes' => [{
        'weights' => [0, 1],
        'primitives' => [{
          'mode' => 8,
          'attributes' => { 'POSITION' => 0, 'BAD' => 1 },
          'indices' => 2,
          'targets' => [{ 'COLOR_0' => 1 }]
        }]
      }]
    )

    expect(result.errors.map(&:code)).to include(
      :invalid_primitive_mode, :invalid_attribute_accessor, :invalid_attribute_semantic,
      :attribute_count_mismatch, :invalid_indices_accessor, :invalid_morph_semantic,
      :mesh_weights_count_mismatch
    )
  end

  it 'validates scene hierarchy, skin, animation, and camera boundaries' do
    result = validate(
      'accessors' => [
        { 'componentType' => 5126, 'count' => 1, 'type' => 'VEC3', 'sparse' => sparse_stub },
        { 'componentType' => 5126, 'count' => 1, 'type' => 'VEC4', 'sparse' => sparse_stub }
      ],
      'nodes' => [
        { 'children' => [1, 1], 'rotation' => [0, 0, 0, 2] },
        { 'children' => [0], 'weights' => [0, 1] }
      ],
      'skins' => [{ 'joints' => [0, 0], 'inverseBindMatrices' => 0 }],
      'animations' => [{
        'samplers' => [{ 'input' => 0, 'output' => 1, 'interpolation' => 'BAD' }],
        'channels' => [
          { 'sampler' => 0, 'target' => { 'node' => 0, 'path' => 'translation' } },
          { 'sampler' => 0, 'target' => { 'node' => 0, 'path' => 'translation' } }
        ]
      }],
      'cameras' => [
        { 'type' => 'perspective', 'perspective' => { 'yfov' => Math::PI, 'znear' => 1, 'zfar' => 0.5 } },
        { 'type' => 'orthographic', 'orthographic' => { 'xmag' => 0, 'ymag' => 1, 'znear' => 2, 'zfar' => 1 } }
      ]
    )

    expect(result.errors.map(&:code)).to include(
      :duplicate_child, :rotation_not_normalized, :node_cycle, :duplicate_skin_joint,
      :invalid_inverse_bind_matrices, :invalid_interpolation, :invalid_animation_input,
      :invalid_animation_output, :duplicate_animation_target, :invalid_camera_value,
      :invalid_camera_range
    )
  end

  it 'validates image source exclusivity, MIME, material factors, assets, and extension declarations' do
    result = described_class.validate(
      'asset' => { 'version' => '1.0' },
      'extensionsUsed' => %w[A A],
      'extensionsRequired' => ['B'],
      'images' => [{ 'uri' => 'x.png', 'bufferView' => 0, 'mimeType' => 'image/gif' }],
      'materials' => [{
        'pbrMetallicRoughness' => { 'baseColorFactor' => [2, 0, 0, 1], 'metallicFactor' => -1 },
        'emissiveFactor' => [0, 0], 'alphaMode' => 'OTHER', 'alphaCutoff' => -1
      }]
    )

    expect(result.errors.map(&:code)).to include(
      :invalid_asset_version, :duplicate_extension, :required_extension_not_used,
      :image_source_missing, :invalid_image_mime, :factor_out_of_range,
      :invalid_numeric_array, :invalid_alpha_mode, :invalid_alpha_cutoff
    )
  end

  it 'accepts WebP and KTX2 image MIME types only with their texture extensions' do
    base = {
      'asset' => { 'version' => '2.0' },
      'buffers' => [{ 'byteLength' => 16 }],
      'bufferViews' => [{ 'buffer' => 0, 'byteLength' => 16 }]
    }
    webp = described_class.validate(base.merge(
                                      'extensionsUsed' => ['EXT_texture_webp'],
                                      'images' => [{ 'bufferView' => 0, 'mimeType' => 'image/webp' }]
                                    ))
    ktx2 = described_class.validate(base.merge(
                                      'extensionsUsed' => ['KHR_texture_basisu'],
                                      'images' => [{ 'bufferView' => 0, 'mimeType' => 'image/ktx2' }]
                                    ))
    unextended = described_class.validate(base.merge(
                                            'images' => [{ 'bufferView' => 0, 'mimeType' => 'image/webp' }]
                                          ))

    expect(webp).to be_valid
    expect(ktx2).to be_valid
    expect(unextended.errors.map(&:code)).to include(:invalid_image_mime)
  end

  it 'accepts node-free KHR_animation_pointer targets' do
    result = validate(
      'extensionsUsed' => ['KHR_animation_pointer'],
      'buffers' => [{ 'byteLength' => 8 }],
      'bufferViews' => [{ 'buffer' => 0, 'byteLength' => 8 }],
      'accessors' => [
        { 'bufferView' => 0, 'componentType' => 5126, 'count' => 1, 'type' => 'SCALAR', 'min' => [0], 'max' => [0] },
        { 'bufferView' => 0, 'byteOffset' => 4, 'componentType' => 5126, 'count' => 1, 'type' => 'SCALAR' }
      ],
      'animations' => [{
        'samplers' => [{ 'input' => 0, 'output' => 1 }],
        'channels' => [{
          'sampler' => 0,
          'target' => {
            'path' => 'pointer',
            'extensions' => { 'KHR_animation_pointer' => { 'pointer' => '/materials/0/metallicFactor' } }
          }
        }]
      }]
    )

    expect(result).to be_valid
  end

  it 'accepts KHR_mesh_quantization attributes, morph targets, and animation output' do
    result = validate(
      'extensionsUsed' => ['KHR_mesh_quantization'],
      'buffers' => [{ 'byteLength' => 64 }],
      'bufferViews' => [
        { 'buffer' => 0, 'byteLength' => 16, 'target' => 34_962 },
        { 'buffer' => 0, 'byteOffset' => 16, 'byteLength' => 16 },
        { 'buffer' => 0, 'byteOffset' => 32, 'byteLength' => 16 }
      ],
      'accessors' => [
        { 'bufferView' => 0, 'componentType' => 5123, 'count' => 1, 'type' => 'VEC3', 'min' => [0, 0, 0],
          'max' => [1, 1, 1] },
        { 'bufferView' => 1, 'componentType' => 5126, 'count' => 1, 'type' => 'SCALAR', 'min' => [0], 'max' => [0] },
        { 'bufferView' => 2, 'componentType' => 5121, 'normalized' => true, 'count' => 1, 'type' => 'SCALAR' }
      ],
      'meshes' => [{ 'primitives' => [{ 'attributes' => { 'POSITION' => 0 }, 'targets' => [{ 'POSITION' => 0 }] }] }],
      'nodes' => [{ 'mesh' => 0 }],
      'animations' => [{
        'samplers' => [{ 'input' => 1, 'output' => 2 }],
        'channels' => [{ 'sampler' => 0, 'target' => { 'node' => 0, 'path' => 'weights' } }]
      }]
    )

    expect(result).to be_valid
  end

  it 'uses tolerant quaternion and camera magnitude semantics' do
    result = validate(
      'nodes' => [{ 'rotation' => [0, 0, 0, 0.9995] }],
      'cameras' => [
        { 'type' => 'perspective', 'perspective' => { 'yfov' => Math::PI, 'znear' => 0.1 } },
        { 'type' => 'orthographic', 'orthographic' => { 'xmag' => -1, 'ymag' => 1, 'znear' => 0, 'zfar' => 1 } }
      ]
    )

    expect(result).to be_valid
    expect(result.warnings.map(&:code)).to include(:unusual_camera_yfov, :negative_camera_magnitude)
  end

  it 'defers compressed accessor data and index ranges to KHR_draco_mesh_compression' do
    result = validate(
      'extensionsUsed' => ['KHR_draco_mesh_compression'],
      'buffers' => [{ 'byteLength' => 4 }],
      'bufferViews' => [{ 'buffer' => 0, 'byteLength' => 4 }],
      'accessors' => [
        { 'componentType' => 5126, 'count' => 2, 'type' => 'VEC3', 'min' => [0, 0, 0], 'max' => [1, 1, 1] },
        { 'componentType' => 5123, 'count' => 3, 'type' => 'SCALAR', 'max' => [4] }
      ],
      'meshes' => [{ 'primitives' => [{
        'attributes' => { 'POSITION' => 0 },
        'indices' => 1,
        'extensions' => { 'KHR_draco_mesh_compression' => { 'bufferView' => 0, 'attributes' => { 'POSITION' => 0 } } }
      }] }]
    )

    expect(result).to be_valid
  end

  def sparse_stub
    {
      'count' => 1,
      'indices' => { 'bufferView' => 0, 'componentType' => 5121 },
      'values' => { 'bufferView' => 0 }
    }
  end
end

RSpec.describe 'Rgltf load error contract' do
  it 'wraps every public load failure in the Rgltf error hierarchy' do
    unreadable = Object.new
    def unreadable.read = raise(IOError, 'read failed')

    operations = [
      -> { Rgltf.load(unreadable) },
      -> { Rgltf.load_json(Object.new) },
      -> { Rgltf.load_glb(Object.new) }
    ]
    operations.each { |operation| expect(&operation).to raise_error(Rgltf::Error) }
  end

  it 'raises ValidationError for constructor-level validation failures' do
    input = {
      'asset' => { 'version' => '2.0' },
      'accessors' => [{ 'componentType' => 9999, 'count' => 1, 'type' => 'SCALAR' }]
    }

    expect { Rgltf.load_json(input, validate: true) }.to raise_error(Rgltf::ValidationError)
    expect { Rgltf.load_json(input) }.to raise_error(Rgltf::FormatError)
  end
end
