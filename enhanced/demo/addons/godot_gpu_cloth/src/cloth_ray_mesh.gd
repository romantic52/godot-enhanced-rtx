extends MeshInstance3D

# The ray tracer consumes explicit triangles. Publish a sampled mesh while the GPU solver continues at render rate.
var solver: GPUClothSolver
var elapsed := 1.0
var pending := false
var material := StandardMaterial3D.new()
var hidden_material := StandardMaterial3D.new()
var whole_mesh := false
var source_visible := true
var surfaces := PackedInt32Array()

func setup(source: GPUClothSolver) -> void:
	solver = source
	var parent: Node = solver._ref_node
	if solver._mesh_instance_node.is_ancestor_of(parent) or solver._mesh_instance_node == parent:
		parent = solver._mesh_instance_node.get_parent()
	parent.add_child(self)
	top_level = true
	global_transform = solver._ref_node.global_transform
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = solver.fabric.roughness
	material.anisotropy_enabled = true
	material.anisotropy = solver.fabric.anisotropy
	if solver.fabric.sheerness > 0.0: material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hidden_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hidden_material.albedo_color = Color(0,0,0,0)
	for i in solver._mesh_instance_node.mesh.get_surface_count():
		if solver._mesh_instance_node.get_surface_override_material(i) == solver._surf_mat:
			surfaces.append(i)
	whole_mesh = surfaces.size() == solver._mesh_instance_node.mesh.get_surface_count()
	source_visible = solver._mesh_instance_node.visible
	layers = solver._mesh_instance_node.layers
	material_override = material
	solver.snapshot_ready.connect(_snapshot)
	set_process(false)

func tick(delta: float) -> void:
	global_transform = solver._ref_node.global_transform
	elapsed += delta
	if not pending and elapsed >= 1.0/30.0:
		pending = true
		elapsed = 0.0
		solver.request_snapshot()

func disable() -> void:
	visible = false
	if whole_mesh: solver._mesh_instance_node.visible = source_visible
	for i in surfaces:
		solver._mesh_instance_node.set_surface_override_material(i,solver._surf_mat)

func _snapshot(points: PackedFloat32Array, damage: PackedInt32Array) -> void:
	if not pending: return
	pending = false
	if not is_instance_valid(solver) or not solver.is_inside_tree(): return
	var env := solver.get_world_3d().environment
	if not env or not env.pathtracing_enabled: return
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var count := solver._original_to_welded.size()
	vertices.resize(count)
	normals.resize(count)
	colors.resize(count)
	var areas := PackedFloat32Array()
	areas.resize(count)
	var rest_areas := PackedFloat32Array()
	rest_areas.resize(count)
	for i in count:
		var j := solver._original_to_welded[i]*4
		vertices[i] = Vector3(points[j],points[j+1],points[j+2])
	var rest := solver._src_vertices
	var indices := solver._src_indices
	var basis_ref := solver._ref_node.global_basis.inverse()*solver._mesh_instance_node.global_basis
	for tri in indices.size()/3:
		var a := indices[tri*3]
		var b := indices[tri*3+1]
		var c := indices[tri*3+2]
		var n := (vertices[c]-vertices[a]).cross(vertices[b]-vertices[a])
		var area := n.length()
		var rest_area := (basis_ref*(rest[c]-rest[a])).cross(basis_ref*(rest[b]-rest[a])).length()
		for i in [a,b,c]:
			normals[i] += n
			areas[i] += area
			rest_areas[i] += rest_area
	for i in count:
		normals[i] = normals[i].normalized()
		var stretch := clampf(areas[i]/maxf(rest_areas[i],0.000000001)-1.0,0.0,1.5)
		var color := solver.fabric.tint.lightened(0.18*damage[solver._original_to_welded[i]])
		color.a = clampf(1.0-solver.fabric.sheerness*(0.25+0.55*stretch),0.15,1.0)
		colors[i] = color
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = solver._src_uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	if not mesh:
		var updated := ArrayMesh.new()
		updated.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		updated.surface_set_material(0,material)
		mesh = updated
		extra_cull_margin = 2.0
	else:
		var data := vertices.to_byte_array()
		var normal_offset := data.size()
		data.resize(normal_offset + count * 4)
		for i in count:
			var oct := normals[i].octahedron_encode()
			var low := clampi(roundi(oct.x * 65535.0),0,65535)
			var high := clampi(roundi(oct.y * 65535.0),0,65535)
			var offset := normal_offset + i * 4
			data.encode_u16(offset,low)
			data.encode_u16(offset+2,high)
		mesh.surface_update_vertex_region(0,0,data)
		var attributes := PackedByteArray()
		attributes.resize(count*12)
		for i in count:
			var color := colors[i]
			attributes.encode_u32(i*12,color.to_abgr32())
			attributes.encode_float(i*12+4,solver._src_uvs[i].x)
			attributes.encode_float(i*12+8,solver._src_uvs[i].y)
		mesh.surface_update_attribute_region(0,0,attributes)
	if whole_mesh:
		solver._mesh_instance_node.hide()
	elif not surfaces.is_empty() and solver._mesh_instance_node.get_surface_override_material(surfaces[0]) != hidden_material:
		for i in surfaces: solver._mesh_instance_node.set_surface_override_material(i,hidden_material)
	visible = true
