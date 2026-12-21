extends RefCounted
## Hand-built hockey gear: goalie trapper, blocker, goalie stick, player stick.
## Each returns a Node3D whose local frame is documented so it can be placed exactly.

const U = preload("res://util.gd")


## Catching glove. Origin = palm. Pocket opens toward +Z, fingers point +Y.
static func trapper() -> Node3D:
	var g := Node3D.new()
	var white := U.toon(Color("f7f7f2"), true, 0.012)
	var red := U.toon(Color("e63946"), true, 0.012)
	var tan := U.toon(Color("c9874a"), false)
	var lace := U.toon(Color("7a4a24"), false)
	var outline := PackedVector2Array([
		Vector2(-0.09, -0.15), Vector2(0.08, -0.15), Vector2(0.14, -0.06), Vector2(0.165, 0.06),
		Vector2(0.15, 0.17), Vector2(0.08, 0.235), Vector2(-0.02, 0.24), Vector2(-0.1, 0.2),
		Vector2(-0.165, 0.11), Vector2(-0.17, 0.0), Vector2(-0.14, -0.08)])
	U.mi(U.extrude(outline, 0.08), white, g, Vector3(0, 0, -0.01))
	# red trim around the edge
	var trim := U.mi(U.extrude(outline, 0.03), red, g, Vector3(0, 0, -0.06))
	trim.scale = Vector3(1.07, 1.07, 1)
	# pocket + T-trap web
	var pocket := U.mi(U.cyl(0.085, 0.03), tan, g, Vector3(0.01, 0.05, 0.035), Vector3(PI / 2, 0, 0))
	pocket.scale = Vector3(1.0, 1.0, 1.25)
	U.mi(U.box(Vector3(0.035, 0.16, 0.02)), lace, g, Vector3(-0.1, 0.12, 0.04), Vector3(0, 0, 0.5))
	U.mi(U.box(Vector3(0.12, 0.03, 0.02)), lace, g, Vector3(-0.08, 0.17, 0.042), Vector3(0, 0, 0.5))
	# finger ridges on the back
	for i in 3:
		U.mi(U.capsule(0.022, 0.2), white, g, Vector3(0.03 + i * 0.045, 0.1, -0.055))
	# cuff
	U.mi(U.box(Vector3(0.17, 0.11, 0.13)), white, g, Vector3(0.0, -0.2, -0.02))
	U.mi(U.box(Vector3(0.175, 0.035, 0.135)), red, g, Vector3(0.0, -0.2, -0.02))
	return g


## Blocker. Origin = hand. Board faces +Z, long side along +Y.
static func blocker() -> Node3D:
	var g := Node3D.new()
	var white := U.toon(Color("f7f7f2"), true, 0.012)
	var red := U.toon(Color("e63946"), false)
	var blue := U.toon(Color("1d3557"), false)
	var dark := U.toon(Color("2a2a3a"), true, 0.01)
	U.mi(U.extrude(U.rrect(0.22, 0.38, 0.035), 0.06), white, g, Vector3(-0.03, 0.03, 0.05))
	U.mi(U.box(Vector3(0.225, 0.05, 0.062)), red, g, Vector3(-0.03, 0.15, 0.052))
	U.mi(U.box(Vector3(0.225, 0.025, 0.062)), blue, g, Vector3(-0.03, 0.11, 0.052))
	U.mi(U.box(Vector3(0.225, 0.05, 0.062)), red, g, Vector3(-0.03, -0.09, 0.052))
	# the glove part that holds the stick, behind the board
	U.mi(U.capsule(0.06, 0.2), dark, g, Vector3(0.0, -0.02, -0.03), Vector3(0, 0, PI / 2))
	U.mi(U.box(Vector3(0.12, 0.1, 0.11)), white, g, Vector3(0.02, -0.15, -0.03))
	return g


