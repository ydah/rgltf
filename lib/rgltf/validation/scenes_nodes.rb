# frozen_string_literal: true

module Rgltf
  module Validation
    class ScenesNodes < Rule
      def validate
        validate_scenes
        validate_nodes
        validate_hierarchy
      end

      private

      def validate_scenes
        array('scenes').each_with_index do |raw, scene_index|
          scene = object(raw, "scenes/#{scene_index}")
          nodes = scene.fetch('nodes', [])
          unless nodes.is_a?(Array)
            error(:invalid_type, "scenes/#{scene_index}/nodes", 'must be an array')
            next
          end
          validate_unique(nodes, "scenes/#{scene_index}/nodes", :duplicate_scene_node)
          nodes.each_with_index do |node, index|
            reference('nodes', node, "scenes/#{scene_index}/nodes/#{index}", required: true)
          end
        end
      end

      def validate_nodes
        array('nodes').each_with_index do |raw, node_index|
          node = object(raw, "nodes/#{node_index}")
          path = "nodes/#{node_index}"
          validate_transform(node, path)
          %w[mesh skin camera].each do |key|
            reference((key == 'mesh' ? 'meshes' : "#{key}s").to_s, node[key], "#{path}/#{key}") if node.key?(key)
          end
          if node.key?('skin') && !node.key?('mesh')
            warning(:skin_without_mesh, "#{path}/skin",
                    'skin has no effect without a mesh on the same node')
          end
          validate_children(node.fetch('children', []), node_index, path)
          validate_node_weights(node, path)
        end
      end

      def validate_transform(node, path)
        trs = %w[translation rotation scale].any? { |key| node.key?(key) }
        error(:matrix_trs_conflict, path, 'cannot define both matrix and TRS') if node.key?('matrix') && trs
        context.numeric_array(node['matrix'], 16, "#{path}/matrix") if node.key?('matrix')
        context.numeric_array(node['translation'], 3, "#{path}/translation") if node.key?('translation')
        context.numeric_array(node['scale'], 3, "#{path}/scale") if node.key?('scale')
        return unless node.key?('rotation') && context.numeric_array(node['rotation'], 4, "#{path}/rotation")

        magnitude = Math.sqrt(node['rotation'].sum { |value| value * value })
        return if (magnitude - 1.0).abs <= 1e-3

        error(:rotation_not_normalized, "#{path}/rotation",
              'quaternion must have unit length')
      end

      def validate_children(children, node_index, path)
        unless children.is_a?(Array)
          error(:invalid_type, "#{path}/children", 'must be an array')
          return
        end
        validate_unique(children, "#{path}/children", :duplicate_child)
        children.each_with_index do |child, index|
          reference('nodes', child, "#{path}/children/#{index}", required: true)
          if child == node_index
            error(:node_self_reference, "#{path}/children/#{index}",
                  'node cannot be its own child')
          end
        end
      end

      def validate_node_weights(node, path)
        return unless node.key?('weights')

        weights = node['weights']
        unless weights.is_a?(Array) && weights.all? { |weight| finite?(weight) }
          error(:invalid_node_weights, "#{path}/weights", 'must be an array of finite numbers')
          return
        end
        mesh = array('meshes')[node['mesh']] if node['mesh'].is_a?(Integer)
        targets = mesh&.dig('primitives', 0, 'targets')
        return unless targets.is_a?(Array) && weights.length != targets.length

        error(:node_weights_count_mismatch, "#{path}/weights", 'count must equal morph target count')
      end

      def validate_hierarchy
        parents = Hash.new { |hash, key| hash[key] = [] }
        array('nodes').each_with_index do |node, parent|
          next unless node.is_a?(Hash) && node['children'].is_a?(Array)

          node['children'].grep(Integer).each do |child|
            parents[child] << parent if child.between?(0, array('nodes').length - 1)
          end
        end
        parents.each do |child, values|
          error(:node_multiple_parents, "nodes/#{child}", 'node has more than one parent') if values.uniq.length > 1
        end
        array('scenes').each_with_index do |scene, scene_index|
          next unless scene.is_a?(Hash) && scene['nodes'].is_a?(Array)

          scene['nodes'].each_with_index do |root, root_index|
            next unless root.is_a?(Integer) && parents[root].any?

            error(:scene_node_has_parent, "scenes/#{scene_index}/nodes/#{root_index}",
                  'scene root node must not have a parent')
          end
        end
        visiting = {}
        visited = {}
        array('nodes').each_index { |index| visit(index, visiting, visited) }
      end

      def visit(index, visiting, visited)
        return if visited[index]

        if visiting[index]
          error(:node_cycle, "nodes/#{index}/children", 'node hierarchy contains a cycle')
          return
        end
        visiting[index] = true
        node = array('nodes')[index]
        children = node.is_a?(Hash) && node['children'].is_a?(Array) ? node['children'] : []
        children.grep(Integer).each do |child|
          visit(child, visiting, visited) if child.between?(0, array('nodes').length - 1)
        end
        visiting.delete(index)
        visited[index] = true
      end

      def validate_unique(values, path, code)
        duplicates = values.select { |value| values.count(value) > 1 }.uniq
        duplicates.each { |value| error(code, path, "contains duplicate #{value.inspect}") }
      end
    end
  end
end
