extends SceneTree

# Checks the installed GDExtension addons.
# Run: godot --headless --path . --script tools/test_addons.gd

func _init() -> void:
	print("physics engine setting: ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	print("JoltPhysicsServer3D class: ", ClassDB.class_exists("JoltPhysicsServer3D"))
	print("Terrain3D class: ", ClassDB.class_exists("Terrain3D"))
	print("Terrain3DData class: ", ClassDB.class_exists("Terrain3DData"))
	print("EffekseerEmitter3D class: ", ClassDB.class_exists("EffekseerEmitter3D"))
	print("EffekseerEffect class: ", ClassDB.class_exists("EffekseerEffect"))
	# Note: a Terrain3D node needs a real renderer. In the headless dummy renderer it
	# crashes when it is freed, so the node is not created in this test.
	print("ADDONS DONE")
	quit(0)
