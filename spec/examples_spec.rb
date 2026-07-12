# frozen_string_literal: true

require 'open3'
require 'tmpdir'

RSpec.describe 'runnable examples' do
  let(:examples) { File.expand_path('../examples', __dir__) }
  let(:library) { File.expand_path('../lib', __dir__) }

  def run_example(name, *arguments)
    Open3.capture3(RbConfig.ruby, '-I', library, File.join(examples, name), *arguments)
  end

  it 'builds, inspects, and converts a triangle' do
    Dir.mktmpdir('rgltf-examples') do |directory|
      glb = File.join(directory, 'triangle.glb')
      embedded = File.join(directory, 'triangle.gltf')

      stdout, stderr, status = run_example('build_triangle.rb', glb)
      expect([status.success?, stderr, stdout]).to eq([true, '', "wrote #{glb}\n"])

      stdout, stderr, status = run_example('inspect.rb', glb)
      expect(status.success?).to be(true), stderr
      expect(stdout).to include('meshes: 1', 'POSITION: count=3', 'indices: count=3')

      stdout, stderr, status = run_example('convert.rb', glb, embedded, '--embed')
      expect([status.success?, stderr, stdout]).to eq([true, '', "wrote #{embedded}\n"])
      expect(Rgltf.load(embedded, validate: true).meshes.length).to eq(1)
      expect(File).not_to exist(File.join(directory, 'triangle.bin'))
    end
  end
end
