extends RefCounted
## The table-hockey table: printed rink, slots, boards, wooden cabinet, rods, nets.
## Rink runs along Z. Your goal is at +Z (nearest the camera), theirs at -Z.

const U = preload("res://util.gd")

const W := 1.2        # rink width (x)
const L := 2.2        # rink length (z)
const CORNER := 0.26  # corner radius
const BOARD_H := 0.075
const GOAL_Z := 0.97  # goal line distance from centre
const NET_W := 0.25
const NET_H := 0.1
const NET_D := 0.08

## Player lanes for the RED team (you). Blue is the mirror image (x and z flipped).
## kind, x, z_min, z_max   (goalie: lane runs along x at fixed z)
const LANES := [
	["goalie", 0.0, 0.0, 0.0],
	["skater", -0.25, 0.18, 0.72],   # left D
	["skater", 0.14, 0.18, 0.72],    # right D
	["skater", -0.45, -0.86, 0.08],  # left wing
	["skater", -0.06, -0.7, 0.02],   # centre
	["skater", 0.33, -0.86, 0.08],   # right wing
]
const GOALIE_X := 0.19
const GOALIE_Z := 0.91


static func rink_outline(inset: float = 0.0, segs: int = 10) -> PackedVector2Array:
	# rounded-rectangle outline in (x, z)
	var hw := W / 2 - inset
	var hl := L / 2 - inset
	var r := CORNER - inset
	var pts := PackedVector2Array()
	var cs := [Vector2(hw - r, hl - r), Vector2(-hw + r, hl - r), Vector2(-hw + r, -hl + r), Vector2(hw - r, -hl + r)]
	for ci in 4:
		for k in segs + 1:
			var a := (ci * 0.5 + float(k) / segs * 0.5) * PI
			pts.append(cs[ci] + Vector2(cos(a), sin(a)) * r)
	return pts


