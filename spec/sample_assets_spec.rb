# frozen_string_literal: true

require_relative 'support/sample_assets'

RSpec.describe 'Khronos sample asset manifest' do
  unless SampleAssets.available?
    it 'is opt-in during the normal unit suite' do
      skip 'set GLTF_SAMPLE_ASSETS or run rake sample_assets:verify'
    end
    next
  end

  before(:all) { SampleAssets.assert_pinned! }

  it 'contains 30 existing representations from 30 distinct models' do
    paths = SampleAssets.manifest_paths
    expect(paths.length).to eq(30)
    expect(paths).to all(satisfy { |path| File.file?(path) })
    expect(paths.map { |path| SampleAssets.model_name(path) }.uniq.length).to eq(30)
  end

  it 'covers external, embedded, and binary glTF representations' do
    representations = SampleAssets.manifest_paths.map { |path| File.basename(File.dirname(path)) }
    expect(representations).to include('glTF', 'glTF-Embedded', 'glTF-Binary')
  end

  it 'covers sparse, skin, animation, camera, data URI, and bundled KHR features' do
    documents = SampleAssets.manifest_paths.map { |path| SampleAssets.json_for(path) }
    extensions = documents.flat_map { |json| json.fetch('extensionsUsed', []) }.uniq
    bundled = %w[
      KHR_materials_unlit KHR_texture_transform
      KHR_lights_punctual KHR_materials_emissive_strength
    ]
    expect(documents.any? do |json|
      json.fetch('accessors', []).any? do |accessor|
        accessor.key?('sparse')
      end
    end).to be(true)
    expect(documents.any? { |json| json.key?('skins') }).to be(true)
    expect(documents.any? { |json| json.key?('animations') }).to be(true)
    expect(documents.any? { |json| json.key?('cameras') }).to be(true)
    expect(documents.any? { |json| JSON.generate(json).include?('data:') }).to be(true)
    expect(extensions).to include(*bundled)
  end

  SampleAssets.manifest_paths.each do |path|
    it "eagerly loads #{SampleAssets.model_name(path)} and every resource" do
      document = Rgltf.load(path, lazy: false, strict_extensions: false)
      expect(SampleAssets.materialize(document)).to be_a(Rgltf::Document)
    end
  end
end
