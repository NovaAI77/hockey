extends Node3D
## SHOOTOUT — arcade hockey. Skate in, aim, wind up, shoot. Beat the goalie as many
## times as you can in 60 seconds. Goals add time; streaks multiply points.

const U = preload("res://util.gd")
const GoalieScript = preload("res://goalie.gd")
const RigScript = preload("res://rig.gd")
const Gear = preload("res://equipment.gd")

const NET_W := 2.2
const NET_H := 1.3
const NET_D := 0.9
const START_Z := 14.0
const POKE_Z := 2.9
const ROUND_TIME := 60.0
const SKATE_SPEED := 7.0
const MAX_WIND := 0.55

enum S { MENU, SKATE, SHOT, RESULT, OVER }

var cam: Camera3D
var player: Node3D
var p_legs: Array = []
var p_stick: Node3D
var p_body: Node3D
var s_model: Node3D
var s_rig = null
var s_scale := 1.0
var s_shaft: MeshInstance3D
var s_blade: MeshInstance3D
var blade_local := Vector3(0.3, 0.03, -0.95)
var s_stick: Node3D
var s_gloves: Array = []
var s_number: Label3D
const PLAYER_NUMBER := "13"
const PLAYER_NAME := ""
const GLOVE_COLOR := Color("1d2b53")
var last_v := Vector3.ZERO
var caught := false
var puck: RigidBody3D
var goalie
var reticle: MeshInstance3D
var power_ring: MeshInstance3D
var power_mat: StandardMaterial3D
var goal_light: OmniLight3D
var goal_lamp_mat: StandardMaterial3D
var net_back: Node3D
var crowd_mat: ShaderMaterial
var confetti: CPUParticles3D
var spray: CPUParticles3D
var post_bodies: Array = []
var sfx := {}
var players: Array = []

var state := S.MENU
var px := 0.0
var pz := START_Z
var deke_off := 0.0
var aim := Vector3(0, 0.6, 0)
var holding := false
var hold_t := 0.0
var swing := 0.0
var deke_used := false
var shot_t := 0.0
var pinged := false
var touched_goalie := false
var resolved := false
var result_t := 0.0
var score := 0
var goals := 0
var shots := 0
var combo := 0
var best_combo := 0
var time_left := ROUND_TIME
var best := 0
var shake := 0.0
var stride := 0.0
var slowmo_until := 0
var light_t := 0.0
var cheer := 0.2
var last_tick := 99
var menu_t := 0.0
var pop_t := 99.0
var pop_dur := 0.0

var demo := false
var closeup := 0
var demo_aim := Vector3.ZERO
var demo_shoot_z := 8.0
var demo_wind := 0.2
var demo_deke := false

# UI
var ui: CanvasLayer
var l_score: Label
var l_time: Label
var l_combo: Label
var l_pop: Label
var l_sub: Label
var l_hint: Label
var menu: Control
var over: Control
var l_final: Label
var l_stats: Label
var l_best: Label
var l_menu_best: Label
var deke_btn: Button
var hud: Control


func _ready() -> void:
	randomize()
	_build_env()
	_build_rink()
	_build_net()
	_build_crowd()
	_build_player()
	_build_puck()
	goalie = GoalieScript.new()
	add_child(goalie)
	_build_fx()
	_build_sfx()
	_build_ui()
	_load_best()
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("window.location.search", true)
		demo = str(q).find("demo") >= 0
		if str(q).find("closeup") >= 0:
			closeup = int(str(q).get_slice("closeup=", 1).get_slice("&", 0))
			menu.visible = false
	if demo:
		_start_round()


# ---------------------------------------------------------------- world ----

func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1b2464")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d6ff")
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = false
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 25, 0)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)

	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 9, 4)
	spot.rotation_degrees = Vector3(-75, 0, 0)
	spot.spot_angle = 32
	spot.spot_range = 20
	spot.light_energy = 2.0
	spot.light_color = Color("fff4dc")
	add_child(spot)

	cam = Camera3D.new()
	cam.fov = 52.0
	cam.position = Vector3(0, 2.2, START_Z + 3.5)
	add_child(cam)
	cam.look_at(Vector3(0, 0.8, 0))


func _build_rink() -> void:
	# ice (physics + visual)
	var ice := U.static_box(self, Vector3(40, 0.2, 60), Vector3(0, -0.1, 8), 0.15, 0.02)
	var ice_mat := StandardMaterial3D.new()
	ice_mat.albedo_color = Color("cfe4fa")
	ice_mat.roughness = 0.15
	ice_mat.metallic = 0.05
	ice_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	U.mi(U.box(Vector3(26, 0.2, 40)), ice_mat, ice, Vector3(0, 0, 0))

	var red := U.unshaded(Color("e63946"))
	var blue := U.unshaded(Color("3a6ff7"))
	var crease := U.unshaded(Color(0.45, 0.7, 1.0, 0.75))
	# goal line, blue line, centre line
	U.mi(U.box(Vector3(26, 0.01, 0.08)), red, self, Vector3(0, 0.006, 0))
	U.mi(U.box(Vector3(26, 0.01, 0.3)), blue, self, Vector3(0, 0.006, 7.5))
	U.mi(U.box(Vector3(26, 0.01, 0.3)), red, self, Vector3(0, 0.006, 17.5))
	# crease (half disc in front of the net)
	U.mi(U.arc_mesh(1.8, 0.0, 0.0, PI), crease, self, Vector3(0, 0.008, 0))
	U.mi(U.arc_mesh(1.83, 1.77, 0.0, PI), red, self, Vector3(0, 0.009, 0))
	# faceoff circles & dots
	for s in [-1, 1]:
		U.mi(U.arc_mesh(2.8, 2.72, 0.0, TAU, 64), red, self, Vector3(s * 6.5, 0.007, 5.5))
		U.mi(U.arc_mesh(0.3, 0.0, 0.0, TAU, 20), red, self, Vector3(s * 6.5, 0.008, 5.5))

	# boards: behind the net and down both sides
	var board_white := U.toon(Color("fafafa"), false)
	var kick := U.toon(Color("ffb703"), false)
	var rail := U.toon(Color("e63946"), false)
	var back := U.static_box(self, Vector3(26, 1.2, 0.3), Vector3(0, 0.6, -4.2), 0.5)
	U.mi(U.box(Vector3(26, 1.2, 0.3)), board_white, back)
	U.mi(U.box(Vector3(26, 0.25, 0.32)), kick, back, Vector3(0, -0.47, 0))
	U.mi(U.box(Vector3(26, 0.08, 0.4)), rail, back, Vector3(0, 0.62, 0))
	for s in [-1, 1]:
		var side := U.static_box(self, Vector3(0.3, 1.2, 40), Vector3(s * 12.5, 0.6, 15.8), 0.5)
		U.mi(U.box(Vector3(0.3, 1.2, 40)), board_white, side)
		U.mi(U.box(Vector3(0.32, 0.25, 40)), kick, side, Vector3(0, -0.47, 0))
		U.mi(U.box(Vector3(0.4, 0.08, 40)), rail, side, Vector3(0, 0.62, 0))
	# ad panels on the back boards
	var ads := [["SNIPE CITY", Color("3a6ff7")], ["TOP CHEESE", Color("e63946")], ["BIG RINK", Color("2a9d8f")], ["ZAMBO", Color("8338ec")]]
	for i in ads.size():
		var x := -9.0 + i * 6.0
		U.mi(U.box(Vector3(4.6, 0.6, 0.02)), U.unshaded(ads[i][1]), self, Vector3(x, 0.72, -4.04))
		var l := Label3D.new()
		l.text = ads[i][0]
		l.font_size = 64
		l.outline_size = 0
		l.modulate = Color.WHITE
		l.pixel_size = 0.0055
		l.position = Vector3(x, 0.72, -4.02)
		add_child(l)
	# glass
	var glass := U.unshaded(Color(0.75, 0.9, 1.0, 0.1))
	U.mi(U.box(Vector3(26, 1.8, 0.04)), glass, self, Vector3(0, 2.1, -4.2))

	# goal light behind the net
	goal_lamp_mat = U.unshaded(Color("5a1010"))
	U.mi(U.cyl(0.18, 0.3), U.toon(Color("333344"), false), self, Vector3(0, 3.15, -4.4))
	U.mi(U.sphere(0.2), goal_lamp_mat, self, Vector3(0, 3.4, -4.4))
	goal_light = OmniLight3D.new()
	goal_light.position = Vector3(0, 3.2, -3.6)
	goal_light.light_color = Color("ff2a2a")
	goal_light.light_energy = 0.0
	goal_light.omni_range = 14.0
	add_child(goal_light)

	# arena lights
	for i in 6:
		var lx := -12.5 + i * 5.0
		U.mi(U.box(Vector3(1.6, 0.18, 0.7)), U.unshaded(Color("fff3c4")), self, Vector3(lx, 9.5, 2.0))


