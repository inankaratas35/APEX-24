class_name MeshUtil
extends RefCounted
## Small SurfaceTool helpers.  Every face is wound against its outward normal, so callers
## never have to think about triangle order.

static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func commit(st: SurfaceTool, material: Material = null, tangents: bool = true) -> ArrayMesh:
	if tangents:
		var vertices: Variant = st.commit_to_arrays()[Mesh.ARRAY_VERTEX]
		if vertices == null or (vertices as PackedVector3Array).is_empty():
			return ArrayMesh.new()
		st.generate_tangents()
	var mesh := st.commit()
	if material != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, material)
	return mesh

static func tri(st: SurfaceTool, p: Array, n: Array, uv: Array, color: Color = Color.WHITE) -> void:
	shaded_tri(st, p, n, uv, [color, color, color])

## A triangle with its own colour at each corner.
static func shaded_tri(st: SurfaceTool, p: Array, n: Array, uv: Array, colors: Array) -> void:
	var order := [0, 1, 2]
	var face: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	if face.dot(n[0] + n[1] + n[2]) < 0.0:
		order = [0, 2, 1]
	for i in order:
		st.set_color(colors[i])
		st.set_normal(n[i])
		st.set_uv(uv[i])
		st.add_vertex(p[i])

static func quad(st: SurfaceTool, p: Array, n: Array, uv: Array, color: Color = Color.WHITE) -> void:
	tri(st, [p[0], p[1], p[2]], [n[0], n[1], n[2]], [uv[0], uv[1], uv[2]], color)
	tri(st, [p[0], p[2], p[3]], [n[0], n[2], n[3]], [uv[0], uv[2], uv[3]], color)

static func shaded_quad(st: SurfaceTool, p: Array, n: Array, uv: Array, colors: Array) -> void:
	shaded_tri(st, [p[0], p[1], p[2]], [n[0], n[1], n[2]], [uv[0], uv[1], uv[2]], [colors[0], colors[1], colors[2]])
	shaded_tri(st, [p[0], p[2], p[3]], [n[0], n[2], n[3]], [uv[0], uv[2], uv[3]], [colors[0], colors[2], colors[3]])

static func flat_quad(st: SurfaceTool, p: Array, outward: Vector3, color: Color = Color.WHITE, uv_scale: float = 1.0) -> void:
	var u: Vector3 = p[1] - p[0]
	var v: Vector3 = p[3] - p[0]
	var uvs := [Vector2.ZERO, Vector2(u.length(), 0) * uv_scale, Vector2(u.length(), v.length()) * uv_scale, Vector2(0, v.length()) * uv_scale]
	var n := outward.normalized()
	quad(st, p, [n, n, n, n], uvs, color)

static func box(st: SurfaceTool, center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY, color: Color = Color.WHITE) -> void:
	var h := size * 0.5
	for axis in 3:
		for side in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var a := (axis + 1) % 3
			var b := (axis + 2) % 3
			var pts: Array = []
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var v := Vector3.ZERO
				v[axis] = side * h[axis]
				v[a] = c.x * h[a]
				v[b] = c.y * h[b]
				pts.append(center + basis * v)
			flat_quad(st, pts, basis * n, color, 2.0)

