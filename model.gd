class_name Model extends SubViewport
# Draws a 3D file once, for its thumbnail. One at a time; big files load on a thread.

var queue := []               # [source, picture, callback]
var busy := false
var pivot: Node3D
var cam: Camera3D

func _init() -> void:
	size = Vector2i(480, 360)
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.87, 0.89, 0.93)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	for a in [[Vector3(-40, 35, 0), 1.1], [Vector3(-15, -130, 0), 0.4]]:
		var l := DirectionalLight3D.new()
		l.rotation_degrees = a[0]
		l.light_energy = a[1]
		add_child(l)
	cam = Camera3D.new()
	cam.fov = 30
	add_child(cam)

func ask(source: String, picture: String, done: Callable) -> void:
	queue.append([source, picture, done])
	if not busy:
		next()

func next() -> void:
	busy = queue.size() > 0
	if not busy:
		return
	var q: Array = queue.pop_front()
	var t := Thread.new()
	t.start(read.bind(q[0]))
	while t.is_alive():
		await get_tree().process_frame
	var node: Node3D = t.wait_to_finish()
	if q[0].ends_with(".tri"):
		DirAccess.remove_absolute(q[0])
	var good := false
	if node:
		add_child(node)
		var box := bounds(node)
		if box.size.length() > 0:
			var r := box.size.length() / 2
			var dir := Vector3(0.75, 0.5, 1).normalized()
			cam.position = box.get_center() + dir * r / sin(deg_to_rad(15)) * 1.25
			cam.look_at(box.get_center())
			cam.near = r * 0.05
			cam.far = r * 20
			render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			good = get_texture().get_image().save_jpg(q[1], 0.9) == OK
		node.queue_free()
	q[2].call(q[1] if good else "")
	next()

static func read(path: String) -> Node3D:
	if path.ends_with(".tri"):
		var v := FileAccess.get_file_as_bytes(path).to_float32_array()
		var n := v.size() / 6
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		points.resize(n)
		normals.resize(n)
		for i in n:
			# Godot counts the front of a triangle the other way round.
			var k: int = i - i % 3 + [0, 2, 1][i % 3]
			points[i] = Vector3(v[k * 3], v[k * 3 + 1], v[k * 3 + 2])
			normals[i] = Vector3(v[(n + k) * 3], v[(n + k) * 3 + 1], v[(n + k) * 3 + 2])
		a[Mesh.ARRAY_VERTEX] = points
		a[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.62, 0.68, 0.78)
		m.roughness = 0.7
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		var i := MeshInstance3D.new()
		i.mesh = mesh
		i.material_override = m
		return i
	var doc: GLTFDocument = FBXDocument.new() if path.to_lower().ends_with(".fbx") else GLTFDocument.new()
	var state: GLTFState = FBXState.new() if doc is FBXDocument else GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	return doc.generate_scene(state) as Node3D

func bounds(node: Node) -> AABB:
	var res := AABB()
	var first := true
	for v in node.find_children("*", "VisualInstance3D", true, false) + ([node] if node is VisualInstance3D else []):
		if v is Light3D:
			v.visible = false
			continue
		var b: AABB = v.global_transform * v.get_aabb()
		res = b if first else res.merge(b)
		first = false
	return res
