# frozen_string_literal: true

module Rgltf
  module Validation
    class Skins < Rule
      def validate
        array('skins').each_with_index { |raw, index| validate_skin(object(raw, "skins/#{index}"), index) }
        validate_skinned_meshes
      end

      private

      def validate_skin(skin, index)
        path = "skins/#{index}"
        joints = skin['joints']
        unless joints.is_a?(Array) && !joints.empty?
          error(:skin_joints_missing, "#{path}/joints", 'must be a non-empty array')
          joints = []
        end
        duplicates = joints.select { |joint| joints.count(joint) > 1 }.uniq
        duplicates.each do |joint|
          error(:duplicate_skin_joint, "#{path}/joints", "contains duplicate #{joint.inspect}")
        end
        joints.each_with_index do |joint, position|
          reference('nodes', joint, "#{path}/joints/#{position}", required: true)
        end
        reference('nodes', skin['skeleton'], "#{path}/skeleton") if skin.key?('skeleton')
        validate_skeleton(skin['skeleton'], joints, path) if skin['skeleton'].is_a?(Integer)
        return unless skin.key?('inverseBindMatrices')

        validate_inverse_bind_matrices(skin['inverseBindMatrices'], joints.length,
                                       path)
      end

      def validate_inverse_bind_matrices(index, joint_count, path)
        return unless reference('accessors', index, "#{path}/inverseBindMatrices", required: true)

        accessor = array('accessors')[index]
        return unless accessor.is_a?(Hash)

        valid = accessor['componentType'] == 5126 && accessor['type'] == 'MAT4' && !accessor.fetch('normalized', false)
        unless valid
          error(:invalid_inverse_bind_matrices, "#{path}/inverseBindMatrices",
                'must be a non-normalized MAT4 FLOAT accessor')
        end
        return unless accessor['count'].is_a?(Integer) && accessor['count'] < joint_count

        error(:inverse_bind_count_mismatch, "#{path}/inverseBindMatrices", 'count must be at least joint count')
      end

      def validate_skeleton(skeleton, joints, path)
        return unless skeleton.between?(0, array('nodes').length - 1)

        descendants = collect_descendants(skeleton, {})
        joints.grep(Integer).each do |joint|
          unless descendants[joint]
            error(:joint_outside_skeleton, "#{path}/joints",
                  "joint #{joint} is not below skeleton")
          end
        end
      end

      def collect_descendants(index, found)
        return found if found[index]

        found[index] = true
        node = array('nodes')[index]
        children = node.is_a?(Hash) && node['children'].is_a?(Array) ? node['children'] : []
        children.grep(Integer).each do |child|
          collect_descendants(child, found) if child.between?(0, array('nodes').length - 1)
        end
        found
      end

      def validate_skinned_meshes
        array('nodes').each_with_index do |node, node_index|
          next unless node.is_a?(Hash) && node.key?('skin') && node['mesh'].is_a?(Integer)

          mesh = array('meshes')[node['mesh']]
          next unless mesh.is_a?(Hash) && mesh['primitives'].is_a?(Array)

          mesh['primitives'].each_with_index do |primitive, primitive_index|
            attributes = primitive.is_a?(Hash) ? primitive['attributes'] : nil
            next if attributes.is_a?(Hash) && attributes.key?('JOINTS_0') && attributes.key?('WEIGHTS_0')

            error(:skinned_primitive_attributes_missing,
                  "nodes/#{node_index}/mesh/primitives/#{primitive_index}/attributes",
                  'skinned primitives must define JOINTS_0 and WEIGHTS_0')
          end
        end
      end
    end
  end
end
