extends RefCounted

static func run(root: Node) -> void:
	for frame in 120:
		await RenderingServer.frame_post_draw
	var samples := PackedFloat64Array()
	var presents := RenderingServer.get_fsr_swapchain_present_count()
	var generated := RenderingServer.get_fsr_generated_frame_count()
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
		"generated": RenderingServer.get_fsr_generated_frame_count()-generated,
		"sdk_presents": RenderingServer.get_fsr_swapchain_present_count()-presents,
		"mean_fps": samples.size() * 1000000.0 / (previous - start),
		"frame_time_median_ms": samples[samples.size() / 2],
		"frame_time_p95_ms": samples[ceili(samples.size() * 0.95) - 1],
		"engine_video_memory_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	}))
	root.get_tree().quit()
