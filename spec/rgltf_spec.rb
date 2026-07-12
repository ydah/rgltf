# frozen_string_literal: true

RSpec.describe Rgltf do
  it 'exposes its version' do
    expect(Rgltf::VERSION).to eq('1.0.0')
  end

  it 'loads a minimal glTF document' do
    document = described_class.load_json('{"asset":{"version":"2.0"}}')

    expect(document.asset.version).to eq('2.0')
    expect(document.buffers).to be_empty
  end

  it 'reports missing path resources through the error hierarchy' do
    expect { described_class.load('does-not-exist.gltf') }
      .to raise_error(Rgltf::MissingResourceError)
  end
end
