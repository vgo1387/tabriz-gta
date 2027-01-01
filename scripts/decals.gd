extends Node3D

# Ground decals projected onto the road surface: oil stains, cracks, leaves.
# Uses Godot Decal nodes with procedurally generated albedo textures.

var rng := RandomNumberGenerator.new()
var decal_count := 0
const MAX_DECALS := 600
const MAP_X := 3200.0
const MAP_Z := 2450.0

var _tex_stain: Texture2D
var _tex_crack: Texture2D
var _tex_leaves: Texture2D

func _ready() -> void:
	rng.seed = 20260202
	_tex_stain = _make_stain()
	_tex_crack = _make_crack()
	_tex_leaves = _make_leaves()

func build(routes: Array) -> void:
	if routes.is_empty():
		return
	for r in routes:
		if decal_count >= MAX_DECALS:
			break
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["hw"]
		if hw < 3.0:
			continue
		var seg_count := pts.size() - 1
		for i in range(seg_count):
			if decal_count >= MAX_DECALS:
				break
			var a := pts[i]
			var b := pts[i + 1]
			var d := b - a
			var seg := d.length()
			if seg < 1.0:
				continue
			d /= seg
			var n := Vector2(-d.y, d.x)
			# place a few decals along this segment
			var t := 4.0
			while t < seg:
				if rng.randf() < 0.35:
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					var off := rng.randf_range(0.5, hw - 1.0)
					var p := a + d * t + n * side * off
					if absf(p.x) < MAP_X and absf(p.y) < MAP_Z:
						_spawn_decals(p)
				t += rng.randf_range(6.0, 14.0)
	print("Decals: %d" % decal_count)

func _spawn_decals(p: Vector2) -> void:
	var kind_roll := rng.randf()
	var tex: Texture2D
	var size: Vector3
	if kind_roll < 0.4:
		tex = _tex_stain
		var s := rng.randf_range(1.2, 2.6)
		size = Vector3(s, 0.4, s)
	elif kind_roll < 0.75:
		tex = _tex_crack
		var s := rng.randf_range(1.5, 3.0)
		size = Vector3(s, 0.4, s)
	else:
		tex = _tex_leaves
		var s := rng.randf_range(1.0, 2.0)
		size = Vector3(s, 0.4, s)
	var decal := Decal.new()
	decal.size = size
	decal.texture_albedo = tex
	decal.position = Vector3(p.x, 0.05, p.y)
	decal.rotation_degrees = Vector3(-90.0, rng.randf() * 360.0, 0.0)
	decal.modulate = Color(1, 1, 1, rng.randf_range(0.7, 1.0))
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 60.0
	decal.distance_fade_length = 30.0
	add_child(decal)
	decal_count += 1

# ---------------------------------------------------------------- texture generators

func _make_stain() -> Texture2D:
	var w := 64
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(w * 0.5, w * 0.5)
	for y in range(w):
		for x in range(w):
			var d := Vector2(x, y).distance_to(c) / (w * 0.5)
			if d < 1.0:
				var a := pow(1.0 - d, 1.6) * 0.75
				var col := Color(0.08, 0.06, 0.04, a)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

func _make_crack() -> Texture2D:
	var w := 64
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# draw a few jagged lines
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 7
	for line in range(3):
		var x := rng2.randi_range(8, 56)
		var y := rng2.randi_range(8, 56)
		var steps := rng2.randi_range(8, 16)
		for s in range(steps):
			var nx := x + rng2.randi_range(-3, 3)
			var ny := y + rng2.randi_range(-3, 3)
			if nx >= 0 and nx < w and ny >= 0 and ny < w:
				img.set_pixel(nx, ny, Color(0.05, 0.05, 0.05, 0.85))
				if nx + 1 < w:
					img.set_pixel(nx + 1, ny, Color(0.05, 0.05, 0.05, 0.5))
			x = nx
			y = ny
	return ImageTexture.create_from_image(img)

func _make_leaves() -> Texture2D:
	var w := 64
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 11
	for i in range(18):
		var x := rng2.randi_range(4, 59)
		var y := rng2.randi_range(4, 59)
		var r := rng2.randi_range(1, 3)
		var green := rng2.randf() < 0.5
		var col := Color(0.25, 0.45, 0.15, 0.9) if green else Color(0.55, 0.35, 0.12, 0.9)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dy * dy <= r * r:
					var px := x + dx
					var py := y + dy
					if px >= 0 and px < w and py >= 0 and py < w:
						img.set_pixel(px, py, col)
	return ImageTexture.create_from_image(img)
