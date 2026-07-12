# frozen_string_literal: true

require_relative '../lib/rgltf'

vertex_count = Integer(ENV.fetch('VERTEX_COUNT', '1000000'))
source = Array.new(vertex_count * 3, 1.0).pack('e*')
document = Rgltf.load_json(
  {
    'asset' => { 'version' => '2.0' },
    'buffers' => [{ 'byteLength' => source.bytesize }],
    'bufferViews' => [{ 'buffer' => 0, 'byteLength' => source.bytesize }],
    'accessors' => [{ 'bufferView' => 0, 'componentType' => 5126, 'count' => vertex_count, 'type' => 'VEC3' }]
  },
  buffers: [source]
)
accessor = document.accessors.first

def measure(label)
  started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  yield
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
  puts format('%-14s %0.6fs', label, elapsed)
end

measure('packed') { accessor.packed }
measure('to_a') { accessor.to_a }
