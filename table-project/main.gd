extends Node3D
## TABLE HOCKEY — classic rod hockey on a 3D table.
## You are red, defending the net nearest the camera. Slide your player with the
## mouse (or finger), hold and release to spin him and shoot. First to 5 wins.
## The puck runs on a small custom 2D physics model (boards, posts, nets, the
## figures' skates and stick blades), which keeps it fast, fair and tunnel-free.

const U = preload("res://util.gd")
const Fig = preload("res://figure.gd")
const Table = preload("res://table.gd")

const PUCK_R := 0.016
const PUCK_H := 0.009
const WIN_SCORE := 5
const SUBSTEPS := 6
const FRICTION := 0.55      # per second, exponential
const MAX_SPEED := 3.6
const BOARD_E := 0.72
const SLIDE_SPEED := 1.9    # how fast you can move a figure along its slot
const WIND_MAX := 0.32      # seconds of hold for a full-power shot
const SKATER_H := 0.16
const GOALIE_H := 0.15

enum S { MENU, FACEOFF, PLAY, GOAL, OVER }

var state := S.MENU
var figs: Array = []
var puck_node: Node3D
var puck_p := Vector2.ZERO
var puck_v := Vector2.ZERO
var puck_spin := 0.0
var still_t := 0.0
var last_touch := 0
var score := [0, 0]   # [red, blue]
var state_t := 0.0
var difficulty := 1
var active = null
var holding := false
var hold_t := 0.0
var mouse_pt := Vector2.ZERO
var cam: Camera3D
var zoom := 0.0
var zoom_target := 0.0
var cam_focus := Vector3.ZERO
var ring: MeshInstance3D
var lamp_goal: OmniLight3D
var goal_flash := 0.0
var touches := {}
var pinch_d := 0.0
var demo := false
var view := -1
var sfx := {}
var players: Array = []
var hit_cool := 0.0
var board_cool := 0.0
var debug_shapes := false
var n_shots := 0
var n_nudges := 0
var n_spins := 0
var n_touch := 0
var shot_time := -9.0
var n_saves := 0
var n_blocks := 0

# UI
var l_score: Label
var l_msg: Label
var l_sub: Label
var l_hint: Label
var menu: Control
var over: Control
var l_final: Label
var diff_btns: Array = []


func _ready() -> void:
	randomize()
	_build_world()
	var t := Table.build(self)
	for ln in t["lanes"]:
		_add_figure(ln)
	_build_puck()
	_build_sfx()
	_build_ui()
	var q = JavaScriptBridge.eval("window.location.search", true) if OS.has_feature("web") else ""
	var qs := str(q)
	demo = qs.find("demo") >= 0
	debug_shapes = qs.find("debug") >= 0
	if qs.find("zoom=") >= 0:
		zoom_target = float(qs.get_slice("zoom=", 1).get_slice("&", 0))
	if qs.find("view=") >= 0:
		view = int(qs.get_slice("view=", 1).get_slice("&", 0))
	if debug_shapes:
		_draw_debug_shapes()
	if demo or view >= 0:
		_start_game()
	_place_figures()


# ------------------------------------------------------------------ world ----

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1c1714")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff0dc")
	env.ambient_light_energy = 0.4
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("3b4a66")
	sm.sky_horizon_color = Color("e8e2d6")
	sm.ground_bottom_color = Color("1a1714")
	sm.ground_horizon_color = Color("6a6056")
	sky.sky_material = sm
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-62, 18, 0)
	key.light_energy = 1.1
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 6.0
	add_child(key)
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(0, 2.2, 0.2)
	lamp.rotation_degrees = Vector3(-90, 0, 0)
	lamp.spot_angle = 45
	lamp.spot_range = 4
	lamp.light_energy = 0.9
	lamp.light_color = Color("fff1d6")
	add_child(lamp)
	lamp_goal = OmniLight3D.new()
	lamp_goal.light_color = Color("ff3030")
	lamp_goal.light_energy = 0.0
	lamp_goal.omni_range = 1.5
	add_child(lamp_goal)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("221c18")
	U.mi(U.box(Vector3(8, 0.02, 8)), floor_mat, self, Vector3(0, -0.9, 0))

	cam = Camera3D.new()
	cam.fov = 45
	add_child(cam)

	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.045
	tm.outer_radius = 0.055
	ring.mesh = tm
	ring.material_override = U.unshaded(Color(1.0, 0.82, 0.2, 0.9))
	ring.scale = Vector3(1, 0.15, 1)
	ring.visible = false
	add_child(ring)


