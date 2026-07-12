# frozen_string_literal: true

require 'open3'
require 'rbconfig'
require 'tempfile'

RSpec.describe 'glTF API model edge cases' do
  def document_with_nested_properties(registry = Rgltf::ExtensionRegistry.new)
    Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'extensionsUsed' => ['KHR_animation_pointer'],
        'buffers' => [{ 'byteLength' => 16 }],
        'bufferViews' => [{ 'buffer' => 0, 'byteLength' => 16 }],
        'accessors' => [{
          'componentType' => 5126, 'count' => 1, 'type' => 'SCALAR',
          'sparse' => {
            'count' => 1, 'extras' => { 'at' => 'sparse' },
            'extensions' => { 'VENDOR_sparse' => { 'value' => 1 } },
            'indices' => {
              'bufferView' => 0, 'componentType' => 5121, 'extras' => { 'at' => 'indices' },
              'extensions' => { 'VENDOR_indices' => { 'value' => 2 } }
            },
            'values' => {
              'bufferView' => 0, 'byteOffset' => 4, 'extras' => { 'at' => 'values' },
              'extensions' => { 'VENDOR_values' => { 'value' => 3 } }
            }
          }
        }],
        'animations' => [{
          'samplers' => [{ 'input' => 0, 'output' => 0 }],
          'channels' => [{
            'sampler' => 0,
            'target' => {
              'path' => 'pointer', 'extras' => { 'at' => 'target' },
              'extensions' => { 'KHR_animation_pointer' => { 'pointer' => '/materials/0/alphaCutoff' } }
            }
          }]
        }],
        'cameras' => [{
          'type' => 'perspective',
          'perspective' => {
            'yfov' => 1.0, 'znear' => 0.1, 'extras' => { 'at' => 'perspective' },
            'extensions' => { 'VENDOR_projection' => { 'value' => 4 } }
          }
        }]
      },
      buffers: ["\0" * 16], extensions: registry
    )
  end

  it 'preserves extensions and extras on every nested property' do
    document = document_with_nested_properties
    sparse = document.accessors.first.sparse
    target = document.animations.first.channels.first.target
    perspective = document.cameras.first.perspective

    expect([sparse.extras, sparse.indices.extras, sparse.values.extras, target.extras, perspective.extras])
      .to eq(%w[sparse indices values target perspective].map { |at| { 'at' => at } })
    expect(sparse.extension('VENDOR_sparse')).to eq('value' => 1)
    expect(sparse.indices.extension('VENDOR_indices')).to eq('value' => 2)
    expect(sparse.values.extension('VENDOR_values')).to eq('value' => 3)
    expect(perspective.extension('VENDOR_projection')).to eq('value' => 4)
    expect(target.extension('KHR_animation_pointer')).to eq('pointer' => '/materials/0/alphaCutoff')
    expect(target.node).to be_nil
    expect(target.path).to eq(:pointer)
  end

  it 'parses a texture info extension exactly once' do
    calls = 0
    handler = Object.new
    handler.define_singleton_method(:parse) do |json, **|
      calls += 1
      json
    end
    registry = Rgltf::ExtensionRegistry.new.add('VENDOR_texture', handler, on: :texture_info)
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' }, 'textures' => [{}],
        'materials' => [{
          'pbrMetallicRoughness' => {
            'baseColorTexture' => { 'index' => 0, 'extensions' => { 'VENDOR_texture' => {} } }
          }
        }]
      },
      extensions: registry
    )

    expect(document.materials.first.pbr.base_color_texture.extension('VENDOR_texture')).to eq({})
    expect(calls).to eq(1)
  end

  it "decodes only a primitive's registered extensions and keeps replacements" do
    calls = []
    replacement = Object.new
    registry = Rgltf::ExtensionRegistry.new
    registry.add('VENDOR_present', primitive_handler(calls, :present, replacement), on: :primitive)
    registry.add('VENDOR_absent', primitive_handler(calls, :absent, nil), on: :primitive)
    document = Rgltf.load_json(
      {
        'asset' => { 'version' => '2.0' },
        'meshes' => [{ 'primitives' => [{ 'attributes' => {}, 'extensions' => { 'VENDOR_present' => {} } }] }]
      },
      extensions: registry
    )

    expect(document.meshes.first.primitives).to eq([replacement])
    expect(calls).to eq([:present])
  end

  it 'validates the default scene reference while loading' do
    expect { Rgltf.load_json({ 'asset' => { 'version' => '2.0' }, 'scene' => 0 }) }
      .to raise_error(Rgltf::FormatError, /scene.*index 0/)
  end

  it 'preserves plus signs in percent-encoded data URI payloads' do
    document = Rgltf.load_json({
                                 'asset' => { 'version' => '2.0' },
                                 'buffers' => [{ 'uri' => 'data:application/octet-stream,a+b%2Bc', 'byteLength' => 5 }]
                               })

    expect(document.buffers.first.bytes).to eq('a+b+c')
  end

  it 'percent-decodes base64 data URI payloads before strict decoding' do
    document = Rgltf.load_json({
                                 'asset' => { 'version' => '2.0' },
                                 'buffers' => [
                                   { 'uri' => 'data:application/octet-stream;base64,YQ%3D%3D', 'byteLength' => 1 },
                                   { 'uri' => 'data:application/octet-stream;base64,+w%3D%3D', 'byteLength' => 1 }
                                 ]
                               })

    expect(document.buffers.first.bytes).to eq('a')
    expect(document.buffers.last.bytes).to eq("\xFB".b)
  end

  it 'does not let arbitrary extensions omit a core animation target node' do
    json = {
      'asset' => { 'version' => '2.0' },
      'accessors' => [
        { 'componentType' => 5126, 'count' => 1, 'type' => 'SCALAR' },
        { 'componentType' => 5126, 'count' => 1, 'type' => 'VEC3' }
      ],
      'animations' => [{
        'samplers' => [{ 'input' => 0, 'output' => 1 }],
        'channels' => [{
          'sampler' => 0,
          'target' => { 'path' => 'translation', 'extensions' => { 'VENDOR_target' => {} } }
        }]
      }]
    }

    expect { Rgltf.load_json(json) }.to raise_error(Rgltf::FormatError, /invalid animation target/)
  end

  it 'rejects a .glb path whose magic is invalid' do
    Tempfile.create(['invalid', '.glb']) do |file|
      file.binmode
      file.write('{"asset":{"version":"2.0"}}')
      file.flush
      expect { Rgltf.load(file.path) }.to raise_error(Rgltf::FormatError, /bad magic/)
    end
  end

  it 'defines to_larb only when Larb is already loaded and preserves column-major order' do
    expect(Rgltf::Node.instance_methods(false)).not_to include(:to_larb)
    code = <<~RUBY
      module Larb
        class Mat4
          attr_reader :values
          def initialize(values) = @values = values
        end
      end
      require "rgltf"
      doc = Rgltf.load_json({"asset" => {"version" => "2.0"}, "nodes" => [{"translation" => [1, 2, 3]}]})
      abort "incorrect matrix" unless doc.nodes.first.to_larb.values.values_at(12, 13, 14) == [1, 2, 3]
    RUBY
    _stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I#{File.expand_path('../lib', __dir__)}", '-e', code)

    expect(status).to be_success, stderr
  end

  it 'wraps invalid input failures in the library error hierarchy' do
    expect { Rgltf.load(Object.new) }.to raise_error(Rgltf::Error)
    expect { Rgltf.load_json(Object.new) }.to raise_error(Rgltf::Error)
    expect { Rgltf.load_glb(Object.new) }.to raise_error(Rgltf::Error)
  end

  def primitive_handler(calls, label, replacement)
    Object.new.tap do |handler|
      handler.define_singleton_method(:parse) { |json, **| json }
      handler.define_singleton_method(:decode_primitive) do |primitive, **|
        calls << label
        replacement || primitive
      end
    end
  end
end
