# frozen_string_literal: true

require 'rgltf'

path = ARGV.shift || abort('usage: ruby examples/inspect.rb MODEL.glb|MODEL.gltf')
abort "unexpected arguments: #{ARGV.join(' ')}" unless ARGV.empty?

document = Rgltf.load(path, validate: true, strict_extensions: false)
puts "asset version: #{document.asset.version}"
puts "generator: #{document.asset.generator || '(unspecified)'}"
puts "scenes: #{document.scenes.length}"
puts "meshes: #{document.meshes.length}"

document.meshes.each_with_index do |mesh, mesh_index|
  puts "mesh #{mesh_index}: #{mesh.name || '(unnamed)'}"
  mesh.primitives.each_with_index do |primitive, primitive_index|
    puts "  primitive #{primitive_index}: #{primitive.mode}"
    primitive.attributes.each do |semantic, accessor|
      puts "    #{semantic}: count=#{accessor.count} format=#{accessor.vertex_format || 'n/a'} " \
           "bytes=#{accessor.packed.bytesize}"
    end
    next unless primitive.indices

    puts "    indices: count=#{primitive.indices.count} " \
         "u32_bytes=#{primitive.indices.packed_as_u32.bytesize}"
  end
end