func _build_net() -> void:
	var red := U.toon(Color("e63946"))
	var post_mat := PhysicsMaterial.new()
	post_mat.bounce = 0.85
	post_mat.friction = 0.1
	# posts + crossbar (physics: a ping is a ping)
	for s in [-1, 1]:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.05
		sh.height = NET_H
		cs.shape = sh
		sb.add_child(cs)
		sb.position = Vector3(s * NET_W / 2, NET_H / 2, 0)
		sb.physics_material_override = post_mat
		add_child(sb)
		post_bodies.append(sb)
		U.mi(U.cyl(0.05, NET_H), red, sb)
	var bar := StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bsh := CylinderShape3D.new()
	bsh.radius = 0.05
	bsh.height = NET_W
	bcs.shape = bsh
	bar.add_child(bcs)
	bar.position = Vector3(0, NET_H, 0)
	bar.rotation = Vector3(0, 0, PI / 2)
	bar.physics_material_override = post_mat
	add_child(bar)
	post_bodies.append(bar)
	U.mi(U.cyl(0.05, NET_W), red, bar)
	# base frame
	U.mi(U.box(Vector3(NET_W, 0.04, 0.04)), U.toon(Color("e63946"), false), self, Vector3(0, 0.02, -NET_D))

	# net mesh (soft: absorbs the puck)
	var net_tex := _net_texture()
	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_texture = net_tex
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	net_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	net_mat.uv1_scale = Vector3(6, 4, 1)
	net_back = Node3D.new()
	net_back.position = Vector3(0, 0, -NET_D)
	add_child(net_back)
	U.mi(U.box(Vector3(NET_W, NET_H, 0.01)), net_mat, net_back, Vector3(0, NET_H / 2, 0))
	U.mi(U.box(Vector3(NET_W, 0.01, NET_D)), net_mat, self, Vector3(0, NET_H, -NET_D / 2))
	for s in [-1, 1]:
		U.mi(U.box(Vector3(0.01, NET_H, NET_D)), net_mat, self, Vector3(s * NET_W / 2, NET_H / 2, -NET_D / 2))
	U.static_box(self, Vector3(NET_W, NET_H, 0.06), Vector3(0, NET_H / 2, -NET_D - 0.03), 0.05, 0.9)
	U.static_box(self, Vector3(NET_W, 0.06, NET_D), Vector3(0, NET_H + 0.05, -NET_D / 2), 0.05, 0.9)
	for s in [-1, 1]:
		U.static_box(self, Vector3(0.06, NET_H, NET_D), Vector3(s * (NET_W / 2 + 0.03), NET_H / 2, -NET_D / 2), 0.05, 0.9)

	# goal detector
	var area := Area3D.new()
	var acs := CollisionShape3D.new()
	var ash := BoxShape3D.new()
	ash.size = Vector3(NET_W - 0.1, NET_H - 0.04, NET_D - 0.12)
	acs.shape = ash
	area.add_child(acs)
	area.position = Vector3(0, NET_H / 2, -NET_D / 2 - 0.04)
	area.monitoring = true
	add_child(area)
	area.body_entered.connect(_on_goal_area)


func _net_texture() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for i in 32:
		for w in 2:
			img.set_pixel(i, w, Color(1, 1, 1, 0.85))
			img.set_pixel(w, i, Color(1, 1, 1, 0.85))
	return ImageTexture.create_from_image(img)


