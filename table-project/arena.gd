extends RefCounted
# The arena around the toy table: dark stands full of phone lights, an LED ribbon
# board, spotlight beams, and neon trim. Built from code like the table.

const Table = preload("res://table.gd")

const TIERS := 22
const TIER_RUN := 0.12     # how far each row steps back
const TIER_RISE := 0.075   # how much each row steps up
const START := 0.55        # gap between the boards and the first row
const BASE_Y := -0.42
const RIBBON_TIER := 9


static func build(parent: Node3D) -> void:
	_stands(parent)
	_crowd_lights(parent)
	_ribbon(parent)
	_beams(parent)


# ------------------------------------------------------------------ stands --

static func _ring(o: float) -> PackedVector2Array:
	return Table.rink_outline(-o, 8)


static func _stands(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in TIERS:
		var o0 := START + k * TIER_RUN
		var o1 := o0 + TIER_RUN
		var y0 := BASE_Y + k * TIER_RISE
		var y1 := y0 + TIER_RISE
		if k == RIBBON_TIER:
			y1 += 0.1   # a taller wall carries the ribbon board
		var inner := _ring(o0)
		var outer := _ring(o1)
		var shade := 0.55 + 0.45 * float(k % 2)
		st.set_color(Color(shade, shade, shade))
		var n := inner.size()
		for i in n:
			var a := inner[i]
			var b := inner[(i + 1) % n]
			var c := outer[i]
			var d := outer[(i + 1) % n]
			# riser (faces the rink)
			_quad(st, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y))
			# tread
			_quad(st, Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(d.x, y1, d.y), Vector3(c.x, y1, c.y))
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("0a1020")
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	# arena floor between the table and the first row
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("0a0e1a")
	floor_mat.roughness = 0.3
	floor_mat.metallic_specular = 0.6
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 10)
	fl.mesh = pm
	fl.material_override = floor_mat
	fl.position.y = BASE_Y
	parent.add_child(fl)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


# ---------------------------------------------------- phone lights in crowd --

