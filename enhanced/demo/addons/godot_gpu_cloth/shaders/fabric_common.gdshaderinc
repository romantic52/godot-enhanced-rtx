uniform bool      gpu_driven           = false;
uniform sampler2D positions_tex       : filter_nearest;
uniform sampler2D normals_tex         : filter_nearest;
uniform sampler2D welded_index_tex    : filter_nearest;
uniform int       tex_width           = 4096;
uniform int       render_tex_width    = 4096;
uniform mat4      skel_to_mesh_transform;
// Visual-only outward extrusion along the per-vertex normal, in mesh-local
// units. Hides body-poke-through when fast animation outruns the cloth solver.
// Does not affect physics.
uniform float     render_offset        = 0.0;

// PBR scalars
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4  color_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness  : hint_range(0.0, 1.0) = 0.9;
uniform float metallic   : hint_range(0.0, 1.0) = 0.0;
uniform float specular   : hint_range(0.0, 1.0) = 0.5;

// PBR maps (auto-ported from StandardMaterial3D when cloth_material is null).
// Each defaults to its no-op placeholder so the uniform is inert when unused:
//   metallic / roughness / ao → 1×1 white (multiplied into the scalar, so the
//                                scalar wins when no texture is assigned);
//   normal → flat tangent-space normal (no perturbation).
// Channel selects which of (R, G, B, A) of the sampled texture to use.
uniform sampler2D metallic_texture     : hint_default_white, filter_linear_mipmap;
uniform int       metallic_channel     : hint_range(0, 3) = 0;
uniform sampler2D roughness_texture    : hint_default_white, filter_linear_mipmap;
uniform int       roughness_channel    : hint_range(0, 3) = 0;
uniform sampler2D normal_texture       : hint_normal, filter_linear_mipmap;
uniform float     normal_scale         : hint_range(-2.0, 2.0) = 1.0;
uniform sampler2D ao_texture           : hint_default_white, filter_linear_mipmap;
uniform int       ao_channel           : hint_range(0, 3) = 0;
uniform float     ao_light_affect      : hint_range(0.0, 1.0) = 0.0;

uniform float weave = 110.0;
uniform float fiber_anisotropy = 0.5;
uniform float sheer = 0.0;
varying vec3 rest_position;
varying vec3 deformed;
varying float torn;
void vertex() {
	rest_position = VERTEX;
	torn = 0.0;
	if (gpu_driven) {
		ivec2 r_coord  = ivec2(int(VERTEX_ID) % render_tex_width,
		                       int(VERTEX_ID) / render_tex_width);
		int welded_idx = int(texelFetch(welded_index_tex, r_coord, 0).r);
		ivec2 p_coord  = ivec2(welded_idx % tex_width,
		                       welded_idx / tex_width);
		torn = texelFetch(normals_tex, p_coord, 0).w;
		vec3 skel_pos = texelFetch(positions_tex, p_coord, 0).xyz;
		vec3 skel_nrm = texelFetch(normals_tex,   p_coord, 0).xyz;
		VERTEX = (skel_to_mesh_transform * vec4(skel_pos, 1.0)).xyz;
		NORMAL = normalize(mat3(skel_to_mesh_transform) * skel_nrm);
		// Outward shell expansion. Pure visual; physics is untouched.
		VERTEX += NORMAL * render_offset;
	}
	deformed = VERTEX;
}
void fragment() {
	vec2 knit = UV * weave;
	knit.y += 0.32 * cos(knit.x * 6.283185);
	vec2 thread = cos(knit * 6.283185);
	float detail = 1.0 - smoothstep(0.2, 0.8, length(fwidth(UV * weave)));
	float rib = thread.x * thread.y * detail;
	float original_area = length(cross(dFdx(rest_position), dFdy(rest_position)));
	float area = length(cross(dFdx(deformed), dFdy(deformed)));
	float stretch = clamp(area / max(original_area, 1e-9) - 1.0, 0.0, 1.5);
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
