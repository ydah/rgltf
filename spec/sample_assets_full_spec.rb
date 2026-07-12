# frozen_string_literal: true

require_relative 'support/sample_assets'

RSpec.describe 'complete pinned Khronos sample asset corpus' do
  unless SampleAssets.available?
    it 'is opt-in during the normal unit suite' do
      skip 'set GLTF_SAMPLE_ASSETS or run rake sample_assets:verify'
    end
    next
  end

  before(:all) { SampleAssets.assert_pinned! }

  it 'contains the frozen representation counts' do
    paths = SampleAssets.paths
    packed, decode_required = paths.partition { |path| !SampleAssets.decode_required?(path) }
    expect(paths.length).to eq(SampleAssets::REPRESENTATION_COUNT)
    expect(packed.length).to eq(SampleAssets::PACKED_REPRESENTATION_COUNT)
    expect(decode_required.length).to eq(24)
  end

  SampleAssets.paths.each do |path|
    relative = path.delete_prefix("#{SampleAssets.root}/")
    it "loads and resolves #{relative}" do
      decode_required = SampleAssets.decode_required?(path)
      document = Rgltf.load(path, lazy: decode_required, strict_extensions: false)
      SampleAssets.materialize(document, packed: !decode_required, decode_required:)
      expect(document).to be_a(Rgltf::Document)
    end
  end
end
