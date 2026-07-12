# frozen_string_literal: true

module Rgltf
  class Document
    COLLECTIONS = {
      'buffers' => Buffer,
      'bufferViews' => BufferView,
      'accessors' => Accessor,
      'images' => Image,
      'samplers' => Sampler,
      'textures' => Texture,
      'materials' => Material,
      'meshes' => Mesh,
      'cameras' => Camera,
      'nodes' => Node,
      'skins' => Skin,
      'animations' => Animation,
      'scenes' => Scene
    }.freeze

    attr_reader :asset, :scenes, :nodes, :meshes, :accessors, :buffer_views,
                :buffers, :materials, :textures, :images, :samplers, :skins,
                :animations, :cameras, :extensions_used, :extensions_required,
                :extensions, :extras, :extension_registry, :buffer_resolver,
                :raw_json, :validation_result

    def initialize(json, base_dir:, supplied_buffers:, glb_bin:, lazy:,
                   extension_registry:, validate:, strict_extensions:)
      @raw_json = json
      @extension_registry = extension_registry
      @extensions_used = json.fetch('extensionsUsed', []).freeze
      @extensions_required = json.fetch('extensionsRequired', []).freeze
      @extras = json['extras']
      reject_unsupported_extensions! if strict_extensions
      @buffer_resolver = BufferResolver.new(base_dir:, glb_bin:, supplied_buffers:)
      @asset = Asset.new(json.fetch('asset'), document: self)
      reject_unsupported_version!

      build_collections(json)
      validate_default_scene_reference!
      @extensions = parse_extensions(json.fetch('extensions', {}), :document, self).freeze
      nodes.each(&:resolve_references!)
      parse_property_extensions!
      decode_primitives!
      buffers.each(&:bytes) unless lazy

      @validation_result = Validator.validate(self) if validate || !strict_extensions
      if validate && !validation_result.errors.empty?
        raise ValidationError, validation_result.errors.map(&:message).join('; ')
      end
    rescue KeyError => e
      raise FormatError, "missing required glTF property: #{e.message}"
    end

    def fetch_reference(collection, index, path)
      objects = public_send(collection)
      return objects[index] if index.is_a?(Integer) && index >= 0 && index < objects.length

      raise FormatError, "#{path} references missing #{collection.to_s.tr('_', ' ')} index #{index.inspect}"
    end

    def default_scene
      @default_scene_index.nil? ? nil : fetch_reference(:scenes, @default_scene_index, 'scene')
    end

    def extension(name)
      extensions[name]
    end

    def each_mesh_instance
      return enum_for(:each_mesh_instance) unless block_given?

      scenes.each do |scene|
        scene.nodes.each { |node| visit_mesh_instances(node, Matrix4::IDENTITY, {}) { |*values| yield(*values) } }
      end
      self
    end

    def release_buffers!
      accessors.each(&:release!)
      images.each(&:release!)
      buffer_resolver.release!
      self
    end

    def to_glb(validate: true)
      Writer.new(self, validate:).to_glb
    end

    def write_glb(path, validate: true)
      Writer.new(self, validate:).write_glb(path)
    end

    def write_gltf(path, embed: false, validate: true)
      Writer.new(self, validate:).write_gltf(path, embed:)
    end

    private

    def build_collections(json)
      COLLECTIONS.each do |json_key, klass|
        ruby_name = json_key == 'bufferViews' ? :buffer_views : json_key.to_sym
        values = json.fetch(json_key, []).each_with_index.map do |properties, index|
          klass.new(properties, document: self, index:)
        end.freeze
        instance_variable_set("@#{ruby_name}", values)
      end
      @default_scene_index = json['scene']
    end

    def parse_property_extensions!
      objects = [asset, *COLLECTIONS.keys.flat_map do |json_key|
        public_send(json_key == 'bufferViews' ? :buffer_views : json_key)
      end]
      objects.each(&:parse_extensions!)
    end

    def decode_primitives!
      meshes.each do |mesh|
        decoded = mesh.primitives.map { |primitive| extension_registry.decode_primitive(primitive, doc: self) }
        mesh.replace_primitives!(decoded)
      end
    end

    def validate_default_scene_reference!
      return if @default_scene_index.nil?

      fetch_reference(:scenes, @default_scene_index, 'scene')
    end

    def parse_extensions(values, owner_type, owner)
      values.to_h do |name, value|
        [name, extension_registry.parse(name, value, on: owner_type, owner:, doc: self)]
      end
    end

    def reject_unsupported_extensions!
      missing = extensions_required.reject { |name| extension_registry.known?(name) }
      return if missing.empty?

      raise UnsupportedExtensionError, "required extension is not registered: #{missing.join(', ')}"
    end

    def reject_unsupported_version!
      version = asset.version.to_s
      raise UnsupportedError, "glTF version #{version}" unless version.split('.').first == '2'
    end

    def visit_mesh_instances(node, parent_matrix, visiting, &block)
      raise FormatError, "node hierarchy contains a cycle at node #{node.index}" if visiting[node.object_id]

      visiting[node.object_id] = true
      world = node.world_matrix(parent_matrix)
      block.call(node, node.mesh, world) if node.mesh
      node.children.each { |child| visit_mesh_instances(child, world, visiting, &block) }
      visiting.delete(node.object_id)
    end
  end
end
