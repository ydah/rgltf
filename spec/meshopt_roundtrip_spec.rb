# frozen_string_literal: true

require_relative 'support/sample_assets'

RSpec.describe 'meshopt decode-target round trips' do
  CASES = {
    'BrainStem' => 'glTF-Meshopt/BrainStem.gltf',
    'DragonAttenuation' => 'glTF-Meshopt-EXT/DragonAttenuation.gltf',
    'MeshoptCubeTest' => 'glTF-Meshopt/MeshoptCubeTest.gltf'
  }.freeze

  it 'preserves compressed payloads and allocates URI-less decode targets' do
    document = Rgltf.load_json(meshopt_fixture, validate: true, strict_extensions: false)

    glb = document.to_glb
    json_string, binary = Rgltf::GLB.read(glb)
    json = JSON.parse(json_string)
    expect(binary.byteslice(0, 3)).to eq('abc')
    expect(binary.byteslice(4, 5)).to eq("\0" * 5)
    expect(json.dig('bufferViews', 0)).to include('buffer' => 0, 'byteOffset' => 5)
    expect(json.dig('bufferViews', 0, 'extensions', 'KHR_meshopt_compression'))
      .to include('buffer' => 0, 'byteOffset' => 1)
    reloaded = Rgltf.load_glb(glb, validate: true, strict_extensions: false)
    expect(reloaded.to_glb).to eq(glb)
  end

  it 'detects an untagged URI-less target from its meshopt buffer view' do
    fixture = meshopt_fixture
    fixture.fetch('buffers').last.delete('extensions')

    expect(Rgltf::Validator.validate(fixture)).to be_valid

    document = Rgltf.load_json(fixture, validate: true, strict_extensions: false)
    _json, binary = Rgltf::GLB.read(document.to_glb)

    expect(binary.byteslice(4, 5)).to eq("\0" * 5)
  end

  it 'keeps real bytes when the meshopt target buffer has a URI' do
    fixture = meshopt_fixture
    fixture.fetch('buffers').last.replace(
      'uri' => 'data:application/octet-stream;base64,MTIzNDU=',
      'byteLength' => 5
    )

    document = Rgltf.load_json(fixture, validate: true, strict_extensions: false)
    _json, binary = Rgltf::GLB.read(document.to_glb)

    expect(binary.byteslice(4, 5)).to eq('12345')
  end

  %w[EXT_meshopt_compression KHR_meshopt_compression].each do |extension|
    it "keeps a supplied #{extension} target buffer" do
      fixture = meshopt_fixture(extension:)
      fixture.delete('extensionsRequired')
      document = Rgltf.load_json(
        fixture,
        buffers: ['abc'.b, '12345'.b],
        validate: true,
        strict_extensions: false
      )
      _json, binary = Rgltf::GLB.read(document.to_glb)

      expect(binary.byteslice(4, 5)).to eq('12345')
    end
  end

  def meshopt_fixture(extension: 'KHR_meshopt_compression')
    {
      'asset' => { 'version' => '2.0' },
      'extensionsUsed' => [extension],
      'extensionsRequired' => [extension],
      'buffers' => [
        { 'uri' => 'data:application/octet-stream;base64,YWJj', 'byteLength' => 3 },
        { 'byteLength' => 5, 'extensions' => { extension => { 'fallback' => true } } }
      ],
      'bufferViews' => [{
        'buffer' => 1, 'byteOffset' => 1, 'byteLength' => 4,
        'extensions' => { extension => {
          'buffer' => 0, 'byteOffset' => 1, 'byteLength' => 2,
          'byteStride' => 1, 'count' => 2, 'mode' => 'ATTRIBUTES'
        } }
      }]
    }
  end

  unless SampleAssets.available?
    it 'runs sample regressions when the pinned corpus is available' do
      skip 'set GLTF_SAMPLE_ASSETS or run rake sample_assets:verify'
    end
    next
  end

  before(:all) { SampleAssets.assert_pinned! }

  CASES.each do |model, representation|
    it "validates and round-trips #{model}" do
      path = File.join(SampleAssets.root, 'Models', model, representation)
      document = Rgltf.load(path, validate: true, strict_extensions: false)
      glb = document.to_glb
      reloaded = Rgltf.load_glb(glb, validate: true, strict_extensions: false)

      expect(reloaded.to_glb).to eq(glb)
    end
  end
end
