extends RefCounted

static func run(room: Node3D, sphere: MeshInstance3D) -> void:
	var tree := room.get_tree()
	Engine.max_fps = 90
	if not RenderingServer.is_fsr_frame_generation_available():
		print("FSR unavailable; fallback uses the standard renderer")
		tree.quit(4)
		return
	var hud := Label.new()
	hud.text = "FSR X2   |   GPU presentation test"
	hud.position = Vector2(18, 18)
	room.add_child(hud)
	if "--hud-check" in OS.get_cmdline_user_args():
		Engine.max_fps = 24
		var backing := ColorRect.new()
		backing.position = Vector2(18,50)
		backing.size = Vector2(160,20)
		backing.color = Color("#2379af")
		room.add_child(backing)
	var window := room.get_window()
	RenderingServer.set_fsr_frame_generation_enabled(true)
	var initial_size := window.size
	var original_mode := window.mode
	var passed := true
	for phase in ["window", "resize", "fullscreen", "restore"]:
		match phase:
			"resize": window.size = Vector2i(832, 496)
			"fullscreen": window.mode = Window.MODE_FULLSCREEN
			"restore":
				window.mode = original_mode
				window.size = initial_size
		for i in 12:
			await RenderingServer.frame_post_draw
		var generated_before := RenderingServer.get_fsr_generated_frame_count()
		var presented_before := RenderingServer.get_fsr_swapchain_present_count()
		for i in 100:
			sphere.position.x = sin(i * 0.05)
			await RenderingServer.frame_post_draw
		var generated := RenderingServer.get_fsr_generated_frame_count() - generated_before
		var presented := RenderingServer.get_fsr_swapchain_present_count() - presented_before
		print("FSR phase=", phase, " rendered=100 generated=", generated, " swapchain_presents=", presented)
		passed = passed and generated >= 96 and presented >= 190 and presented <= 210
	RenderingServer.set_fsr_frame_generation_enabled(false)
	for i in 10:
		await RenderingServer.frame_post_draw
	var count := RenderingServer.get_fsr_generated_frame_count()
	for i in 20:
		await RenderingServer.frame_post_draw
	var extras := RenderingServer.get_fsr_generated_frame_count() - count
	print("FSR off generated=", extras)
	tree.quit(0 if passed and extras == 0 else 5)


