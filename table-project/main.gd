extends Node3D
## TABLE HOCKEY — classic rod hockey on a 3D table.
## You are red, defending the net nearest the camera. Slide your player with the
## mouse (or finger), hold and release to spin him and shoot. First to 5 wins.
## The puck runs on a small custom 2D physics model (boards, posts, nets, the
## figures' skates and stick blades), which keeps it fast, fair and tunnel-free.

const U = preload("res://util.gd")
const Fig = preload("res://figure.gd")
const Arena = preload("res://arena.gd")
const Table = preload("res://table.gd")

const PUCK_R := 0.016
const PUCK_H := 0.009
const WIN_SCORE := 5
const SUBSTEPS := 6
const FRICTION := 0.4       # per second, exponential
const MAX_SPEED := 5.2
const BOARD_E := 0.72
const GOALIE_SPEED := 0.75   # your goalie, steered by hand (his slot is short)
const SLIDE_SPEED := 2.8    # how fast you can move a figure along its slot
const WIND_MAX := 0.32      # seconds of hold for a full-power shot
const SKATER_H := 0.16
const GOALIE_H := 0.15

enum S { MENU, FACEOFF, PLAY, GOAL, OVER }
enum M { RETRO, SUPER }

var state := S.MENU
var mode := M.SUPER
var carrier = null          # Super: figure holding the puck
var pass_info := {}         # Super: pass in flight {to, cut, team, t}
var mouse_seen := 0.0
var pad_seen := 0.0   # keys / stick used lately: the mouse stops steering until it moves
var last_mouse := Vector2.ZERO
var mode_btns: Array = []
var pass_btn: Button
var shoot_btn: Button
var l_mode: Label
var figs: Array = []
var puck_node: Node3D
var puck_p := Vector2.ZERO
var puck_v := Vector2.ZERO
var puck_spin := 0.0
var trail_mesh: ImmediateMesh
var trail_mats: Array = []
var trail_pts: Array = []      # [position, time] along the puck's recent path
var trail_k := 0.0             # streak strength, eases in and out
var trail_clock := 0.0
const TRAIL_T := 0.13         # seconds of path the streak covers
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
var n_passes := 0
var n_pokes := 0
var shot_lift := false
var shot_clock := 9.0
var sim_time := 0.0
var sim_clock := 0.0
var n_goals_red := 0
var n_cuts := 0

# UI
var l_score: Label
var l_msg: Label
var l_sub: Label
var l_hint: Label
var menu: Control
var controls: Control
var controls_body: VBoxContainer
var auto_goalie := false
var auto_goalie_cb: CheckBox
var trig_down := {}
const DEADZONE := 0.25
const MENU_W := 600.0
const MENU_H := 700.0
const MENU_SCALE := 0.68
var over: Control
var l_final: Label
var diff_btns: Array = []
var play_btn: Button
var again_btn: Button
var start_btn: Button


func _ready() -> void:
	randomize()
	var qs0 := " ".join(OS.get_cmdline_user_args())
	if qs0.find("seed=") >= 0:   # repeatable games, for recording clips
		seed(int(qs0.get_slice("seed=", 1).get_slice(" ", 0)))
	_build_world()
	var t := Table.build(self)
	for ln in t["lanes"]:
		_add_figure(ln)
	_build_puck()
	_load_settings()
	_build_sfx()
	_build_ui()
	_apply_teams()
	var q = JavaScriptBridge.eval("window.location.search", true) if OS.has_feature("web") else ""
	var qs := str(q)
	for arg in OS.get_cmdline_user_args():
		qs += "&" + arg.trim_prefix("--")
	sim_time = float(qs.get_slice("simtime=", 1).get_slice("&", 0)) if qs.find("simtime=") >= 0 else 0.0
	demo = qs.find("demo") >= 0
	debug_shapes = qs.find("debug") >= 0
	beauty = qs.find("beauty") >= 0
	spin_test = qs.find("spintest") >= 0
	qs_streak = qs.find("streaktest") >= 0
	qs_clip = qs.find("clip") >= 0
	if qs_clip:
		l_hint.visible = false
	if qs.find("retro") >= 0:
		_set_mode(M.RETRO)
	elif qs.find("super") >= 0:
		_set_mode(M.SUPER)
	if qs.find("zoom=") >= 0:
		zoom_target = float(qs.get_slice("zoom=", 1).get_slice("&", 0))
	if qs.find("view=") >= 0:
		view = int(qs.get_slice("view=", 1).get_slice("&", 0))
	if debug_shapes:
		_draw_debug_shapes()
	if qs.find("showcontrols") >= 0:   # test hook: open on the controls page
		_show_controls()
		_music(true)
	elif qs.find("showover") >= 0:   # test hook: open straight onto the after-game bar
		_start_game()
		score = [3, 5]
		game_time = 251.0
		_game_over()
	elif demo or view >= 0:
		_start_game()
	elif not OS.has_feature("web") and sim_time <= 0.0 and qs.find("nointro") < 0 and ResourceLoader.exists("res://intro/intro.ogv"):
		_play_intro()
	else:
		_music(true)
	_place_figures()


# ------------------------------------------------------------------ world ----

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("04060d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a8c4ff")
	env.ambient_light_energy = 0.32
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("0b1430")
	sm.sky_horizon_color = Color("3a6f9e")
	sm.ground_bottom_color = Color("05070d")
	sm.ground_horizon_color = Color("1c3350")
	sky.sky_material = sm
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.85
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	if not OS.has_feature("web"):
		# Desktop (Forward+): reflections on the ice and tin, contact shadows, glow.
		env.ssr_enabled = true
		env.ssr_max_steps = 64
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 0.05
		env.ssao_enabled = true
		env.ssao_radius = 0.12
		env.ssao_intensity = 1.6
		env.ssao_power = 1.4
		env.ssil_enabled = true
		env.ssil_radius = 0.25
		env.glow_enabled = true
		env.glow_intensity = 0.45
		env.glow_bloom = 0.0
		env.glow_hdr_threshold = 1.15
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.tonemap_exposure = 0.95
		get_viewport().msaa_3d = Viewport.MSAA_4X
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-62, 18, 0)
	key.light_energy = 1.0
	key.light_color = Color("e6f0ff")
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 6.0
	add_child(key)
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(0, 2.2, 0.2)
	lamp.rotation_degrees = Vector3(-90, 0, 0)
	lamp.spot_angle = 45
	lamp.spot_range = 4
	lamp.light_energy = 1.1
	lamp.light_color = Color("eef8ff")
	if not OS.has_feature("web"):
		lamp.shadow_enabled = true
		lamp.light_size = 0.3
		key.light_angular_distance = 1.5
		key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(lamp)
	lamp_goal = OmniLight3D.new()
	lamp_goal.light_color = Color("ff3030")
	lamp_goal.light_energy = 0.0
	lamp_goal.omni_range = 1.5
	add_child(lamp_goal)
	# cyan fill from the neon, so the tin figures pick up the arena colour
	for sx in [-1.0, 1.0]:
		var fill := OmniLight3D.new()
		fill.light_color = Color("3ad8ff")
		fill.light_energy = 0.5
		fill.omni_range = 1.6
		fill.position = Vector3(sx * 0.95, 0.35, 0.0)
		add_child(fill)
	Arena.build(self)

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
	var node := Fig.make(kind, SKATER_H if kind == "skater" else GOALIE_H, Color("d7263d"), false)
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
	f["swish"] = _make_swish(f)
	f["swish_a"] = 0.0
	f["spin_total"] = 0.0
	figs.append(f)


var spin_test := false
var qs_streak := false
var qs_clip := false   # recording: hide the controls hint
const SWISH_SWEEP := 2.8   # radians of arc the trail can cover