static func _crowd_lights(parent: Node3D) -> void:
	var pts: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in TIERS:
		if k == RIBBON_TIER:
			continue
		var o := START + (k + 0.5) * TIER_RUN
		var y := BASE_Y + (k + 1) * TIER_RISE + (0.1 if k > RIBBON_TIER else 0.0)
		var ring := _ring(o)
		# walk the ring and drop lights at random spacing
		var n := ring.size()
		for i in n:
			var a := ring[i]
			var b := ring[(i + 1) % n]
			var seg := a.distance_to(b)
			var count := int(seg * (55.0 + k * 3.0) * rng.randf_range(0.6, 1.4))
			for j in count:
				if rng.randf() < 0.45:
					continue
				var p := a.lerp(b, rng.randf())
				pts.append(Vector3(p.x, y + rng.randf_range(0.015, 0.05), p.y))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(0.011, 0.011)
	mm.mesh = q
	mm.instance_count = pts.size()
	var tints := [Color(1, 1, 1), Color(1, 1, 1), Color(1, 1, 1), Color(0.75, 0.95, 1.0), Color(0.55, 0.9, 1.0), Color(1.0, 0.85, 1.0)]
	for i in pts.size():
		var s := rng.randf_range(0.6, 1.4)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), pts[i]))
		mm.set_instance_color(i, tints[rng.randi() % tints.size()])
		mm.set_instance_custom_data(i, Color(rng.randf() * TAU, rng.randf_range(0.6, 2.5), rng.randf(), 0))
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying float tw;
varying vec2 lp;
void vertex() {
	// billboard each light toward the camera
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	float ph = INSTANCE_CUSTOM.x;
	float sp = INSTANCE_CUSTOM.y;
	tw = 0.55 + 0.45 * sin(TIME * sp + ph);
	tw *= step(0.04, fract(TIME * 0.11 + INSTANCE_CUSTOM.z)) ;   // now and then a light blinks off
	lp = UV * 2.0 - 1.0;
}
void fragment() {
	float d = dot(lp, lp);
	float core = exp(-d * 9.0);
	float halo = exp(-d * 2.2) * 0.35;
	ALBEDO = COLOR.rgb * (core * 2.2 + halo) * tw;
	ALPHA = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# ---------------------------------------------------------- LED ribbon board --

static func _ribbon(parent: Node3D) -> void:
	var o := START + RIBBON_TIER * TIER_RUN - 0.002
	var y0 := BASE_Y + RIBBON_TIER * TIER_RISE + TIER_RISE + 0.012
	var h := 0.07
	var ring := _ring(o)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := ring.size()
	var dist := 0.0
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		var l := a.distance_to(b)
		var u0 := dist
		var u1 := dist + l
		dist = u1
		var vs := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y0 + h, b.y), Vector3(a.x, y0 + h, a.y)]
		var uvs := [Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0), Vector2(u0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[k])
			st.add_vertex(vs[k])
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float energy = 1.6;
void fragment() {
	float u = UV.x * 2.2 - TIME * 0.18;
	// flowing purple / magenta / cyan bands
	vec3 a = vec3(0.45, 0.12, 0.95);
	vec3 b = vec3(0.95, 0.25, 0.85);
	vec3 c = vec3(0.15, 0.85, 1.0);
	float w = sin(u * 3.0) * 0.5 + 0.5;
	float w2 = sin(u * 1.3 + 1.7) * 0.5 + 0.5;
	vec3 col = mix(mix(a, b, w), c, w2 * w2 * 0.6);
	// "logo" panels: white blocks that slide along with the bands
	float cell = fract(UV.x * 1.4 - TIME * 0.05);
	float logo = step(0.08, cell) * step(cell, 0.22) * step(0.3, UV.y) * step(UV.y, 0.7);
	col = mix(col, vec3(1.0), logo * 0.85);
	// LED pixel grid
	vec2 g = fract(vec2(UV.x * 260.0, UV.y * 9.0));
	float dots = smoothstep(0.0, 0.25, g.x) * smoothstep(1.0, 0.75, g.x) * smoothstep(0.0, 0.25, g.y) * smoothstep(1.0, 0.75, g.y);
	float edge = step(0.06, UV.y) * step(UV.y, 0.94);
	ALBEDO = col * (0.55 + 0.45 * dots) * energy * edge;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	# thin cyan neon lines above and below the ribbon
	for yy in [y0 - 0.004, y0 + h + 0.004]:
		var line := MeshInstance3D.new()
		line.mesh = Table._wall_mesh(_ring(o + 0.002), _ring(o + 0.01), 0.004)
		line.material_override = neon_mat(Color("38e8ff"), 2.2)
		line.position.y = yy
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(line)


# ----------------------------------------------------------- spotlight beams --

static func _beams(parent: Node3D) -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(0.6, 0.85, 1.0, 1.0);
uniform float strength = 0.08;
void fragment() {
	float along = UV.y;                     // 0 at the lamp, 1 at the floor
	float side = abs(dot(NORMAL, VIEW));    // soft edges on the cone
	float a = strength * pow(side, 2.2) * (1.0 - along * 0.75) * smoothstep(0.0, 0.08, along);
	ALBEDO = col.rgb * a;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var spots := [
		[Vector3(-1.9, 3.2, -2.6), Vector3(-0.35, 0, -0.6)],
		[Vector3(1.9, 3.2, -2.6), Vector3(0.35, 0, -0.6)],
		[Vector3(-0.7, 3.4, -3.0), Vector3(-0.15, 0, -0.1)],
		[Vector3(0.7, 3.4, -3.0), Vector3(0.15, 0, -0.1)],
		[Vector3(-2.6, 3.0, 0.2), Vector3(-0.3, 0, 0.45)],
		[Vector3(2.6, 3.0, 0.2), Vector3(0.3, 0, 0.45)],
	]
	for sp in spots:
		var top: Vector3 = sp[0]
		var bot: Vector3 = sp[1]
		var length := top.distance_to(bot)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.42
		cm.height = length
		cm.radial_segments = 24
		cm.rings = 1
		cm.cap_top = false
		cm.cap_bottom = false
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		var mid := (top + bot) * 0.5
		var up := (top - bot).normalized()
		var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		var fwd := side.cross(up).normalized()
		mi.transform = Transform3D(Basis(side, up, fwd), mid)
		# the lamp itself, a bright dot at the top of the beam
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.12
		lamp.mesh = sm
		lamp.material_override = neon_mat(Color("dff6ff"), 3.0)
		lamp.position = top
		parent.add_child(lamp)


static func neon_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c * 0.4
	m.roughness = 0.4
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m