func _add_figure(ln: Dictionary) -> void:
	var team: int = ln["team"]
	var red := team == 1
	var kind: String = ln["kind"]
	var node := Fig.make(kind, SKATER_H if kind == "skater" else GOALIE_H, Color("d7263d") if red else Color("1f4fbf"), not red)
	add_child(node)
	var f := {
		"node": node, "team": team, "kind": kind,
		"a": Vector2(ln["a"].x, ln["a"].z), "b": Vector2(ln["b"].x, ln["b"].z),
		"t": 0.5, "home": 0.5, "base": PI if red else 0.0,
		"rot": 0.0, "omega": 0.0, "spin_left": 0.0, "power": 0.0, "wind": 0.0,
		"cool": 0.0, "pos": Vector2.ZERO, "vel": Vector2.ZERO, "think": 0.0,
		"boxes": Fig.shapes(kind)["boxes"],
	}
	# forwards start a little back from centre ice, defence a little up
	if kind == "skater":
		f["home"] = 0.62 if (f["a"] as Vector2).distance_to(Vector2.ZERO) < 0.4 and absf((f["a"] as Vector2).y) < 0.1 else 0.5
	f["t"] = f["home"]
	figs.append(f)


func _build_puck() -> void:
	puck_node = Node3D.new()
	add_child(puck_node)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color("111114")
	pm.roughness = 0.35
	pm.metallic = 0.2
	U.mi(U.cyl(PUCK_R, PUCK_H), pm, puck_node, Vector3(0, PUCK_H / 2, 0))
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color("d7263d")
	U.mi(U.cyl(PUCK_R * 0.35, PUCK_H + 0.001), stripe, puck_node, Vector3(0, PUCK_H / 2, 0))


func _build_sfx() -> void:
	sfx["clack"] = U.tone([], 0.05, "noise", 0.9)
	sfx["shot"] = U.tone([], 0.08, "noise", 1.0)
	sfx["board"] = U.tone([110, 80], 0.12, "sine", 0.9, -40)
	sfx["ping"] = U.tone([2093, 2794], 0.5, "sine", 0.5)
	sfx["horn"] = U.tone([233, 294, 349], 1.4, "saw", 0.4, 0.0, true)
	sfx["whistle"] = U.tone([2600, 2650], 0.35, "sine", 0.35, 0.0, true)
	sfx["spin"] = U.tone([], 0.12, "noise", 0.3)
	for i in 10:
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


# --------------------------------------------------------------------- UI ----

