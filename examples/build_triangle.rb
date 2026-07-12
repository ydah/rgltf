# frozen_string_literal: true

require 'rgltf'

output = File.expand_path(ARGV.fetch(0, 'triangle.glb'))
abort 'output must use the .glb extension' unless File.extname(output).downcase == '.glb'

positions = [
  -0.5, -0.5, 0.0,
  0.5, -0.5, 0.0,
  0.0, 0.5, 0.0
].pack('e*')
colors = [
  255, 64, 64, 255,
  64, 255, 64, 255,
  64, 64, 255, 255
].pack('C*')
indices = [0, 1, 2].pack('S<*')

document = Rgltf::Builder.build do |builder|
  builder.asset(generator: 'rgltf build_triangle example')
  position_accessor = builder.accessor(:VEC3, :f32, positions, min_max: true)
  color_accessor = builder.accessor(:VEC4, :u8, colors, normalized: true)
  index_accessor = builder.accessor(:SCALAR, :u16, indices, target: :element_array)
  material = builder.material(name: 'vertex colors', metallic_factor: 0.0, roughness_factor: 1.0)

  mesh = builder.mesh(name: 'triangle') do |mesh_builder|
    mesh_builder.primitive(
      attributes: { POSITION: position_accessor, COLOR_0: color_accessor },
      indices: index_accessor,
      material: material
    )
  end

  node = builder.node(name: 'triangle', mesh: mesh)
  builder.scene(name: 'main', nodes: [node], default: true)
end

document.write_glb(output)
puts "wrote #{output}"
