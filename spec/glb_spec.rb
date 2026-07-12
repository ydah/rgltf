# frozen_string_literal: true

RSpec.describe Rgltf::GLB do
  it 'round-trips JSON and BIN chunks' do
    binary = described_class.write('{"asset":{"version":"2.0"}}', 'abc')
    json, bin = described_class.read(binary)

    expect(JSON.parse(json)).to eq('asset' => { 'version' => '2.0' })
    expect(bin).to start_with('abc')
    expect(binary.bytesize % 4).to eq(0)
  end

  it 'rejects malformed containers' do
    expect { described_class.read('nope') }.to raise_error(Rgltf::FormatError)
  end

  it 'requires the declared length to exactly match the container' do
    binary = described_class.write('{"asset":{"version":"2.0"}}')

    expect { described_class.read("#{binary}junk") }.to raise_error(Rgltf::FormatError, /length/)
    expect { described_class.read(binary.byteslice(0, binary.bytesize - 1)) }
      .to raise_error(Rgltf::FormatError, /length/)
  end

  it 'rejects duplicate standard chunks' do
    json = described_class.pad('{"asset":{"version":"2.0"}}'.b, 0x20)
    bin = described_class.pad('data'.b, 0x00)

    duplicate_json = container([Rgltf::GLB::CHUNK_JSON, json], [Rgltf::GLB::CHUNK_JSON, json])
    duplicate_bin = container(
      [Rgltf::GLB::CHUNK_JSON, json],
      [Rgltf::GLB::CHUNK_BIN, bin],
      [Rgltf::GLB::CHUNK_BIN, bin]
    )
    expect { described_class.read(duplicate_json) }.to raise_error(Rgltf::FormatError, /duplicate JSON/)
    expect { described_class.read(duplicate_bin) }.to raise_error(Rgltf::FormatError, /duplicate BIN/)
  end

  it 'rejects unaligned totals and chunks while skipping aligned unknown chunks' do
    json = described_class.pad('{"asset":{"version":"2.0"}}'.b, 0x20)
    unknown = container([Rgltf::GLB::CHUNK_JSON, json], [0x12345678, 'skip'.b])
    expect(described_class.read(unknown).first).to eq(json)

    unaligned_chunk = container([Rgltf::GLB::CHUNK_JSON, json], [0x12345678, 'bad'.b])
    expect { described_class.read(unaligned_chunk) }.to raise_error(Rgltf::FormatError, /aligned/)

    unaligned_total = unknown.dup
    unaligned_total[8, 4] = [unknown.bytesize - 1].pack('L<')
    expect { described_class.read(unaligned_total.byteslice(0, unknown.bytesize - 1)) }
      .to raise_error(Rgltf::FormatError, /aligned/)
  end

  def container(*chunks)
    payload = chunks.map { |type, body| [body.bytesize, type].pack('L<L<') + body }.join
    [Rgltf::GLB::MAGIC, 2, 12 + payload.bytesize].pack('L<L<L<') + payload
  end
end
