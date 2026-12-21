extends RefCounted
## Small helpers for building the cartoon scene in code.

const OUTLINE := Color(0.07, 0.07, 0.16)


static func toon(c: Color, outline: bool = true, grow: float = 0.02) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = 0.55
	if outline:
		var o := StandardMaterial3D.new()
		o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o.albedo_color = OUTLINE
		o.cull_mode = BaseMaterial3D.CULL_FRONT
		o.grow = true
		o.grow_amount = grow
		m.next_pass = o
	return m


static func unshaded(c: Color, on_top: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if on_top:
		m.no_depth_test = true
		m.render_priority = 10
	return m


static func mi(mesh: Mesh, mat: Material, parent: Node, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
	return m


static func box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 20
	c.rings = 6
	return c


static func sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 12
	return s


static func cyl(r: float, h: float, r_bottom: float = -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r if r_bottom < 0.0 else r_bottom
	c.height = h
	c.radial_segments = 24
	return c


static func static_box(parent: Node, size: Vector3, pos: Vector3, bounce: float = 0.3, friction: float = 0.2) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.position = pos
	var pm := PhysicsMaterial.new()
	pm.bounce = bounce
	pm.friction = friction
	sb.physics_material_override = pm
	parent.add_child(sb)
	return sb


## Flat fan (disc or arc) lying on the ice, for rink markings.
static func arc_mesh(radius: float, inner: float, a0: float, a1: float, segs: int = 40) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in segs:
		var t0 := lerpf(a0, a1, float(i) / segs)
		var t1 := lerpf(a0, a1, float(i + 1) / segs)
		var o0 := Vector3(cos(t0), 0, sin(t0))
		var o1 := Vector3(cos(t1), 0, sin(t1))
		st.add_vertex(o0 * inner)
		st.add_vertex(o1 * radius)
		st.add_vertex(o0 * radius)
		st.add_vertex(o0 * inner)
		st.add_vertex(o1 * inner)
		st.add_vertex(o1 * radius)
	return st.commit()


## A short procedural sound effect as 16-bit PCM.
static func tone(freqs: Array, dur: float, kind: String = "sine", vol: float = 0.5, slide: float = 0.0, sustain: bool = false) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phases := []
	for f in freqs:
		phases.append(0.0)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var env: float
		if sustain:
			env = minf(1.0, t * 30.0) * minf(1.0, (dur - t) * 4.0)
		else:
			env = pow(1.0 - t / dur, 2.0)
		var s := 0.0
		if kind == "noise":
			lp = lerpf(lp, randf() * 2.0 - 1.0, 0.35)
			s = lp
		else:
			for k in freqs.size():
				var f: float = freqs[k] + slide * (t / dur)
				phases[k] += TAU * f / rate
				var v := sin(phases[k])
				if kind == "square":
					v = signf(v) * 0.6
				elif kind == "saw":
					v = fmod(phases[k] / TAU, 1.0) * 2.0 - 1.0
				s += v
			s /= max(1, freqs.size())
		var val := int(clampf(s * vol * env, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, val)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


## Extrude a 2D outline (XY plane) along Z, centred on z = 0. Smooth-ish normals on
## the sides so the cartoon outline pass stays closed.
static func extrude(pts: PackedVector2Array, depth: float, uv_box: Rect2 = Rect2(), caps_only: int = 0) -> ArrayMesh:
	var st := SurfaceTool.new()
	var use_uv := uv_box.size != Vector2.ZERO
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := depth * 0.5
	var tris := Geometry2D.triangulate_polygon(pts)
	var cw := Geometry2D.is_polygon_clockwise(pts)
	# caps
	for i in range(0, tris.size(), 3):
		var a := pts[tris[i]]
		var b := pts[tris[i + 1]]
		var c := pts[tris[i + 2]]
		var front := [a, c, b] if not cw else [a, b, c]
		if caps_only != 2:
			st.set_normal(Vector3(0, 0, 1))
			for p in front:
				if use_uv:
					st.set_uv(Vector2((p.x - uv_box.position.x) / uv_box.size.x, 1.0 - (p.y - uv_box.position.y) / uv_box.size.y))
				st.add_vertex(Vector3(p.x, p.y, hz))
		if caps_only != 2:
			st.set_normal(Vector3(0, 0, -1))
			for p in [front[0], front[2], front[1]]:
				if use_uv:
					st.set_uv(Vector2((p.x - uv_box.position.x) / uv_box.size.x, 1.0 - (p.y - uv_box.position.y) / uv_box.size.y))
				st.add_vertex(Vector3(p.x, p.y, -hz))
	if caps_only == 1:
		return st.commit()
	# sides
	if caps_only == 1:
		return st.commit()
	var n := pts.size()
	for i in n:
		var p0 := pts[i]
		var p1 := pts[(i + 1) % n]
		var pm := pts[(i - 1 + n) % n]
		var p2 := pts[(i + 2) % n]
		var n0 := _edge_n(pm, p0, cw) + _edge_n(p0, p1, cw)
		var n1 := _edge_n(p0, p1, cw) + _edge_n(p1, p2, cw)
		var v0 := Vector3(n0.x, n0.y, 0).normalized()
		var v1 := Vector3(n1.x, n1.y, 0).normalized()
		var q := [[Vector3(p0.x, p0.y, hz), v0], [Vector3(p1.x, p1.y, hz), v1], [Vector3(p1.x, p1.y, -hz), v1], [Vector3(p0.x, p0.y, -hz), v0]]
		for k in [0, 1, 2, 0, 2, 3] if not cw else [0, 2, 1, 0, 3, 2]:
			st.set_normal(q[k][1])
			st.add_vertex(q[k][0])
	return st.commit()


static func _edge_n(a: Vector2, b: Vector2, cw: bool) -> Vector2:
	var d := (b - a).normalized()
	return Vector2(d.y, -d.x) if not cw else Vector2(-d.y, d.x)


## Rounded rectangle outline.
static func rrect(w: float, h: float, r: float, segs: int = 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := [Vector2(w / 2 - r, h / 2 - r), Vector2(-w / 2 + r, h / 2 - r), Vector2(-w / 2 + r, -h / 2 + r), Vector2(w / 2 - r, -h / 2 + r)]
	for ci in 4:
		for k in segs + 1:
			var a := (ci * 0.5 + float(k) / segs * 0.5) * PI
			pts.append(cs[ci] + Vector2(cos(a), sin(a)) * r)
	return pts