# A flat fan of colour that trails the stick blade while a figure spins.
func _make_swish(f: Dictionary) -> MeshInstance3D:
	var c := Vector2(0, -0.08)
	for b in f["boxes"]:
		if b["blade"]:
			c = b["c"]
	var r := c.length()
	var dir := c / maxf(r, 1e-4)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
	var r_in := r * 0.3
	var r_out := r * 1.25
	for i in n:
		var s0 := SWISH_SWEEP * i / n
		var s1 := SWISH_SWEEP * (i + 1) / n
		var a0 := rot2(dir, -s0)
		var a1 := rot2(dir, -s1)
		var q := [Vector3(a0.x * r_in, 0, a0.y * r_in), Vector3(a0.x * r_out, 0, a0.y * r_out),
			Vector3(a1.x * r_out, 0, a1.y * r_out), Vector3(a1.x * r_in, 0, a1.y * r_in)]
		var uv := [Vector2(float(i) / n, 0), Vector2(float(i) / n, 1), Vector2(float(i + 1) / n, 1), Vector2(float(i + 1) / n, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[k])
			st.add_vertex(q[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform vec4 col : source_color = vec4(1.0);
uniform float amount = 0.0;
uniform float len = 1.0;
void fragment() {
	float u = UV.x / max(len, 0.001);
	if (u > 1.0) discard;
	float head = pow(1.0 - u, 1.1);
	float rim = smoothstep(0.0, 0.55, UV.y) * (1.0 - smoothstep(0.82, 1.0, UV.y));
	float edge = smoothstep(0.7, 0.92, UV.y) * (1.0 - smoothstep(0.92, 1.0, UV.y));
	float inner = smoothstep(0.0, 0.4, UV.y) * (1.0 - smoothstep(0.93, 1.0, UV.y));
	ALBEDO = mix(col.rgb, vec3(1.0), edge * 0.7);
	ALPHA = clamp(amount * head * inner * (0.75 + edge * 0.5) * 1.3, 0.0, 0.95);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.position = Vector3(0, 0.014, 0)
	mi.visible = false
	(f["node"] as Node3D).add_child(mi)
	return mi


func _update_swish(f: Dictionary, dt: float) -> void:
	var mi: MeshInstance3D = f["swish"]
	var spinning := float(f["spin_left"]) > 0.0
	var a: float = f["swish_a"]
	a = move_toward(a, 1.0 if spinning else 0.0, dt * (14.0 if spinning else 5.0))
	f["swish_a"] = a
	mi.visible = a > 0.01
	if mi.visible:
		var done := float(f["spin_total"]) - float(f["spin_left"]) if spinning else SWISH_SWEEP
		var m: ShaderMaterial = mi.material_override
		m.set_shader_parameter("amount", a)
		m.set_shader_parameter("len", clampf(done / SWISH_SWEEP, 0.05, 1.0))


func _build_puck() -> void:
	puck_node = Node3D.new()
	add_child(puck_node)
	_build_trail()
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color("111114")
	pm.roughness = 0.35
	pm.metallic = 0.2
	U.mi(U.cyl(PUCK_R, PUCK_H), pm, puck_node, Vector3(0, PUCK_H / 2, 0))
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color("d7263d")
	U.mi(U.cyl(PUCK_R * 0.35, PUCK_H + 0.001), stripe, puck_node, Vector3(0, PUCK_H / 2, 0))


const TEAMS := [   # city code, colour, lettering
	["DET", "d7263d", "ffffff"], ["TOR", "1f4fbf", "ffffff"], ["DAL", "1d8a4e", "ffffff"], ["PIT", "f2b400", "111111"],
	["PHI", "f25a13", "ffffff"], ["LA", "6b3fa0", "ffffff"], ["NYR", "1d2b53", "ffffff"], ["BOS", "1e1e1e", "f2b400"],
	["SJ", "0e8c8c", "ffffff"], ["QUE", "eeeeee", "1d2b53"],
]
const Badge = preload("res://badge.gd")
const VOICES := ["voice_nicehands", "voice_skateyahoser", "voice_hands", "voice_heyref"]
const SOUND_NAMES := ["ambiance", "voice_nicehands", "voice_skateyahoser", "voice_hands", "voice_heyref", "horn", "cheer", "crowd_loop", "menu_music", "hit", "board", "ping", "whistle", "buzzer", "spin", "drop", "click"]

var team_idx := 0
var ui_layer: CanvasLayer
var beauty := false
var opp_idx := 1
var music_vol := 0.7
var sfx_vol := 0.9
var music_player: AudioStreamPlayer
var voice_player: AudioStreamPlayer
var next_voice := 10.0
var last_voice := ""
var crowd_base := -2.0
var crowd_player: AudioStreamPlayer
var badges: Array = []          # [badge, team] pairs: every badge on screen follows its team
var menu_glows: Array = []
var pill_btns: Array = []       # [button, kind, index]
var team_btns: Array = []       # buttons painted in your team's colour
var sound_box: Control
var over_stripe: TextureRect
var l_result: Label
var sb_scores: Array = []
var l_clock: Label
var game_time := 0.0
var font_title: Font
var font_ui: Font
var font_ui_bold: Font


func _build_sfx() -> void:
	# buses: Music and SFX, each with its own volume slider
	# your files in res://audio/<name>.ogg / .mp3 / .wav (placeholders ship with the game)
	for n in SOUND_NAMES:
		for ext in ["ogg", "mp3", "wav"]:
			var path := "res://audio/%s.%s" % [n, ext]
			if ResourceLoader.exists(path):
				sfx[n] = load(path)
				break
	for loop_name in ["ambiance", "crowd_loop", "menu_music"]:
		if sfx.has(loop_name):
			var st = sfx[loop_name]
			if st is AudioStreamOggVorbis or st is AudioStreamMP3:
				st.loop = true
			elif st is AudioStreamWAV:
				(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
				(st as AudioStreamWAV).loop_end = int((st as AudioStreamWAV).get_length() * (st as AudioStreamWAV).mix_rate)
	music_player = AudioStreamPlayer.new()
	music_player.bus = "Master"
	add_child(music_player)
	crowd_player = AudioStreamPlayer.new()
	crowd_player.bus = "Master"
	crowd_player.volume_db = -10.0
	add_child(crowd_player)
	voice_player = AudioStreamPlayer.new()
	voice_player.bus = "Master"
	add_child(voice_player)
	for i in 12:
		var a := AudioStreamPlayer.new()
		a.bus = "Master"
		add_child(a)
		players.append(a)


const ALIASES := {"clack": "hit", "shot": "hit"}

func play(n: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	var key: String = ALIASES.get(n, n)
	if not sfx.has(key):
		return
	if n == "shot":
		vol_db += 4.0
	for a in players:
		var ap: AudioStreamPlayer = a
		if not ap.playing:
			ap.stream = sfx[key]
			ap.pitch_scale = pitch
			ap.volume_db = _vdb(vol_db, sfx_vol)
			ap.play()
			return


func _music(on: bool) -> void:
	if on and sfx.has("menu_music"):
		if music_player.stream != sfx["menu_music"] or not music_player.playing:
			music_player.stream = sfx["menu_music"]
			music_player.play()
	else:
		music_player.stop()


func _crowd(on: bool) -> void:
	var bed := "ambiance" if sfx.has("ambiance") else "crowd_loop"
	if on and sfx.has(bed):
		if not crowd_player.playing:
			crowd_player.stream = sfx[bed]
			crowd_base = -2.0 if bed == "ambiance" else -10.0
			crowd_player.volume_db = _vdb(crowd_base, sfx_vol)
			crowd_player.play()
		next_voice = randf_range(6.0, 12.0)
	elif not on:
		crowd_player.stop()


func _voices(dt: float) -> void:
	if state != S.PLAY or demo:
		return
	next_voice -= dt
	if next_voice > 0.0:
		return
	var pool := []
	for v in VOICES:
		if sfx.has(v) and v != last_voice:
			pool.append(v)
	if pool.is_empty():
		return
	last_voice = pool[randi() % pool.size()]
	voice_player.stream = sfx[last_voice]
	voice_player.pitch_scale = randf_range(0.97, 1.03)
	voice_player.play()
	next_voice = randf_range(9.0, 20.0)


func _vdb(base: float, vol: float) -> float:
	return base + linear_to_db(maxf(vol, 0.0001))


func _apply_volumes() -> void:
	if music_player:
		music_player.volume_db = _vdb(0.0, music_vol)
	if crowd_player:
		crowd_player.volume_db = _vdb(crowd_base, sfx_vol)
	if voice_player:
		voice_player.volume_db = _vdb(0.0, sfx_vol)


func _team_color(team: int) -> Color:
	return Color(TEAMS[team_idx if team == 1 else opp_idx][1])


func _team_ink(team: int) -> Color:
	return Color(TEAMS[team_idx if team == 1 else opp_idx][2])


func _team_name(team: int) -> String:
	return TEAMS[team_idx if team == 1 else opp_idx][0]


func _apply_teams() -> void:
	for f in figs:
		var c := _team_color(int(f["team"]))
		if f.has("swish"):
			((f["swish"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("col", c)
		for mi in (f["node"] as Node).find_children("*", "MeshInstance3D", true, false):
			if mi == f.get("swish"):
				continue
			var m := (mi as MeshInstance3D).material_override as ShaderMaterial
			if m:
				m.set_shader_parameter("team", c)
				m.set_shader_parameter("swap", 0.0 if c == Color(TEAMS[0][1]) else 1.0)
	for pair in badges:
		var t: int = pair[1]
		(pair[0] as Control).call("set_team", _team_name(t), _team_color(t), _team_ink(t))
	for k in menu_glows.size():
		(menu_glows[k] as CanvasItem).modulate = Color(_team_color(1 if k == 0 else -1), 0.45)
	if over_stripe:
		var g := (over_stripe.texture as GradientTexture2D).gradient
		g.colors = PackedColorArray([_team_color(1), _team_color(1), _team_color(-1), _team_color(-1)])
	_restyle_buttons()


func _cycle_team(which: int, d: int) -> void:
	var i: int = team_idx if which == 0 else opp_idx
	var other: int = opp_idx if which == 0 else team_idx
	i = (i + d + TEAMS.size()) % TEAMS.size()
	if i == other:
		i = (i + d + TEAMS.size()) % TEAMS.size()
	_pick_team(which, i)


func _pick_team(which: int, i: int) -> void:
	if which == 0:
		team_idx = i
		if opp_idx == i:
			opp_idx = (i + 1) % TEAMS.size()
	else:
		opp_idx = i
		if team_idx == i:
			team_idx = (i + 1) % TEAMS.size()
	play("click", 1.2)
	_apply_teams()
	_save_settings()


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		team_idx = int(cf.get_value("game", "team", 0))
		opp_idx = int(cf.get_value("game", "opp", 1))
		mode = int(cf.get_value("game", "mode", M.SUPER))
		difficulty = int(cf.get_value("game", "difficulty", 1))
		music_vol = float(cf.get_value("sound", "music", 0.7))
		sfx_vol = float(cf.get_value("sound", "sfx", 0.9))
		auto_goalie = bool(cf.get_value("game", "auto_goalie", DisplayServer.is_touchscreen_available()))
	else:
		auto_goalie = DisplayServer.is_touchscreen_available()   # phones: nothing to steer the goalie with


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "team", team_idx)
	cf.set_value("game", "opp", opp_idx)
	cf.set_value("game", "mode", mode)
	cf.set_value("game", "difficulty", difficulty)
	cf.set_value("sound", "music", music_vol)
	cf.set_value("sound", "sfx", sfx_vol)
	cf.set_value("game", "auto_goalie", auto_goalie)
	cf.save("user://settings.cfg")


# --------------------------------------------------------------------- UI ----

func _lbl(text: String, size: int, color: Color, parent: Node, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font = font if font else font_ui_bold
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = int(size * 0.22)
	ls.outline_color = Color("08122a")
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _style(col: Color, radius: int = 12, border: int = 3, bcol: Color = Color("08122a")) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = bcol
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _btn(text: String, parent: Node, col: Color = Color("c8202f"), size: int = 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(180, 54)
	b.add_theme_font_override("font", font_title)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _style(col))
	b.add_theme_stylebox_override("hover", _style(col.lightened(0.15)))
	b.add_theme_stylebox_override("pressed", _style(col.darkened(0.2)))
	b.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), 12, 3, Color("ffd23f")))
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func(): play("click"))
	if parent:
		parent.add_child(b)
	return b


func _section(parent: Node, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	parent.add_child(v)
	var l := _lbl(title, 17, Color("7fb2e5"), v, font_ui_bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.label_settings.outline_size = 0
	return v


func _row(parent: Node, sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h


func _slider(parent: Node, label: String, value: float, cb: Callable) -> void:
	var h := _row(parent, 12)
	var l := _lbl(label, 20, Color.WHITE, h, font_ui_bold)
	l.custom_minimum_size = Vector2(90, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.label_settings.outline_size = 0
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size = Vector2(300, 28)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.add_theme_stylebox_override("slider", _style(Color("0f1a33"), 6, 1))
	sl.add_theme_stylebox_override("grabber_area", _style(Color("2ec8ff"), 6, 1))
	sl.add_theme_stylebox_override("grabber_area_highlight", _style(Color("ffd23f"), 6, 1))
	var fsb := _style(Color(1, 0.82, 0.25, 0.12), 8, 3, Color("ffd23f"))
	fsb.expand_margin_left = 6
	fsb.expand_margin_right = 6
	fsb.expand_margin_top = 4
	fsb.expand_margin_bottom = 4
	sl.add_theme_stylebox_override("focus", fsb)
	sl.focus_mode = Control.FOCUS_ALL
	sl.value_changed.connect(cb)
	h.add_child(sl)


func _build_ui() -> void:
	font_title = load("res://fonts/bungee.woff2")
	font_ui = load("res://fonts/barlow600.woff2")
	font_ui_bold = load("res://fonts/barlow800.woff2")
	var ui := CanvasLayer.new()
	ui_layer = ui
	add_child(ui)
	var hud := Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	l_score = _lbl("", 1, Color.WHITE, hud, font_title)
	l_score.visible = false
	l_msg = _lbl("", 96, Color("ffd23f"), hud, font_title)
	l_msg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l_msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_msg.offset_bottom = -160
	l_sub = _lbl("", 34, Color.WHITE, hud)
	l_sub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l_sub.offset_top = -20
	l_sub.offset_bottom = -20
	l_hint = _lbl("", 20, Color(1, 1, 1, 0.85), hud)
	l_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	l_hint.offset_left = -600
	l_hint.offset_right = 600
	l_hint.offset_top = -40
	l_hint.offset_bottom = -10

	pass_btn = _btn("PASS", hud, Color("1688d6"), 24)
	pass_btn.custom_minimum_size = Vector2(140, 66)
	pass_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pass_btn.offset_left = -320
	pass_btn.offset_right = -175
	pass_btn.offset_top = -130
	pass_btn.offset_bottom = -58
	pass_btn.pressed.connect(func(): _human_pass())
	shoot_btn = _btn("SHOOT", hud, Color("f2561d"), 24)
	shoot_btn.custom_minimum_size = Vector2(140, 66)
	shoot_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	shoot_btn.offset_left = -165
	shoot_btn.offset_right = -20
	shoot_btn.offset_top = -130
	shoot_btn.offset_bottom = -58
	shoot_btn.pressed.connect(func(): _human_shoot())

	_build_scoreboard(hud)

	# ---- main menu: the faceoff card, centred, the table turning slowly behind it
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(menu)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.07, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	menu.add_child(shade)
	for k in 2:   # your colour glowing from the left, theirs from the right
		var glow := TextureRect.new()
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		gt.gradient = gr
		gt.width = 256
		gt.height = 256
		glow.texture = gt
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if k == 0:
			glow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
			glow.offset_left = -520
			glow.offset_right = 520
		else:
			glow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
			glow.offset_left = -520
			glow.offset_right = 520
		glow.offset_top = -480
		glow.offset_bottom = 480
		menu.add_child(glow)
		menu_glows.append(glow)
	var cc0 := CenterContainer.new()
	cc0.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc0.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(cc0)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 16)
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	cc0.add_child(mv)
	var title := TextureRect.new()
	title.texture = load("res://art/title_wide.png")
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.custom_minimum_size = Vector2(440, 60)
	mv.add_child(title)
	_matchup(mv, 148, false)
	# mode and difficulty in one bar of pills
	var bar := PanelContainer.new()
	var bsb := _style(Color(0.016, 0.03, 0.08, 0.8), 14, 0)
	bsb.set_content_margin_all(6)
	bar.add_theme_stylebox_override("panel", bsb)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mv.add_child(bar)
	var prow := _row(bar, 6)
	for i in 2:
		var b := _btn(["RETRO", "SUPER"][i], prow, Color("1c2a4a"), 15)
		b.custom_minimum_size = Vector2(104, 44)
		b.pressed.connect(_set_mode.bind(i))
		pill_btns.append([b, "mode", i])
		mode_btns.append(b)
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.15)
	sep.custom_minimum_size = Vector2(2, 30)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prow.add_child(sep)
	for i in 3:
		var b := _btn(["EASY", "NORMAL", "HARD"][i], prow, Color("1c2a4a"), 15)
		b.custom_minimum_size = Vector2(104, 44)
		b.pressed.connect(_set_difficulty.bind(i))
		pill_btns.append([b, "diff", i])
		diff_btns.append(b)
	var play_b := _btn("PLAY", mv, Color("f2561d"), 32)
	play_btn = play_b
	play_b.custom_minimum_size = Vector2(360, 66)
	play_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play_b.pressed.connect(_show_controls)
	team_btns.append(play_b)
	# small links under PLAY
	var links := _row(mv, 10)
	links.alignment = BoxContainer.ALIGNMENT_CENTER
	var snd_b := _link_btn("SOUND", links)
	snd_b.pressed.connect(func() -> void: sound_box.visible = not sound_box.visible)
	var ctl_b := _link_btn("CONTROLS", links)
	ctl_b.pressed.connect(_show_controls)
	if not OS.has_feature("web"):
		var quit_b := _link_btn("QUIT", links)
		quit_b.pressed.connect(func() -> void: get_tree().quit())
	sound_box = PanelContainer.new()
	var ssb := _style(Color(0.016, 0.03, 0.08, 0.88), 12, 2, Color("2a3a5e"))
	ssb.set_content_margin_all(12)
	sound_box.add_theme_stylebox_override("panel", ssb)
	sound_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sound_box.visible = false
	mv.add_child(sound_box)
	var sv := VBoxContainer.new()
	sound_box.add_child(sv)
	_slider(sv, "Music", music_vol, func(v):
		music_vol = v
		_apply_volumes()
		_save_settings())
	_slider(sv, "Effects", sfx_vol, func(v):
		sfx_vol = v
		_apply_volumes()
		_save_settings())

	_set_difficulty(difficulty)
	_set_mode(mode)
	_apply_volumes()

	_build_controls(ui)

	# ---- after a game: a slim matchup bar along the bottom, the table still in view
	over = Control.new()
	over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.visible = false
	ui.add_child(over)
	var obar := Panel.new()
	obar.add_theme_stylebox_override("panel", _style(Color(0.016, 0.03, 0.08, 0.9), 0, 0))
	obar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	obar.offset_top = -176
	obar.mouse_filter = Control.MOUSE_FILTER_STOP
	over.add_child(obar)
	over_stripe = TextureRect.new()
	var st := GradientTexture2D.new()
	var sg := Gradient.new()
	sg.offsets = PackedFloat32Array([0.0, 0.45, 0.55, 1.0])
	sg.colors = PackedColorArray([Color.RED, Color.RED, Color.BLUE, Color.BLUE])
	st.gradient = sg
	st.width = 256
	st.height = 4
	over_stripe.texture = st
	over_stripe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	over_stripe.stretch_mode = TextureRect.STRETCH_SCALE
	over_stripe.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	over_stripe.offset_bottom = 4
	obar.add_child(over_stripe)
	var om := MarginContainer.new()
	om.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		om.add_theme_constant_override("margin_" + side, 36)
	obar.add_child(om)
	var orow := _row(om, 30)
	orow.alignment = BoxContainer.ALIGNMENT_CENTER
	var rv := VBoxContainer.new()
	rv.custom_minimum_size = Vector2(240, 0)
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	orow.add_child(rv)
	l_result = _lbl("", 34, Color.WHITE, rv, font_title)
	l_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l_final = _lbl("", 22, Color("cfe6ff"), rv, font_ui_bold)
	l_final.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l_final.label_settings.outline_size = 0
	var mid := HBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	orow.add_child(mid)
	_matchup(mid, 100, true)
	var rb := VBoxContainer.new()
	rb.add_theme_constant_override("separation", 10)
	rb.alignment = BoxContainer.ALIGNMENT_CENTER
	orow.add_child(rb)
	var again := _btn("PLAY AGAIN", rb, Color("f2561d"), 24)
	again_btn = again
	again.custom_minimum_size = Vector2(240, 60)
	again.pressed.connect(_start_game)
	team_btns.append(again)
	var to_menu := _btn("MENU", rb, Color("1c2a4a"), 18)
	to_menu.custom_minimum_size = Vector2(240, 44)
	to_menu.pressed.connect(_to_menu)
	_apply_teams()

# two badges with arrows either side of VS; `small` is the after-game bar's version
func _matchup(parent: Node, size: int, small: bool) -> void:
	var row := _row(parent, 18 if small else 26)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for k in 2:
		var team := 1 if k == 0 else -1
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var holder := HBoxContainer.new()
		holder.add_theme_constant_override("separation", 10)
		holder.alignment = BoxContainer.ALIGNMENT_CENTER
		var prev := _btn("<", null, Color(0.016, 0.03, 0.08, 0.7), 20)
		var nxt := _btn(">", null, Color(0.016, 0.03, 0.08, 0.7), 20)
		for ab in [prev, nxt]:
			(ab as Button).custom_minimum_size = Vector2(44, 44)
			(ab as Button).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prev.pressed.connect(_cycle_team.bind(k, -1))
		nxt.pressed.connect(_cycle_team.bind(k, 1))
		prev.tooltip_text = "Previous team"
		nxt.tooltip_text = "Next team"
		var bd := _make_badge(team, size, true)
		if small:
			holder.add_child(prev)
			holder.add_child(bd)
			holder.add_child(nxt)
			col.add_child(holder)
			var who := _lbl("YOU" if k == 0 else "CPU", 14, Color("cfe6ff"), col, font_ui_bold)
			who.label_settings.outline_size = 0
		else:
			col.add_child(bd)
			holder.add_child(prev)
			holder.add_child(nxt)
			col.add_child(holder)
		row.add_child(col)
		if k == 0:
			var vs := _lbl("VS", 26 if small else 40, Color.WHITE, row, font_title)
			vs.label_settings.outline_size = 0
			vs.label_settings.shadow_color = Color(0.37, 0.91, 1.0, 0.7)
			vs.label_settings.shadow_size = 10
			vs.label_settings.shadow_offset = Vector2.ZERO
			vs.custom_minimum_size = Vector2(70, 0)


func _make_badge(team: int, size: int, glow: bool) -> Control:
	var bd: Control = Badge.new()
	bd.custom_minimum_size = Vector2(size, size)
	bd.set("font", font_title)
	bd.set("glow", glow)
	bd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badges.append([bd, team])
	return bd


func _link_btn(text: String, parent: Node) -> Button:
	var b := _btn(text, parent, Color(0.016, 0.03, 0.08, 0.72), 14)
	b.custom_minimum_size = Vector2(124, 40)
	return b


# pills and PLAY buttons follow your team's colour
func _restyle_buttons() -> void:
	var c := _team_color(1)
	var ink := _team_ink(1)
	for e in pill_btns:
		var b: Button = e[0]
		var on: bool = (mode == e[2]) if e[1] == "mode" else (difficulty == e[2])
		var normal := _style(c if on else Color(0, 0, 0, 0), 10, 0)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", _style(c.lightened(0.12) if on else Color(1, 1, 1, 0.08), 10, 0))
		b.add_theme_stylebox_override("pressed", normal)
		var tc := ink if on else Color("8fb3d9")
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, tc)
		b.modulate = Color.WHITE
	for b in team_btns:
		var btn: Button = b
		btn.add_theme_stylebox_override("normal", _style(c, 14, 3, Color(1, 1, 1, 0.9)))
		btn.add_theme_stylebox_override("hover", _style(c.lightened(0.12), 14, 3, Color.WHITE))
		btn.add_theme_stylebox_override("pressed", _style(c.darkened(0.15), 14, 3, Color.WHITE))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			btn.add_theme_color_override(k, ink)


# ---------------------------------------------------- old-school scoreboard ----

func _build_scoreboard(hud: Control) -> void:
	var box := PanelContainer.new()
	var sb := _style(Color(0.03, 0.035, 0.045, 0.92), 6, 2, Color("3a3f4a"))
	sb.content_margin_left = 10
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", sb)
	box.position = Vector2(14, 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(box)
	box.set_meta("scoreboard", true)
	var h := _row(box, 12)
	var teams := VBoxContainer.new()
	teams.add_theme_constant_override("separation", 2)
	h.add_child(teams)
	for k in 2:
		var tr := _row(teams, 8)
		tr.add_child(_make_badge(1 if k == 0 else -1, 30, false))
		var code := _lbl("", 17, Color.WHITE, tr, font_title)
		code.custom_minimum_size = Vector2(48, 0)
		code.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		code.label_settings.outline_size = 0
		code.set_meta("team", 1 if k == 0 else -1)
		sb_scores.append([code, _led(tr, "88", 24)])
	var line := ColorRect.new()
	line.color = Color("3a3f4a")
	line.custom_minimum_size = Vector2(2, 0)
	h.add_child(line)
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(cv)
	var tl := _lbl("TIME", 11, Color("8a8f99"), cv, font_ui_bold)
	tl.label_settings.outline_size = 0
	l_clock = _led(cv, "88:88", 26)
	box.visible = false
	hud.set_meta("scoreboard_box", box)


# amber digits with the unlit segments faintly showing behind, like an old arena clock
func _led(parent: Node, ghost: String, size: int) -> Label:
	var holder := Control.new()
	parent.add_child(holder)
	var g := _lbl(ghost, size, Color(1.0, 0.62, 0.1, 0.1), holder, font_title)
	g.label_settings.outline_size = 0
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var v := _lbl("", size, Color("ffa21a"), holder, font_title)
	v.label_settings.outline_size = 0
	v.label_settings.shadow_color = Color(1.0, 0.55, 0.05, 0.55)
	v.label_settings.shadow_size = 6
	v.label_settings.shadow_offset = Vector2.ZERO
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var w := g.get_minimum_size()
	holder.custom_minimum_size = w
	for l in [g, v]:
		(l as Label).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return v


func _update_scoreboard() -> void:
	var box: Control = l_clock.get_parent().get_parent().get_parent().get_parent()
	box.visible = state != S.MENU and state != S.OVER and not beauty
	if not box.visible:
		return
	for k in sb_scores.size():
		var e: Array = sb_scores[k]
		(e[0] as Label).text = _team_name(1 if k == 0 else -1)
		(e[1] as Label).text = str(score[k])
	var t := int(game_time)
	l_clock.text = "%02d:%02d" % [t / 60, t % 60]

func _to_menu() -> void:
	over.visible = false
	controls.visible = false
	if _pad_used:
		play_btn.call_deferred("grab_focus")
	menu.visible = true
	state = S.MENU
	msg("", "")
	_crowd(false)
	_music(true)


# ------------------------------------------------------- controls page ----

func _build_controls(ui: CanvasLayer) -> void:
	controls = ColorRect.new()
	(controls as ColorRect).color = Color(0.015, 0.03, 0.07, 0.9)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.mouse_filter = Control.MOUSE_FILTER_STOP
	controls.visible = false
	ui.add_child(controls)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.add_child(cc)
	controls_body = VBoxContainer.new()
	controls_body.add_theme_constant_override("separation", 18)
	cc.add_child(controls_body)


func _show_controls() -> void:
	play("click")
	_save_settings()
	for c in controls_body.get_children():
		c.queue_free()
	var pad := Input.get_connected_joypads().size() > 0
	var retro := mode == M.RETRO
	var t := _lbl("CONTROLS", 54, Color.WHITE, controls_body, font_title)
	t.label_settings.outline_color = Color("0a4f8a")
	var sub := _lbl(("RETRO" if retro else "SUPER") + "  •  " + ("controller connected" if pad else "no controller found: keyboard & mouse"), 20, Color("5fe9ff"), controls_body)
	sub.label_settings.outline_size = 0
	var cols := _row(controls_body, 22)
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	var g := "(auto)" if auto_goalie else ""
	var pad_rows := [
		["LEFT STICK  left / right", "Goalie " + g],
		["RIGHT STICK  up / down", "Player"],
	]
	var kb_rows := [
		["A / D", "Goalie " + g],
		["W / S", "Player" + ("  (or slide the mouse)" if retro else "")],
	]
	if retro:
		pad_rows.append(["HOLD & RELEASE  A", "Spin to shoot"])
		kb_rows.append(["HOLD & RELEASE  LEFT CLICK", "Spin to shoot"])
	else:
		pad_rows.append(["A  or  RT", "Shoot  •  poke-check"])
		pad_rows.append(["X  or  RB", "Pass  •  poke-check"])
		kb_rows.append(["RIGHT CLICK  or  X", "Shoot  •  poke-check"])
		kb_rows.append(["LEFT CLICK  or  Z", "Pass  •  poke-check"])
	pad_rows.append(["START", "Menu"])
	kb_rows.append(["WHEEL  /  ESC", "Zoom  /  Menu"])
	_controls_card(cols, "CONTROLLER", pad_rows, pad)
	_controls_card(cols, "KEYBOARD & MOUSE", kb_rows, not pad)
	var note := _lbl("Without the puck, your shot button spins whoever's closest (your player or your goalie) to poke it loose.", 18, Color("cfe6ff"), controls_body)
	note.label_settings.outline_size = 0
	auto_goalie_cb = CheckBox.new()
	auto_goalie_cb.text = "  AUTO GOALIE  —  the computer plays your goalie"
	auto_goalie_cb.button_pressed = auto_goalie
	auto_goalie_cb.add_theme_font_override("font", font_ui_bold)
	auto_goalie_cb.add_theme_font_size_override("font_size", 24)
	auto_goalie_cb.add_theme_color_override("font_color", Color.WHITE)
	auto_goalie_cb.add_theme_color_override("font_pressed_color", Color("ffd23f"))
	auto_goalie_cb.add_theme_color_override("font_hover_color", Color("5fe9ff"))
	auto_goalie_cb.add_theme_color_override("font_hover_pressed_color", Color("ffd23f"))
	auto_goalie_cb.add_theme_icon_override("checked", _box_icon(true))
	auto_goalie_cb.add_theme_icon_override("unchecked", _box_icon(false))
	auto_goalie_cb.focus_mode = Control.FOCUS_ALL
	auto_goalie_cb.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), 8, 3, Color("ffd23f")))
	auto_goalie_cb.toggled.connect(func(on: bool) -> void:
		auto_goalie = on
		play("click")
		_save_settings()
		_show_controls())
	var cbc := CenterContainer.new()
	cbc.add_child(auto_goalie_cb)
	controls_body.add_child(cbc)
	var brow := _row(controls_body, 14)
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	var back := _btn("BACK", brow, Color("1c2a4a"), 24)
	back.custom_minimum_size = Vector2(170, 58)
	back.pressed.connect(_controls_back)
	var go := _btn("START", brow, Color("f2561d"), 32)
	start_btn = go
	go.custom_minimum_size = Vector2(300, 58)
	go.pressed.connect(_start_game)
	var hint := _lbl(("START to play  •  Y for auto goalie  •  B to go back" if pad else "Press Space or Enter to start  •  G for auto goalie"), 18, Color("7fb2e5"), controls_body)
	hint.label_settings.outline_size = 0
	menu.visible = false
	controls.visible = true
	if pad or _pad_used:
		start_btn.call_deferred("grab_focus")


func _controls_card(parent: Node, title: String, rows: Array, lit: bool) -> void:
	var pc := PanelContainer.new()
	var sb := _style(Color(0.04, 0.08, 0.17, 0.95), 14, 3, Color("2ee6ff") if lit else Color("1c2a4a"))
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(470, 0)
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	var h := _lbl(title, 26, Color("ffb02e") if lit else Color("7fb2e5"), v, font_title)
	h.label_settings.outline_size = 0
	for r in rows:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		v.add_child(hb)
		var k := _lbl(r[0], 19, Color("5fe9ff"), hb, font_ui_bold)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.custom_minimum_size = Vector2(230, 0)
		k.label_settings.outline_size = 0
		var d := _lbl(r[1], 19, Color.WHITE, hb, font_ui)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		d.label_settings.outline_size = 0


func _box_icon(on: bool) -> ImageTexture:
	var n := 30
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var edge := x < 3 or y < 3 or x >= n - 3 or y >= n - 3
			if edge:
				img.set_pixel(x, y, Color("2ee6ff"))
			elif on and x >= 7 and y >= 7 and x < n - 7 and y < n - 7:
				img.set_pixel(x, y, Color("ffb02e"))
			else:
				img.set_pixel(x, y, Color(0.03, 0.06, 0.14, 1))
	return ImageTexture.create_from_image(img)


func _overlay(ui: CanvasLayer) -> Control:
	var c := ColorRect.new()
	c.color = Color(0.02, 0.035, 0.08, 0.75)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(c)
	return c


func _set_difficulty(i: int) -> void:
	difficulty = i
	_restyle_buttons()
	_save_settings()


func _set_mode(i: int) -> void:
	mode = i
	_restyle_buttons()
	if l_mode:
		l_mode.text = ("Like the old table. Slide with the mouse, W/S or a stick, hold and release to spin. Where the puck goes is all physics." if i == M.RETRO
			else "Pass, shoot and poke-check. Touch the puck and it's yours until someone pokes it loose. Controllers work too.")
	if l_hint:
		l_hint.text = ("W/S or mouse: player  •  A/D: goalie  •  hold & release click to spin  •  wheel / pinch to zoom" if i == M.RETRO
			else "W/S: player  •  A/D: goalie  •  right click / X: shoot  •  left click / Z: pass  •  wheel / pinch to zoom")
		if not OS.has_feature("web"):
			l_hint.text = l_hint.text.replace("wheel / pinch to zoom", "wheel to zoom") + "  •  Esc menu  •  F11 fullscreen"
	_save_settings()


func msg(text: String, sub: String = "", col: Color = Color("ffd23f")) -> void:
	l_msg.text = text
	l_sub.text = sub
	l_msg.label_settings.font_color = col


# ------------------------------------------------------------- game flow ----

func _start_game() -> void:
	menu.visible = false
	controls.visible = false
	_music(false)
	_crowd(true)
	_save_settings()
	over.visible = false
	score = [0, 0]
	game_time = 0.0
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
	carrier = null
	pass_info = {}
	msg("FACEOFF", "")
	_place_figures()


func _drop_puck() -> void:
	state = S.PLAY
	puck_p = Vector2.ZERO
	var a := randf() * TAU
	puck_v = Vector2(cos(a), sin(a)) * randf_range(0.25, 0.45)
	play("whistle")
	play("drop", 1.0, -4.0)
	msg("", "")
	if OS.has_feature("web") and str(JavaScriptBridge.eval("window.location.search", true)).find("testgoal") >= 0:
		puck_p = Vector2(0.06, -0.55)
		puck_v = Vector2(0.0, -3.0)


func _goal(scorer: int) -> void:
	if sim_time > 0.0 or qs_clip:
		print("GOAL frame=%d team=%d" % [Engine.get_physics_frames(), scorer])
	state = S.GOAL
	state_t = 0.0
	score[0 if scorer == 1 else 1] += 1
	play("horn")
	play("cheer", 1.0, -3.0)
	goal_flash = 1.6
	lamp_goal.position = Vector3(0, 0.35, Table.GOAL_Z * -scorer)
	var who := _team_name(scorer)
	msg("GOAL!" if scorer == 1 else "GOAL", "%s scores  %d – %d" % [who, score[0], score[1]], Color("ffd23f") if scorer == 1 else _team_color(-1).lightened(0.35))


# ------------------------------------------------------------------ input ----

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_target = clampf(zoom_target + 0.15, 0.0, 1.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_target = clampf(zoom_target - 0.15, 0.0, 1.0)
		elif mode == M.SUPER and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			# a finger on the screen moves; only real mouse clicks pass / shoot
			if mb.device != InputEvent.DEVICE_ID_EMULATION:
				if mb.button_index == MOUSE_BUTTON_LEFT:
					_human_pass()
				else:
					_human_shoot()
		elif mode == M.RETRO and mb.button_index == MOUSE_BUTTON_LEFT and touches.size() < 2:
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
	elif event is InputEventJoypadButton:
		_joy_button(event as InputEventJoypadButton)
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		var k: InputEventKey = event
		if k.keycode == KEY_ENTER and k.alt_pressed:
			_toggle_fullscreen()
			return
		match k.keycode:
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				zoom_target = clampf(zoom_target + 0.25, 0.0, 1.0)
			KEY_MINUS, KEY_KP_SUBTRACT:
				zoom_target = clampf(zoom_target - 0.25, 0.0, 1.0)
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if state == S.MENU and not k.alt_pressed:
					if controls.visible:
						_start_game()
					elif menu.visible:
						_show_controls()
			KEY_G:
				if controls.visible:
					auto_goalie_cb.button_pressed = not auto_goalie
			KEY_Z, KEY_J:
				_human_pass()
			KEY_X, KEY_K:
				_human_shoot()
			KEY_F11:
				_toggle_fullscreen()
			KEY_F:
				pass
			KEY_ESCAPE:
				if controls.visible:
					controls.visible = false
					menu.visible = true
				elif OS.has_feature("web"):
					pass
				elif state == S.MENU:
					get_tree().quit()
				else:
					_to_menu()


func _joy_axis(axis: JoyAxis) -> float:
	var best := 0.0
	for d in Input.get_connected_joypads():
		var v := Input.get_joy_axis(d, axis)
		if absf(v) > absf(best):
			best = v
	if absf(best) < DEADZONE:
		return 0.0
	return signf(best) * (absf(best) - DEADZONE) / (1.0 - DEADZONE)


var _pad_used := false


func _controls_back() -> void:
	controls.visible = false
	menu.visible = true
	if _pad_used:
		play_btn.call_deferred("grab_focus")


# the button a controller lands on when a screen opens
func _focus_default() -> void:
	if controls.visible:
		start_btn.grab_focus()
	elif over.visible:
		again_btn.grab_focus()
	elif menu.visible:
		play_btn.grab_focus()


func _ui_screen() -> bool:
	return (controls != null and controls.visible) or (menu != null and menu.visible) or (over != null and over.visible)


func _joy_button(e: InputEventJoypadButton) -> void:
	_pad_used = true
	if _ui_screen():
		# with something highlighted, Godot's own navigation (d-pad / stick + A) already
		# handled the press; we only see what it didn't use
		if not e.pressed:
			return
		if get_viewport().gui_get_focus_owner() == null and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			_focus_default()
			return
		if controls.visible:
			if e.button_index == JOY_BUTTON_START:
				_start_game()
			elif e.button_index == JOY_BUTTON_Y:
				auto_goalie_cb.button_pressed = not auto_goalie
			elif e.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]:
				_controls_back()
		elif over.visible:
			if e.button_index == JOY_BUTTON_START:
				_start_game()
			elif e.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]:
				_to_menu()
		elif menu.visible:
			if e.button_index == JOY_BUTTON_START:
				_show_controls()
		return
	if e.pressed and e.button_index == JOY_BUTTON_START:
		_to_menu()
		return
	if mode == M.SUPER:
		if e.pressed and e.button_index == JOY_BUTTON_A:
			_human_shoot()
		elif e.pressed and e.button_index in [JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER]:
			_human_pass()
	elif e.button_index == JOY_BUTTON_A:
		if e.pressed:
			holding = true
			hold_t = 0.0
		elif holding:
			holding = false
			_shoot_active()


func _poll_triggers() -> void:
	# triggers are axes, so watch for them crossing the halfway mark
	for d in Input.get_connected_joypads():
		for ax in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT]:
			var key := "%d_%d" % [d, ax]
			var down := Input.get_joy_axis(d, ax) > 0.6
			if down and not trig_down.get(key, false) and state == S.PLAY and mode == M.SUPER:
				if ax == JOY_AXIS_TRIGGER_RIGHT:
					_human_shoot()
				else:
					_human_pass()
			trig_down[key] = down


func _my_goalie():
	for f in figs:
		if int(f["team"]) == 1 and f["kind"] == "goalie":
			return f
	return null


# whoever should spin when you hit shoot without the puck: your player, or your
# goalie if he's the one nearer the puck (and you're steering him)
func _spinner():
	var g = _my_goalie()
	if active == null or auto_goalie or g == null:
		return active
	var da := _blade_world(active).distance_to(puck_p)
	var dg := _blade_world(g).distance_to(puck_p)
	return g if dg < da else active


func _goalie_human_move(f: Dictionary, dt: float) -> void:
	var dir := (1.0 if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) else 0.0)
	for d in Input.get_connected_joypads():
		dir += (1.0 if Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_RIGHT) else 0.0) - (1.0 if Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_LEFT) else 0.0)
	var stick := _joy_axis(JOY_AXIS_LEFT_X)
	if stick != 0.0:
		dir = stick
	dir = clampf(dir, -1.0, 1.0)
	if dir == 0.0:
		f["g_hold"] = 0.0
		return
	# precise: a tap nudges him a little, holding builds up to full speed
	f["g_hold"] = minf(float(f.get("g_hold", 0.0)) + dt, 1.0)
	var ramp := lerpf(0.35, 1.0, smoothstep(0.0, 0.35, float(f["g_hold"])))
	var a: Vector2 = f["a"]
	var b: Vector2 = f["b"]
	# screen right is +x for the near goalie
	dir *= signf(b.x - a.x)
	f["t"] = clampf(float(f["t"]) + dir * GOALIE_SPEED * ramp * dt / maxf(a.distance_to(b), 0.01), 0.0, 1.0)


