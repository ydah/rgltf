# Examples

Run these scripts from the repository with Bundler. When `rgltf` is installed,
the same commands work without `bundle exec`.

Build a self-contained triangle GLB:

```sh
bundle exec ruby examples/build_triangle.rb tmp/triangle.glb
```

Inspect meshes and GPU-ready accessor data:

```sh
bundle exec ruby examples/inspect.rb tmp/triangle.glb
```

Convert between GLB and glTF. Add `--embed` to place binary data in a data URI:

```sh
bundle exec ruby examples/convert.rb model.glb model.gltf --embed
bundle exec ruby examples/convert.rb model.gltf model.glb
```
