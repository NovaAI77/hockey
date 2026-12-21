extends Node3D
## Cartoon goalie: positions on the angle, reads the shooter, reacts to shots with
## glove, blocker, butterfly and stick saves. Every body part is a physics body, so
## saves are real collisions with the puck.

const U = preload("res://util.gd")
const RigScript = preload("res://rig.gd")
const Gear = preload("res://equipment.gd")

const GLOVE_READY := Vector3(0.52, 0.8, 0.24)
const BLOCKER_READY := Vector3(-0.52, 0.76, 0.24)
const STICK_READY := Vector3(-0.32, 0.0, 0.42)

var level := 0
var base_x := 0.0
var base_target := 0.0
var slide_speed := 3.0
var depth := 1.2
var bf := 0.0
var bf_target := 0.0
var body_shift := 0.0
var shift_target := 0.0
var lean := 0.0
var lean_t := 0.0
var glove_p := GLOVE_READY
var glove_t := GLOVE_READY
var blocker_p := BLOCKER_READY
var blocker_t := BLOCKER_READY
var stick_p := STICK_READY
var stick_t := STICK_READY
var saving := false
var react := -1.0
var save_pt := Vector3.ZERO
var bite_timer := 0.0
var bite_x := 0.0
var t := 0.0
var parts := {}
var bodies: Array = []
var model: Node3D
var rig = null
var ms := 1.0
var g_glove: Node3D
var g_blocker: Node3D
var g_stick: Node3D
var glove_closed := 0.0


