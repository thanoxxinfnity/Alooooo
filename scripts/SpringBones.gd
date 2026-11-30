class_name SpringBones
extends RefCounted
## Spring-bone (VRM style) simulation for hair, skirts, ribbons, capes and other
## secondary bones. Each bone's tail is a verlet point pulled back to its animated
## rest position, with drag, gravity and a fixed bone length.

const KEYS_HAIR := ["hair", "bangs", "twintail", "ponytail"]
const KEYS_CLOTH := ["skirt", "parka", "cape", "coat", "cloth", "cuff", "sleeve", "hood", "scarf", "dress", "robe", "mantle"]
const KEYS_SOFT := ["ribbon", "string", "tail", "ear_", "antenna", "tassel", "bow", "charm", "chain", "lace"]
const SKIP := ["eye", "brow", "lash", "finger", "index", "middle", "ring", "little", "thumb", "pinky", "bust", "breast", "toe", "end", "mouth", "jaw"]

var skel: Skeleton3D
var enabled := true
var strength := 1.0
var bones: Array = []      # Dictionary entries, parents before children
var _t := 0.0


func clear() -> void:
	bones.clear()
	skel = null


func setup(p_skel: Skeleton3D) -> void:
	clear()
	skel = p_skel
	if skel == null:
		return
	var n := skel.get_bone_count()
	var kind := PackedStringArray()
	kind.resize(n)
	for i in n:
		kind[i] = _kind(skel.get_bone_name(i))
	for i in n:
		if kind[i] == "":
			continue
		# only the last bone of a chain has no spring child; give it a virtual tail
		var child := -1
		for j in n:
			if skel.get_bone_parent(j) == i and kind[j] != "":
				child = j
				break
		var rest_local: Transform3D = skel.get_bone_pose(i)
		var tail_local := Vector3.ZERO
		if child >= 0:
			tail_local = skel.get_bone_pose(child).origin
		else:
			var plen := rest_local.origin.length()
			var d := rest_local.origin.normalized() if plen > 0.0001 else Vector3.DOWN * 0.05
			tail_local = d * maxf(plen * 0.8, 0.03)
		var gp := skel.global_transform * skel.get_bone_global_pose(i)
		var tail_w := gp * tail_local
		var length := (tail_w - gp.origin).length()
		if length < 0.0005:
			continue
		var p := _params(str(kind[i]))
		bones.append({"i": i, "parent": skel.get_bone_parent(i), "rest": rest_local,
			"rest_q": rest_local.basis.orthonormalized().get_rotation_quaternion(),
			"tail_local": tail_local, "len": length, "cur": tail_w, "prev": tail_w,
			"stiff": p[0], "drag": p[1], "grav": p[2], "kind": kind[i]})
	# order: parents first (bone indices are not guaranteed to be ordered)
	bones.sort_custom(func(a, b): return _depth(a.i) < _depth(b.i))


func _depth(i: int) -> int:
	var d := 0
	var p := skel.get_bone_parent(i)
	while p >= 0:
		d += 1
		p = skel.get_bone_parent(p)
	return d


func _kind(bone_name: String) -> String:
	var low := bone_name.to_lower()
	if ModelManager.canonical_bone(bone_name) != "":
		return ""
	for k in SKIP:
		if low.contains(k) and not low.contains("hair") and not low.contains("skirt"):
			return ""
	for k in KEYS_HAIR:
		if low.contains(k):
			return "hair"
	for k in KEYS_CLOTH:
		if low.contains(k):
			return "cloth"
	for k in KEYS_SOFT:
		if low.contains(k):
			return "soft"
	return ""


func _params(kind: String) -> Array:
	# stiffness (1/s), drag (per 1/60 s), gravity (m/s^2-ish)
	match kind:
		"hair":
			return [7.0, 0.38, 0.9]
		"cloth":
			return [16.0, 0.5, 0.5]
		_:
			return [10.0, 0.4, 0.6]


## Give every hair / cloth point a push (world-space direction), e.g. when she is touched.
func kick(world_dir: Vector3, amount: float, only_kind: String = "") -> void:
	for b in bones:
		if only_kind != "" and str(b.kind) != only_kind:
			continue
		b.cur = (b.cur as Vector3) + world_dir.normalized() * amount * float(b.len)


func step(dt: float) -> void:
	if skel == null or bones.is_empty() or not enabled:
		return
	dt = clampf(dt, 0.001, 0.04)
	var sk_xf := skel.global_transform
	var sk_inv := sk_xf.affine_inverse()
	for b in bones:
		var i: int = b.i
		var par: int = b.parent
		var par_g := Transform3D.IDENTITY if par < 0 else skel.get_bone_global_pose(par)
		var rest: Transform3D = b.rest
		# current (animated) transform of this bone with its rest rotation, in world space
		var bone_g: Transform3D = sk_xf * (par_g * Transform3D(rest.basis, rest.origin))
		var pos: Vector3 = bone_g.origin
		var rest_tail: Vector3 = bone_g * (b.tail_local as Vector3)
		var cur: Vector3 = b.cur
		var prev: Vector3 = b.prev
		var drag := pow(1.0 - float(b.drag), dt * 60.0)
		var inertia := (cur - prev) * drag
		var stiff: float = clampf(float(b.stiff) * dt / maxf(strength, 0.05), 0.0, 0.95)
		var nxt := cur + inertia
		nxt += (rest_tail - nxt) * stiff
		nxt += Vector3.DOWN * float(b.grav) * float(b.len) * dt * strength
		var dir := nxt - pos
		if dir.length() < 0.00001:
			dir = rest_tail - pos
		nxt = pos + dir.normalized() * float(b.len)
		b.prev = cur
		b.cur = nxt
		# rotate the bone so its tail points at nxt
		var to_local: Vector3 = (bone_g.basis.orthonormalized().inverse() * (nxt - pos)).normalized()
		var from_local: Vector3 = (b.tail_local as Vector3).normalized()
		if from_local.length() < 0.5 or to_local.length() < 0.5:
			continue
		var delta := Quaternion(from_local, to_local)
		var max_a := 0.9 if str(b.kind) == "hair" else 0.6      # radians from the animated rest direction
		var ang := delta.get_angle()
		if ang > max_a:
			delta = Quaternion.IDENTITY.slerp(delta, max_a / ang)
			# keep the verlet point consistent with the clamped direction
			b.cur = pos + (bone_g.basis.orthonormalized() * (delta * from_local)).normalized() * float(b.len)
		skel.set_bone_pose_rotation(i, (b.rest_q as Quaternion) * delta)
