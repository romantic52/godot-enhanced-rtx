extends Node3D

@export_enum("Wardrobe", "Layers", "Tears", "Stress") var scenario := 0
const STYLES := ["Колготки", "Легинсы", "Футболка", "Рубашка", "Свитер", "Брюки", "Юбка", "Куртка", "Перчатки"]
const FABRICS := ["nylon","nylon","cotton","silk","wool","denim","cotton","leather","leather"]
var outfit := Node3D.new()
var camera := Camera3D.new()
var solvers: Array[GPUClothSolver] = []
var status := Label.new()
var held: GPUClothSolver
var held_index := -1
var drag_depth := 0.0
var pick_ticket := 0
var parts: Array[GPUClothCollider] = []

func _ready() -> void:
	add_child(outfit)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#28323d")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.65
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40,-20,0)
	sun.shadow_enabled = true
	add_child(sun)
	camera.position = Vector3(0,1.35,2.1 if scenario != 3 else 5.6)
	add_child(camera)
	camera.look_at(Vector3(0,1.13,0))
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(30,30)
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color("#404951")
	ground.material_override = clay
	add_child(ground)
	if scenario < 2:
		body(Vector3(0,1.45,0),0.226,0.6)
		body(Vector3(0,1.96,0),0.144,0.34)
		body(Vector3(0,1.78,0),0.078,0.20)
		body(Vector3(0,1.12,0),0.206,0.42)
		for side in [-1,1]:
			body(Vector3(0.13*side,0.63,0),0.105,1.08)
			body(Vector3(0.35*side,1.38,0),0.075,0.62)
			body(Vector3(0.24*side,1.60,0),0.101,0.22)
			body(Vector3(0.35*side,1.07,0),0.058,0.17)
			body(Vector3(0.13*side,0.12,0.04),0.095,0.19)
	var bar := HBoxContainer.new()
	bar.position = Vector2(16,16)
	add_child(bar)
	var home := Button.new()
	home.text = "Комната"
	home.pressed.connect(func(): get_tree().change_scene_to_file("res://room.tscn"))
	bar.add_child(home)
	if scenario == 0:
		var choices := OptionButton.new()
		for item in STYLES: choices.add_item(item)
		choices.selected = 6
		choices.item_selected.connect(dress)
		bar.add_child(choices)
	bar.add_child(status)
	match scenario:
		0: dress(6)
		1:
			garment(Vector3(0,1.28,0),0.26,0.32,0.52,"silk")
			garment(Vector3(0,1.27,0),0.29,0.36,0.55,"wool")
		2: garment(Vector3(0,1.65,0),0.38,0.42,0.85,"nylon")
		3:
			for i in 12:
				garment(Vector3((i%6-2.5)*0.54,1.85-(i/6)*0.7,0),0.19,0.23,0.62,FABRICS[i%9])
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		var manager := GraphicsManager.new()
		manager.environment = world.environment
		add_child(manager)
		var settings := preload("addons/enhanced_graphics/settings_menu.gd").new()
		settings.manager = manager
		settings.button_position = Vector2(16,52)
		add_child(settings)
	if "--measure" in args: preload("frame_benchmark.gd").run.call_deferred(self)
	if "--pt" in args:
		world.environment.pathtracing_enabled = true
		get_viewport().use_pathtracing = true
	if "--wardrobe-test" in OS.get_cmdline_user_args(): check_wardrobe.call_deferred()
	if "--cloth-test" in OS.get_cmdline_user_args(): check_cloth.call_deferred()

func body(center: Vector3, radius: float, height: float) -> void:
	var shape := CapsuleMesh.new()
	shape.radius = radius
	shape.height = height
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#b09b85")
	shape.material = skin
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.position = center
	add_child(mesh)
	var collider := GPUClothCollider.new()
	collider.position = center
	collider.radius = radius + 0.012
	collider.height = height + 0.024
	add_child(collider)
	parts.append(collider)

