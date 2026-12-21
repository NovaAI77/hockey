extends RefCounted
## Procedural posing for a Meshy humanoid rig: aim bones at directions, simple
## two-bone IK for arms, and bone positions in model space. Poses are computed
## here (rest pose + our changes) and written to the Skeleton3D each frame.

var sk: Skeleton3D
var model: Node3D
var n := 0
var idx := {}
var parent := PackedInt32Array()
var rest: Array = []
var local: Array = []
var glob: Array = []
var to_model := Transform3D()   # skeleton space -> model space
var to_skel := Transform3D()
var shrink := {}   # bone name -> scale (hide baked-in parts under gear)


func setup(m: Node3D) -> bool:
	model = m
	var found := m.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return false
	sk = found[0]
	var t := Transform3D()
	var node: Node = sk
	while node != m and node != null:
		t = (node as Node3D).transform * t
		node = node.get_parent()
	to_model = t
	to_skel = t.affine_inverse()
	n = sk.get_bone_count()
	for i in n:
		idx[sk.get_bone_name(i)] = i
		parent.append(sk.get_bone_parent(i))
		rest.append(sk.get_bone_rest(i))
	local = rest.duplicate()
	glob = rest.duplicate()
	return true


func has(b: String) -> bool:
	return idx.has(b)


func begin() -> void:
	local = rest.duplicate()


func compute() -> void:
	for i in n:
		var p := parent[i]
		glob[i] = (glob[p] as Transform3D) * (local[i] as Transform3D) if p >= 0 else local[i]


func _pglob(i: int) -> Transform3D:
	var p := parent[i]
	return glob[p] if p >= 0 else Transform3D()


## Rotate bone `b` so the direction to `child` points along `dir` (model space).
func aim(b: String, child: String, dir: Vector3) -> void:
	if not (idx.has(b) and idx.has(child)) or dir.length() < 0.0001:
		return
	compute()
	var i: int = idx[b]
	var c: int = idx[child]
	var g: Transform3D = glob[i]
	var cur := (g.basis * (rest[c] as Transform3D).origin).normalized()
	var want := (to_skel.basis * dir).normalized()
	if cur.dot(want) > 0.99999:
		return
	var q := Quaternion(cur, want)
	var nb := Basis(q) * g.basis
	var lt: Transform3D = local[i]
	lt.basis = _pglob(i).basis.inverse() * nb
	local[i] = lt


## Rotate bone `b` by `angle` around a model-space axis.
func turn(b: String, axis: Vector3, angle: float) -> void:
	if not idx.has(b) or absf(angle) < 0.00001:
		return
	compute()
	var i: int = idx[b]
	var g: Transform3D = glob[i]
	var ax := (to_skel.basis * axis).normalized()
	var nb := Basis(ax, angle) * g.basis
	var lt: Transform3D = local[i]
	lt.basis = _pglob(i).basis.inverse() * nb
	local[i] = lt


## Move bone `b` by a model-space offset.
func shift(b: String, delta: Vector3) -> void:
	if not idx.has(b):
		return
	compute()
	var i: int = idx[b]
	var lt: Transform3D = local[i]
	lt.origin += _pglob(i).basis.inverse() * (to_skel.basis * delta)
	local[i] = lt


## Model-space position of a bone (call compute() first).
func pos(b: String) -> Vector3:
	return to_model * (glob[idx[b]] as Transform3D).origin


func bone_len(a: String, b: String) -> float:
	compute()
	return pos(a).distance_to(pos(b))


## Two-bone IK: put the `hand` of chain arm->fore->hand at `target` (model space).
func reach(arm: String, fore: String, hand: String, target: Vector3, pole: Vector3) -> void:
	if not (idx.has(arm) and idx.has(fore) and idx.has(hand)):
		return
	compute()
	var s := pos(arm)
	var a := pos(arm).distance_to(pos(fore))
	var bl := pos(fore).distance_to(pos(hand))
	var to := target - s
	var d := clampf(to.length(), absf(a - bl) + 0.001, a + bl - 0.001)
	var dn := to.normalized()
	var cos_a := clampf((a * a + d * d - bl * bl) / (2.0 * a * d), -1.0, 1.0)
	var ang := acos(cos_a)
	var perp := (pole - dn * pole.dot(dn))
	if perp.length() < 0.001:
		perp = Vector3.UP.cross(dn)
	perp = perp.normalized()
	var elbow := s + (dn * cos(ang) + perp * sin(ang)) * a
	aim(arm, fore, elbow - s)
	compute()
	aim(fore, hand, (s + dn * d) - pos(fore))


func apply() -> void:
	for i in n:
		var lt: Transform3D = local[i]
		sk.set_bone_pose_position(i, lt.origin)
		sk.set_bone_pose_rotation(i, lt.basis.get_rotation_quaternion())
		var bn := sk.get_bone_name(i)
		sk.set_bone_pose_scale(i, Vector3.ONE * float(shrink[bn]) if shrink.has(bn) else Vector3.ONE)
