# frozen_string_literal: true

RSpec.describe Rgltf::BufferResolver do
  it 'decodes data URI buffers' do
    json = {
      'asset' => { 'version' => '2.0' },
      'buffers' => [{ 'uri' => 'data:application/octet-stream;base64,AQID', 'byteLength' => 3 }]
    }

    expect(Rgltf.load_json(json).buffers.first.bytes).to eq("\x01\x02\x03".b)
  end

  it 'rejects paths outside base_dir' do
    json = {
      'asset' => { 'version' => '2.0' },
      'buffers' => [{ 'uri' => '../secret.bin', 'byteLength' => 1 }]
    }

    expect { Rgltf.load_json(json, base_dir: __dir__).buffers.first.bytes }
      .to raise_error(Rgltf::MissingResourceError, /escapes base_dir/)
  end

  it 'safely reports whether a supplied buffer index has bytes' do
    resolver = described_class.new(base_dir: nil, supplied_buffers: ['a'.b, nil, 'b'.b])
    supplied = 4.times.map { |index| resolver.send(:supplied?, index) }
    expect(supplied)
      .to eq([true, false, true, false])

    unsafe = Object.new
    unsafe.define_singleton_method(:[]) { |_index| raise 'boom' }
    resolver = described_class.new(base_dir: nil, supplied_buffers: unsafe)
    expect(resolver.send(:supplied?, 0)).to be(false)
  end
end
