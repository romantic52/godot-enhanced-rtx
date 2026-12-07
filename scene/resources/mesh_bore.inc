// CPU-side triangle operations for editable static environment meshes.
// Only the triangles touched by the cutter need polygon clipping. Store the
// clipped boundary in barycentric coordinates so every attribute uses the
// same intersections and surviving source vertices keep their indices.
#include "core/templates/local_vector.h"

static PackedVector3Array mesh_expand_surface_faces(const PackedVector3Array &p_vertices, const PackedInt32Array &p_indices) {
	if (p_indices.is_empty()) {
		return p_vertices;
	}
	PackedVector3Array faces;
	faces.resize(p_indices.size());
	Vector3 *out = faces.ptrw();
	const Vector3 *points = p_vertices.ptr();
	const int32_t *indices = p_indices.ptr();
	for (int i = 0; i < p_indices.size(); i++) {
		ERR_FAIL_UNSIGNED_INDEX_V(indices[i], p_vertices.size(), PackedVector3Array());
		out[i] = points[indices[i]];
	}
	return faces;
}

struct BoreVertex {
	Vector3 pos;
	Vector3 weights;
};

struct BoreTriangle {
	int source[3];
	BoreVertex vertex[3];
};

// NIL asks the caller to handle unsupported vertex channels; an empty Array
// means no change. An ARRAY_MAX result with no vertices is fully cut away.
static Variant mesh_clip_surface_bore(const Array &p_arrays, const TypedArray<Plane> &p_planes, const AABB &p_bounds) {
	ERR_FAIL_COND_V(p_arrays.size() != Mesh::ARRAY_MAX || p_planes.is_empty() || p_planes.size() > 16, Variant());
	for (int i = Mesh::ARRAY_CUSTOM0; i <= Mesh::ARRAY_WEIGHTS; i++) {
		if (p_arrays[i].get_type() != Variant::NIL) {
			return Variant();
		}
	}
	PackedVector3Array points = p_arrays[Mesh::ARRAY_VERTEX];
	PackedVector3Array normals = p_arrays[Mesh::ARRAY_NORMAL];
	PackedVector2Array uv = p_arrays[Mesh::ARRAY_TEX_UV];
	PackedVector2Array uv2 = p_arrays[Mesh::ARRAY_TEX_UV2];
	PackedColorArray colors = p_arrays[Mesh::ARRAY_COLOR];
	PackedFloat32Array tangents = p_arrays[Mesh::ARRAY_TANGENT];
	PackedInt32Array indices = p_arrays[Mesh::ARRAY_INDEX];
	const int point_count = points.size();
	const int count = indices.is_empty() ? point_count : indices.size();
	if (!point_count || count % 3 || normals.size() != point_count ||
			(!uv.is_empty() && uv.size() != point_count) || (!uv2.is_empty() && uv2.size() != point_count) ||
			(!colors.is_empty() && colors.size() != point_count) || (!tangents.is_empty() && tangents.size() != point_count * 4)) {
		return Variant();
	}
	Plane planes[16];
	const int plane_count = p_planes.size();
	for (int i = 0; i < plane_count; i++) {
		planes[i] = p_planes[i];
	}
	LocalVector<BoreTriangle> patch;
	PackedInt32Array kept;
	kept.resize(count);
	int kept_count = 0;
	int32_t *kept_w = kept.ptrw();
	const int32_t *ids = indices.ptr();
	const Vector3 *pts = points.ptr();
	bool changed = false;
	for (int i = 0; i < count; i += 3) {
		const int face[3] = { ids ? ids[i] : i, ids ? ids[i + 1] : i + 1, ids ? ids[i + 2] : i + 2 };
		for (int j = 0; j < 3; j++) {
			ERR_FAIL_UNSIGNED_INDEX_V(face[j], point_count, Variant());
		}
		const Vector3 a = pts[face[0]], b = pts[face[1]], c = pts[face[2]];
		const Vector3 lo = a.min(b).min(c), hi = a.max(b).max(c);
		bool separated = !p_bounds.intersects_inclusive(AABB(lo, hi - lo));
		for (int j = 0; !separated && j < plane_count; j++) {
			separated = planes[j].is_point_over(a) && planes[j].is_point_over(b) && planes[j].is_point_over(c);
		}
		if (!separated) {
			// A convex polygon gains at most one vertex per clipping plane.
			BoreVertex inner[20] = { { a, Vector3(1, 0, 0) }, { b, Vector3(0, 1, 0) }, { c, Vector3(0, 0, 1) } };
			int inner_count = 3;
			uint32_t patch_start = patch.size();
			for (int j = 0; j < plane_count && inner_count >= 3; j++) {
				BoreVertex left[20], right[20];
				int nl = 0, nr = 0;
				bool any_outside = false;
				BoreVertex prev = inner[inner_count - 1];
				real_t pd = planes[j].distance_to(prev.pos);
				for (int k = 0; k < inner_count; k++) {
					const BoreVertex v = inner[k];
					const real_t d = planes[j].distance_to(v.pos);
					if ((d > 0 && pd < 0) || (d < 0 && pd > 0)) {
						const real_t t = pd / (pd - d);
						const BoreVertex intersection = { prev.pos.lerp(v.pos, t), prev.weights.lerp(v.weights, t) };
						left[nl++] = intersection;
						right[nr++] = intersection;
					}
					if (d >= 0) {
						right[nr++] = v;
						any_outside |= d > 0;
					}
					if (d <= 0) {
						left[nl++] = v;
					}
					prev = v;
					pd = d;
				}
				for (int k = 1; any_outside && k + 1 < nr; k++) {
					if ((right[k].pos - right[0].pos).cross(right[k + 1].pos - right[0].pos).length_squared() >= 1e-16f) {
						patch.push_back({ { face[0], face[1], face[2] }, { right[0], right[k], right[k + 1] } });
					}
				}
				for (int k = 0; k < nl; k++) {
					inner[k] = left[k];
				}
				inner_count = nl;
			}
			if (inner_count >= 3) {
				changed = true;
				continue;
			}
			patch.resize(patch_start);
		}
		for (int j = 0; j < 3; j++) {
			kept_w[kept_count++] = face[j];
		}
	}
	if (!changed) {
		return Array();
	}
	Array result;
	result.resize(Mesh::ARRAY_MAX);
	if (kept_count == 0 && patch.is_empty()) {
		result[Mesh::ARRAY_VERTEX] = PackedVector3Array();
		return result;
	}
	// Compact unused source vertices as cuts accumulate. Source arrays are COW
	// copies, so imported meshes shared by the remaining cars remain immutable.
	PackedVector3Array new_points, new_normals;
	PackedVector2Array new_uv, new_uv2;
	PackedColorArray new_colors;
	PackedFloat32Array new_tangents;
	LocalVector<int32_t> remap;
	remap.resize(point_count);
	for (int i = 0; i < point_count; i++) {
		remap[i] = -1;
	}
	for (int i = 0; i < kept_count; i++) {
		const int old = kept_w[i];
		if (remap[old] == -1) {
			remap[old] = new_points.size();
			new_points.push_back(points[old]);
			new_normals.push_back(normals[old]);
			if (!uv.is_empty()) { new_uv.push_back(uv[old]); }
			if (!uv2.is_empty()) { new_uv2.push_back(uv2[old]); }
			if (!colors.is_empty()) { new_colors.push_back(colors[old]); }
			if (!tangents.is_empty()) {
				for (int j = 0; j < 4; j++) { new_tangents.push_back(tangents[4 * old + j]); }
			}
		}
		kept_w[i] = remap[old];
	}
	kept.resize(kept_count);
	for (const BoreTriangle &tri : patch) {
		const int a = tri.source[0], b = tri.source[1], c = tri.source[2];
		for (const BoreVertex &v : tri.vertex) {
			const Vector3 w = v.weights;
			kept.push_back(new_points.size());
			new_points.push_back(v.pos);
			new_normals.push_back((normals[a] * w.x + normals[b] * w.y + normals[c] * w.z).normalized());
			if (!uv.is_empty()) { new_uv.push_back(uv[a] * w.x + uv[b] * w.y + uv[c] * w.z); }
			if (!uv2.is_empty()) { new_uv2.push_back(uv2[a] * w.x + uv2[b] * w.y + uv2[c] * w.z); }
			if (!colors.is_empty()) { new_colors.push_back(colors[a] * w.x + colors[b] * w.y + colors[c] * w.z); }
			if (!tangents.is_empty()) {
				Vector3 tangent;
				for (int j = 0; j < 3; j++) { tangent[j] = tangents[4*a+j]*w.x + tangents[4*b+j]*w.y + tangents[4*c+j]*w.z; }
				tangent.normalize();
				for (int j = 0; j < 3; j++) { new_tangents.push_back(tangent[j]); }
				new_tangents.push_back(tangents[4*a+3]*w.x + tangents[4*b+3]*w.y + tangents[4*c+3]*w.z < 0 ? -1.0f : 1.0f);
			}
		}
	}
	result[Mesh::ARRAY_VERTEX] = new_points;
	result[Mesh::ARRAY_NORMAL] = new_normals;
	result[Mesh::ARRAY_INDEX] = kept;
	if (!uv.is_empty()) { result[Mesh::ARRAY_TEX_UV] = new_uv; }
	if (!uv2.is_empty()) { result[Mesh::ARRAY_TEX_UV2] = new_uv2; }
	if (!colors.is_empty()) { result[Mesh::ARRAY_COLOR] = new_colors; }
	if (!tangents.is_empty()) { result[Mesh::ARRAY_TANGENT] = new_tangents; }
	return result;
}