# -1..1 for the player's up/down: W/S, arrow keys, d-pad, right stick
func _player_input() -> float:
	var dir := (1.0 if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) else 0.0)
	for d in Input.get_connected_joypads():
		dir += (1.0 if Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_UP) else 0.0) - (1.0 if Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_DOWN) else 0.0)
	var stick := -_joy_axis(JOY_AXIS_RIGHT_Y)
	if stick != 0.0:
		dir = stick
	return clampf(dir, -1.0, 1.0)


# ---------------------------------------------------- desktop intro video ----

var intro_layer: CanvasLayer
var intro_player: VideoStreamPlayer


func _play_intro() -> void:
	intro_layer = CanvasLayer.new()
	intro_layer.layer = 100
	add_child(intro_layer)
	var bg := ColorRect.new()
	bg.color = Color("04060d")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_layer.add_child(bg)
	intro_player = VideoStreamPlayer.new()
	intro_player.stream = load("res://intro/intro.ogv")
	intro_player.expand = true
	intro_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intro_player.volume_db = linear_to_db(maxf(music_vol, 0.0001))
	intro_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(intro_player)
	var hint := _lbl("Press any key to skip", 18, Color(1, 1, 1, 0.7), bg)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.offset_left = -300
	hint.offset_top = -44
	hint.offset_right = -24
	hint.offset_bottom = -16
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.label_settings.outline_size = 4
	intro_player.finished.connect(_end_intro)
	intro_player.play()