func _lbl(text: String, size: int, color: Color, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = int(size * 0.25)
	ls.outline_color = Color("120d0a")
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _btn(text: String, parent: Node, col: Color = Color("c8202f")) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 64)
	b.add_theme_font_size_override("font_size", 32)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col if st != "hover" else col.lightened(0.15)
		if st == "pressed":
			sb.bg_color = col.darkened(0.2)
		sb.set_corner_radius_all(14)
		sb.set_border_width_all(4)
		sb.border_color = Color("120d0a")
		if st == "focus":
			sb.draw_center = false
			sb.border_color = Color("ffd23f")
		b.add_theme_stylebox_override(st, sb)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var hud := Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	l_score = _lbl("", 46, Color.WHITE, hud)
	l_score.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l_score.offset_left = -300
	l_score.offset_right = 300
	l_score.offset_top = 10
	l_msg = _lbl("", 96, Color("ffd23f"), hud)
	l_msg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l_msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_msg.offset_bottom = -160
	l_sub = _lbl("", 34, Color.WHITE, hud)
	l_sub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_sub.offset_top = -20
	l_sub.offset_bottom = -20
	l_hint = _lbl("Move to slide your player  •  hold & release to spin and shoot  •  wheel / pinch to zoom", 20, Color(1, 1, 1, 0.8), hud)
	l_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	l_hint.offset_left = -600
	l_hint.offset_right = 600
	l_hint.offset_top = -40
	l_hint.offset_bottom = -10

	menu = _overlay(ui)
	var mv := _box(menu)
	var title := _lbl("TABLE HOCKEY", 110, Color.WHITE, mv)
	title.label_settings.outline_color = Color("c8202f")
	title.label_settings.outline_size = 26
	_lbl("You're red. First to %d wins." % WIN_SCORE, 30, Color("ffd23f"), mv)
	_lbl("Move the mouse (or your finger) to slide the player nearest the puck along his slot.\nHold and release to spin him and fire. Longer hold = harder shot.  Wheel or pinch to zoom.", 22, Color.WHITE, mv)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	mv.add_child(row)
	for i in 3:
		var b := _btn(["Easy", "Normal", "Hard"][i], row, Color("3a3f4a"))
		b.custom_minimum_size = Vector2(150, 54)
		b.add_theme_font_size_override("font_size", 26)
		b.pressed.connect(_set_difficulty.bind(i))
		diff_btns.append(b)
	_set_difficulty(1)
	var play_b := _btn("PLAY", mv)
	play_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play_b.pressed.connect(_start_game)

	over = _overlay(ui)
	over.visible = false
	var ov := _box(over)
	l_final = _lbl("", 90, Color.WHITE, ov)
	var again := _btn("PLAY AGAIN", ov)
	again.custom_minimum_size = Vector2(300, 64)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(_start_game)
	var to_menu := _btn("MENU", ov, Color("3a3f4a"))
	to_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	to_menu.pressed.connect(func():
		over.visible = false
		menu.visible = true
		state = S.MENU)


func _overlay(ui: CanvasLayer) -> Control:
	var c := ColorRect.new()
	c.color = Color(0.06, 0.04, 0.03, 0.72)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(c)
	return c


func _box(parent: Control) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	cc.add_child(v)
	return v


func _set_difficulty(i: int) -> void:
	difficulty = i
	for k in diff_btns.size():
		var b: Button = diff_btns[k]
		b.modulate = Color(1, 1, 1, 1) if k == i else Color(1, 1, 1, 0.5)


func msg(text: String, sub: String = "", col: Color = Color("ffd23f")) -> void:
	l_msg.text = text
	l_sub.text = sub
	l_msg.label_settings.font_color = col


# ------------------------------------------------------------- game flow ----

func _start_game() -> void:
	menu.visible = false
	over.visible = false
	score = [0, 0]
	_faceoff()


func _faceoff() -> void:
	state = S.FACEOFF
	state_t = 0.0
	for f in figs:
		f["t"] = f["home"]
		f["rot"] = 0.0
		f["omega"] = 0.0
		f["spin_left"] = 0.0
		f["wind"] = 0.0
	puck_p = Vector2.ZERO
	puck_v = Vector2.ZERO
	active = null
	holding = false
	msg("FACEOFF", "")
	_place_figures()


func _drop_puck() -> void:
	state = S.PLAY
	puck_p = Vector2.ZERO
	var a := randf() * TAU
	puck_v = Vector2(cos(a), sin(a)) * randf_range(0.25, 0.45)
	play("whistle")
	msg("", "")
	if OS.has_feature("web") and str(JavaScriptBridge.eval("window.location.search", true)).find("testgoal") >= 0:
		puck_p = Vector2(0.06, -0.55)
		puck_v = Vector2(0.0, -3.0)


func _goal(scorer: int) -> void:
	state = S.GOAL
	state_t = 0.0
	score[0 if scorer == 1 else 1] += 1
	play("horn")
	goal_flash = 1.6
	lamp_goal.position = Vector3(0, 0.35, Table.GOAL_Z * -scorer)
	if scorer == 1:
		msg("GOAL!", "Red scores  %d – %d" % [score[0], score[1]], Color("ffd23f"))
	else:
		msg("GOAL", "Blue scores  %d – %d" % [score[0], score[1]], Color("8fb5ff"))