## Goalie stick. Origin = heel (bottom of the paddle, on the ice).
## Blade runs along +X, paddle and shaft go up +Y, face toward +Z.
static func goalie_stick() -> Node3D:
	var g := Node3D.new()
	var wood := U.toon(Color("e9c48a"), true, 0.01)
	var black := U.toon(Color("1f2033"), true, 0.01)
	var tape := U.toon(Color("fafafa"), false)
	var red := U.toon(Color("e63946"), false)
	# blade: tapers toward the toe
	var blade := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.4, 0.0), Vector2(0.42, 0.03), Vector2(0.41, 0.075), Vector2(0.0, 0.095)])
	U.mi(U.extrude(blade, 0.025), black, g)
	U.mi(U.box(Vector3(0.28, 0.075, 0.028)), tape, g, Vector3(0.2, 0.045, 0))
	# paddle
	U.mi(U.box(Vector3(0.1, 0.66, 0.035)), black, g, Vector3(0.0, 0.33 + 0.07, 0))
	U.mi(U.box(Vector3(0.087, 0.06, 0.032)), red, g, Vector3(0.0, 0.62, 0))
	# shaft + knob
	U.mi(U.box(Vector3(0.035, 0.6, 0.03)), wood, g, Vector3(0.0, 0.73 + 0.3, 0))
	U.mi(U.box(Vector3(0.04, 0.09, 0.034)), tape, g, Vector3(0.0, 1.3, 0))
	return g


## Player stick. Origin = heel. Shaft runs along local +Y; the blade sits at the
## stick's lie angle, pointing along BLADE_DIR (local), face toward local +Z.
const BLADE_DIR := Vector3(0.88, -0.47, 0.0)
const SHAFT_LEN := 1.45

static func player_stick() -> Node3D:
	var g := Node3D.new()
	var shaft_mat := U.toon(Color("1f2033"), true, 0.008)
	var accent := U.toon(Color("ffb703"), false)
	var tape := U.toon(Color("fafafa"), false)
	U.mi(U.box(Vector3(0.042, SHAFT_LEN, 0.03)), shaft_mat, g, Vector3(0, SHAFT_LEN / 2, 0))
	U.mi(U.box(Vector3(0.034, 0.22, 0.024)), accent, g, Vector3(0, 0.75, 0))
	U.mi(U.box(Vector3(0.038, 0.12, 0.028)), tape, g, Vector3(0, SHAFT_LEN - 0.06, 0))
	# blade: slight curve, rotated to the lie angle
	var b := Node3D.new()
	b.basis = Basis(Vector3(0, 0, 1), atan2(BLADE_DIR.y, BLADE_DIR.x))
	g.add_child(b)
	var prof := PackedVector2Array([Vector2(-0.01, -0.02), Vector2(0.27, -0.035), Vector2(0.3, -0.005), Vector2(0.29, 0.04), Vector2(-0.01, 0.045)])
	var bm := U.mi(U.extrude(prof, 0.016), shaft_mat, b)
	bm.rotation = Vector3(0, 0, 0.0)
	U.mi(U.box(Vector3(0.2, 0.06, 0.018)), tape, b, Vector3(0.15, 0.005, 0))
	return g


## World/parent-space basis for a player stick whose shaft points along `up` and
## whose blade toe should point (roughly) along `toe`.
static func stick_basis(up: Vector3, toe: Vector3) -> Basis:
	var y := up.normalized()
	var c := BLADE_DIR.x
	var s := -BLADE_DIR.y
	var x := (toe.normalized() + y * s) / c
	x = (x - y * x.dot(y)).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


## Player hockey glove. Origin = wrist, fingers along +Y, palm toward +Z.
static func player_glove(main: Color, trim: Color) -> Node3D:
	var g := Node3D.new()
	var m := U.toon(main, true, 0.01)
	var t := U.toon(trim, false)
	var palm := U.toon(Color("6b4a2f"), false)
	U.mi(U.cyl(0.075, 0.13, 0.085), m, g, Vector3(0, -0.02, 0))         # cuff
	U.mi(U.cyl(0.078, 0.03), t, g, Vector3(0, 0.0, 0))                  # cuff stripe
	U.mi(U.extrude(U.rrect(0.13, 0.15, 0.04), 0.085), m, g, Vector3(0, 0.12, 0))
	U.mi(U.box(Vector3(0.11, 0.1, 0.01)), palm, g, Vector3(0, 0.13, 0.045))
	for i in 3:                                                         # finger rolls
		U.mi(U.capsule(0.022, 0.13), m, g, Vector3(-0.035 + i * 0.035, 0.2, -0.01))
	U.mi(U.capsule(0.024, 0.09), m, g, Vector3(0.075, 0.1, 0.02), Vector3(0, 0, -0.6))  # thumb
	return g