func _end_intro() -> void:
	if intro_layer == null:
		return
	var l := intro_layer
	intro_layer = null
	if intro_player:
		intro_player.stop()
	l.queue_free()
	intro_player = null
	_music(true)


func _input(event: InputEvent) -> void:
	# moving the mouse hides the controller highlight; the stick brings it back
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0:
		var fo := get_viewport().gui_get_focus_owner()
		if fo:
			fo.release_focus()
	elif event is InputEventJoypadMotion and _ui_screen() and absf((event as InputEventJoypadMotion).axis_value) > 0.5 and get_viewport().gui_get_focus_owner() == null:
		_pad_used = true
		_focus_default()
		get_viewport().set_input_as_handled()
		return
	# any key, click or controller button skips the intro
	if intro_layer != null and event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch):
		get_viewport().set_input_as_handled()
		_end_intro()


func _toggle_fullscreen() -> void:
	if OS.has_feature("web"):
		return
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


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
	f["spin_total"] = f["spin_left"]
	f["omega"] = 32.0 + power * 16.0
	f["cool"] = 0.45
	f["fired"] = false
	n_spins += 1
	play("spin", 1.0 + power * 0.4, -6.0)


func _shoot_active() -> void:
	if state != S.PLAY or active == null:
		return
	var who = _spinner()
	if who != active:
		active["rot"] = 0.0
		_start_spin(who, 0.35 + clampf(hold_t / WIND_MAX, 0.0, 1.0) * 0.65)
		return
	var p := clampf(hold_t / WIND_MAX, 0.0, 1.0)
	_start_spin(active, 0.35 + p * 0.65)


