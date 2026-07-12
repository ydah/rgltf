# frozen_string_literal: true

require_relative 'builder/accessor_data'
require_relative 'builder/accessors'
require_relative 'builder/materials'
require_relative 'builder/component_builders'
require_relative 'builder/document_properties'

module Rgltf
  class Builder
    include AccessorData
    include Accessors
    include Materials
    include DocumentProperties

    Handle = Struct.new(:kind, :index, :buffer_view_index, :owner, keyword_init: true)
    TARGETS = { array_buffer: 34_962, array: 34_962, element_array: 34_963, element_array_buffer: 34_963 }.freeze

    class << self
      def build(&block)
        builder = new
        block.call(builder)
        builder.document
      end
    end

    def initialize
      @handle_owner = Object.new.freeze
      @json = { 'asset' => { 'version' => '2.0' } }
      @binary = String.new(encoding: Encoding::BINARY)
    end

    def asset(generator: nil, copyright: nil, **properties)
      values = { 'version' => '2.0' }
      values['generator'] = generator if generator
      values['copyright'] = copyright if copyright
      properties.each { |key, value| values[camelize(key)] = value }
      @json['asset'] = values
      self
    end

    def mesh(name: nil, weights: nil, extensions: nil, extras: nil)
      mesh_builder = MeshBuilder.new(self)
      yield mesh_builder
      value = { 'primitives' => mesh_builder.primitives }
      add_common_properties(value, name:, extensions:, extras:)
      value['weights'] = weights if weights
      handle(:mesh, append('meshes', value))
    end

    def node(name: nil, mesh: nil, skin: nil, camera: nil, children: nil,
             translation: nil, rotation: nil, scale: nil, matrix: nil, weights: nil, **properties)
      value = {}
      value['name'] = name if name
      value['mesh'] = reference(mesh, :mesh) if mesh
      value['skin'] = reference(skin, :skin) if skin
      value['camera'] = reference(camera, :camera) if camera
      value['children'] = children.map { |child| reference(child, :node) } if children
      value['translation'] = translation if translation
      value['rotation'] = rotation if rotation
      value['scale'] = scale if scale
      value['matrix'] = matrix if matrix
      value['weights'] = weights if weights
      value.merge!(stringify_properties(properties))
      handle(:node, append('nodes', value))
    end

    def camera(type:, name: nil, extensions: nil, extras: nil,
               projection_extensions: nil, projection_extras: nil, **projection)
      camera_type = type.to_sym
      raise ArgumentError, 'camera type must be perspective or orthographic' unless %i[perspective
                                                                                       orthographic].include?(camera_type)

      projection_value = stringify_properties(projection)
      projection_value['extensions'] = projection_extensions if projection_extensions
      projection_value['extras'] = projection_extras unless projection_extras.nil?
      value = { 'type' => camera_type.to_s, camera_type.to_s => projection_value }
      add_common_properties(value, name:, extensions:, extras:)
      handle(:camera, append('cameras', value))
    end

    def skin(joints:, inverse_bind_matrices: nil, skeleton: nil, name: nil, extensions: nil, extras: nil)
      value = { 'joints' => joints.map { |joint| reference(joint, :node) } }
      value['inverseBindMatrices'] = reference(inverse_bind_matrices, :accessor) if inverse_bind_matrices
      value['skeleton'] = reference(skeleton, :node) if skeleton
      add_common_properties(value, name:, extensions:, extras:)
      handle(:skin, append('skins', value))
    end

    def attach_skin(node, skin)
      node_handle = verify_handle(node, :node)
      @json.fetch('nodes').fetch(node_handle.index)['skin'] = reference(skin, :skin)
      node
    end

    def animation(name: nil, extensions: nil, extras: nil)
      animation_builder = AnimationBuilder.new(self)
      yield animation_builder
      value = { 'samplers' => animation_builder.samplers, 'channels' => animation_builder.channels }
      add_common_properties(value, name:, extensions:, extras:)
      handle(:animation, append('animations', value))
    end

    def scene(nodes:, name: nil, default: false, **properties)
      value = { 'nodes' => nodes.map { |node| reference(node, :node) } }
      value['name'] = name if name
      value.merge!(stringify_properties(properties))
      scene_handle = handle(:scene, append('scenes', value))
      @json['scene'] = scene_handle.index if default
      scene_handle
    end

    def document
      @json['buffers'] = [{ 'byteLength' => @binary.bytesize }] unless @binary.empty?
      Rgltf.load_json(@json, buffers: @binary.empty? ? nil : [@binary], strict_extensions: false)
    end

    def mark_accessor_target(handle, target)
      verify_handle(handle, :accessor)
      return handle unless handle.buffer_view_index

      @json.fetch('bufferViews').fetch(handle.buffer_view_index)['target'] = TARGETS.fetch(target)
      handle
    end

    def reference(handle, kind)
      verify_handle(handle, kind).index
    end

    private

    def append(collection, value)
      (@json[collection] ||= []) << value
      @json.fetch(collection).length - 1
    end

    def append_buffer_view(bytes, target:, byte_stride: nil, name: nil, extensions: nil, extras: nil)
      @binary << ("\0" * ((4 - (@binary.bytesize % 4)) % 4))
      value = { 'buffer' => 0, 'byteOffset' => @binary.bytesize, 'byteLength' => bytes.bytesize }
      value.delete('byteOffset') if value['byteOffset'].zero?
      value['target'] = target if target
      value['byteStride'] = byte_stride if byte_stride
      add_common_properties(value, name:, extensions:, extras:)
      @binary << bytes
      append('bufferViews', value)
    end

    def verify_handle(handle, kind)
      unless handle.is_a?(Handle) && handle.kind == kind && handle.owner.equal?(@handle_owner)
        raise ArgumentError, "expected a #{kind} builder handle"
      end

      handle
    end

    def stringify_properties(properties)
      properties.to_h { |key, value| [camelize(key), value] }
    end

    def add_common_properties(value, name: nil, extensions: nil, extras: nil)
      value['name'] = name if name
      value['extensions'] = extensions if extensions
      value['extras'] = extras unless extras.nil?
      value
    end

    def handle(kind, index, buffer_view_index: nil)
      Handle.new(kind:, index:, buffer_view_index:, owner: @handle_owner).freeze
    end

    def camelize(key)
      parts = key.to_s.split('_')
      parts.first + parts.drop(1).map(&:capitalize).join
    end
  end
end
