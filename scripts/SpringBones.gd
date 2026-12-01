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
var bones: Array = []        # metadata only: {i, kind} (ordered parents first)

# packed per-bone data (fast path)
var _n := 0
var _idx := PackedInt32Array()
var _par := PackedInt32Array()
var _par_slot := PackedInt32Array()   # index into the spring arrays when the parent is also a spring bone, else -1
var _rest_o := PackedVector3Array()
var _rest_scale := PackedVector3Array()
var _rest_q: Array = []
var _tail_l := PackedVector3Array()
var _len := PackedFloat32Array()
var _cur := PackedVector3Array()
var _prev := PackedVector3Array()
var _stiff := PackedFloat32Array()
var _drag := PackedFloat32Array()
var _grav := PackedFloat32Array()
var _max_a := PackedFloat32Array()
var _kind := PackedStringArray()
var _gt: Array = []                    # per-frame global transform of each spring bone


func clear() -> void:
	bones.clear()
	_n = 0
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
		kind[i] = _kind_of(skel.get_bone_name(i))
	var tmp: Array = []
	for i in n:
		if kind[i] == "":
			continue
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
		tmp.append({"i": i, "parent": skel.get_bone_parent(i), "rest": rest_local, "tail_local": tail_local,
			"len": length, "cur": tail_w, "stiff": p[0], "drag": p[1], "grav": p[2], "kind": kind[i], "depth": _depth(i)})
	tmp.sort_custom(func(a, b): return a.depth < b.depth)
	_n = tmp.size()
	var slot_of := {}
	for k in _n:
		slot_of[tmp[k].i] = k
	_idx.resize(_n)
	_par.resize(_n)
	_par_slot.resize(_n)
	_rest_o.resize(_n)
	_rest_scale.resize(_n)
	_tail_l.resize(_n)
	_len.resize(_n)
	_cur.resize(_n)
	_prev.resize(_n)
	_stiff.resize(_n)
	_drag.resize(_n)
	_grav.resize(_n)
	_max_a.resize(_n)
	_kind.resize(_n)
	_rest_q.clear()
	_gt.clear()
	for k in _n:
		var e: Dictionary = tmp[k]
		_idx[k] = e.i
		_par[k] = e.parent
		_par_slot[k] = int(slot_of.get(e.parent, -1))
		var rest: Transform3D = e.rest
		_rest_o[k] = rest.origin
		_rest_scale[k] = rest.basis.get_scale()
		_rest_q.append(rest.basis.orthonormalized().get_rotation_quaternion())
		_tail_l[k] = e.tail_local
		_len[k] = e.len
		_cur[k] = e.cur
		_prev[k] = e.cur
		_stiff[k] = e.stiff
		_drag[k] = e.drag
		_grav[k] = e.grav
		_kind[k] = e.kind
		_max_a[k] = 0.9 if str(e.kind) == "hair" else 0.6
		_gt.append(Transform3D.IDENTITY)
		bones.append({"i": e.i, "kind": e.kind, "rest_q": _rest_q[k]})


func _depth(i: int) -> int:
	var d := 0
	var p := skel.get_bone_parent(i)
	while p >= 0:
		d += 1
		p = skel.get_bone_parent(p)
	return d


func _kind_of(bone_name: String) -> String:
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
	var d := world_dir.normalized() * amount
	for k in _n:
		if only_kind != "" and _kind[k] != only_kind:
			continue
		_cur[k] = _cur[k] + d * _len[k]


func step(dt: float) -> void:
	if skel == null or _n == 0 or not enabled:
		return
	dt = clampf(dt, 0.001, 0.05)
	var sk_xf := skel.global_transform
	var grav_s := dt * strength
	var stiff_div := maxf(strength, 0.05)
	var pow_e := dt * 60.0
	var parent_cache := {}
	for k in _n:
		var par := _par[k]
		var pslot := _par_slot[k]
		var par_g: Transform3D
		if pslot >= 0:
			par_g = _gt[pslot]
		elif par < 0:
			par_g = Transform3D.IDENTITY
		elif parent_cache.has(par):
			par_g = parent_cache[par]
		else:
			par_g = skel.get_bone_global_pose(par)
			parent_cache[par] = par_g
		# rest rotation + scale at this bone, under the (animated) parent
		var rq: Quaternion = _rest_q[k]
		var local_basis := Basis(rq) * Basis.from_scale(_rest_scale[k])
		var bone_g := par_g * Transform3D(local_basis, _rest_o[k])
		var wg := sk_xf * bone_g
		var pos := wg.origin
		var rest_tail := wg * _tail_l[k]
		var cur := _cur[k]
		var prev := _prev[k]
		var inertia := (cur - prev) * pow(1.0 - _drag[k], pow_e)
		var stiff := clampf(_stiff[k] * dt / stiff_div, 0.0, 0.95)
		var nxt := cur + inertia
		nxt += (rest_tail - nxt) * stiff
		nxt.y -= _grav[k] * _len[k] * grav_s
		var dir := nxt - pos
		if dir.length_squared() < 0.0000001:
			dir = rest_tail - pos
		nxt = pos + dir.normalized() * _len[k]
		var wb := wg.basis.orthonormalized()
		var to_local := (wb.inverse() * (nxt - pos)).normalized()
		var from_local := _tail_l[k].normalized()
		var delta := Quaternion(from_local, to_local)
		var ang := delta.get_angle()
		if ang > _max_a[k]:
			delta = Quaternion.IDENTITY.slerp(delta, _max_a[k] / ang)
			nxt = pos + (wb * (delta * from_local)).normalized() * _len[k]
		_prev[k] = cur
		_cur[k] = nxt
		var new_q := rq * delta
		skel.set_bone_pose_rotation(_idx[k], new_q)
		# global transform of this bone with the rotation we just applied (for its children)
		_gt[k] = par_g * Transform3D(Basis(new_q) * Basis.from_scale(_rest_scale[k]), _rest_o[k])