static func build(parent: Node3D) -> Dictionary:
	var out := {}
	# ---- rink surface (with UV-mapped printed markings)
	var surf_mat := StandardMaterial3D.new()
	surf_mat.albedo_texture = load("res://art/rink.png")
	surf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surf_mat.albedo_color = Color(0.84, 0.94, 1.0)
	surf_mat.roughness = 0.1
	surf_mat.metallic = 0.0
	surf_mat.metallic_specular = 0.75
	if OS.has_feature("web"):
		# the web renderer lights the ice harder; tone it down so the lines keep their colour
		surf_mat.albedo_color = Color(0.68, 0.78, 0.86)
		surf_mat.metallic_specular = 0.5
	var outline := rink_outline()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(outline)
	st.set_normal(Vector3.UP)
	for i in tris:
		var p := outline[i]
		st.set_uv(Vector2(p.x / W + 0.5, p.y / L + 0.5))
		st.add_vertex(Vector3(p.x, 0, p.y))
	# fix winding so the surface faces up
	var surf := MeshInstance3D.new()
	surf.mesh = st.commit()
	surf.material_override = surf_mat
	parent.add_child(surf)

	# ---- slots (dark grooves) for every lane, both teams
	var slot_mat := StandardMaterial3D.new()
	slot_mat.albedo_color = Color("1a2236")
	slot_mat.roughness = 0.5
	var lanes := []
	for team in [1, -1]:
		for ln in LANES:
			if ln[0] == "goalie":
				var gz: float = GOALIE_Z * team
				U.mi(U.box(Vector3(GOALIE_X * 2 + 0.03, 0.002, 0.009)), slot_mat, parent, Vector3(0, 0.0012, gz))
				lanes.append({"team": team, "kind": "goalie", "a": Vector3(-GOALIE_X, 0, gz), "b": Vector3(GOALIE_X, 0, gz)})
			else:
				var x: float = ln[1] * team
				var z0: float = ln[2] * team
				var z1: float = ln[3] * team
				U.mi(U.box(Vector3(0.009, 0.002, absf(z1 - z0) + 0.03)), slot_mat, parent, Vector3(x, 0.0012, (z0 + z1) / 2))
				lanes.append({"team": team, "kind": "skater", "a": Vector3(x, 0, z0), "b": Vector3(x, 0, z1)})
	out["lanes"] = lanes

	# ---- boards: white wall following the rounded outline, red top rail
	var wall := _wall_mesh(rink_outline(), rink_outline(-0.018), BOARD_H)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color("eef4fa")
	wall_mat.roughness = 0.25
	wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wmi := MeshInstance3D.new()
	wmi.mesh = wall
	wmi.material_override = wall_mat
	parent.add_child(wmi)
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color("121a30")
	rail_mat.roughness = 0.25
	rail_mat.metallic = 0.4
	rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rail := MeshInstance3D.new()
	rail.mesh = _wall_mesh(rink_outline(-0.004), rink_outline(-0.024), 0.012)
	rail.material_override = rail_mat
	rail.position.y = BOARD_H
	parent.add_child(rail)
	var kick := MeshInstance3D.new()
	kick.mesh = _wall_mesh(rink_outline(0.001), rink_outline(-0.002), 0.012)
	var kick_mat := StandardMaterial3D.new()
	kick_mat.albedo_color = Color("c8202f")
	kick_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	kick.material_override = kick_mat
	parent.add_child(kick)

	# ---- neon: a cyan strip along the top of the rail, and glass above the boards
	var neon := _neon(Color("2ee6ff"), 5.0)
	var strip := MeshInstance3D.new()
	strip.mesh = _wall_mesh(rink_outline(-0.003), rink_outline(-0.022), 0.005)
	strip.material_override = neon
	strip.position.y = BOARD_H + 0.012
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(strip)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.7, 0.9, 1.0, 0.07)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.03
	glass_mat.metallic_specular = 1.0
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glass := MeshInstance3D.new()
	glass.mesh = _wall_mesh(rink_outline(-0.011), rink_outline(-0.012), 0.065)
	glass.material_override = glass_mat
	glass.position.y = BOARD_H + 0.016
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass)
	var glass_top := MeshInstance3D.new()
	glass_top.mesh = _wall_mesh(rink_outline(-0.0105), rink_outline(-0.0125), 0.002)
	glass_top.material_override = _neon(Color("7ff3ff"), 2.5)
	glass_top.position.y = BOARD_H + 0.081
	glass_top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass_top)
	# glass seams: thin posts around the outline
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.85, 0.95, 1.0, 0.35)
	post_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	post_mat.roughness = 0.1
	var ring := rink_outline(-0.0115, 10)
	var acc := 0.0
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		acc += a.distance_to(b)
		if acc >= 0.16:
			acc = 0.0
			var pst := U.mi(U.box(Vector3(0.003, 0.065, 0.003)), post_mat, parent, Vector3(b.x, BOARD_H + 0.0485, b.y))
			pst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# ---- wooden cabinet the rink sits in
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("101829")
	wood.roughness = 0.2
	wood.metallic = 0.5
	wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cab := U.mi(U.extrude(rink_outline(-0.09), 0.16), wood, parent, Vector3(0, -0.085, 0), Vector3(PI / 2, 0, 0))
	cab.scale = Vector3(1, 1, 1)
	# underglow: a neon band round the bottom of the cabinet, and a softer one at its lip
	var under := MeshInstance3D.new()
	under.mesh = _wall_mesh(rink_outline(-0.1), rink_outline(-0.104), 0.012)
	under.material_override = _neon(Color("2ee6ff"), 3.5)
	under.position.y = -0.17
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(under)
	var lip := MeshInstance3D.new()
	lip.mesh = _wall_mesh(rink_outline(-0.088), rink_outline(-0.092), 0.005)
	lip.material_override = _neon(Color("2ee6ff"), 2.0)
	lip.position.y = -0.008
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(lip)

	# ---- nets
	var net_frame := StandardMaterial3D.new()
	net_frame.albedo_color = Color("d7263d")
	net_frame.metallic = 0.6
	net_frame.roughness = 0.3
	var mesh_mat := StandardMaterial3D.new()
	mesh_mat.albedo_texture = _net_texture()
	mesh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_mat.uv1_scale = Vector3(8, 4, 1)
	for team in [1, -1]:
		var g := Node3D.new()
		g.position = Vector3(0, 0, GOAL_Z * team)
		g.rotation.y = 0.0 if team == 1 else PI
		parent.add_child(g)
		for sx in [-1.0, 1.0]:
			U.mi(U.cyl(0.004, NET_H), net_frame, g, Vector3(sx * NET_W / 2, NET_H / 2, 0))
		U.mi(U.cyl(0.004, NET_W), net_frame, g, Vector3(0, NET_H, 0), Vector3(0, 0, PI / 2))
		U.mi(U.box(Vector3(NET_W, 0.004, 0.004)), net_frame, g, Vector3(0, 0.002, NET_D))
		U.mi(U.box(Vector3(NET_W, NET_H, 0.002)), mesh_mat, g, Vector3(0, NET_H / 2, NET_D))
		U.mi(U.box(Vector3(NET_W, 0.002, NET_D)), mesh_mat, g, Vector3(0, NET_H, NET_D / 2))
		for sx in [-1.0, 1.0]:
			U.mi(U.box(Vector3(0.002, NET_H, NET_D)), mesh_mat, g, Vector3(sx * NET_W / 2, NET_H / 2, NET_D / 2))

	# ---- rods sticking out of each end (handles), one per lane
	var rod_mat := StandardMaterial3D.new()
	rod_mat.albedo_color = Color("cfd4da")
	rod_mat.metallic = 0.95
	rod_mat.roughness = 0.2
	var handle_mat := StandardMaterial3D.new()
	handle_mat.albedo_color = Color("1b1b1f")
	handle_mat.roughness = 0.5
	var rods := []
	for ln in lanes:
		var team: int = ln["team"]
		var end_z := (L / 2 + 0.02) * team
		var x: float = (ln["a"] as Vector3).x if ln["kind"] == "skater" else 0.0
		var rod := Node3D.new()
		rod.position = Vector3(x, -0.035, end_z)
		parent.add_child(rod)
		U.mi(U.cyl(0.006, 0.22), rod_mat, rod, Vector3(0, 0, team * 0.11), Vector3(PI / 2, 0, 0))
		U.mi(U.cyl(0.016, 0.06), handle_mat, rod, Vector3(0, 0, team * 0.24), Vector3(PI / 2, 0, 0))
		rods.append(rod)
	out["rods"] = rods
	return out