func _hold_point(f: Dictionary) -> Vector2:
	var bw := _blade_world(f)
	var out := (bw - (f["pos"] as Vector2))
	return bw + out.normalized() * 0.01 if out.length() > 0.001 else bw


func _capture(f: Dictionary) -> void:
	carrier = f
	pass_info = {}
	f["hold"] = 0.0
	puck_v = Vector2.ZERO
	if int(f["team"]) == 1 and not demo:
		active = f
	play("clack", 0.8, -4.0)


func _release(f: Dictionary) -> void:
	carrier = null
	f["cool_cap"] = 0.3
	puck_p = _hold_point(f)


func _attack_goal(team: int) -> Vector2:
	return Vector2(0, -Table.GOAL_Z * team)


## Best open teammate for a pass, with an interception roll. Returns {} if none.
func _pick_pass(f: Dictionary) -> Dictionary:
	var team: int = f["team"]
	var fp := _hold_point(f)
	var best := {}
	var best_score := -INF
	for g in figs:
		if g == f or int(g["team"]) != team:
			continue
		var gp := _blade_world(g)
		var dist := fp.distance_to(gp)
		if dist < 0.14 or dist > 1.4:
			continue
		var fwd := -(gp.y - fp.y) * team
		var block := INF
		var blocker = null
		for o in figs:
			if int(o["team"]) == team:
				continue
			for q in [_blade_world(o), o["pos"]]:
				var d := _seg_dist(q, fp, gp)
				if d < block:
					block = d
					blocker = o
		var sc := fwd * 1.6 - dist * 0.25 + (0.0 if block > 0.06 else -0.9)
		if g["kind"] == "goalie":
			sc -= 1.5
		if sc > best_score:
			best_score = sc
			best = {"to": g, "block": block, "blocker": blocker}
	return best


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
	return (a + ab * t).distance_to(p)


