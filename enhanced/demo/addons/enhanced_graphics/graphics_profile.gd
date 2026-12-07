class_name GraphicsProfile
extends Resource

enum Upscaler { NATIVE, DLAA, DLSS_QUALITY, DLSS_BALANCED, DLSS_PERFORMANCE, DLSS_ULTRA_PERFORMANCE, FSR_QUALITY }
@export var upscaler: Upscaler = Upscaler.NATIVE
@export var frame_generation_x2 := false
@export var ray_tracing := true
@export var path_tracing := false
@export var ray_reconstruction := false
@export_enum("Off", "On", "Boost") var reflex := 0
@export_range(0, 8) var max_bounces := 3
@export_range(1, 16) var samples := 1
@export_range(0, 500) var fps_limit := 0
