extends SceneTree

# Loads the car GLB at runtime with GLTFDocument (no Godot import step needed).
# Run: godot --headless --path . --script tools/test_car_gltf.gd -- <path to .glb>

func _init() -> void:
	var path := "res://models/tabriz_car.glb"
	for a in OS.get_cmdline_user_args():
		path = a
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		print("GLB LOAD FAILED: ", err, " path=", path)
		quit(1)
		return
	var scene := doc.generate_scene(state)
	root.add_child(scene)
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	var names := []
	for m in meshes:
		names.append(m.name)
	print("GLB OK: ", path, " nodes=", names)
	for m in meshes:
		m.mesh = null
	root.remove_child(scene)
	scene.free()
	print("CAR GLTF DONE")
	quit(0)
