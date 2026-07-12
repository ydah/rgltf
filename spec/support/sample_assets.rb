# frozen_string_literal: true

require 'json'

module SampleAssets
  SHA = '2bac6f8c57bf471df0d2a1e8a8ec023c7801dddf'
  REPRESENTATION_COUNT = 334
  PACKED_REPRESENTATION_COUNT = 310
  DECODE_EXTENSIONS = %w[
    KHR_draco_mesh_compression
    EXT_meshopt_compression
    KHR_meshopt_compression
  ].freeze
  MANIFEST = File.expand_path('../fixtures/sample_assets_manifest.txt', __dir__)

  module_function

  def root
    ENV.fetch('GLTF_SAMPLE_ASSETS', nil)
  end

  def available?
    root && File.directory?(root)
  end

  def paths
    Dir[File.join(root, 'Models', '**', '*.{gltf,glb}')]
  end

  def manifest_paths
    entries = File.readlines(MANIFEST, chomp: true).reject { |line| line.empty? || line.start_with?('#') }
    entries.map { |entry| File.join(root, entry) }
  end

  def model_name(path)
    path.delete_prefix("#{root}/").split('/').fetch(1)
  end

  def decode_required?(path)
    !!extensions_used(path).intersect?(DECODE_EXTENSIONS)
  end

  def extensions_used(path)
    json_for(path).fetch('extensionsUsed', [])
  end

  def json_for(path)
    bytes = File.binread(path)
    return JSON.parse(bytes) unless bytes.start_with?('glTF')

    json, = Rgltf::GLB.read(bytes)
    JSON.parse(json)
  end

  def materialize(document, packed: true, decode_required: false)
    buffers = if decode_required
                document.buffers.select { |buffer| buffer.uri || buffer.index.zero? }
              else
                document.buffers
              end
    buffers.each(&:bytes)
    document.images.each(&:bytes)
    document.accessors.each(&:packed) if packed
    document
  end

  def assert_pinned!
    actual = IO.popen(['git', '-C', root, 'rev-parse', 'HEAD'], &:read).strip
    raise "expected glTF-Sample-Assets #{SHA}, got #{actual.inspect}" unless actual == SHA
  end
end
