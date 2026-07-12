# frozen_string_literal: true

module Rgltf
  module Matrix4
    IDENTITY = [
      1.0, 0.0, 0.0, 0.0,
      0.0, 1.0, 0.0, 0.0,
      0.0, 0.0, 1.0, 0.0,
      0.0, 0.0, 0.0, 1.0
    ].freeze

    module_function

    def multiply(left, right)
      Array.new(16) do |index|
        row = index % 4
        column = index / 4
        4.times.sum { |inner| left[(inner * 4) + row] * right[(column * 4) + inner] }
      end.freeze
    end

    def from_trs(translation, rotation, scale)
      x, y, z, w = rotation
      sx, sy, sz = scale
      xx = x * x
      yy = y * y
      zz = z * z
      xy = x * y
      xz = x * z
      yz = y * z
      xw = x * w
      yw = y * w
      zw = z * w
      [
        (1.0 - (2.0 * (yy + zz))) * sx, (2.0 * (xy + zw)) * sx, (2.0 * (xz - yw)) * sx, 0.0,
        (2.0 * (xy - zw)) * sy, (1.0 - (2.0 * (xx + zz))) * sy, (2.0 * (yz + xw)) * sy, 0.0,
        (2.0 * (xz + yw)) * sz, (2.0 * (yz - xw)) * sz, (1.0 - (2.0 * (xx + yy))) * sz, 0.0,
        translation[0], translation[1], translation[2], 1.0
      ].freeze
    end
  end

  class Node < Properties::Base
    IDENTITY = Matrix4::IDENTITY

    attr_reader :children, :mesh, :skin, :camera, :translation, :rotation,
                :scale, :weights

    def initialize(json, document:, index:)
      super(json, document:, index:, owner_type: :node)
      @child_indices = json.fetch('children', [])
      @mesh_index = json['mesh']
      @skin_index = json['skin']
      @camera_index = json['camera']
      @translation = json.fetch('translation', [0.0, 0.0, 0.0]).freeze
      @rotation = json.fetch('rotation', [0.0, 0.0, 0.0, 1.0]).freeze
      @scale = json.fetch('scale', [1.0, 1.0, 1.0]).freeze
      @weights = json['weights']&.freeze
      @matrix = json['matrix']&.freeze
      return unless @matrix && (json.key?('translation') || json.key?('rotation') || json.key?('scale'))

      raise FormatError, "node #{index} cannot define both matrix and TRS"
    end

    def resolve_references!
      @children = @child_indices.each_with_index.map do |child_index, child_position|
        @document.fetch_reference(:nodes, child_index, "nodes/#{index}/children/#{child_position}")
      end.freeze
      @mesh = optional_reference(:meshes, @mesh_index, "nodes/#{index}/mesh")
      @skin = optional_reference(:skins, @skin_index, "nodes/#{index}/skin")
      @camera = optional_reference(:cameras, @camera_index, "nodes/#{index}/camera")
      self
    end

    def matrix
      @matrix || (@computed_matrix ||= Matrix4.from_trs(translation, rotation, scale))
    end

    def trs?
      @matrix.nil?
    end

    def traverse(&block)
      return enum_for(:traverse) unless block

      traverse_guarded({}, &block)
      self
    end

    def world_matrix(parent_matrix = IDENTITY)
      Matrix4.multiply(parent_matrix, matrix)
    end

    class << self
      def install_larb_conversion!
        return false unless defined?(::Larb::Mat4)
        return true if public_method_defined?(:to_larb, false)

        define_method(:to_larb) { ::Larb::Mat4.new(matrix) }
        public :to_larb
        true
      end
    end

    private_class_method :install_larb_conversion!
    install_larb_conversion!

    private

    def method_missing(name, ...)
      return public_send(name, ...) if name == :to_larb && self.class.send(:install_larb_conversion!)

      super
    end

    def respond_to_missing?(name, include_private = false)
      return true if name == :to_larb && self.class.send(:install_larb_conversion!)

      super
    end

    def traverse_guarded(visiting, &block)
      raise FormatError, "node hierarchy contains a cycle at node #{index}" if visiting[object_id]

      visiting[object_id] = true
      block.call(self)
      children.each { |child| child.send(:traverse_guarded, visiting, &block) }
      visiting.delete(object_id)
    end

    def optional_reference(collection, value, path)
      value.nil? ? nil : @document.fetch_reference(collection, value, path)
    end
  end
end
