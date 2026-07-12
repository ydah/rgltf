# frozen_string_literal: true

require 'rgltf'

embed = ARGV.delete('--embed')
input, output = ARGV
abort 'usage: ruby examples/convert.rb INPUT OUTPUT [--embed]' unless input && output && ARGV.length == 2

input = File.expand_path(input)
output = File.expand_path(output)
abort 'input and output must be different files' if input == output

document = Rgltf.load(input, validate: true, strict_extensions: false)
case File.extname(output).downcase
when '.glb'
  abort '--embed only applies to .gltf output' if embed
  document.write_glb(output)
when '.gltf'
  document.write_gltf(output, embed: !embed.nil?)
else
  abort 'output must use the .glb or .gltf extension'
end

puts "wrote #{output}"