func dress(style: int) -> void:
	pick_ticket += 1
	held = null
	solvers.clear()
	for child in outfit.get_children():
		outfit.remove_child(child)
		child.queue_free()
	var fabric: String = FABRICS[style]
	match style:
		0,1,5:
			garment(Vector3(0,1.34,0),0.245,0.243,0.32,fabric)
			for side in [-1,1]:
				garment(Vector3(0.13*side,1.06,0),0.118,0.09 if style < 2 else 0.135,0.94 if style != 1 else 0.80,fabric)
		2,3,4,7:
			garment(Vector3(0,1.72,0),0.24,0.27 if style != 7 else 0.30,0.56,fabric, 0.19 if style == 7 else 0.0)
			if style in [3,4,7]:
				garment(Vector3(0,1.78,0),0.105,0.20 if style==3 else 0.145,0.09,fabric,0.20 if style!=4 else 0.0)
			for side in [-1,1]:
				garment(Vector3(0.35*side,1.65,0),0.092,0.088,0.18 if style == 2 else 0.51,fabric)
				if style in [3,4]: garment(Vector3(0.35*side,1.18,0),0.092,0.080,0.065,fabric)
		6: garment(Vector3(0,1.32,0),0.245,0.39,0.58,fabric)
		8:
			for side in [-1,1]:
				garment(Vector3(side*0.35,1.19,0),0.077,0.068,0.15,fabric)
				for digit in 5:
					garment(Vector3(side*0.35+(digit-2)*0.026,1.055,0),0.016,0.011,0.07 + 0.012*sin(digit*PI/4),fabric)