func _do_pass(f: Dictionary) -> bool:
	var pk := _pick_pass(f)
	if pk.is_empty():
		return false
	var to: Dictionary = pk["to"]
	var block: float = pk["block"]
	var chance := 0.02 if block > 0.1 else (0.06 if block > 0.06 else 0.16)
	var cut = pk["blocker"] if randf() < chance else null
	_release(f)
	var target := _blade_world(to)
	puck_v = (target - puck_p).normalized() * 3.2
	pass_info = {"to": to, "cut": cut, "team": f["team"], "t": 0.0}
	n_passes += 1
	if cut != null:
		n_cuts += 1
	f["rot"] = -0.7   # flick of the wrists
	play("clack", 1.3)
	if int(f["team"]) == 1 and not demo:
		active = to
	return true


func _do_shot(f: Dictionary) -> void:
	var team: int = f["team"]
	var gx := 0.0
	for g in figs:
		if g["kind"] == "goalie" and int(g["team"]) != team:
			gx = (g["pos"] as Vector2).x
	var side := -signf(gx) if absf(gx) > 0.02 else (1.0 if randf() < 0.5 else -1.0)
	var miss: float = [0.05, 0.035, 0.02][difficulty] if team == -1 else 0.025
	var target := _attack_goal(team) + Vector2(side * (Table.NET_W / 2 - 0.035) + randf_range(-miss, miss), 0)
	_release(f)
	puck_v = (target - puck_p).normalized() * randf_range(4.0, 4.7)
	_start_spin(f, 0.9)
	f["fired"] = true
	play("shot", 1.2)
	n_shots += 1
	shot_time = Time.get_ticks_msec() / 1000.0
	last_touch = team
	shot_lift = randf() < 0.6   # most shots get up and over the sticks in the way
	shot_clock = 0.0


