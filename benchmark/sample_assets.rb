# frozen_string_literal: true

require 'json'

library = ENV.fetch('RGLTF_LIB_PATH', File.expand_path('../lib', __dir__))
$LOAD_PATH.unshift(library)
require 'rgltf'

root = ENV.fetch('GLTF_SAMPLE_ASSETS') do
  abort 'Set GLTF_SAMPLE_ASSETS to a pinned glTF-Sample-Assets checkout'
end
iterations = Integer(ENV.fetch('BENCHMARK_ITERATIONS', '5'))
warmup = Integer(ENV.fetch('BENCHMARK_WARMUP', '1'))
abort 'BENCHMARK_ITERATIONS must be at least 3' if iterations < 3

def measure
  started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  value = yield
  [Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at, value]
end

def median(values)
  sorted = values.sort
  middle = sorted.length / 2
  return sorted.fetch(middle) if sorted.length.odd?

  (sorted.fetch(middle - 1) + sorted.fetch(middle)) / 2.0
end

def representation(root, model)
  path = File.join(root, 'Models', model, 'glTF-Binary', "#{model}.glb")
  abort "Missing benchmark representation: #{path}" unless File.file?(path)

  path
end

def run_once(path)
  GC.start
  load_seconds, document = measure { Rgltf.load(path, strict_extensions: false) }
  packed_seconds, = measure { document.accessors.each(&:packed) }
  { 'load_seconds' => load_seconds, 'packed_seconds' => packed_seconds }
end

models = %w[NodePerformanceTest BrainStem].to_h do |model|
  path = representation(root, model)
  warmup.times { run_once(path) }
  samples = Array.new(iterations) { run_once(path) }
  metrics = %w[load_seconds packed_seconds].to_h do |metric|
    values = samples.map { |sample| sample.fetch(metric) }
    [metric, { 'median' => median(values), 'samples' => values }]
  end
  [model, metrics]
end

puts JSON.pretty_generate(
  'schema' => 1,
  'ruby' => RUBY_DESCRIPTION,
  'warmup' => warmup,
  'iterations' => iterations,
  'models' => models
)
