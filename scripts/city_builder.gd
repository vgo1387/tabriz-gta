extends Node3D

# Simple city builder
# Lat/Lon to Meters: x = (lon - lon0) * 87836, z = (lat0 - lat) * 110205
const LON0 = 46.293
const LAT0 = 38.073

# Materials
var road_material: StandardMaterial3D
var wall_material: StandardMaterial3D

func _ready():
	setup_materials()
	load_data()
	spawn_car()

func setup_materials():
	road_material = StandardMaterial3D.new()
	road_material.albedo_color = Color(0.2, 0.2, 0.2)
	
	wall_material = StandardMaterial3D.new()
	wall_material.albedo_color = Color(0.7, 0.6, 0.5)

func latlon_to_vec3(lat, lon):
	var x = (lon - LON0) * 87836.0
	var z = (LAT0 - lat) * 110205.0
	return Vector3(x, 0, z)

func load_data():
	var file = FileAccess.open("res://data/tabriz_center.json", FileAccess.READ)
	if not file:
		printerr("Failed to open data/tabriz_center.json")
		return
	
	var json_text = file.get_as_text()
	var data = JSON.parse_string(json_text)
	
	if not data or not data.has("elements"):
		return
		
	var road_mesh = ArrayMesh.new()
	var building_mesh = ArrayMesh.new()
	
	# Using SurfaceTool for building meshes
	var road_st = SurfaceTool.new()
	road_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	road_st.set_material(road_material)

	var building_st = SurfaceTool.new()
	building_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	building_st.set_material(wall_material)
	
	for element in data.elements:
		if element.type != "way" or not element.has("geometry"):
			continue
		if element.geometry.size() < 2:
			continue
			
		var geom = element.geometry
		var points = []
		for node in geom:
			points.append(latlon_to_vec3(node.lat, node.lon))
			
		if element.tags.has("highway"):
			add_road_geometry(road_st, points)
		elif element.tags.has("building"):
			add_building_geometry(building_st, points, element.tags)
	
	road_st.commit(road_mesh)
	building_st.commit(building_mesh)
	
	var road_instance = MeshInstance3D.new()
	road_instance.mesh = road_mesh
	add_child(road_instance)
	
	var build_instance = MeshInstance3D.new()
	build_instance.mesh = building_mesh
	add_child(build_instance)

func add_road_geometry(st, points):
	# Simplified road ribbon: 10m wide (7m road + 1.5m * 2 sidewalk)
	var width = 5.0 # half-width
	for i in range(points.size() - 1):
		var p1 = points[i]
		var p2 = points[i+1]
		var dir = (p2 - p1).normalized()
		var normal = Vector3(-dir.z, 0, dir.x)
		
		# Quad
		st.add_vertex(p1 + normal * width)
		st.add_vertex(p1 - normal * width)
		st.add_vertex(p2 + normal * width)
		
		st.add_vertex(p2 + normal * width)
		st.add_vertex(p1 - normal * width)
		st.add_vertex(p2 - normal * width)

func add_building_geometry(st, points, tags):
	var levels = int(tags.get("building:levels", "3"))
	var height = levels * 3.2
	
	for i in range(points.size() - 1):
		var p1 = points[i]
		var p2 = points[i+1]
		
		# Wall
		st.add_vertex(Vector3(p1.x, 0, p1.z))
		st.add_vertex(Vector3(p2.x, 0, p2.z))
		st.add_vertex(Vector3(p1.x, height, p1.z))
		
		st.add_vertex(Vector3(p2.x, 0, p2.z))
		st.add_vertex(Vector3(p2.x, height, p2.z))
		st.add_vertex(Vector3(p1.x, height, p1.z))

func spawn_car():
	# Simple placeholder for car spawning
	print("Car spawned at origin")
