# frozen_string_literal: true

RSpec.describe 'optional meshopt fallback validation' do
  EXTENSION = 'KHR_meshopt_compression'

  it 'validates index semantics from a URI fallback' do
    expect do
      Rgltf.load_json(index_fixture, validate: true, strict_extensions: false)
    end.to raise_error(Rgltf::ValidationError, /index maximum/)
  end

  it 'validates animation times from a URI fallback' do
    expect do
      Rgltf.load_json(animation_fixture, validate: true, strict_extensions: false)
    end.to raise_error(Rgltf::ValidationError, /strictly increasing/)
  end

  %w[EXT_meshopt_compression KHR_meshopt_compression].each do |extension|
    it "reports an optional URI-less #{extension} fallback as missing" do
      fixture = base_fixture('x'.b, 1)
      fixture['extensionsUsed'] = [extension]
      fixture.fetch('buffers') << {
        'byteLength' => 1,
        'extensions' => { extension => { 'fallback' => true } }
      }
      fixture['bufferViews'] = [meshopt_view(buffer: 1, byte_length: 1, extension:)]

      result = Rgltf::Validator.validate(fixture)
      expect(result.errors.map(&:code)).to include(:missing_buffer)

      expect do
        Rgltf.load_json(fixture, validate: true, strict_extensions: false)
      end.to raise_error(Rgltf::ValidationError, /no URI or GLB BIN chunk/)
    end
  end

  def index_fixture
    fallback = "\x05".b + ("\0" * 15)
    base_fixture('x'.b, 1).merge(
      'buffers' => uri_buffers('x'.b, fallback),
      'bufferViews' => [
        meshopt_view(buffer: 1, byte_length: 1, target: 34_963),
        { 'buffer' => 1, 'byteOffset' => 4, 'byteLength' => 12, 'target' => 34_962 }
      ],
      'accessors' => [
        { 'bufferView' => 0, 'componentType' => 5121, 'count' => 1, 'type' => 'SCALAR' },
        position_accessor(1)
      ],
      'meshes' => [{ 'primitives' => [{ 'attributes' => { 'POSITION' => 1 }, 'indices' => 0 }] }]
    )
  end

  def animation_fixture
    fallback = [0.0, 0.0].pack('e*') + ("\0" * 24)
    base_fixture('x'.b, 1).merge(
      'buffers' => uri_buffers('x'.b, fallback),
      'bufferViews' => [
        meshopt_view(buffer: 1, byte_length: 8),
        { 'buffer' => 1, 'byteOffset' => 8, 'byteLength' => 24 }
      ],
      'accessors' => [
        {
          'bufferView' => 0, 'componentType' => 5126, 'count' => 2,
          'type' => 'SCALAR', 'min' => [0.0], 'max' => [0.0]
        },
        { 'bufferView' => 1, 'componentType' => 5126, 'count' => 2, 'type' => 'VEC3' }
      ],
      'nodes' => [{}],
      'animations' => [{
        'samplers' => [{ 'input' => 0, 'output' => 1 }],
        'channels' => [{ 'sampler' => 0, 'target' => { 'node' => 0, 'path' => 'translation' } }]
      }]
    )
  end

  def base_fixture(source, source_length)
    {
      'asset' => { 'version' => '2.0' },
      'extensionsUsed' => [EXTENSION],
      'buffers' => [{ 'uri' => data_uri(source), 'byteLength' => source_length }]
    }
  end

  def uri_buffers(source, fallback)
    [
      { 'uri' => data_uri(source), 'byteLength' => source.bytesize },
      { 'uri' => data_uri(fallback), 'byteLength' => fallback.bytesize }
    ]
  end

  def meshopt_view(buffer:, byte_length:, target: nil, extension: EXTENSION)
    view = {
      'buffer' => buffer,
      'byteLength' => byte_length,
      'extensions' => { extension => {
        'buffer' => 0, 'byteLength' => 1, 'byteStride' => 1,
        'count' => 1, 'mode' => 'ATTRIBUTES'
      } }
    }
    view['target'] = target if target
    view
  end

  def position_accessor(view)
    {
      'bufferView' => view, 'componentType' => 5126, 'count' => 1,
      'type' => 'VEC3', 'min' => [0.0, 0.0, 0.0], 'max' => [0.0, 0.0, 0.0]
    }
  end

  def data_uri(bytes)
    "data:application/octet-stream;base64,#{[bytes].pack('m0')}"
  end
end
