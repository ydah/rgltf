# frozen_string_literal: true

require 'digest'

RSpec.describe 'the frozen public API contract' do
  contract = JSON.parse(File.read(File.expand_path('fixtures/public_api.json', __dir__)))

  def parameters(callable)
    callable.parameters.map { |kind, name| [kind.to_s, name.to_s] }
  end

  def owned_instance_methods(object)
    object.public_instance_methods.select do |method_name|
      owner = object.instance_method(method_name).owner.name
      owner&.start_with?('Rgltf')
    end.sort.to_h { |method_name| [method_name.to_s, parameters(object.instance_method(method_name))] }
  end

  def module_surface(object)
    {
      'kind' => object.class.name,
      'constants' => object.constants(false).map(&:to_s).sort,
      'instance_methods' => owned_instance_methods(object),
      'class_methods' => object.singleton_methods(false).sort.to_h do |method_name|
        [method_name.to_s, parameters(object.method(method_name))]
      end
    }
  end

  def public_surface
    modules = { 'Rgltf' => Rgltf }
    seen = { Rgltf.object_id => true }
    pending = [Rgltf]
    until pending.empty?
      owner = pending.shift
      owner.constants(false).sort.each do |constant_name|
        object = owner.const_get(constant_name, false)
        next unless object.is_a?(Module) && object.name&.start_with?('Rgltf::')
        next if seen[object.object_id]

        seen[object.object_id] = true
        modules[object.name] = object
        pending << object
      end
    end
    modules.sort.to_h { |name, object| [name, module_surface(object)] }
  end

  it 'keeps every top-level class, module, constant, method, and signature exact' do
    constants = Rgltf.constants(false).reject { |name| name == :VERSION }.map(&:to_s).sort
    expect(constants).to eq(contract.fetch('public_constants').sort)
    digest = Digest::SHA256.hexdigest(JSON.generate(public_surface))
    expect(digest).to eq(contract.fetch('surface_sha256'))
  end

  it 'keeps the published version and primary signatures readable' do
    expect(Rgltf::VERSION).to eq(contract.fetch('version'))
    signatures = {
      'Rgltf.load' => parameters(Rgltf.method(:load)),
      'Rgltf.load_glb' => parameters(Rgltf.method(:load_glb)),
      'Rgltf.load_json' => parameters(Rgltf.method(:load_json)),
      'Document#to_glb' => parameters(Rgltf::Document.instance_method(:to_glb)),
      'Document#write_glb' => parameters(Rgltf::Document.instance_method(:write_glb)),
      'Document#write_gltf' => parameters(Rgltf::Document.instance_method(:write_gltf)),
      'Builder.build' => parameters(Rgltf::Builder.method(:build))
    }
    expect(signatures).to eq(contract.fetch('signatures'))
  end

  it 'keeps documented failures under Rgltf::Error' do
    errors = %i[FormatError UnsupportedError UnsupportedExtensionError MissingResourceError ValidationError]
    expect(errors.map { |name| Rgltf.const_get(name) < Rgltf::Error }).to all(be(true))
  end
end
