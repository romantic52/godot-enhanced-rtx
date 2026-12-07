extends Node3D

var environment := Environment.new()
var sphere := MeshInstance3D.new()

func material(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = roughness
	surface.metallic = metallic
	return surface

func panel(size: Vector3, center: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = material(color, 0.65)
	var face := MeshInstance3D.new()
	face.mesh = box
	face.position = center
	add_child(face)

func _ready() -> void:
	var world := WorldEnvironment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.13, 0.15, 0.19)
	world.environment = environment
	add_child(world)
	panel(Vector3(8, 0.2, 8), Vector3(0, -0.1, 0), Color.SLATE_GRAY)
	panel(Vector3(8, 5, 0.2), Vector3(0, 2.5, -4), Color.IVORY)
	panel(Vector3(0.2, 5, 8), Vector3(-4, 2.5, 0), Color.INDIAN_RED)
	panel(Vector3(0.2, 5, 8), Vector3(4, 2.5, 0), Color.SEA_GREEN)
	sphere.mesh = SphereMesh.new()
	sphere.scale = Vector3.ONE * 2
	sphere.position = Vector3(0, 1, -0.5)
	sphere.material_override = material(Color.WHITE, 0.12, 0.92)
	add_child(sphere)
	panel(Vector3(1, 1.5, 1), Vector3(-2, 0.75, -1.5), Color.GOLDENROD)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.8, 1)
	light.light_energy = 5
	light.omni_range = 10
	light.shadow_enabled = true
	add_child(light)
	var camera := Camera3D.new()
	camera.position = Vector3(1, 2.5, 5.2)
	add_child(camera)
	camera.look_at(Vector3(0, 1.2, -0.6))
	var args := OS.get_cmdline_user_args()
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		push_error("A RenderingDevice is required")
		get_tree().quit(2)
		return
	var dlss := Streamline.get_capability(Streamline.STREAMLINE_CAPABILITY_DLSS)
	var rr := Streamline.get_capability(Streamline.STREAMLINE_CAPABILITY_DLSS_RR)
	var rt := rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE)
	print("Adapter=", rd.get_device_name(), " DLSS=", dlss, " RR=", rr, " RT=", rt)
	if ("--pt" in args and not rt) or ("--rr" in args and not (rt and rr and dlss)) or ("--dlss" in args and not dlss):
		push_error("Requested mode unavailable")
		get_tree().quit(2)
		return
	if "--rr" in args or "--dlss" in args:
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_DLSS
		get_viewport().scaling_3d_scale = 0.66
	environment.pathtracing_denoiser = RenderingServer.PT_DENOISER_DLSS_RAY_RECONSTRUCTION if "--rr" in args else RenderingServer.PT_DENOISER_NONE
	environment.pathtracing_enabled = "--pt" in args or "--rr" in args
	if args.is_empty():
		var manager := preload("addons/enhanced_graphics/graphics_manager.gd").new()
		manager.environment = environment
		add_child(manager)
		var menu := preload("addons/enhanced_graphics/settings_menu.gd").new()
		menu.manager = manager
		add_child(menu)
	if "--fg-test" in args:
		await preload("frame_generation_test.gd").run(self, sphere)
		return
	if "--capture" in args:
		for frame in 90:
			await RenderingServer.frame_post_draw
		var markers := PackedStringArray()
		for index in rd.get_captured_timestamps_count():
			markers.append(rd.get_captured_timestamp_name(index))
		print("render_passes=", JSON.stringify(markers))
		var path := "user://room-%s.png" % ("rr" if "--rr" in args else "pt" if "--pt" in args else "dlss" if "--dlss" in args else "native")
		var error := get_viewport().get_texture().get_image().save_png(path)
		print("capture=", ProjectSettings.globalize_path(path), " result=", error)
		get_tree().quit(error)

	if "--measure" in args:
		for frame in 120:
			await RenderingServer.frame_post_draw
		var samples := PackedFloat64Array()
		var start := Time.get_ticks_usec()
		var previous := start
		while previous - start < 15000000:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			samples.append((now - previous) / 1000.0)
			previous = now
		samples.sort()
		print("render_measure=", JSON.stringify({
			"seconds": (previous - start) / 1000000.0,
			"rendered_frames": samples.size(),
			"mean_fps": samples.size() * 1000000.0 / (previous - start),
			"frame_time_median_ms": samples[samples.size() / 2],
			"frame_time_p95_ms": samples[ceili(samples.size() * 0.95) - 1],
			"engine_video_memory_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
		}))
		get_tree().quit()