static func _wall_mesh(outer: PackedVector2Array, inner: PackedVector2Array, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := outer.size()
	for i in n:
		var a := outer[i]
		var b := outer[(i + 1) % n]
		var c := inner[i]
		var d := inner[(i + 1) % n]
		# inner face (toward the rink)
		var nrm := Vector3(-(a.x), 0, -(a.y)).normalized()
		st.set_normal(nrm)
		for v in [Vector3(a.x, 0, a.y), Vector3(b.x, h, b.y), Vector3(b.x, 0, b.y), Vector3(a.x, 0, a.y), Vector3(a.x, h, a.y), Vector3(b.x, h, b.y)]:
			st.add_vertex(v)
		# top
		st.set_normal(Vector3.UP)
		for v in [Vector3(a.x, h, a.y), Vector3(d.x, h, d.y), Vector3(b.x, h, b.y), Vector3(a.x, h, a.y), Vector3(c.x, h, c.y), Vector3(d.x, h, d.y)]:
			st.add_vertex(v)
		# outer face
		st.set_normal(-nrm)
		for v in [Vector3(c.x, 0, c.y), Vector3(d.x, 0, d.y), Vector3(d.x, h, d.y), Vector3(c.x, 0, c.y), Vector3(d.x, h, d.y), Vector3(c.x, h, c.y)]:
			st.add_vertex(v)
	var m := StandardMaterial3D.new()
	return st.commit()


static func _neon(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c * 0.4
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _net_texture() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for i in 16:
		img.set_pixel(i, 0, Color(1, 1, 1, 0.9))
		img.set_pixel(0, i, Color(1, 1, 1, 0.9))
	return ImageTexture.create_from_image(img)
