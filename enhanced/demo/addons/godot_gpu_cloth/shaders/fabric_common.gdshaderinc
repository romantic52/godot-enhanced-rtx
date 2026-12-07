uniform bool gpu_driven = false;
uniform int tex_width = 1;
uniform int render_tex_width = 1;
uniform mat4 skel_to_mesh_transform;
uniform float render_offset = 0.0;
uniform sampler2D positions_tex : filter_nearest, repeat_disable;
uniform sampler2D normals_tex : filter_nearest, repeat_disable;
uniform sampler2D welded_index_tex : filter_nearest, repeat_disable;
uniform vec4 color_tint : source_color = vec4(1.0);
uniform float roughness = 0.7;
uniform float weave = 110.0;
uniform float fiber_anisotropy = 0.5;
uniform float sheer = 0.0;
varying float stretch;
varying float torn;
uniform int simulation_frame = -1;
void vertex() {
	stretch = 0.0;
	torn = 0.0;
	if (gpu_driven && simulation_frame >= 0) {
		ivec2 r_coord  = ivec2(int(VERTEX_ID) % render_tex_width,
		                       int(VERTEX_ID) / render_tex_width);
		int welded_idx = int(texelFetch(welded_index_tex, r_coord, 0).r);
		ivec2 p_coord  = ivec2(welded_idx % tex_width,
		                       welded_idx / tex_width);
		torn = texelFetch(normals_tex, p_coord, 0).w;
		vec4 sample_pos = texelFetch(positions_tex, p_coord, 0);
		stretch = sample_pos.w;
		vec3 skel_pos = sample_pos.xyz;
		vec3 skel_nrm = texelFetch(normals_tex,   p_coord, 0).xyz;
		VERTEX = (skel_to_mesh_transform * vec4(skel_pos, 1.0)).xyz;
		NORMAL = normalize(mat3(skel_to_mesh_transform) * skel_nrm);
		// Outward shell expansion. Pure visual; physics is untouched.
		VERTEX += NORMAL * render_offset;
	}
}
void fragment() {
	vec2 knit = UV * weave;
	knit.y += 0.32 * cos(knit.x * 6.283185);
	vec2 thread = cos(knit * 6.283185);
	float detail = 1.0 - smoothstep(0.2, 0.8, length(fwidth(UV * weave)));
	float rib = thread.x * thread.y * detail;
	ALBEDO = color_tint.rgb * (0.93 + 0.07 * rib) + vec3(0.12 * torn);
	ROUGHNESS = clamp(roughness + 0.045 * rib, 0.0, 1.0);
	ANISOTROPY = fiber_anisotropy;
	ANISOTROPY_FLOW = normalize(vec2(1.0, 0.22 * thread.y * detail));
	NORMAL_MAP = normalize(vec3(0.16 * thread * detail, 1.0)) * 0.5 + 0.5;

#ifdef SHEER_FABRIC
	ALPHA = clamp(1.0 - sheer * (0.25 + 0.55 * stretch) - torn * (0.2 + 0.16 * thread.y), 0.15, 1.0);
#endif
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