func _human_pass() -> void:
	if mode != M.SUPER or state != S.PLAY:
		return
	if carrier != null and int(carrier["team"]) == 1:
		_do_pass(carrier)
	elif _spinner() != null:
		_start_spin(_spinner(), 0.7)   # no puck: poke-check


func _human_shoot() -> void:
	if mode != M.SUPER or state != S.PLAY:
		return
	if carrier != null and int(carrier["team"]) == 1:
		_do_shot(carrier)
	elif _spinner() != null:
		_start_spin(_spinner(), 0.7)   # no puck: spin to knock it off their stick


func _super_carrier_ai(f: Dictionary, dt: float) -> void:
	# carry it up the ice a little, then pass or shoot
	f["hold"] = float(f.get("hold", 0.0)) + dt
	var team: int = f["team"]
	var a: Vector2 = f["a"]
	var b: Vector2 = f["b"]
	var up_t := 0.0 if (a.y - b.y) * team < 0 else 1.0
	_move_toward_t(f, up_t, 0.5, dt)
	var delay: float = [0.9, 0.6, 0.4][difficulty] if team == -1 else 0.5
	if float(f["hold"]) < delay:
		return
	var fp := _hold_point(f)
	var dgoal := fp.distance_to(_attack_goal(team))
	if dgoal < 0.95 and absf(fp.x) < 0.42:
		_do_shot(f)
	elif not _do_pass(f):
		_do_shot(f)


func _choose_active() -> void:
	if mode == M.SUPER and carrier != null and int(carrier["team"]) == 1:
		active = carrier
		return
	if mode == M.SUPER and not pass_info.is_empty() and int(pass_info["team"]) == 1:
		return
	if holding and active != null:
		return
	if active != null and float(active["spin_left"]) > 0.0:
		return
	var best = null
	var best_d := INF
	for f in figs:
		if int(f["team"]) != 1 or f["kind"] == "goalie":
			continue
		var lp := _lane_point(f, _lane_t(f, puck_p))
		var d := lp.distance_to(puck_p)
		if d < best_d:
			best_d = d
			best = f
	if active == null or active["kind"] == "goalie":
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
	var speeds := [1.0, 1.5, 2.1]
	var reacts := [0.35, 0.2, 0.1]
	var lvl := difficulty if not human_side else 2
	var team: int = f["team"]
	f["think"] = maxf(0.0, float(f["think"]) - dt)
	# aim the blade at where the puck is going to be
	var lead := puck_p + puck_v * (0.12 if lvl > 0 else 0.0)
	var blade_off := _blade_world(f) - (f["pos"] as Vector2)
	var want := _lane_t(f, lead - blade_off * 0.8)
	var reach0 := 0.0
	for bx in f["boxes"]:
		if bx["blade"]:
			reach0 = maxf(reach0, (bx["c"] as Vector2).length())
	# sticks always spin the same way, so the puck leaves along the tangent: put the
	# puck where that tangent points at the net
	var dgoal := (_attack_goal(int(f["team"])) - lead).normalized()
	var want_off := Vector2(-dgoal.y, dgoal.x) * reach0
	if mode == M.RETRO and f["kind"] != "goalie":
		want = _lane_t(f, lead - want_off)
	if f["kind"] == "goalie":
		# goalies read the play with a lag, so quick shots to the corners can beat them
		var rates := [2.5, 4.0, 6.5]
		f["track"] = lerpf(float(f.get("track", 0.0)), puck_p.x * 0.8, 1.0 - exp(-dt * rates[lvl]))
		var gspeed: float = [0.7, 0.95, 1.25][lvl]
		var gz := (f["pos"] as Vector2).y
		# a shot coming in: read where it crosses the crease and slide across
		if shot_clock > [0.11, 0.075, 0.05][lvl] and shot_clock < 0.7 and last_touch != int(f["team"]) and absf(puck_v.y) > 0.5 and signf(puck_v.y) == signf(gz):
			var tt := (gz - puck_p.y) / puck_v.y
			if tt > 0.0:
				f["track"] = puck_p.x + puck_v.x * tt
				gspeed = [1.9, 2.4, 2.9][lvl]
		want = _lane_t(f, Vector2(f["track"], 0))
		_move_toward_t(f, want, gspeed, dt)
	else:
		_move_toward_t(f, want, speeds[lvl], dt)
	# shoot once the puck has been inside the stick's sweep for the reaction time
	var reach := 0.0
	for bx in f["boxes"]:
		if bx["blade"]:
			reach = maxf(reach, (bx["c"] as Vector2).length() + (bx["half"] as Vector2).x)
	var dist := (f["pos"] as Vector2).distance_to(puck_p)
	var lined_up := ((puck_p - (f["pos"] as Vector2)) - want_off).length() < 0.07
	if dist < reach + PUCK_R:
		f["wait"] = float(f.get("wait", 0.0)) + dt
	else:
		f["wait"] = 0.0
	if mode == M.RETRO and f["kind"] != "goalie" and not lined_up and float(f["wait"]) < 0.8:
		dist = INF   # hold on a moment for a better angle
	if dist < reach + PUCK_R and state == S.PLAY and float(f["spin_left"]) <= 0.0 and float(f["cool"]) <= 0.0:
		f["think"] = float(f["think"]) + dt * 2.0
		if float(f["think"]) >= reacts[lvl]:
			_start_spin(f, randf_range(0.55, 1.0))
			f["think"] = 0.0
	else:
		f["think"] = maxf(0.0, float(f["think"]))


func _update_figures(dt: float) -> void:
	if state == S.PLAY:
		var mp := get_viewport().get_mouse_position()
		if mp.distance_to(last_mouse) > 2.0:
			mouse_seen = 0.8
			pad_seen = 0.0
			last_mouse = mp
		mouse_seen = maxf(0.0, mouse_seen - dt)
		pad_seen = maxf(0.0, pad_seen - dt) if pad_seen < 1.0 else pad_seen
		mouse_pt = _mouse_on_table()
		if not demo:
			_choose_active()
		if holding:
			hold_t += dt
		_poll_triggers()
	for f in figs:
		var old: Vector2 = f["pos"]
		var team: int = f["team"]
		f["cool"] = maxf(0.0, float(f["cool"]) - dt)
		f["cool_cap"] = maxf(0.0, float(f.get("cool_cap", 0.0)) - dt)
		var super_mode := mode == M.SUPER
		var my_goalie: bool = state == S.PLAY and team == 1 and not demo and f["kind"] == "goalie"
		if my_goalie:
			if super_mode and carrier == f and auto_goalie:
				_super_carrier_ai(f, dt)
			elif super_mode and not pass_info.is_empty() and pass_info["to"] == f:
				pass
			elif auto_goalie:
				_ai(f, dt, false)
			else:
				_goalie_human_move(f, dt)
		elif state == S.PLAY and super_mode and carrier == f and (team == -1 or demo):
			_super_carrier_ai(f, dt)
		elif state == S.PLAY and super_mode and not pass_info.is_empty() and pass_info["to"] == f:
			pass   # receiver waits for the pass
		elif state == S.PLAY and super_mode and team == 1 and f == active and not demo:
			_super_human_move(f, dt)
		elif state == S.PLAY:
			if team == -1 or demo:
				_ai(f, dt, team == 1)
			elif f == active:
				var pin := _player_input()
				if pin != 0.0:
					var a2: Vector2 = f["a"]
					var b2: Vector2 = f["b"]
					f["t"] = clampf(float(f["t"]) + pin * signf(a2.y - b2.y) * SLIDE_SPEED * dt / maxf(a2.distance_to(b2), 0.01), 0.0, 1.0)
					pad_seen = 1.0
				elif pad_seen <= 0.0 or touches.size() > 0:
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


func _super_human_move(f: Dictionary, dt: float) -> void:
	if f["kind"] == "goalie":
		_goalie_human_move(f, dt)
		return
	var a: Vector2 = f["a"]
	var b: Vector2 = f["b"]
	var length := a.distance_to(b)
	# up the screen = toward the far end (-z)
	var dir := _player_input() * signf(a.y - b.y)
	if dir != 0.0:
		f["t"] = clampf(float(f["t"]) + dir * SLIDE_SPEED * dt / maxf(length, 0.01), 0.0, 1.0)
	elif touches.size() > 0:
		var off := _blade_world(f) - (f["pos"] as Vector2)
		_move_toward_t(f, _lane_t(f, mouse_pt - off * 0.6), SLIDE_SPEED, dt)


