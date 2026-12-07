class_name GraphicsManager
extends Node

const PROFILE = preload("graphics_profile.gd")
const NAMES := ["Native", "DLAA", "DLSS Quality", "DLSS Balanced", "DLSS Performance", "DLSS Ultra Performance", "FSR 2 Quality"]
const SCALES := [1.0, 1.0, 2.0/3.0, 0.58, 0.5, 1.0/3.0, 2.0/3.0]
const KEYS := ["upscaler", "frame_generation_x2", "ray_tracing", "path_tracing", "ray_reconstruction", "reflex", "max_bounces", "samples", "fps_limit"]
@export var defaults: GraphicsProfile
@export var environment: Environment
@export var settings_path := "user://graphics.cfg"
var profile: GraphicsProfile
var caps: Dictionary

func _ready() -> void:
	profile = defaults.duplicate() if defaults else PROFILE.new()
	var rd := RenderingServer.get_rendering_device()
	var forward := rd != null and RenderingServer.get_current_rendering_method() == "forward_plus"
	caps = {
		"gpu": rd.get_device_name() if rd else "",
		"dlss": forward and Streamline.get_capability(Streamline.STREAMLINE_CAPABILITY_DLSS),
		"rr": forward and Streamline.get_capability(Streamline.STREAMLINE_CAPABILITY_DLSS_RR),
		"reflex": forward and Streamline.get_capability(Streamline.STREAMLINE_CAPABILITY_REFLEX),
		"rt": forward and rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE),
		"fsr": forward
	}
	load_settings()
	apply()

func available_upscalers() -> Array[int]:
	var modes: Array[int] = [PROFILE.Upscaler.NATIVE]
	if caps.dlss:
		modes.append_array([1, 2, 3, 4, 5])
	if caps.fsr:
		modes.append(PROFILE.Upscaler.FSR_QUALITY)
	return modes

func can_generate() -> bool:
	return RenderingServer.is_fsr_frame_generation_available()

func apply() -> void:
	if not profile.upscaler in available_upscalers():
		profile.upscaler = PROFILE.Upscaler.NATIVE
	var vp := get_viewport()
	var mode := int(profile.upscaler)
	vp.frame_generation = false
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if mode == 0 else Viewport.SCALING_3D_MODE_FSR2 if mode == PROFILE.Upscaler.FSR_QUALITY else Viewport.SCALING_3D_MODE_DLSS
	vp.scaling_3d_scale = SCALES[mode]
	vp.use_pathtracing = caps.rt and profile.ray_tracing
	if environment:
		environment.pathtracing_enabled = vp.use_pathtracing and profile.path_tracing
		var rr_enabled := environment.pathtracing_enabled and profile.ray_reconstruction and bool(caps.rr) and mode in [1, 2, 3, 4, 5]
		environment.pathtracing_denoiser = RenderingServer.PT_DENOISER_DLSS_RAY_RECONSTRUCTION if rr_enabled else RenderingServer.PT_DENOISER_NONE
		environment.pathtracing_max_bounces = clampi(profile.max_bounces, 0, 8)
		environment.pathtracing_samples_per_pixel = clampi(profile.samples, 1, 16)
	Engine.max_fps = clampi(profile.fps_limit, 0, 500)
	if caps.reflex:
		Streamline.set_parameter(Streamline.STREAMLINE_PARAM_REFLEX_MODE, clampi(profile.reflex, 0, 2))
	RenderingServer.set_fsr_frame_generation_enabled(can_generate() and profile.frame_generation_x2)

func apply_preset(index: int) -> void:
	profile.max_bounces = [1, 3, 5][clampi(index, 0, 2)]
	profile.samples = [1, 2, 4][clampi(index, 0, 2)]
	profile.ray_tracing = caps.rt
	profile.path_tracing = caps.rt and index > 0
	profile.ray_reconstruction = caps.rr and profile.path_tracing
	profile.upscaler = ([4, 3, 2][clampi(index, 0, 2)] if caps.dlss else PROFILE.Upscaler.FSR_QUALITY if caps.fsr else PROFILE.Upscaler.NATIVE)
	apply()

func save_settings() -> Error:
	var cfg := ConfigFile.new()
	for key in KEYS:
		cfg.set_value("graphics", key, profile.get(key))
	return cfg.save(settings_path)

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return
	for key in KEYS:
		var old: Variant = profile.get(key)
		var value: Variant = cfg.get_value("graphics", key, old)
		if typeof(value) == typeof(old):
			profile.set(key, value)
