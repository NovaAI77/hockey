extends RefCounted
## Table-hockey figures from the Meshy models: painted-metal finish, team colours,
## optional depth squash. Also works out each figure's collision footprint (feet and
## stick blade) from the model itself, so what you see is what hits the puck.
## Origin of a made figure = its spin pivot (between the skates), on the table.

const SHADER = preload("res://figure.gdshader")
static var _scenes := {}
static var _shapes := {}   # kind -> {"boxes": [ {c, half, ang} ...], "pivot": Vector3, "s": float}


static func _chain(inst: Node, mi: Node) -> Transform3D:
	var t := Transform3D()
	var n: Node = mi
	while n != null and n != inst:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Collision footprint in figure-local x/z (after scaling and re-centring).
static func shapes(kind: String) -> Dictionary:
	return _shapes.get(kind, {})


static func make(kind: String, height: float, team: Color, recolor: bool, depth_scale: float = 1.0) -> Node3D:
	if not _scenes.has(kind):
		_scenes[kind] = load("res://models/%s.glb" % kind)
	var inst: Node3D = (_scenes[kind] as PackedScene).instantiate()
	var mi: MeshInstance3D = inst.find_children("*", "MeshInstance3D", true, false)[0]
	var src := mi.get_active_material(0) as StandardMaterial3D
	var m := ShaderMaterial.new()
	m.shader = SHADER
	if src:
		m.set_shader_parameter("albedo_tex", src.albedo_texture)
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("orm_tex", src.roughness_texture if src.roughness_texture else src.metallic_texture)
	m.set_shader_parameter("team", team)
	m.set_shader_parameter("swap", 1.0 if recolor else 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var chain := _chain(inst, mi)
	var aabb := chain * mi.get_aabb()
	var s := height / aabb.size.y
	if not _shapes.has(kind):
		_shapes[kind] = _analyse(mi, chain, aabb, s, depth_scale, kind)
	var info: Dictionary = _shapes[kind]
	var pivot: Vector3 = info["pivot"]
	var root := Node3D.new()
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(inst)
	holder.scale = Vector3(s, s, s * depth_scale)
	holder.position = Vector3(-pivot.x, -aabb.position.y * s, -pivot.z)
	return root


## Look at the vertices touching the table: the cluster furthest out is the stick
## blade, the rest are skates/pads. Pivot = centre of the skates.
static func _analyse(mi: MeshInstance3D, chain: Transform3D, aabb: AABB, s: float, ds: float, kind: String) -> Dictionary:
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var floor_y := aabb.position.y
	var low := []
	var lim := aabb.size.y * 0.07
	for v in verts:
		var p := chain * v
		if p.y - floor_y < lim:
			low.append(Vector2(p.x * s, p.z * s * ds))
	var c := Vector2(aabb.get_center().x * s, aabb.get_center().z * s * ds)
	var boxes := []
	var pivot := Vector3(c.x, 0, c.y)
	if kind == "goalie" or low.size() < 20:
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for p in low:
			mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
			mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
		var ctr := (mn + mx) * 0.5
		pivot = Vector3(ctr.x, 0, ctr.y)
		boxes.append({"c": Vector2.ZERO, "half": (mx - mn) * 0.5 + Vector2(0.004, 0.004), "ang": 0.0, "blade": true})
		return {"boxes": boxes, "pivot": pivot}
	# blade = low points near the one furthest from the figure's centre
	var far: Vector2 = low[0]
	for p in low:
		if (p as Vector2).distance_to(c) > far.distance_to(c):
			far = p
	var blade := []
	var feet := []
	var span := (Vector2(aabb.size.x, aabb.size.z) * s).length()
	for p in low:
		if (p as Vector2).distance_to(far) < span * 0.3:
			blade.append(p)
		else:
			feet.append(p)
	# feet box (axis aligned) and pivot
	var fmn := Vector2(INF, INF)
	var fmx := Vector2(-INF, -INF)
	for p in feet:
		fmn = Vector2(minf(fmn.x, p.x), minf(fmn.y, p.y))
		fmx = Vector2(maxf(fmx.x, p.x), maxf(fmx.y, p.y))
	if feet.is_empty():
		fmn = c - Vector2(0.01, 0.01)
		fmx = c + Vector2(0.01, 0.01)
	var pc := (fmn + fmx) * 0.5
	pivot = Vector3(pc.x, 0, pc.y)
	boxes.append({"c": Vector2.ZERO, "half": (fmx - fmn) * 0.5 * 0.6, "ang": 0.0, "blade": false})   # skates, not the whole stance
	# blade box: oriented along the cluster's main direction (PCA)
	var mean := Vector2.ZERO
	for p in blade:
		mean += p
	mean /= blade.size()
	var sxx := 0.0
	var sxy := 0.0
	var syy := 0.0
	for p in blade:
		var d: Vector2 = p - mean
		sxx += d.x * d.x
		sxy += d.x * d.y
		syy += d.y * d.y
	var ang := 0.5 * atan2(2.0 * sxy, sxx - syy)
	var ax := Vector2(cos(ang), sin(ang))
	var ay := Vector2(-ax.y, ax.x)
	var mn2 := Vector2(INF, INF)
	var mx2 := Vector2(-INF, -INF)
	for p in blade:
		var d: Vector2 = p - mean
		var q := Vector2(d.dot(ax), d.dot(ay))
		mn2 = Vector2(minf(mn2.x, q.x), minf(mn2.y, q.y))
		mx2 = Vector2(maxf(mx2.x, q.x), maxf(mx2.y, q.y))
	var bc := mean + ax * (mn2.x + mx2.x) * 0.5 + ay * (mn2.y + mx2.y) * 0.5
	boxes.append({"c": bc - pc, "half": (mx2 - mn2) * 0.5 + Vector2(0.002, 0.004), "ang": ang, "blade": true})
	return {"boxes": boxes, "pivot": pivot}