func _place_figures() -> void:
	for f in figs:
		var n: Node3D = f["node"]
		var p := _lane_point(f, f["t"])
		f["pos"] = p
		n.position = Vector3(p.x, 0, p.y)
		n.rotation.y = _yaw(f)
		_update_swish(f, get_physics_process_delta_time())


# ---------------------------------------------------------- puck physics ----

func _physics_step(dt: float) -> void:
	if carrier != null:
		puck_p = _hold_point(carrier)
		puck_v = carrier["vel"]
		# an opponent's spinning stick knocks it loose
		for o in figs:
			var ob := _blade_world(o)
			if int(o["team"]) != int(carrier["team"]) and float(o["spin_left"]) > 0.0 and (ob.distance_to(puck_p) < 0.045 or ob.distance_to(_blade_world(carrier)) < 0.05):
				var c = carrier
				_release(c)
				c["cool_cap"] = 0.5
				var a := randf() * TAU
				puck_v = Vector2(cos(a), sin(a)) * 1.2
				play("clack", 1.1)
				n_pokes += 1
				break
		return
	shot_clock += dt
	if not pass_info.is_empty():
		pass_info["t"] = float(pass_info["t"]) + dt
		if float(pass_info["t"]) > 1.3:
			pass_info = {}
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
	if mode == M.SUPER and state == S.PLAY and shot_clock < 0.8 and puck_v.length() > 1.5:
		if int(f["team"]) == last_touch:
			return   # a shot slides past the shooter's own teammates
		if shot_lift and f["kind"] != "goalie":
			return   # ...and usually gets up over the defenders' sticks
	if mode == M.SUPER and state == S.PLAY:
		var in_pass := not pass_info.is_empty()
		if in_pass and f != pass_info["to"] and f != pass_info["cut"]:
			return   # a clean pass slides past everyone else
		if float(f.get("cool_cap", 0.0)) <= 0.0 and _blade_world(f).distance_to(puck_p) < PUCK_R + 0.03:
			if true:
				if in_pass and f == pass_info["cut"]:
					msg("", "Picked off!", Color.WHITE)
					get_tree().create_timer(0.9).timeout.connect(func(): if state == S.PLAY: msg("", ""))
				_capture(f)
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
		if mode == M.SUPER and state == S.PLAY and float(f.get("cool_cap", 0.0)) <= 0.0:
			# Super: whoever touches the puck gets it on his stick
			if not pass_info.is_empty() and f == pass_info["cut"]:
				msg("", "Picked off!", Color.WHITE)
				get_tree().create_timer(0.9).timeout.connect(func(): if state == S.PLAY: msg("", ""))
			_capture(f)
			return
		puck_p += n * pen
		var contact := puck_p - n * PUCK_R
		var off := contact - fp
		var vf: Vector2 = (f["vel"] as Vector2) + omega * Vector2(off.y, -off.x)
		var vrel := puck_v - vf
		var vn := vrel.dot(n)
		if vn < 0:
			var e := 0.62 if b["blade"] else 0.3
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


# ------------------------------------------------------------------- loop ----

func _physics_process(delta: float) -> void:
	if state == S.PLAY:
		game_time += delta
	if qs_streak and state == S.PLAY and Engine.get_physics_frames() % 90 == 0:
		puck_p = Vector2(-0.25, 0.55)
		puck_v = Vector2(0.9, -4.6)   # a hard shot up the ice
		last_touch = 1
	if spin_test and Engine.get_physics_frames() % 50 == 0:
		for f in figs:
			_start_spin(f, 0.6)
	if sim_time > 0.0:
		sim_clock += delta
		if sim_clock >= sim_time:
			print("SIM pokes=%d mode=%d red=%d blue=%d shots=%d passes=%d cuts=%d spins=%d saves=%d blocks=%d nudges=%d inside=%s" % [n_pokes, mode, score[0], score[1], n_shots, n_passes, n_cuts, n_spins, n_saves, n_blocks, n_nudges, str(absf(puck_p.x) < Table.W / 2 + 0.01 and absf(puck_p.y) < Table.L / 2 + 0.01)])
			get_tree().quit()
			return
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
	l_result.text = "YOU WIN!" if won else "%s WINS" % _team_name(-1)
	l_result.label_settings.font_color = Color("ffd23f") if won else Color.WHITE
	l_final.text = "%s %d  –  %d %s   •   %02d:%02d" % [_team_name(1), score[0], score[1], _team_name(-1), int(game_time) / 60, int(game_time) % 60]
	play("buzzer")
	_crowd(false)
	over.visible = true
	msg("", "")
	if _pad_used:
		again_btn.call_deferred("grab_focus")


# ------------------------------------------------------ puck speed streak ----

func _build_trail() -> void:
	trail_mesh = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = trail_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16.0
	add_child(mi)
	for k in 2:   # 0: coloured glow, 1: dark motion-blur core
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.render_priority = k
		trail_mats.append(m)


func _update_trail(dt: float) -> void:
	trail_clock += dt   # game time, so the streak is the same length at any frame rate
	var now := trail_clock
	var free := carrier == null and state != S.MENU
	if not free or (trail_pts.size() > 0 and (trail_pts[-1][0] as Vector2).distance_to(puck_p) > 0.3):
		trail_pts.clear()   # on a stick, or the puck was just placed somewhere new
	if free:
		trail_pts.append([puck_p, now])
	while trail_pts.size() > 0 and now - float(trail_pts[0][1]) > TRAIL_T:
		trail_pts.pop_front()
	var spd := puck_v.length() if free else 0.0
	trail_k = move_toward(trail_k, smoothstep(1.2, 3.4, spd), dt * 20.0)
	trail_mesh.clear_surfaces()
	var n := trail_pts.size()
	if trail_k < 0.02 or n < 3:
		return
	var tint := Color("2ee6ff").lerp(_team_color(last_touch) if last_touch != 0 else Color("2ee6ff"), 0.5)
	for layer in 2:
		var w := PUCK_R * (2.6 if layer == 0 else 1.0)
		var col := tint if layer == 0 else Color(0.02, 0.03, 0.06)
		var amax := (0.8 if layer == 0 else 0.8) * trail_k
		var y := PUCK_H * (0.35 if layer == 0 else 0.6)
		trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, trail_mats[layer])
		for i in n:
			var p: Vector2 = trail_pts[i][0]
			if i == n - 1:
				p = puck_p
			var d: Vector2 = (trail_pts[mini(i + 1, n - 1)][0] as Vector2) - (trail_pts[maxi(i - 1, 0)][0] as Vector2)
			if d.length() < 1e-5:
				d = puck_v
			var perp := Vector2(-d.y, d.x).normalized()
			var t := float(i) / float(n - 1)
			var ww := w * lerpf(0.12, 1.0, t)
			var c := Color(col.r, col.g, col.b, amax * pow(t, 1.4))
			trail_mesh.surface_set_color(c)
			trail_mesh.surface_add_vertex(Vector3(p.x - perp.x * ww, y, p.y - perp.y * ww))
			trail_mesh.surface_set_color(c)
			trail_mesh.surface_add_vertex(Vector3(p.x + perp.x * ww, y, p.y + perp.y * ww))
		trail_mesh.surface_end()


func _process(delta: float) -> void:
	_voices(delta)
	puck_node.position = Vector3(puck_p.x, 0, puck_p.y)
	puck_node.rotation.y = puck_spin
	_update_trail(delta)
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
	if beauty:
		ui_layer.visible = false
		cam.h_offset = 0.0
		cam.position = Vector3(0.75, 0.42, 1.25)
		cam.look_at(Vector3(0.05, 0.02, 0.35))
	elif state == S.MENU and view < 0:
		var a := Time.get_ticks_msec() / 1000.0 * 0.08
		cam.position = Vector3(sin(a) * 1.7, 0.85, cos(a) * 1.7)
		cam.look_at(Vector3(0, 0.0, 0))
		cam.h_offset = 0.0
	else:
		cam.h_offset = 0.0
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
	_update_scoreboard()
	l_hint.visible = (state == S.PLAY or state == S.FACEOFF) and not qs_clip
	pass_btn.visible = mode == M.SUPER and (state == S.PLAY or state == S.FACEOFF) and DisplayServer.is_touchscreen_available()
	shoot_btn.visible = pass_btn.visible
	if demo and OS.has_feature("web"):
		var inside := absf(puck_p.x) < Table.W / 2 + 0.01 and absf(puck_p.y) < Table.L / 2 + 0.01
		JavaScriptBridge.eval("window.__th={state:%d,red:%d,blue:%d,px:%.3f,pz:%.3f,speed:%.2f,inside:%s,shots:%d,nudges:%d,spins:%d,touch:%d,saves:%d,blocks:%d,mode:%d,carrier:%s,passes:%d,cuts:%d}" % [state, score[0], score[1], puck_p.x, puck_p.y, puck_v.length(), str(inside), n_shots, n_nudges, n_spins, n_touch, n_saves, n_blocks, mode, "0" if carrier == null else str(int(carrier["team"])), n_passes, n_cuts])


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