func garment(top: Vector3, radius: float, hem: float, length_m: float, fabric_name: String, opening := 0.0) -> void:
	var pos := PackedVector3Array()
	var normal := PackedVector3Array()
	var uv := PackedVector2Array()
	var weights := PackedColorArray()
	var indices := PackedInt32Array()
	const N := 24
	const ROWS := 8
	# Four knit panels meet at coincident positions. Distinct UV islands retain
	# independent vertices so a run can open inside the garment on the GPU.
	const PANELS := 4
	const COLUMNS := N / PANELS
	for panel in PANELS:
		var first := pos.size()
		for j in ROWS+1:
			var v := float(j)/ROWS
			for i in COLUMNS+1:
				var u := float(panel*COLUMNS+i)/N
				var angle := lerpf(opening, TAU-opening, u)
				var axis := Vector3(sin(angle),0,cos(angle))
				pos.append(top + axis * (lerpf(radius,hem,v) + 0.024 * hem * v * sin(TAU*8*u)) + Vector3.DOWN * length_m*v)
				normal.append(axis)
				uv.append(Vector2(u + panel,v))
				weights.append(Color(0 if j == 0 else 1,0,0))
				if i < COLUMNS and j < ROWS:
					var a := first+j*(COLUMNS+1)+i
					indices.append_array([a,a+1,a+COLUMNS+1,a+1,a+COLUMNS+2,a+COLUMNS+1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = normal
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mesh := MeshInstance3D.new()
	mesh.mesh = surface
	outfit.add_child(mesh,true)
	var solver := GPUClothSolver.new()
	solver.target_mesh = NodePath("../"+str(mesh.name))
	solver.shared_reference = NodePath("../..")
	for part in parts: solver.collider_targets.append(NodePath("../../"+str(part.name)))
	solver.fabric = load("res://addons/godot_gpu_cloth/fabrics/"+fabric_name+".tres")
	solver.max_travel_distance = 1.0
	solver.enable_fishing_line = false
	solver.wind = Vector3(0.55,0,0.2)
	solver.self_collide = true
	solver.substeps = 2
	solver.solver_iterations = 3
	if scenario == 1 and not solvers.is_empty():
		solver.peer_cloth_solvers.append(NodePath("../"+str(solvers[0].name)))
	outfit.add_child(solver,true)
	solvers.append(solver)

func _process(_delta: float) -> void:
	status.text = "  %d FPS   •   Захват ткани левой кнопкой мыши" % Engine.get_frames_per_second()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pick_ticket += 1
		if event.pressed: pick(event.position,pick_ticket)
		elif held:
			held.release_grab()
			held = null
	elif event is InputEventMouseMotion and held:
		held.grab_particle(held_index,camera.project_position(event.position,drag_depth))

func pick(pixel: Vector2, ticket: int) -> void:
	var best := 22.0
	var depth := INF
	var choice: GPUClothSolver
	var index := -1
	for solver in solvers.duplicate():
		if not solver._gpu_init_done: continue
		solver.request_snapshot()
		var result: Array = await solver.snapshot_ready
		if ticket != pick_ticket: return
		var points: PackedFloat32Array = result[0]
		for i in points.size()/4:
			if points[i*4+3] <= 0: continue
			var point: Vector3 = solver._ref_node.to_global(Vector3(points[4*i],points[4*i+1],points[4*i+2]))
			var d := camera.unproject_position(point).distance_to(pixel)
			var z := -camera.to_local(point).z
			if z > 0 and d <= 22 and (d < best-3 or (absf(d-best)<=3 and z < depth)):
				best = d
				depth = z
				index = i
				choice = solver
	if choice and ticket == pick_ticket:
		held = choice
		held_index = index
		drag_depth = depth
		held.grab_particle(index,camera.project_position(pixel,depth))

func check_cloth() -> void:
	for frame in 40: await RenderingServer.frame_post_draw
	var s := solvers[0]
	if not s._gpu_init_done or s._seams.is_empty():
		get_tree().quit(7)
		return
	s.request_snapshot()
	var before: Array = await s.snapshot_ready
	var d0: PackedInt32Array = before[1]
	var p: PackedFloat32Array = before[0]
	var seam := Vector2i(-1,-1)
	for candidate in s._seams:
		if p[candidate.y*4+3] > 0 and not d0[candidate.y] and not d0[candidate.x]:
			seam = candidate
	if seam.y < 0:
		push_error("No intact free stitch available")
		get_tree().quit(8)
		return
	var i := seam.y*4
	s.grab_particle(seam.y,Vector3(p[i]+0.62,p[i+1],p[i+2]+0.35))
	for frame in 15: await RenderingServer.frame_post_draw
	s.release_grab()
	for frame in 10: await RenderingServer.frame_post_draw
	s.request_snapshot()
	var after: Array = await s.snapshot_ready
	var damage: PackedInt32Array = after[1]
	var points: PackedFloat32Array = after[0]
	var valid := true
	for coordinate in points: valid = valid and is_finite(coordinate)
	print("cloth particles=",points.size()/4," seams=",s._seams.size()," damaged_before=",d0.count(1)," damaged_after=",damage.count(1)," finite=",valid," peers=",solvers.back()._peers.size())
	if "--pt" in OS.get_cmdline_user_args():
		var rd := RenderingServer.get_rendering_device()
		var markers := PackedStringArray()
		for frame in 100: await RenderingServer.frame_post_draw
		for n in rd.get_captured_timestamps_count(): markers.append(rd.get_captured_timestamp_name(n))
		print("cloth_pt_passes=",markers)
		for solver in solvers:
			print("RT garment active=", is_instance_valid(solver._ray_mesh), " bounds=", solver._ray_mesh.mesh.get_aabb() if solver._ray_mesh and solver._ray_mesh.mesh else AABB(), " environment=",solver.get_world_3d().environment.pathtracing_enabled, " viewport=",get_viewport().use_pathtracing)
		valid = valid and "Pathtracer" in markers
		var picture := get_viewport().get_texture().get_image()
		picture.save_png("user://cloth-pt.png")
		if scenario == 1:
			var wool_pixels := 0
			for y in range(int(picture.get_height()*0.4), int(picture.get_height()*0.72), 2):
				for x in range(int(picture.get_width()*0.4), int(picture.get_width()*0.6), 2):
					var c := picture.get_pixel(x,y)
					if c.g > 0.14 and c.g > c.r*1.25 and c.g > c.b*1.10: wool_pixels += 1
			print("Path-traced outer fabric pixel samples=",wool_pixels)
			valid = valid and wool_pixels > 50
	if scenario == 1: valid = valid and solvers.back()._peers.size() > 0
	get_tree().quit(0 if valid and damage.count(1)>d0.count(1) else 8)



func check_wardrobe() -> void:
	var ok := true
	for style in STYLES.size():
		dress(style)
		for frame in 20: await RenderingServer.frame_post_draw
		for solver in solvers: ok = ok and solver._gpu_init_done
		print("wardrobe style=", style, " solvers=", solvers.size(), " initialized=",ok)
		if style == 6:
			get_viewport().get_texture().get_image().save_png("user://cloth-wardrobe.png")
	get_tree().quit(0 if ok else 10)
