@tool
class_name FabricMaterial
extends Resource

@export var tint := Color.STEEL_BLUE
@export_range(0, 1) var roughness := 0.7
@export_range(0, 1) var anisotropy := 0.4
@export_range(4, 400) var thread_density := 100.0
@export_range(0, 1) var sheerness := 0.0
@export_range(0, 1) var stretch_stiffness := 0.6
@export_range(0, 1) var bend_stiffness := 0.15
@export_range(0.001, 0.3) var seam_strength_m := 0.05

func apply(solver: Node) -> void:
	solver.stiffness = stretch_stiffness
	solver.bend_stiffness = bend_stiffness
	solver.seam_opening_limit = seam_strength_m
	var surface := ShaderMaterial.new()
	surface.shader = preload("../shaders/fabric.gdshader") if sheerness > 0 else preload("../shaders/fabric_opaque.gdshader")
	for pair in [["color_tint", tint], ["roughness", roughness], ["fiber_anisotropy", anisotropy], ["weave", thread_density], ["sheer", sheerness]]:
		surface.set_shader_parameter(pair[0], pair[1])
	solver.cloth_material = surface
