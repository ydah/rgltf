# frozen_string_literal: true

require "fileutils"
require_relative "../../lib/rgltf"

destination = File.expand_path(ARGV.fetch(0, "../../tmp/validator-fixtures"), Dir.pwd)
FileUtils.mkdir_p(destination)

png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Y9ZlqcAAAAASUVORK5CYII=".unpack1("m0")
identity = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1].map(&:to_f)

document = Rgltf::Builder.build do |builder|
  builder.asset(generator: "rgltf validator fixture")
  positions = builder.accessor(:VEC3, :f32, [0, 0, 0, 1, 0, 0, 0, 1, 0].pack("e*"), min_max: true)
  normals = builder.accessor(:VEC3, :f32, ([0, 0, 1] * 3).pack("e*"))
  texcoords = builder.accessor(:VEC2, :f32, [0, 0, 1, 0, 0, 1].pack("e*"))
  joints = builder.accessor(:VEC4, :u16, ([0, 0, 0, 0] * 3).pack("S<*"))
  weights = builder.accessor(:VEC4, :f32, ([1, 0, 0, 0] * 3).pack("e*"))
  indices = builder.accessor(:SCALAR, :u16, [0, 1, 2].pack("S<*"), target: :element_array)
  inverse_bind = builder.accessor(:MAT4, :f32, identity.pack("e*"), target: nil)
  times = builder.accessor(:SCALAR, :f32, [0, 1].pack("e*"), min_max: true, target: nil)
  translations = builder.accessor(:VEC3, :f32, [0, 0, 0, 0, 0.25, 0].pack("e*"), target: nil)

  image = builder.image(bytes: png, mime_type: "image/png", name: "pixel")
  texture = builder.texture(image:)
  material = builder.material(name: "textured", base_color_texture: texture,
                              metallic_factor: 0.0, roughness_factor: 1.0)
  mesh = builder.mesh(name: "triangle") do |part|
    part.primitive(attributes: {
      POSITION: positions, NORMAL: normals, TEXCOORD_0: texcoords,
      JOINTS_0: joints, WEIGHTS_0: weights
    }, indices:, material:)
  end
  joint = builder.node(name: "joint")
  model = builder.node(name: "model", mesh:, children: [joint])
  skin = builder.skin(joints: [joint], inverse_bind_matrices: inverse_bind, skeleton: joint)
  builder.attach_skin(model, skin)
  builder.animation(name: "move") do |animation|
    sampler = animation.sampler(input: times, output: translations)
    animation.channel(sampler:, node: joint, path: :translation)
  end
  builder.scene(nodes: [model], default: true)
end

document.write_glb(File.join(destination, "fixture.glb"))
document.write_gltf(File.join(destination, "fixture.gltf"))
document.write_gltf(File.join(destination, "fixture-embedded.gltf"), embed: true)