func _ready() -> void:
	var jersey := U.toon(Color("e63946"))
	var jersey2 := U.toon(Color("e63946"), false)
	var white := U.toon(Color("f7f7f2"))
	var dark := U.toon(Color("1f2033"))
	var gold := U.toon(Color("ffb703"))
	var navy := U.toon(Color("1d3557"))

	# body: chunky chest protector + jersey
	var b := _part("body", Vector3(0.7, 0.8, 0.42))
	U.mi(U.capsule(0.37, 1.0), jersey, b)
	U.mi(U.cyl(0.375, 0.09), U.toon(Color.WHITE, false), b, Vector3(0, -0.22, 0))
	U.mi(U.cyl(0.375, 0.05), navy, b, Vector3(0, -0.12, 0))
	# shoulders
	for s in [1, -1]:
		U.mi(U.sphere(0.2), jersey, b, Vector3(s * 0.36, 0.3, 0))
	var num := Label3D.new()
	num.text = "1"
	num.font_size = 120
	num.outline_size = 24
	num.modulate = Color.WHITE
	num.outline_modulate = Color("1d3557")
	num.position = Vector3(0, 0.05, 0.38)
	num.pixel_size = 0.004
	b.add_child(num)

	# head: big round mask with cage and eyes
	var h := _part("head", Vector3(0.4, 0.42, 0.4))
	U.mi(U.sphere(0.25), white, h)
	U.mi(U.sphere(0.255), U.toon(Color("e63946"), false), h, Vector3(0, 0.03, -0.02)).scale = Vector3(1, 0.55, 1)
	for i in 4:
		U.mi(U.box(Vector3(0.3, 0.022, 0.03)), dark, h, Vector3(0, -0.12 + i * 0.065, 0.22))
	for s in [1, -1]:
		U.mi(U.box(Vector3(0.022, 0.24, 0.03)), dark, h, Vector3(s * 0.07, -0.02, 0.225))
		var eye := U.mi(U.sphere(0.045), U.toon(Color.WHITE, false), h, Vector3(s * 0.08, 0.04, 0.19))
		U.mi(U.sphere(0.022), U.unshaded(Color("111111")), eye, Vector3(0, 0, 0.03))

	# leg pads
	for s in [1, -1]:
		var p := _part("pad" + ("L" if s > 0 else "R"), Vector3(0.3, 0.7, 0.26))
		U.mi(U.box(Vector3(0.3, 0.7, 0.26)), white, p)
		U.mi(U.box(Vector3(0.31, 0.07, 0.27)), jersey2, p, Vector3(0, 0.16, 0))
		U.mi(U.box(Vector3(0.31, 0.07, 0.27)), jersey2, p, Vector3(0, -0.12, 0))
		U.mi(U.box(Vector3(0.2, 0.08, 0.32)), dark, p, Vector3(0, -0.36, 0.03))

	# catching glove (goalie's left = +x = shooter's right)
	var g := _part("glove", Vector3(0.34, 0.34, 0.16))
	U.mi(U.cyl(0.19, 0.12), gold, g, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	U.mi(U.cyl(0.12, 0.13), U.toon(Color("c98a00"), false), g, Vector3(0, 0, 0.005), Vector3(PI / 2, 0, 0))
	# blocker
	var bl := _part("blocker", Vector3(0.12, 0.4, 0.3))
	U.mi(U.box(Vector3(0.1, 0.4, 0.3)), navy, bl)
	U.mi(U.box(Vector3(0.11, 0.1, 0.31)), white, bl, Vector3(0, 0.08, 0))
	# goalie stick paddle on the ice
	var st := _part("stick", Vector3(0.6, 0.09, 0.08))
	U.mi(U.box(Vector3(0.6, 0.08, 0.06)), dark, st)
	U.mi(U.box(Vector3(0.05, 0.5, 0.05)), U.toon(Color("8d5a2b")), st, Vector3(0.28, 0.27, -0.04), Vector3(0, 0, -0.25))
	_setup_model()
	reset(0)


func _setup_model() -> void:
	if not ResourceLoader.exists("res://models/goalie.glb"):
		return
	var ps: PackedScene = load("res://models/goalie.glb")
	model = ps.instantiate()
	ms = 1.75 / 1.5
	model.scale = Vector3.ONE * ms
	add_child(model)
	rig = RigScript.new()
	if not rig.setup(model):
		rig = null
		model.queue_free()
		return
	for k in parts:
		for c in (parts[k] as Node).get_children():
			if c is GeometryInstance3D:
				(c as GeometryInstance3D).visible = false
	# the model's own gloves would poke out from under the trapper and blocker
	rig.shrink = {"LeftHand": 0.05, "RightHand": 0.05}
	g_glove = Gear.trapper()
	g_blocker = Gear.blocker()
	g_stick = Gear.goalie_stick()
	for gn in [g_glove, g_blocker]:
		(gn as Node3D).scale = Vector3.ONE * 1.15
	add_child(g_glove)
	add_child(g_blocker)
	add_child(g_stick)
	(((parts["glove"] as Node).get_child(0) as CollisionShape3D).shape as BoxShape3D).size = Vector3(0.38, 0.44, 0.16)
	(((parts["blocker"] as Node).get_child(0) as CollisionShape3D).shape as BoxShape3D).size = Vector3(0.27, 0.45, 0.09)
	(((parts["stick"] as Node).get_child(0) as CollisionShape3D).shape as BoxShape3D).size = Vector3(0.44, 0.11, 0.07)
	var shin: float = rig.bone_len("LeftLeg", "LeftFoot") * ms
	for pn in ["padL", "padR"]:
		var cs: CollisionShape3D = (parts[pn] as Node).get_child(0)
		(cs.shape as BoxShape3D).size = Vector3(0.32, shin + 0.22, 0.3)


func _part(n: String, size: Vector3) -> AnimatableBody3D:
	var ab := AnimatableBody3D.new()
	ab.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	ab.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35
	pm.friction = 0.4
	ab.physics_material_override = pm
	add_child(ab)
	parts[n] = ab
	bodies.append(ab)
	return ab


func reset(lv: int) -> void:
	level = lv
	base_x = 0.0
	base_target = 0.0
	depth = 1.2
	bf = 0.0
	bf_target = 0.0
	body_shift = 0.0
	shift_target = 0.0
	lean = 0.0
	lean_t = 0.0
	glove_t = GLOVE_READY
	blocker_t = BLOCKER_READY
	stick_t = STICK_READY
	saving = false
	react = -1.0
	bite_timer = 0.0


## Before the shot: play the angle and read the shooter.
func track(puck_pos: Vector3, aim: Vector3, winding: bool, delta: float) -> void:
	if saving:
		return
	var d := clampf(0.5 + puck_pos.z * 0.05, 0.65, 1.3)
	depth = move_toward(depth, d, delta * 1.6)
	var tx := puck_pos.x * depth / maxf(puck_pos.z, 1.0)
	if winding:
		# better goalies read where you're looking
		tx += clampf(aim.x * 0.05 * level, -0.35, 0.35)
	if bite_timer > 0.0:
		bite_timer -= delta
		tx = bite_x
		bf_target = 0.8
		slide_speed = 6.0
	else:
		bf_target = 0.0
		slide_speed = 3.0 + level * 0.25
	base_target = tx
	shift_target = 0.0
	lean_t = 0.0
	glove_t = GLOVE_READY
	blocker_t = BLOCKER_READY
	stick_t = STICK_READY


## The shooter faked: commit hard to one side for a moment.
func bite(dir: float) -> void:
	if saving:
		return
	bite_timer = 0.5
	bite_x = clampf(base_x + dir * 0.7, -1.0, 1.0)


func start_save(pos: Vector3, vel: Vector3) -> void:
	saving = true
	var r := maxf(0.075, 0.25 - level * 0.015)
	if bite_timer > 0.0:
		r += 0.15 # caught leaning
	react = r
	var tt := (pos.z - depth) / maxf(0.1, -vel.z)
	var p := pos + vel * tt + Vector3(0, -4.9, 0) * tt * tt
	var noise := maxf(0.05, 0.3 - level * 0.02)
	p.x += randf_range(-noise, noise)
	p.y += randf_range(-noise, noise) * 0.7
	save_pt = p


func poke() -> void:
	saving = true
	stick_t = Vector3(-0.2, 0.0, 1.9)
	bf_target = 0.6


func beaten() -> void:
	saving = true
	lean_t = 0.45 if randf() < 0.5 else -0.45
	bf_target = 1.0


func _commit() -> void:
	var l := save_pt - Vector3(base_x, 0, depth)
	slide_speed = 4.5 + level * 0.45
	var push := clampf(l.x * 0.55, -0.45, 0.45)
	base_target = base_x + push
	var lx := l.x - push
	if l.y < 0.42:
		bf_target = 1.0
		stick_t = Vector3(clampf(lx - 0.2, -0.8, 0.5), 0.0, 0.42)
		shift_target = clampf(lx * 0.4, -0.25, 0.25)
	elif lx > 0.1:
		glove_t = _reach(Vector3(0.2, 1.12, 0.2), Vector3(lx, l.y, 0.26), 0.95)
		lean_t = -clampf(lx * 0.45, 0.0, 0.35)
		if l.y < 0.75:
			bf_target = 0.6
	elif lx < -0.1:
		blocker_t = _reach(Vector3(-0.2, 1.08, 0.2), Vector3(lx, l.y, 0.26), 0.9)
		lean_t = clampf(-lx * 0.45, 0.0, 0.35)
		if l.y < 0.75:
			bf_target = 0.6
	else:
		shift_target = clampf(lx, -0.22, 0.22)
		bf_target = 0.35 if l.y < 0.8 else 0.0
		glove_t = Vector3(0.28, clampf(l.y, 0.5, 1.25), 0.32)


func _reach(shoulder: Vector3, target: Vector3, r: float) -> Vector3:
	var v := target - shoulder
	if v.length() > r:
		v = v.normalized() * r
	return shoulder + v


func _physics_process(delta: float) -> void:
	t += delta
	if react > 0.0:
		react -= delta
		if react <= 0.0:
			_commit()
	var k := 1.0 - exp(-delta * (11.0 + level * 1.3))
	bf = lerpf(bf, bf_target, 1.0 - exp(-delta * 16.0))
	glove_p = glove_p.lerp(glove_t, k)
	blocker_p = blocker_p.lerp(blocker_t, k)
	stick_p = stick_p.lerp(stick_t, k)
	body_shift = lerpf(body_shift, shift_target, k)
	lean = lerpf(lean, lean_t, k)
	base_x = move_toward(base_x, base_target, slide_speed * delta)
	position = Vector3(base_x, 0, depth)

	var by := lerpf(0.98, 0.66, bf)
	var bob := 0.0 if saving else sin(t * 3.2) * 0.015
	var drop := by - 0.98
	var gp := glove_p
	var bp := blocker_p
	if not saving:
		gp.y += drop * 0.8
		bp.y += drop * 0.8
	if rig != null:
		_pose_model(gp, bp, bob)
		return
	_pose("body", Vector3(body_shift, by + bob, 0), Vector3(0, 0, lean))
	_pose("head", Vector3(body_shift - lean * 0.6, by + 0.66 + bob, 0.03), Vector3(0, 0, lean))
	for s in [1.0, -1.0]:
		var stand := Vector3(s * 0.19, 0.36, 0.14)
		var fly := Vector3(s * 0.48, 0.15, 0.12)
		var pp := stand.lerp(fly, bf) + Vector3(body_shift * 0.6, 0, 0)
		_pose("padL" if s > 0 else "padR", pp, Vector3(0, 0, -s * 1.45 * bf))
	_pose("glove", gp + Vector3(body_shift, 0, 0), Vector3(0, 0, -0.3))
	_pose("blocker", bp + Vector3(body_shift, 0, 0), Vector3(0, 0, 0.2))
	_pose("stick", stick_p + Vector3(body_shift, 0, 0), Vector3.ZERO)


## Pose the Meshy goalie's skeleton, then move the collision parts onto its bones.
func _pose_model(gp: Vector3, bp: Vector3, bob: float) -> void:
	var s := ms
	rig.begin()
	var drop_m := lerpf(0.06, 0.46, bf) - bob
	rig.shift("Hips", Vector3(body_shift, -drop_m, 0) / s)
	rig.turn("Spine02", Vector3(1, 0, 0), 0.3 + bf * 0.12)
	rig.turn("Spine02", Vector3(0, 0, 1), lean)
	rig.turn("Head", Vector3(1, 0, 0), -0.3)
	for sd in [1.0, -1.0]:
		var side: float = sd
		var L := "Left" if side > 0 else "Right"
		var thigh := Vector3(side * 0.25, -1.0, 0.35).normalized().slerp(Vector3(side * 0.35, -0.45, 0.85).normalized(), bf)
		var shin := Vector3(side * 0.08, -1.0, -0.25).normalized().slerp(Vector3(side * 1.0, -0.12, -0.3).normalized(), bf)
		rig.aim(L + "UpLeg", L + "Leg", thigh)
		rig.aim(L + "Leg", L + "Foot", shin)
		rig.aim(L + "Foot", L + "ToeBase", Vector3(side * 0.4 * bf, -0.25, 1.0).normalized())
	rig.reach("LeftArm", "LeftForeArm", "LeftHand", (gp + Vector3(body_shift, 0, 0)) / s, Vector3(0.6, -1.0, -0.4))
	rig.reach("RightArm", "RightForeArm", "RightHand", (bp + Vector3(body_shift, 0, 0)) / s, Vector3(-0.6, -1.0, -0.4))
	rig.apply()
	rig.compute()
	_pose("body", rig.pos("Spine01") * s, Vector3(0, 0, lean))
	_pose("head", rig.pos("Head") * s + Vector3(0, 0.14, 0), Vector3(0, 0, lean))
	for sd in [1.0, -1.0]:
		var L2 := "Left" if sd > 0 else "Right"
		var a: Vector3 = rig.pos(L2 + "Leg") * s
		var b: Vector3 = rig.pos(L2 + "Foot") * s
		var dir := (a - b).normalized()
		var pb: AnimatableBody3D = parts["padL" if sd > 0 else "padR"]
		pb.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), (a + b) * 0.5 + Vector3(0, 0, 0.06))
	# trapper on the left hand, pocket facing the shooter
	var hl: Vector3 = rig.pos("LeftHand") * s
	var fal: Vector3 = (hl - rig.pos("LeftForeArm") * s).normalized()
	var gb := _gear_basis(fal, 0.45)
	glove_closed = move_toward(glove_closed, 0.0, 0.02)
	var gpos := hl + gb.y * 0.07 + gb.z * 0.03
	g_glove.transform = Transform3D(gb.scaled(Vector3(1.15, 1.15 * (1.0 - glove_closed * 0.25), 1.15)), gpos)
	(parts["glove"] as AnimatableBody3D).transform = Transform3D(gb, gpos + gb.y * 0.04)
	# blocker on the right hand, board facing the shooter
	var hr: Vector3 = rig.pos("RightHand") * s
	var far: Vector3 = (hr - rig.pos("RightForeArm") * s).normalized()
	var bb := _gear_basis(far, 0.35)
	var bpos := hr + bb.y * 0.03 - bb.x * 0.04
	g_blocker.transform = Transform3D(bb.scaled(Vector3.ONE * 1.15), bpos)
	(parts["blocker"] as AnimatableBody3D).transform = Transform3D(bb, bpos + bb * Vector3(-0.035, 0.035, 0.06))
	# stick: held in the blocker hand, heel on the ice in front of the pads
	var heel := stick_p + Vector3(body_shift, 0, 0)
	heel.y = 0.0
	var up := (hr - heel)
	if up.length() < 0.2:
		up = Vector3.UP
	up = up.normalized()
	var sx := Vector3(1, 0, 0) - up * up.x
	sx = sx.normalized()
	var sb := Basis(sx, up, sx.cross(up).normalized())
	g_stick.transform = Transform3D(sb, heel)
	(parts["stick"] as AnimatableBody3D).transform = Transform3D(sb, heel + sb * Vector3(0.2, 0.05, 0.0))


## Gear faces the shooter (+Z) with its long axis following the forearm a bit.
func _gear_basis(forearm: Vector3, follow: float) -> Basis:
	var y := (Vector3.UP * (1.0 - follow) + forearm * follow).normalized()
	var z := Vector3(0, 0, 1)
	z = (z - y * z.dot(y)).normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


func part_name(body: Object) -> String:
	for k in parts:
		if parts[k] == body:
			return k
	return ""


## Puck caught: where it sits in the glove (goalie-local -> world).
func glove_pocket() -> Vector3:
	if g_glove:
		return g_glove.global_transform * Vector3(0.01, 0.05, 0.06)
	return (parts["glove"] as Node3D).global_position


func _pose(n: String, p: Vector3, r: Vector3) -> void:
	var b: AnimatableBody3D = parts[n]
	b.position = p
	b.rotation = r


func is_part(body: Object) -> bool:
	return bodies.has(body)