# ------------------------------------------------------------------ input ----

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_target = clampf(zoom_target + 0.15, 0.0, 1.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_target = clampf(zoom_target - 0.15, 0.0, 1.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT and touches.size() < 2:
			if mb.pressed:
				holding = true
				hold_t = 0.0
			elif holding:
				holding = false
				_shoot_active()
	elif event is InputEventMagnifyGesture:
		var mg: InputEventMagnifyGesture = event
		zoom_target = clampf(zoom_target + (mg.factor - 1.0) * 1.5, 0.0, 1.0)
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			touches[st.index] = st.position
		else:
			touches.erase(st.index)
		if touches.size() == 2:
			holding = false
			var ks := touches.keys()
			pinch_d = (touches[ks[0]] as Vector2).distance_to(touches[ks[1]])
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		touches[sd.index] = sd.position
		if touches.size() == 2:
			var ks := touches.keys()
			var d := (touches[ks[0]] as Vector2).distance_to(touches[ks[1]])
			if pinch_d > 0:
				zoom_target = clampf(zoom_target + (d - pinch_d) / 400.0, 0.0, 1.0)
			pinch_d = d
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		var k: InputEventKey = event
		match k.keycode:
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				zoom_target = clampf(zoom_target + 0.25, 0.0, 1.0)
			KEY_MINUS, KEY_KP_SUBTRACT:
				zoom_target = clampf(zoom_target - 0.25, 0.0, 1.0)
			KEY_SPACE:
				if state == S.MENU:
					_start_game()


func _mouse_on_table() -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	if absf(d.y) < 0.0001:
		return mouse_pt
	var t := -o.y / d.y
	var p := o + d * t
	return Vector2(p.x, p.z)


# --------------------------------------------------------------- figures ----

func _lane_point(f: Dictionary, t: float) -> Vector2:
	return (f["a"] as Vector2).lerp(f["b"], t)


func _lane_t(f: Dictionary, p: Vector2) -> float:
	var a: Vector2 = f["a"]
	var ab: Vector2 = (f["b"] as Vector2) - a
	return clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)


func _yaw(f: Dictionary) -> float:
	return float(f["base"]) + float(f["rot"])


static func rot2(v: Vector2, phi: float) -> Vector2:
	return Vector2(v.x * cos(phi) + v.y * sin(phi), -v.x * sin(phi) + v.y * cos(phi))


func _blade_world(f: Dictionary) -> Vector2:
	for b in f["boxes"]:
		if b["blade"]:
			return (f["pos"] as Vector2) + rot2(b["c"], _yaw(f))
	return f["pos"]


func _start_spin(f: Dictionary, power: float) -> void:
	if float(f["spin_left"]) > 0.0:
		return
	f["power"] = power
	var wound := -float(f["rot"])
	f["spin_left"] = TAU + maxf(wound, 0.0)
	f["omega"] = 26.0 + power * 12.0
	f["cool"] = 0.45
	f["fired"] = false
	n_spins += 1
	play("spin", 1.0 + power * 0.4, -6.0)


func _shoot_active() -> void:
	if state != S.PLAY or active == null:
		return
	var p := clampf(hold_t / WIND_MAX, 0.0, 1.0)
	_start_spin(active, 0.35 + p * 0.65)


func _choose_active() -> void:
	if holding and active != null:
		return
	if active != null and float(active["spin_left"]) > 0.0:
		return
	var best = null
	var best_d := INF
	for f in figs:
		if int(f["team"]) != 1:
			continue
		var lp := _lane_point(f, _lane_t(f, puck_p))
		var d := lp.distance_to(puck_p)
		if d < best_d:
			best_d = d
			best = f
	if active == null:
		active = best
		return
	var cur_d := _lane_point(active, _lane_t(active, puck_p)).distance_to(puck_p)
	if best != active and best_d < cur_d * 0.7:
		active = best


func _move_toward_t(f: Dictionary, target_t: float, speed: float, dt: float) -> void:
	var length := (f["a"] as Vector2).distance_to(f["b"])
	var t0: float = f["t"]
	f["t"] = move_toward(t0, target_t, speed * dt / maxf(length, 0.01))


func _ai(f: Dictionary, dt: float, human_side: bool) -> void:
	var speeds := [0.75, 1.15, 1.6]
	var reacts := [0.35, 0.2, 0.1]
	var lvl := difficulty if not human_side else 2
	var team: int = f["team"]
	f["think"] = maxf(0.0, float(f["think"]) - dt)
	# aim the blade at where the puck is going to be
	var lead := puck_p + puck_v * (0.12 if lvl > 0 else 0.0)
	var blade_off := _blade_world(f) - (f["pos"] as Vector2)
	var want := _lane_t(f, lead - blade_off * 0.8)
	if f["kind"] == "goalie":
		# goalies read the play with a lag, so quick shots to the corners can beat them
		var rates := [2.5, 4.0, 6.5]
		f["track"] = lerpf(float(f.get("track", 0.0)), puck_p.x * 0.8, 1.0 - exp(-dt * rates[lvl]))
		want = _lane_t(f, Vector2(f["track"], 0))
		_move_toward_t(f, want, [0.55, 0.75, 1.0][lvl], dt)
	else:
		_move_toward_t(f, want, speeds[lvl], dt)
	# shoot once the puck has been inside the stick's sweep for the reaction time
	var reach := 0.0
	for bx in f["boxes"]:
		if bx["blade"]:
			reach = maxf(reach, (bx["c"] as Vector2).length() + (bx["half"] as Vector2).x)
	var dist := (f["pos"] as Vector2).distance_to(puck_p)
	if dist < reach + PUCK_R and state == S.PLAY and float(f["spin_left"]) <= 0.0 and float(f["cool"]) <= 0.0:
		f["think"] = float(f["think"]) + dt * 2.0
		if float(f["think"]) >= reacts[lvl]:
			_start_spin(f, randf_range(0.55, 1.0))
			f["think"] = 0.0
	else:
		f["think"] = maxf(0.0, float(f["think"]))


func _update_figures(dt: float) -> void:
	if state == S.PLAY:
		mouse_pt = _mouse_on_table()
		if not demo:
			_choose_active()
		if holding:
			hold_t += dt
	for f in figs:
		var old: Vector2 = f["pos"]
		var team: int = f["team"]
		f["cool"] = maxf(0.0, float(f["cool"]) - dt)
		if state == S.PLAY:
			if team == -1 or demo:
				_ai(f, dt, team == 1)
			elif f == active:
				_move_toward_t(f, _lane_t(f, mouse_pt - (_blade_world(f) - old) * 0.6), SLIDE_SPEED, dt)
				if holding and float(f["spin_left"]) <= 0.0:
					f["rot"] = -clampf(hold_t / WIND_MAX, 0.0, 1.0) * 1.2
			elif f["kind"] == "goalie":
				_move_toward_t(f, _lane_t(f, Vector2(puck_p.x * 0.8, 0)), 0.9, dt)   # your goalie helps out
		# spin
		var prev_rot: float = f["rot"]
		if float(f["spin_left"]) > 0.0:
			var d := float(f["omega"]) * dt
			f["rot"] = float(f["rot"]) + d
			f["spin_left"] = float(f["spin_left"]) - d
			if float(f["spin_left"]) <= 0.0:
				f["rot"] = 0.0
				f["spin_left"] = 0.0
		elif not (f == active and holding):
			f["rot"] = move_toward(float(f["rot"]), 0.0, dt * 6.0)
		f["omega_now"] = (float(f["rot"]) - prev_rot) / maxf(dt, 1e-5) if float(f["spin_left"]) > 0.0 or absf(float(f["rot"]) - prev_rot) < 1.0 else 0.0
		var p := _lane_point(f, f["t"])
		f["pos"] = p
		f["vel"] = (p - old) / maxf(dt, 1e-5) if old != Vector2.ZERO else Vector2.ZERO
	_place_figures()


func _place_figures() -> void:
	for f in figs:
		var n: Node3D = f["node"]
		var p := _lane_point(f, f["t"])
		f["pos"] = p
		n.position = Vector3(p.x, 0, p.y)
		n.rotation.y = _yaw(f)


# ---------------------------------------------------------- puck physics ----

func _physics_step(dt: float) -> void:
	puck_v *= exp(-FRICTION * dt)
	if puck_v.length() > MAX_SPEED:
		puck_v = puck_v.normalized() * MAX_SPEED
	puck_p += puck_v * dt
	_collide_boards()
	_collide_nets()
	for f in figs:
		_collide_figure(f)
	# goals: puck fully over the goal line between the posts
	if state == S.PLAY:
		for side in [1, -1]:
			var gz: float = Table.GOAL_Z * side
			if absf(puck_p.x) < Table.NET_W / 2 - PUCK_R * 0.4 and side * (puck_p.y - gz) > PUCK_R and side * (puck_p.y - gz) < Table.NET_D:
				_goal(-side)
				return


func _collide_boards() -> void:
	var hw := Table.W / 2 - 0.004
	var hl := Table.L / 2 - 0.004
	var r := Table.CORNER
	var q := Vector2(absf(puck_p.x) - (hw - r), absf(puck_p.y) - (hl - r))
	var sd: float
	var n: Vector2
	if q.x > 0 and q.y > 0:
		sd = q.length() - r
		n = q.normalized()
	elif q.x > q.y:
		sd = q.x - r
		n = Vector2(1, 0)
	else:
		sd = q.y - r
		n = Vector2(0, 1)
	n = Vector2(n.x * signf(puck_p.x if puck_p.x != 0 else 1.0), n.y * signf(puck_p.y if puck_p.y != 0 else 1.0))
	if sd > -PUCK_R:
		puck_p -= n * (sd + PUCK_R)
		var vn := puck_v.dot(n)
		if vn > 0:
			puck_v -= (1.0 + BOARD_E) * vn * n
			if vn > 0.4 and board_cool <= 0.0:
				play("board", randf_range(0.9, 1.1), linear_to_db(clampf(vn / 2.5, 0.2, 1.0)))
				board_cool = 0.06


func _seg(a: Vector2, b: Vector2, e: float, sound: String = "") -> void:
	var ab := b - a
	var t := clampf((puck_p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
	var c := a + ab * t
	var d := puck_p - c
	var dist := d.length()
	if dist < PUCK_R and dist > 1e-6:
		var n := d / dist
		puck_p = c + n * PUCK_R
		var vn := puck_v.dot(n)
		if vn < 0:
			puck_v -= (1.0 + e) * vn * n
			if sound != "" and -vn > 0.3:
				play(sound)


func _collide_nets() -> void:
	var hw := Table.NET_W / 2
	for side in [1.0, -1.0]:
		var gz: float = Table.GOAL_Z * side
		var bz: float = gz + Table.NET_D * side
		# posts ring, the cage takes the energy out
		for sx in [-1.0, 1.0]:
			_seg(Vector2(sx * hw, gz), Vector2(sx * hw, gz), 0.8, "ping")
			_seg(Vector2(sx * hw, gz), Vector2(sx * hw, bz), 0.2)
		_seg(Vector2(-hw, bz), Vector2(hw, bz), 0.1)


func _collide_figure(f: Dictionary) -> void:
	var fp: Vector2 = f["pos"]
	if fp.distance_to(puck_p) > 0.16:
		return
	var yaw := _yaw(f)
	var omega: float = f.get("omega_now", 0.0)
	for b in f["boxes"]:
		var c: Vector2 = fp + rot2(b["c"], yaw)
		var ax := rot2(Vector2(cos(b["ang"]), sin(b["ang"])), yaw)
		var ay := Vector2(-ax.y, ax.x)
		var half: Vector2 = b["half"]
		var d := puck_p - c
		var q := Vector2(d.dot(ax), d.dot(ay))
		var cl := Vector2(clampf(q.x, -half.x, half.x), clampf(q.y, -half.y, half.y))
		var diff := q - cl
		var dist := diff.length()
		var n: Vector2
		var pen: float
		if dist > 1e-6:
			if dist >= PUCK_R:
				continue
			n = (ax * diff.x + ay * diff.y) / dist
			pen = PUCK_R - dist
		else:
			# centre inside the box: push out along the shallowest side
			var ex := half.x - absf(q.x)
			var ey := half.y - absf(q.y)
			if ex < ey:
				n = ax * signf(q.x if q.x != 0 else 1.0)
				pen = ex + PUCK_R
			else:
				n = ay * signf(q.y if q.y != 0 else 1.0)
				pen = ey + PUCK_R
		puck_p += n * pen
		var contact := puck_p - n * PUCK_R
		var off := contact - fp
		var vf: Vector2 = (f["vel"] as Vector2) + omega * Vector2(off.y, -off.x)
		var vrel := puck_v - vf
		var vn := vrel.dot(n)
		if vn < 0:
			var e := 0.5 if b["blade"] else 0.3
			puck_v = vf + vrel - (1.0 + e) * vn * n
			last_touch = f["team"]
			n_touch += 1
			if Time.get_ticks_msec() / 1000.0 - shot_time < 1.0 and float(f["spin_left"]) <= 0.0:
				if f["kind"] == "goalie":
					n_saves += 1
				else:
					n_blocks += 1
				shot_time = -9.0
			if hit_cool <= 0.0:
				play("clack", randf_range(0.9, 1.2), linear_to_db(clampf(-vn / 2.0, 0.25, 1.0)))
				hit_cool = 0.05
		# a real shot: blade swinging through the puck sends it at the net
		if b["blade"] and float(f["spin_left"]) > 0.0 and omega > 8.0 and not f.get("fired", false):
			f["fired"] = true
			var team: int = f["team"]
			# pick the corner the goalie isn't covering
			var gx := 0.0
			for g in figs:
				if g["kind"] == "goalie" and int(g["team"]) != team:
					gx = (g["pos"] as Vector2).x
			var side := -signf(gx) if absf(gx) > 0.02 else (1.0 if randf() < 0.5 else -1.0)
			var target := Vector2(side * (Table.NET_W / 2 - 0.035) + randf_range(-0.03, 0.03), -Table.GOAL_Z * team)
			var dir := (target - puck_p).normalized()
			var speed := lerpf(1.6, 3.3, float(f["power"]))
			var phys := puck_v.normalized() if puck_v.length() > 0.01 else dir
			puck_v = (dir * 0.93 + phys * 0.07).normalized() * speed
			f["spin_left"] = minf(float(f["spin_left"]), 1.2)   # follow through
			play("shot", 1.0 + float(f["power"]) * 0.3)
			n_shots += 1
			shot_time = Time.get_ticks_msec() / 1000.0


# ------------------------------------------------------------------- loop ----

func _physics_process(delta: float) -> void:
	hit_cool = maxf(0.0, hit_cool - delta)
	board_cool = maxf(0.0, board_cool - delta)
	state_t += delta
	match state:
		S.FACEOFF:
			if state_t > (0.4 if demo else 1.3):
				_drop_puck()
		S.GOAL:
			if state_t > 2.0:
				if score[0] >= WIN_SCORE or score[1] >= WIN_SCORE:
					_game_over()
				else:
					_faceoff()
	_update_figures(delta)
	if state == S.PLAY or state == S.GOAL:
		var sdt := delta / SUBSTEPS
		for i in SUBSTEPS:
			_physics_step(sdt)
			if state != S.PLAY and state != S.GOAL:
				break
		# a slow puck that no stick can reach (corners, behind the nets) gets nudged
		# back into play, like tilting a real table
		if state == S.PLAY and puck_v.length() < 0.3 and not _reachable(puck_p):
			still_t += delta
			if still_t > 1.0:
				var to_c := (Vector2(0, puck_p.y * 0.6) - puck_p).normalized()
				if absf(puck_p.y) > Table.GOAL_Z - 0.03:
					# behind or beside a net: slide it out along the end boards first
					var sx := signf(puck_p.x) if absf(puck_p.x) > 0.01 else 1.0
					to_c = Vector2(sx * 0.9, -signf(puck_p.y) * 0.45).normalized()
				puck_v = to_c * randf_range(0.7, 1.0) + Vector2(randf_range(-0.15, 0.15), 0)
				still_t = 0.0
				n_nudges += 1
		elif state == S.PLAY and puck_v.length() < 0.02:
			still_t += delta
			if still_t > 3.0:
				puck_v = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized() * 0.4
				still_t = 0.0
		else:
			still_t = 0.0
	puck_spin += puck_v.length() * delta * 40.0


func _reachable(p: Vector2) -> bool:
	for f in figs:
		var a: Vector2 = f["a"]
		var b: Vector2 = f["b"]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		if (a + ab * t).distance_to(p) < 0.07:
			return true
	return false


func _game_over() -> void:
	state = S.OVER
	var won: bool = score[0] > score[1]
	l_final.text = ("YOU WIN!" if won else "BLUE WINS") + "\n%d – %d" % [score[0], score[1]]
	over.visible = true
	msg("", "")


func _process(delta: float) -> void:
	puck_node.position = Vector3(puck_p.x, 0, puck_p.y)
	puck_node.rotation.y = puck_spin
	# active-player ring
	ring.visible = active != null and state == S.PLAY and not demo
	if ring.visible:
		var ap: Vector2 = active["pos"]
		ring.position = Vector3(ap.x, 0.002, ap.y)
	# camera with zoom: full table -> close follow on the puck
	zoom = lerpf(zoom, zoom_target, 1.0 - exp(-delta * 6.0))
	var puck3 := Vector3(puck_p.x, 0, puck_p.y)
	cam_focus = cam_focus.lerp(puck3, 1.0 - exp(-delta * 4.0))
	var far_pos := Vector3(0, 1.12, 1.78)
	var far_look := Vector3(0, 0, -0.08)
	var near_pos := Vector3(cam_focus.x * 0.8, 0.42, cam_focus.z + 0.62)
	var near_look := cam_focus + Vector3(0, 0.02, -0.08)
	cam.position = far_pos.lerp(near_pos, zoom)
	cam.look_at(far_look.lerp(near_look, zoom))
	if view >= 0:
		_debug_view()
	# goal light
	if goal_flash > 0.0:
		goal_flash -= delta
		lamp_goal.light_energy = 3.0 if fmod(goal_flash, 0.3) > 0.15 else 0.6
	else:
		lamp_goal.light_energy = 0.0
	l_score.text = "RED  %d   –   %d  BLUE" % [score[0], score[1]] if state != S.MENU else ""
	l_hint.visible = state == S.PLAY or state == S.FACEOFF
	if demo and OS.has_feature("web"):
		var inside := absf(puck_p.x) < Table.W / 2 + 0.01 and absf(puck_p.y) < Table.L / 2 + 0.01
		JavaScriptBridge.eval("window.__th={state:%d,red:%d,blue:%d,px:%.3f,pz:%.3f,speed:%.2f,inside:%s,shots:%d,nudges:%d,spins:%d,touch:%d,saves:%d,blocks:%d}" % [state, score[0], score[1], puck_p.x, puck_p.y, puck_v.length(), str(inside), n_shots, n_nudges, n_spins, n_touch, n_saves, n_blocks])


# ------------------------------------------------------------------ debug ----

func _debug_view() -> void:
	match view:
		1:
			cam.position = Vector3(0.45, 0.45, 1.25)
			cam.look_at(Vector3(0.05, 0.0, 0.55))
		2:
			cam.position = Vector3(0.0, 1.6, 0.01)
			cam.look_at(Vector3(0.0, 0.0, 0.0))


func _draw_debug_shapes() -> void:
	# thin boxes showing each figure's collision footprint (follow the figures)
	var mat := U.unshaded(Color(0.1, 1.0, 0.3, 0.8), true)
	var matb := U.unshaded(Color(1.0, 0.2, 0.9, 0.85), true)
	for f in figs:
		var n: Node3D = f["node"]
		for b in f["boxes"]:
			var half: Vector2 = b["half"]
			var m := MeshInstance3D.new()
			m.mesh = U.box(Vector3(half.x * 2, 0.003, half.y * 2))
			m.material_override = matb if b["blade"] else mat
			var c: Vector2 = b["c"]
			m.position = Vector3(c.x, 0.004, c.y)
			m.rotation.y = -float(b["ang"])
			n.add_child(m)