## Loft of superellipse rings along Z.  Each section: [z, x_center, half_width, bottom, top, exponent]
static func loft(st: SurfaceTool, sections: Array, segments: int = 20, color: Color = Color.WHITE) -> void:
	var rings: Array = []
	var norms: Array = []
	for s in sections:
		var ring: Array = []
		var nrm: Array = []
		var cy: float = (s[3] + s[4]) * 0.5
		var hy: float = (s[4] - s[3]) * 0.5
		var e: float = s[5]
		for i in segments + 1:
			var a := TAU * i / segments
			var c := cos(a)
			var sn := sin(a)
			var x: float = s[2] * signf(c) * pow(absf(c), 2.0 / e)
			var y: float = hy * signf(sn) * pow(absf(sn), 2.0 / e)
			ring.append(Vector3(s[1] + x, cy + y, s[0]))
			nrm.append(Vector3(signf(c) * pow(absf(c), 2.0 - 2.0 / e) / maxf(s[2], 0.01), signf(sn) * pow(absf(sn), 2.0 - 2.0 / e) / maxf(hy, 0.01), 0).normalized())
		rings.append(ring)
		norms.append(nrm)
	for r in sections.size() - 1:
		for i in segments:
			var u0 := float(i) / segments * 4.0
			var u1 := float(i + 1) / segments * 4.0
			quad(st, [rings[r][i], rings[r][i + 1], rings[r + 1][i + 1], rings[r + 1][i]],
				[norms[r][i], norms[r][i + 1], norms[r + 1][i + 1], norms[r + 1][i]],
				[Vector2(u0, sections[r][0]), Vector2(u1, sections[r][0]), Vector2(u1, sections[r + 1][0]), Vector2(u0, sections[r + 1][0])], color)
	var last := sections.size() - 1
	var front_dir := Vector3(0, 0, signf(sections[0][0] - sections[last][0]))
	for cap in [[0, front_dir], [last, -front_dir]]:
		var ring: Array = rings[cap[0]]
		var mid := Vector3.ZERO
		for i in segments:
			mid += ring[i]
		mid /= segments
		for i in segments:
			var n: Vector3 = cap[1]
			tri(st, [mid, ring[i], ring[i + 1]], [n, n, n], [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)], color)

static func tube(st: SurfaceTool, points: Array, radius: float, segments: int = 8, color: Color = Color.WHITE) -> void:
	for p in points.size() - 1:
		var a: Vector3 = points[p]
		var b: Vector3 = points[p + 1]
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.UP)
		if side.length() < 0.01:
			side = dir.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(dir).normalized()
		for i in segments:
			var n0 := side * cos(TAU * i / segments) + up * sin(TAU * i / segments)
			var n1 := side * cos(TAU * (i + 1) / segments) + up * sin(TAU * (i + 1) / segments)
			quad(st, [a + n0 * radius, a + n1 * radius, b + n1 * radius, b + n0 * radius], [n0, n1, n1, n0],
				[Vector2(float(i) / segments, 0), Vector2(float(i + 1) / segments, 0), Vector2(float(i + 1) / segments, 1), Vector2(float(i) / segments, 1)], color)

## Surface of revolution around the X axis.  profile: Array of Vector2(x, radius).
static func revolve(st: SurfaceTool, profile: Array, segments: int = 28, color: Color = Color.WHITE) -> void:
	for p in profile.size() - 1:
		var a: Vector2 = profile[p]
		var b: Vector2 = profile[p + 1]
		var d := b - a
		var pn := Vector2(-d.y, d.x).normalized()
		for i in segments:
			var t0 := TAU * i / segments
			var t1 := TAU * (i + 1) / segments
			var r0 := Vector3(0, cos(t0), sin(t0))
			var r1 := Vector3(0, cos(t1), sin(t1))
			var n0 := (Vector3(pn.x, 0, 0) + r0 * pn.y).normalized()
			var n1 := (Vector3(pn.x, 0, 0) + r1 * pn.y).normalized()
			quad(st, [Vector3(a.x, 0, 0) + r0 * a.y, Vector3(a.x, 0, 0) + r1 * a.y, Vector3(b.x, 0, 0) + r1 * b.y, Vector3(b.x, 0, 0) + r0 * b.y],
				[n0, n1, n1, n0],
				[Vector2(float(i) / segments * 8.0, float(p) / 6.0), Vector2(float(i + 1) / segments * 8.0, float(p) / 6.0), Vector2(float(i + 1) / segments * 8.0, float(p + 1) / 6.0), Vector2(float(i) / segments * 8.0, float(p + 1) / 6.0)], color)