func _build_crowd() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;
uniform float cheer = 0.2;
uniform sampler2D fan_tex : filter_linear_mipmap;
varying vec3 col;
varying vec3 skin;
varying float arms;
float h(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	float ph = id * 1.618;
	VERTEX.y += max(0.0, sin(TIME * 11.0 + ph)) * 0.3 * cheer;
	VERTEX.x += sin(TIME * 2.0 + ph) * 0.02;
	col = COLOR.rgb;
	float k = h(id);
	skin = mix(vec3(0.98, 0.82, 0.68), vec3(0.45, 0.3, 0.2), k * k);
	arms = step(0.55, h(id + 7.0)) * step(0.5, cheer + h(id + 3.0) * 0.6);
}
void fragment() {
	vec4 t = texture(fan_tex, UV);
	float body = t.r;
	float head = t.g;
	float arm = t.b * arms;
	float a = max(max(body, head), arm);
	if (a < 0.5) discard;
	vec3 c = col;
	if (head > 0.5) c = skin;
	if (t.a < 0.5) c = vec3(0.07, 0.07, 0.16);
	ALBEDO = c;
}
"""
	crowd_mat = ShaderMaterial.new()
	crowd_mat.shader = sh
	var cols := [Color("e63946"), Color("e63946"), Color("3a6ff7"), Color("ffb703"), Color("fafafa"), Color("2a9d8f"), Color("8338ec"), Color("ff7b00"), Color("1d3557")]
	var xforms := []
	for r in 9:
		var y := 1.7 + r * 0.62
		for i in 52:
			xforms.append(Vector3(-15.0 + i * 0.58 + randf_range(-0.1, 0.1), y, -5.0 - r * 0.8))
		for s in [-1, 1]:
			for i in 34:
				xforms.append(Vector3(s * (13.4 + r * 0.8), y, -3.0 + i * 0.6 + randf_range(-0.1, 0.1)))
	crowd_mat.set_shader_parameter("fan_tex", _fan_texture())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.62, 0.9)
	mm.mesh = quad
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var sc := randf_range(0.85, 1.15)
		var p: Vector3 = xforms[i]
		var yaw := 0.0
		if absf(p.x) > 13.0:
			yaw = -signf(p.x) * PI / 2
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), p))
		var c: Color = cols[randi() % cols.size()]
		mm.set_instance_color(i, c.darkened(randf_range(0.0, 0.25)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	# stands
	var stand := U.toon(Color("1e2147"), false)
	U.mi(U.box(Vector3(34, 0.2, 8.5)), stand, self, Vector3(0, 3.6, -8.2), Vector3(deg_to_rad(38), 0, 0))
	for s in [-1, 1]:
		U.mi(U.box(Vector3(8.5, 0.2, 26)), stand, self, Vector3(s * 16.5, 3.6, 10), Vector3(0, 0, deg_to_rad(-38 * s)))


## Cut-out fan: R = body, G = head, B = raised arms, A = outline mask.
func _fan_texture() -> ImageTexture:
	var w := 64
	var hgt := 96
	var img := Image.create(w, hgt, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	for y in hgt:
		for x in w:
			var fx := float(x) + 0.5
			var fy := float(hgt - y) - 0.5  # up
			var body := 0.0
			var head := 0.0
			var arm := 0.0
			# head circle
			if Vector2(fx - 32, fy - 74).length() < 12.5:
				head = 1.0
			# torso: rounded shoulders
			var bx := absf(fx - 32)
			if fy < 58 and bx < 24 - maxf(0.0, fy - 46) * 0.9:
				body = 1.0
			# raised arms
			for sgn in [-1.0, 1.0]:
				var ax: float = 32 + sgn * 20
				if absf(fx - (ax + sgn * (fy - 50) * 0.25)) < 5 and fy > 46 and fy < 88:
					arm = 1.0
			var inside := maxf(maxf(body, head), arm)
			img.set_pixel(x, y, Color(body, head, arm, 1.0))
			if inside < 0.5:
				img.set_pixel(x, y, Color(0, 0, 0, 1))
	# outline: pixels just outside the shape get a = 0 with all masks set
	var out := img.duplicate()
	for y in range(2, hgt - 2):
		for x in range(2, w - 2):
			var c := img.get_pixel(x, y)
			if maxf(maxf(c.r, c.g), c.b) > 0.5:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
				var n := img.get_pixel(x + d.x, y + d.y)
				if n.r > 0.5 or n.g > 0.5:
					out.set_pixel(x, y, Color(1, 0, 0, 0))
					break
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


func _build_player() -> void:
	player = Node3D.new()
	add_child(player)
	p_body = Node3D.new()
	player.add_child(p_body)
	var jersey := U.toon(Color("3a6ff7"))
	var white := U.toon(Color("fafafa"))
	var dark := U.toon(Color("1f2033"))
	var skin := U.toon(Color("f1c27d"))
	# legs
	for s in [-1, 1]:
		var hip := Node3D.new()
		hip.position = Vector3(s * 0.15, 0.78, 0)
		p_body.add_child(hip)
		U.mi(U.capsule(0.13, 0.6), U.toon(Color("1d3557")), hip, Vector3(0, -0.28, 0))
		U.mi(U.capsule(0.1, 0.45), white, hip, Vector3(0, -0.55, 0))
		U.mi(U.box(Vector3(0.14, 0.1, 0.36)), dark, hip, Vector3(0, -0.76, -0.05))
		U.mi(U.box(Vector3(0.03, 0.04, 0.42)), U.toon(Color("c7d0d9"), false), hip, Vector3(0, -0.83, -0.05))
		p_legs.append(hip)
	U.mi(U.capsule(0.36, 0.95), jersey, p_body, Vector3(0, 1.15, 0))
	U.mi(U.cyl(0.365, 0.1), U.toon(Color.WHITE, false), p_body, Vector3(0, 0.88, 0))
	U.mi(U.cyl(0.365, 0.06), U.toon(Color("ffb703"), false), p_body, Vector3(0, 0.96, 0))
	for s in [-1, 1]:
		U.mi(U.sphere(0.19), jersey, p_body, Vector3(s * 0.36, 1.42, 0))
	var num := Label3D.new()
	num.text = "77"
	num.font_size = 140
	num.outline_size = 28
	num.modulate = Color.WHITE
	num.outline_modulate = Color("1d3557")
	num.pixel_size = 0.0035
	num.position = Vector3(0, 1.2, 0.37)
	p_body.add_child(num)
	U.mi(U.sphere(0.24), U.toon(Color("1d3557")), p_body, Vector3(0, 1.82, 0))
	U.mi(U.sphere(0.2), skin, p_body, Vector3(0, 1.74, -0.04))
	# stick (pivot at the hands)
	p_stick = Node3D.new()
	p_stick.position = Vector3(0.25, 1.05, -0.25)
	p_body.add_child(p_stick)
	U.mi(U.box(Vector3(0.05, 1.35, 0.05)), U.toon(Color("1f2033")), p_stick, Vector3(0.06, -0.62, -0.12), Vector3(-0.2, 0, 0.1))
	U.mi(U.box(Vector3(0.36, 0.08, 0.05)), U.toon(Color("1f2033")), p_stick, Vector3(0.0, -1.27, -0.27))
	for s in [-1, 1]:
		U.mi(U.sphere(0.12), U.toon(Color("e63946")), p_stick, Vector3(0.05 * s, -0.05 - 0.25 * (s + 1), -0.05))
	_setup_shooter_model()


func _setup_shooter_model() -> void:
	if not ResourceLoader.exists("res://models/shooter.glb"):
		return
	var ps: PackedScene = load("res://models/shooter.glb")
	s_model = ps.instantiate()
	s_scale = 1.7 / 1.5
	s_model.scale = Vector3.ONE * s_scale
	s_model.rotation.y = PI
	player.add_child(s_model)
	s_rig = RigScript.new()
	if not s_rig.setup(s_model):
		s_rig = null
		s_model.queue_free()
		return
	p_body.visible = false
	s_stick = Gear.player_stick()
	player.add_child(s_stick)
	# the model has bare hands: hide them and put hockey gloves on
	s_rig.shrink = {"LeftHand": 0.05, "RightHand": 0.05}
	for i in 2:
		var gl := Gear.player_glove(GLOVE_COLOR, Color("c9ced6"))
		gl.scale = Vector3.ONE * 1.1
		player.add_child(gl)
		s_gloves.append(gl)
	# number (and name) on the back of the jersey, kept crisp in-game
	s_number = Label3D.new()
	s_number.text = PLAYER_NUMBER if PLAYER_NAME == "" else PLAYER_NAME + "\n" + PLAYER_NUMBER
	s_number.font_size = 150
	s_number.outline_size = 26
	s_number.modulate = Color("1d2b53")
	s_number.outline_modulate = Color("9aa3ad")
	s_number.pixel_size = 0.002
	s_number.double_sided = false
	s_number.shaded = false
	player.add_child(s_number)


## Shooter model space -> player-local point.
func _from_model(m: Vector3) -> Vector3:
	return Vector3(-m.x, m.y, -m.z) * s_scale


## Player-local point -> shooter model space.
func _to_model(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z) / s_scale


func _pose_shooter(stride_amt: float, wind: float) -> void:
	var ph := sin(stride)
	s_rig.begin()
	# athletic stance: knees bent, chest over the puck, shoulders turned to the stick side
	s_rig.shift("Hips", Vector3(ph * 0.05 * stride_amt, -0.16, 0) / s_scale)
	s_rig.turn("Hips", Vector3(0, 1, 0), -0.12)
	s_rig.turn("Spine02", Vector3(1, 0, 0), 0.58 - wind * 0.1)
	s_rig.turn("Spine02", Vector3(0, 0, 1), 0.1)
	s_rig.turn("Spine02", Vector3(0, 1, 0), -0.22 - wind * 0.3 + swing * 0.55)
	s_rig.turn("Head", Vector3(1, 0, 0), -0.5)
	s_rig.turn("Head", Vector3(0, 1, 0), 0.3 + wind * 0.3)
	for sd in [1.0, -1.0]:
		var side: float = sd
		var L := "Left" if side > 0 else "Right"
		var push := maxf(0.0, side * ph) * stride_amt
		var thigh := Vector3(side * 0.12, -1.0, 0.32).lerp(Vector3(side * 0.6, -1.0, -0.15), push).normalized()
		var shin := Vector3(side * 0.04, -1.0, -0.28).lerp(Vector3(side * 0.75, -0.9, -0.15), push).normalized()
		s_rig.aim(L + "UpLeg", L + "Leg", thigh)
		s_rig.aim(L + "Leg", L + "Foot", shin)
		s_rig.aim(L + "Foot", L + "ToeBase", Vector3(side * 0.3 * push, -0.2, 1.0).normalized())
	# stick: heel carries the puck, winds up behind, swings through on release
	var dangle := sin(stride * 0.5) * 0.08
	# Right-hand shot: blade on the ice out to the right side, top (left) hand at the
	# left hip, bottom (right) hand halfway down the shaft.
	var rest := Vector3(0.7 + dangle, 0.035, -0.62 - absf(dangle) * 0.5)
	# wrist shot: draw the puck back beside the back foot, then sweep and snap through
	var heel := rest.lerp(Vector3(0.8, 0.035, 0.2), wind)
	heel = heel.lerp(Vector3(0.05, 0.55, -1.25), swing)
	var top := Vector3(-0.16, 0.8, -0.12).lerp(Vector3(0.02, 0.88, -0.38), wind).lerp(Vector3(-0.35, 1.0, -0.5), swing)
	var toe := Vector3(-0.15, 0.0, -1.0).lerp(Vector3(-0.05, 0.0, -1.0), wind).lerp(Vector3(-0.3, 0.5, -1.0), swing)
	var up := (top - heel).normalized()
	var sb := Gear.stick_basis(up, toe)
	s_stick.transform = Transform3D(sb, heel)
	var toe_h := Vector3(toe.x, 0, toe.z).normalized()
	blade_local = Vector3(heel.x, 0.035, heel.z) + toe_h * 0.15
	var reach_len := clampf((top - heel).length(), 1.05, 1.33)
	var grip_top := heel + up * reach_len
	var grip_low := heel + up * (reach_len - 0.72)
	s_rig.reach("LeftArm", "LeftForeArm", "LeftHand", _to_model(grip_top), Vector3(1, -1, -0.2))
	s_rig.reach("RightArm", "RightForeArm", "RightHand", _to_model(grip_low), Vector3(-1, -1, -0.2))
	s_rig.apply()
	s_rig.compute()
	# gloves on the wrists, wrapped around the shaft
	var hands := [["LeftHand", "LeftForeArm"], ["RightHand", "RightForeArm"]]
	for i in 2:
		var hp := _from_model(s_rig.pos(hands[i][0]))
		var fa := (hp - _from_model(s_rig.pos(hands[i][1]))).normalized()
		var gy := (fa * 0.6 + up * 0.4).normalized()
		var gz := (Vector3(0, 0, -1) - gy * gy.z).normalized()
		(s_gloves[i] as Node3D).transform = Transform3D(Basis(gy.cross(gz).normalized(), gy, gz).scaled(Vector3.ONE * 1.1), hp - gy * 0.03)
	# number rides on the upper back
	var sp := _from_model(s_rig.pos("Spine01"))
	var nk := _from_model(s_rig.pos("neck"))
	var sy := (nk - sp).normalized()
	var sz := (Vector3(0, 0, 1) - sy * sy.z).normalized()
	s_number.transform = Transform3D(Basis(sy.cross(sz).normalized(), sy, sz), sp.lerp(nk, 0.15) + sz * 0.19)


func _build_puck() -> void:
	puck = RigidBody3D.new()
	puck.mass = 0.17
	puck.continuous_cd = true
	puck.contact_monitor = true
	puck.max_contacts_reported = 4
	puck.linear_damp = 0.15
	puck.angular_damp = 0.5
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.45
	pm.friction = 0.05
	puck.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.06
	sh.height = 0.04
	cs.shape = sh
	puck.add_child(cs)
	U.mi(U.cyl(0.06, 0.04), U.toon(Color("15151c"), true, 0.012), puck)
	puck.axis_lock_angular_x = true
	puck.axis_lock_angular_z = true
	puck.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	puck.freeze = true
	add_child(puck)
	puck.body_entered.connect(_on_puck_hit)

	# aim reticle + power ring on the goal plane
	var ring := TorusMesh.new()
	ring.inner_radius = 0.09
	ring.outer_radius = 0.12
	reticle = U.mi(ring, U.unshaded(Color("ffe14d"), true), self, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	var dot := U.mi(U.sphere(0.025), U.unshaded(Color("ffe14d"), true), reticle)
	dot.position = Vector3.ZERO
	var ring2 := TorusMesh.new()
	ring2.inner_radius = 0.16
	ring2.outer_radius = 0.19
	power_mat = U.unshaded(Color(1, 0.5, 0.1, 0.9), true)
	power_ring = U.mi(ring2, power_mat, reticle)


func _build_fx() -> void:
	confetti = CPUParticles3D.new()
	confetti.emitting = false
	confetti.one_shot = true
	confetti.amount = 160
	confetti.lifetime = 2.2
	confetti.explosiveness = 0.95
	confetti.direction = Vector3(0, 1, 0.4)
	confetti.spread = 55.0
	confetti.initial_velocity_min = 5.0
	confetti.initial_velocity_max = 9.0
	confetti.gravity = Vector3(0, -6, 0)
	confetti.angular_velocity_min = -400
	confetti.angular_velocity_max = 400
	confetti.scale_amount_min = 0.6
	confetti.scale_amount_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color("ffb703"))
	g.set_color(1, Color("e63946"))
	g.add_point(0.33, Color("3a6ff7"))
	g.add_point(0.66, Color("2a9d8f"))
	confetti.color_initial_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.05)
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.vertex_color_use_as_albedo = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = cm
	confetti.mesh = q
	confetti.position = Vector3(0, 1.4, -0.4)
	add_child(confetti)

	spray = CPUParticles3D.new()
	spray.emitting = false
	spray.one_shot = true
	spray.amount = 40
	spray.lifetime = 0.7
	spray.explosiveness = 1.0
	spray.direction = Vector3(0, 1, 0.5)
	spray.spread = 60.0
	spray.initial_velocity_min = 1.5
	spray.initial_velocity_max = 4.0
	spray.gravity = Vector3(0, -9, 0)
	var sq := SphereMesh.new()
	sq.radius = 0.03
	sq.height = 0.06
	sq.material = U.unshaded(Color(1, 1, 1, 0.9))
	spray.mesh = sq
	add_child(spray)


func _build_sfx() -> void:
	sfx["shot"] = U.tone([], 0.12, "noise", 0.9)
	sfx["clap"] = U.tone([120, 90], 0.15, "sine", 0.9, -60)
	sfx["ping"] = U.tone([2093, 2637, 3520], 0.7, "sine", 0.55)
	sfx["save"] = U.tone([90, 70], 0.18, "sine", 1.0, -40)
	sfx["glove"] = U.tone([], 0.08, "noise", 0.7)
	sfx["horn"] = U.tone([233, 294, 349], 1.6, "saw", 0.4, 0.0, true)
	sfx["deke"] = U.tone([300], 0.18, "sine", 0.4, 500)
	sfx["tick"] = U.tone([1200], 0.05, "square", 0.25)
	sfx["poke"] = U.tone([200, 150], 0.2, "square", 0.35, -100)
	sfx["buzzer"] = U.tone([180, 182], 1.0, "saw", 0.45, 0.0, true)
	for i in 8:
		var a := AudioStreamPlayer.new()
		add_child(a)
		players.append(a)


func play(n: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	for a in players:
		var ap: AudioStreamPlayer = a
		if not ap.playing:
			ap.stream = sfx[n]
			ap.pitch_scale = pitch
			ap.volume_db = vol_db
			ap.play()
			return


# ------------------------------------------------------------------- UI ----

func _lbl(text: String, size: int, color: Color, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = int(size * 0.28)
	ls.outline_color = Color("14143a")
	ls.shadow_size = 0
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _btn(text: String, parent: Node) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 76)
	b.add_theme_font_size_override("font_size", 40)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("e63946") if st != "hover" else Color("ff5263")
		if st == "pressed":
			sb.bg_color = Color("b81f2e")
		sb.set_corner_radius_all(40)
		sb.border_color = Color("14143a")
		sb.set_border_width_all(5)
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = 0
		sb.shadow_offset = Vector2(0, 6)
		if st == "focus":
			sb.draw_center = false
			sb.border_color = Color("ffe14d")
		b.add_theme_stylebox_override(st, sb)
	parent.add_child(b)
	return b


func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)

	l_score = _lbl("0", 52, Color.WHITE, hud)
	l_score.position = Vector2(24, 12)
	l_time = _lbl("60", 60, Color("ffe14d"), hud)
	l_time.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_time.offset_left = -120
	l_time.offset_right = 120
	l_time.offset_top = 8
	l_combo = _lbl("", 40, Color("ffb703"), hud)
	l_combo.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	l_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l_combo.offset_left = -300
	l_combo.offset_right = -24
	l_combo.offset_top = 18

	l_pop = _lbl("", 110, Color("ffe14d"), hud)
	l_pop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l_pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_pop.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_pop.offset_bottom = -180
	l_sub = _lbl("", 44, Color.WHITE, hud)
	l_sub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_sub.offset_top = -40
	l_sub.offset_bottom = -40

	l_hint = _lbl("Aim with mouse or finger  •  hold & release to shoot  •  Space / right-click to deke", 22, Color(1, 1, 1, 0.85), hud)
	l_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	l_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_hint.offset_left = -600
	l_hint.offset_right = 600
	l_hint.offset_top = -44
	l_hint.offset_bottom = -12

	deke_btn = _btn("DEKE", hud)
	deke_btn.custom_minimum_size = Vector2(150, 70)
	deke_btn.add_theme_font_size_override("font_size", 30)
	deke_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	deke_btn.offset_left = -180
	deke_btn.offset_top = -150
	deke_btn.offset_right = -24
	deke_btn.offset_bottom = -76
	deke_btn.focus_mode = Control.FOCUS_NONE
	deke_btn.pressed.connect(_deke)

	# menu
	menu = _overlay()
	var mv := _center_box(menu)
	var title := _lbl("SHOOTOUT", 140, Color.WHITE, mv)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.label_settings.outline_color = Color("e63946")
	title.label_settings.outline_size = 34
	var sub := _lbl("Beat the goalie. 60 seconds. Every goal adds time.", 30, Color("ffe14d"), mv)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var how := _lbl("AIM  mouse / drag      SHOOT  hold & release (hold longer = harder, less accurate)\nDEKE  Space / right-click / DEKE button  — fake him out, then shoot the other way", 22, Color.WHITE, mv)
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 16)
	mv.add_child(sp)
	var play_b := _btn("PLAY", mv)
	play_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play_b.pressed.connect(_start_round)
	l_menu_best = _lbl("", 26, Color(1, 1, 1, 0.8), mv)
	l_menu_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# game over
	over = _overlay()
	over.visible = false
	var ov := _center_box(over)
	var go := _lbl("TIME!", 120, Color.WHITE, ov)
	go.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go.label_settings.outline_color = Color("e63946")
	go.label_settings.outline_size = 30
	l_final = _lbl("0", 96, Color("ffe14d"), ov)
	l_final.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_stats = _lbl("", 28, Color.WHITE, ov)
	l_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_best = _lbl("", 30, Color("ffb703"), ov)
	l_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var again := _btn("PLAY AGAIN", ov)
	again.custom_minimum_size = Vector2(340, 76)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(_start_round)
	_show_hud(false)


func _overlay() -> Control:
	var c := ColorRect.new()
	c.color = Color(0.05, 0.07, 0.25, 0.72)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(c)
	return c


func _center_box(parent: Control) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	cc.add_child(v)
	return v


func _show_hud(on: bool) -> void:
	for c in [l_score, l_time, l_combo, l_hint, deke_btn]:
		c.visible = on


func pop(text: String, sub_text: String = "", color: Color = Color("ffe14d"), dur: float = 0.9) -> void:
	l_pop.text = text
	l_pop.label_settings.font_color = color
	l_sub.text = sub_text
	pop_t = 0.0
	pop_dur = dur


func _update_pop(rdelta: float) -> void:
	pop_t += rdelta
	var grow := clampf(pop_t / 0.16, 0.0, 1.0)
	var s := lerpf(0.4, 1.0, 1.0 - pow(1.0 - grow, 3.0)) + sin(grow * PI) * 0.12
	l_pop.pivot_offset = l_pop.size / 2
	l_pop.scale = Vector2(s, s)
	var a := 1.0 - clampf((pop_t - 0.16 - pop_dur) / 0.2, 0.0, 1.0)
	l_pop.modulate.a = a
	l_sub.modulate.a = a


# ------------------------------------------------------------ game flow ----

func _start_round() -> void:
	menu.visible = false
	over.visible = false
	_show_hud(true)
	score = 0
	goals = 0
	shots = 0
	combo = 0
	best_combo = 0
	time_left = ROUND_TIME
	last_tick = 99
	Engine.time_scale = 1.0
	_start_attempt()
	pop("GO!", "", Color.WHITE, 0.4)


func _start_attempt() -> void:
	state = S.SKATE
	pz = START_Z
	px = randf_range(-2.0, 2.0)
	deke_off = 0.0
	holding = false
	hold_t = 0.0
	swing = 0.0
	deke_used = false
	pinged = false
	touched_goalie = false
	resolved = false
	shot_t = 0.0
	caught = false
	puck.freeze = true
	puck.linear_velocity = Vector3.ZERO
	puck.angular_velocity = Vector3.ZERO
	puck.rotation = Vector3.ZERO
	goalie.reset(mini(goals, 14))
	net_back.position.z = -NET_D
	if demo:
		var corners := [Vector3(0.95, 1.15, 0), Vector3(-0.95, 1.15, 0), Vector3(0.9, 0.12, 0), Vector3(-0.9, 0.12, 0), Vector3(0.0, 0.1, 0), Vector3(0.6, 0.7, 0)]
		demo_aim = corners[randi() % corners.size()]
		demo_shoot_z = randf_range(5.5, 9.0)
		demo_wind = randf_range(0.05, 0.4)
		demo_deke = randf() < 0.35


func _shoot() -> void:
	if state != S.SKATE:
		return
	holding = false
	var power := clampf(hold_t / MAX_WIND, 0.0, 1.0)
	var speed := lerpf(20.0, 32.0, power)
	var spread := lerpf(0.05, 0.32, power * power)
	var target := aim + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0).limit_length(1.0) * spread
	var from := puck.global_position
	var d := target - from
	var tt := d.length() / speed
	var v := d / tt + Vector3(0, 4.9 * tt, 0)
	puck.freeze = false
	puck.linear_velocity = v
	puck.angular_velocity = Vector3(0, 40, 0)
	goalie.start_save(from, v)
	state = S.SHOT
	shot_t = 0.0
	shots += 1
	swing = 1.0
	play("shot", 1.0 + power * 0.3)
	play("clap", 1.0 + power * 0.4, -4)
	shake = 0.08 + power * 0.1


func _deke() -> void:
	if state != S.SKATE or deke_used:
		return
	deke_used = true
	var dir := signf(aim.x) if absf(aim.x) > 0.1 else (1.0 if randf() < 0.5 else -1.0)
	goalie.bite(dir)
	deke_off = -dir * 1.1
	play("deke")
	spray.global_position = player.global_position + Vector3(0, 0.05, 0)
	spray.restart()
	pop("DEKE!", "", Color("8fd3ff"), 0.25)


func _on_puck_hit(body: Node) -> void:
	if state != S.SHOT:
		return
	if post_bodies.has(body):
		pinged = true
		play("ping")
		shake = 0.1
	elif goalie.is_part(body):
		if not touched_goalie:
			call_deferred("_save_react", goalie.part_name(body), last_v.length())
		touched_goalie = true


## Each piece of gear handles the puck its own way.
func _save_react(part: String, spd: float) -> void:
	if resolved:
		return
	match part:
		"glove":
			caught = true
			puck.freeze = true
			goalie.glove_closed = 1.0
			play("glove", 0.6, 2.0)
			play("save", 1.2)
			_miss("glove")
		"blocker":
			puck.linear_velocity = Vector3(-0.9, 0.55, 0.45).normalized() * maxf(7.0, spd * 0.45)
			play("save", 1.3)
		"padL", "padR", "stick":
			var side := 1.0 if part == "padL" else (-1.0 if part == "padR" else randf_range(-1.0, 1.0))
			puck.linear_velocity = Vector3(side * 0.6 + randf_range(-0.2, 0.2), 0.06, 1.0).normalized() * maxf(5.0, spd * 0.32)
			play("save", 0.9)
		_:
			puck.linear_velocity = Vector3(randf_range(-0.4, 0.4), 1.4, 1.5)
			play("save", 0.8)
	puck.angular_velocity = Vector3(0, randf_range(-30, 30), 0)


func _damp_puck() -> void:
	puck.linear_velocity *= 0.15


func _physics_process(_delta: float) -> void:
	if caught:
		puck.global_position = goalie.glove_pocket()
	elif not puck.freeze:
		last_v = puck.linear_velocity


func _on_goal_area(body: Node) -> void:
	if body != puck or state != S.SHOT or resolved:
		return
	_goal()


func _goal() -> void:
	resolved = true
	call_deferred("_damp_puck")
	goals += 1
	combo += 1
	best_combo = maxi(best_combo, combo)
	var pts := 100
	var tags := []
	var p := puck.global_position
	if p.y > NET_H * 0.68 and absf(p.x) > NET_W * 0.28:
		pts += 75
		tags.append("TOP CHEESE")
	elif p.y > NET_H * 0.68:
		pts += 40
		tags.append("TOP SHELF")
	if pinged:
		pts += 60
		tags.append("POST & IN")
	if p.y < 0.35 and goalie.bf > 0.5 and absf(p.x - goalie.base_x) < 0.25:
		pts += 60
		tags.append("FIVE HOLE")
	if deke_used:
		pts += 40
		tags.append("DANGLE")
	var mult := mini(combo, 5)
	pts *= mult
	score += pts
	time_left += 2.0
	var sub_text := "+%d" % pts
	if tags.size() > 0:
		sub_text = " · ".join(tags) + "   +%d" % pts
	if mult > 1:
		sub_text += "   x%d" % mult
	pop("GOAL!", sub_text + "   +2s", Color("ffe14d"), 1.0)
	play("horn")
	goalie.beaten()
	light_t = 1.8
	cheer = 1.0
	confetti.restart()
	shake = 0.35
	var tw := create_tween()
	tw.tween_property(net_back, "position:z", -NET_D - 0.25, 0.08)
	tw.tween_property(net_back, "position:z", -NET_D, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	Engine.time_scale = 0.3
	slowmo_until = Time.get_ticks_msec() + 450
	state = S.RESULT
	result_t = 1.2


func _miss(kind: String) -> void:
	resolved = true
	combo = 0
	var txt := {"save": "SAVE!", "glove": "GLOVE SAVE!", "post": "POST!", "wide": "WIDE!", "poke": "POKE CHECK!"}
	var quips := {
		"save": ["Robbed!", "What a stop!", "He read you", "Kicked it out"],
		"glove": ["Snagged!", "Flashed the leather", "In the basket"],
		"post": ["So close!", "Ding!", "Iron!"],
		"wide": ["Hit the net!", "Missed the cage"],
		"poke": ["Shoot sooner!", "Too close!"],
	}
	var q: Array = quips[kind]
	pop(str(txt[kind]), str(q[randi() % q.size()]), Color("ff8fa3") if kind == "save" or kind == "glove" else Color.WHITE, 0.6)
	if kind == "poke":
		goalie.poke()
		play("poke")
	state = S.RESULT
	result_t = 0.85


func _game_over() -> void:
	state = S.OVER
	holding = false
	Engine.time_scale = 1.0
	play("buzzer")
	pop("TIME!", "", Color.WHITE, 0.6)
	var new_best := score > best
	if new_best:
		best = score
		_save_best()
	l_final.text = str(score)
	var pct := 0 if shots == 0 else int(round(100.0 * goals / shots))
	l_stats.text = "%d goals on %d shots (%d%%)   •   best streak %d" % [goals, shots, pct, best_combo]
	l_best.text = "★ NEW BEST ★" if new_best else "Best: %d" % best
	l_menu_best.text = "Best: %d" % best
	get_tree().create_timer(1.0).timeout.connect(func():
		over.visible = true
		_show_hud(false))


func _load_best() -> void:
	if FileAccess.file_exists("user://best.save"):
		var f := FileAccess.open("user://best.save", FileAccess.READ)
		if f:
			best = int(f.get_as_text())
	l_menu_best.text = "Best: %d" % best if best > 0 else ""


func _save_best() -> void:
	var f := FileAccess.open("user://best.save", FileAccess.WRITE)
	if f:
		f.store_string(str(best))


# ---------------------------------------------------------------- input ----

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and state == S.SKATE:
				holding = true
				hold_t = 0.0
			elif not mb.pressed and holding:
				_shoot()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_deke()
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		var k: InputEventKey = event
		if k.keycode == KEY_SPACE or k.keycode == KEY_SHIFT:
			if state == S.MENU or (state == S.OVER and over.visible):
				_start_round()
			else:
				_deke()


func _update_aim(delta: float) -> void:
	var target: Vector3
	if demo:
		target = demo_aim
	else:
		var mp := get_viewport().get_mouse_position()
		var o := cam.project_ray_origin(mp)
		var d := cam.project_ray_normal(mp)
		if absf(d.z) < 0.001:
			return
		var t := -o.z / d.z
		target = o + d * t
	target.x = clampf(target.x, -NET_W / 2 - 0.7, NET_W / 2 + 0.7)
	target.y = clampf(target.y, 0.06, NET_H + 0.5)
	target.z = 0.0
	aim = aim.lerp(target, 1.0 - exp(-delta * 30.0))


# ----------------------------------------------------------------- loop ----

func _process(delta: float) -> void:
	if slowmo_until > 0 and Time.get_ticks_msec() > slowmo_until:
		Engine.time_scale = 1.0
		slowmo_until = 0
	var rdelta := delta / maxf(Engine.time_scale, 0.01)

	match state:
		S.MENU:
			menu_t += rdelta
			goalie.track(Vector3(sin(menu_t * 0.6) * 3.0, 0, 8), Vector3.ZERO, false, delta)
			px = sin(menu_t * 0.6) * 3.0
			pz = 9.0
			_place_player(delta, 0.5)
			cam.position = Vector3(sin(menu_t * 0.2) * 4.0, 2.6, 13.0)
			cam.look_at(Vector3(0, 0.8, 0))
			if closeup > 0:
				_closeup_cam()
			_carry_puck()
		S.SKATE:
			time_left -= delta
			_update_aim(delta)
			_tick_clock()
			if holding:
				hold_t += delta
			if demo:
				_demo_step()
			deke_off = move_toward(deke_off, 0.0, delta * 1.6)
			var tx := clampf(aim.x * 1.2, -3.2, 3.2) + deke_off
			px = move_toward(px, tx, delta * (3.0 + absf(deke_off) * 3.0))
			pz -= SKATE_SPEED * delta
			_place_player(delta, 1.0)
			_carry_puck()
			goalie.track(puck.global_position, aim, holding, delta)
			if time_left <= 0.0:
				time_left = 0.0
				_game_over()
			elif pz <= POKE_Z:
				_miss("poke")
		S.SHOT:
			time_left = maxf(0.0, time_left - delta)
			shot_t += delta
			pz -= SKATE_SPEED * 0.35 * delta
			_place_player(delta, 0.4)
			var pp := puck.global_position
			if not resolved:
				var slow := puck.linear_velocity.length() < 1.2 and shot_t > 0.3
				if shot_t > 1.4 or slow or pp.z > pz + 1.0 or (pp.z < -NET_D - 0.2):
					if touched_goalie:
						_miss("save")
					elif pinged:
						_miss("post")
					else:
						_miss("wide")
		S.RESULT:
			result_t -= rdelta
			if not resolved:
				pass
			_place_player(delta, 0.3)
			if result_t <= 0.0:
				if time_left <= 0.0:
					_game_over()
				else:
					_start_attempt()
		S.OVER:
			menu_t += rdelta
			_place_player(delta, 0.2)

	_update_pop(rdelta)

	# reticle & power
	reticle.visible = state == S.SKATE
	reticle.position = aim + Vector3(0, 0, 0.02)
	var pw := clampf(hold_t / MAX_WIND, 0.0, 1.0) if holding else 0.0
	power_ring.visible = holding
	power_ring.scale = Vector3.ONE * (1.6 - pw * 0.6)
	power_mat.albedo_color = Color(1, 0.85, 0.2).lerp(Color(1, 0.15, 0.1), pw)

	# camera
	if state != S.MENU:
		var cpos := Vector3(px * 0.75 + 0.9, 2.5, pz + 4.0)
		if state == S.RESULT or state == S.SHOT:
			cpos = cam.position.lerp(Vector3(px * 0.6 + 1.6, 2.4, maxf(pz + 3.6, 6.5)), 1.0 - exp(-rdelta * 2.5))
		shake = maxf(0.0, shake - rdelta)
		var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.25
		cam.position = cpos + sh
		cam.look_at(Vector3(px * 0.25, 0.55, 0))

	# HUD
	l_score.text = str(score)
	l_time.text = str(ceili(time_left)) if state != S.MENU else ""
	l_time.label_settings.font_color = Color("ff4d5e") if time_left <= 10.0 else Color("ffe14d")
	l_combo.text = ("STREAK x%d" % mini(combo, 5)) if combo > 1 else ""

	# goal light & crowd
	if light_t > 0.0:
		light_t -= rdelta
		var on := fmod(light_t, 0.3) > 0.15
		goal_light.light_energy = 6.0 if on else 1.5
		goal_lamp_mat.albedo_color = Color("ff2a2a") if on else Color("aa1a1a")
	else:
		goal_light.light_energy = 0.0
		goal_lamp_mat.albedo_color = Color("5a1010")
	cheer = move_toward(cheer, 0.2, rdelta * 0.4)
	crowd_mat.set_shader_parameter("cheer", cheer)

	if demo and OS.has_feature("web"):
		JavaScriptBridge.eval("window.__shootout={state:%d,score:%d,goals:%d,shots:%d,time:%.1f,pop:'%s',pa:%.2f,ps:%.2f,pw:%d,pv:%s}" % [state, score, goals, shots, time_left, l_pop.text, l_pop.modulate.a, l_pop.scale.x, int(l_pop.size.x), str(l_pop.is_visible_in_tree())])


func _closeup_cam() -> void:
	var g: Node3D = goalie
	match closeup:
		1: # goalie front, ready
			cam.position = g.position + Vector3(0.0, 1.0, 3.2)
			cam.look_at(g.position + Vector3(0, 0.7, 0))
		2: # goalie butterfly + glove up
			goalie.saving = true
			goalie.bf_target = 1.0
			goalie.glove_t = Vector3(0.75, 1.05, 0.3)
			goalie.blocker_t = Vector3(-0.6, 0.6, 0.3)
			cam.position = g.position + Vector3(0.6, 1.0, 3.0)
			cam.look_at(g.position + Vector3(0, 0.6, 0))
		3: # shooter side view
			pz = 6.0
			px = 0.0
			cam.position = player.position + Vector3(-2.6, 1.2, -0.6)
			cam.look_at(player.position + Vector3(0, 0.7, -0.4))
		5: # shooter from the in-game camera, carrying the puck
			pz = 6.0
			px = 0.0
			cam.position = player.position + Vector3(0.9, 2.3, 4.0)
			cam.look_at(player.position + Vector3(0, 0.6, -1.0))
		6: # shooter front three-quarter
			pz = 6.0
			px = 0.0
			cam.position = player.position + Vector3(1.8, 1.4, -2.6)
			cam.look_at(player.position + Vector3(0.2, 0.7, 0))
		7: # shooter from straight above-behind
			pz = 6.0
			px = 0.0
			cam.position = player.position + Vector3(0.0, 3.5, 1.5)
			cam.look_at(player.position + Vector3(0.2, 0.0, -0.6))
		4: # shooter winding up, from behind
			pz = 6.0
			px = 0.0
			holding = true
			hold_t = MAX_WIND
			cam.position = player.position + Vector3(1.4, 1.6, 2.4)
			cam.look_at(player.position + Vector3(0, 0.8, -0.5))


func _tick_clock() -> void:
	var s := ceili(time_left)
	if s <= 5 and s < last_tick and s > 0:
		play("tick")
	last_tick = s


func _demo_step() -> void:
	if demo_deke and not deke_used and pz < demo_shoot_z + 2.5:
		_deke()
		demo_aim.x = -demo_aim.x
	if pz < demo_shoot_z + demo_wind * SKATE_SPEED and not holding:
		holding = true
		hold_t = 0.0
	if holding and hold_t >= demo_wind:
		_shoot()


func _place_player(delta: float, stride_amt: float) -> void:
	stride += delta * 9.0 * stride_amt
	player.position = Vector3(px, 0, pz)
	p_body.position.y = absf(sin(stride)) * 0.04 * stride_amt
	p_body.rotation.z = sin(stride) * 0.06 * stride_amt
	p_body.rotation.x = -0.12
	for i in p_legs.size():
		var hip: Node3D = p_legs[i]
		hip.rotation.x = sin(stride + i * PI) * 0.45 * stride_amt
		hip.rotation.z = (0.12 if i == 1 else -0.12) * stride_amt
	# stick: wind-up raises it, release swings through
	var wind := clampf(hold_t / MAX_WIND, 0.0, 1.0) if holding else 0.0
	swing = move_toward(swing, 0.0, delta * 3.0)
	p_stick.rotation = Vector3(wind * 1.1 - swing * 0.9, 0, wind * 0.6)
	if s_rig != null:
		_pose_shooter(stride_amt, wind)


func _carry_puck() -> void:
	if not puck.freeze:
		return
	if s_rig != null:
		puck.global_position = player.global_position + Vector3(blade_local.x, 0.022, blade_local.z)
		return
	var dangle := sin(stride * 0.5) * 0.12
	puck.global_position = player.global_position + Vector3(0.28 + dangle, 0.025, -0.95)
