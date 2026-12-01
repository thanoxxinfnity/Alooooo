class_name ModelManager
extends Node
## Loads/equips avatars (female preset slots, imported files, Sketchfab male
## downloads, procedural fallback), normalises rigs (bone names + blendshapes)
## and exposes a single set_morph() API for every other system.

signal slots_changed
signal model_equipped(info: Dictionary)
signal model_failed(slot_id: String, reason: String)
signal busy_changed(text: String)

const TARGET_HEIGHT := 1.65
const MAX_TRIS := 45000
const FEMALE_RES := "res://models/female/"
const FEMALE_USER := "user://models/female/"
const MALE_RES := "res://models/male/"
const MALE_USER := "user://models/male/"

const FEMALE_SLOTS := [
	{"id": "female_1", "file": "female_1.glb", "label": "Anime Girl 1",
		"uid": "5c5dd1d4d8f34198b8b13014576c01fb",
		"source": "anime-bikini-girl-3d-character-model-5c5dd1d4d8f34198b8b13014576c01fb"},
	{"id": "female_2", "file": "female_2.glb", "label": "Airi Akizuki",
		"uid": "95b2e90868104c668b2ea53c6e3e030b",
		"source": "airi-akizuki-model-contains-rigging-95b2e90868104c668b2ea53c6e3e030b"},
]

# --- universal bone naming -------------------------------------------------
const BONE_BASE := {
	"hips": "Hips", "hip": "Hips", "pelvis": "Hips",
	"spine": "Spine", "spine1": "Chest", "chest": "Chest",
	"spine2": "UpperChest", "upperchest": "UpperChest", "spine3": "UpperChest",
	"neck": "Neck", "neck1": "Neck", "head": "Head",
	"shoulder": "Shoulder", "clavicle": "Shoulder",
	"upperarm": "UpperArm", "arm": "UpperArm",
	"forearm": "ForeArm", "lowerarm": "ForeArm",
	"hand": "Hand", "elbow": "ForeArm", "wrist": "Hand", "jaw": "Jaw", "chin": "Jaw", "face": "Head",
	"spine001": "Spine", "spine002": "Chest", "spine003": "UpperChest", "spine004": "Neck",
	"upleg": "UpperLeg", "upperleg": "UpperLeg", "thigh": "UpperLeg",
	"leg": "LowerLeg", "lowerleg": "LowerLeg", "calf": "LowerLeg", "shin": "LowerLeg",
	"foot": "Foot",
}
const SIDED := ["Shoulder", "UpperArm", "ForeArm", "Hand", "UpperLeg", "LowerLeg", "Foot"]
const JP_BONES := {
	"下半身": "Hips", "上半身": "Spine", "上半身2": "Chest", "首": "Neck", "頭": "Head",
	"左肩": "LeftShoulder", "右肩": "RightShoulder",
	"左腕": "LeftUpperArm", "右腕": "RightUpperArm",
	"左ひじ": "LeftForeArm", "右ひじ": "RightForeArm",
	"左手首": "LeftHand", "右手首": "RightHand",
	"左足": "LeftUpperLeg", "右足": "RightUpperLeg",
	"左ひざ": "LeftLowerLeg", "右ひざ": "RightLowerLeg",
	"左足首": "LeftFoot", "右足首": "RightFoot",
}
const BONE_PREFIXES := ["mixamorig:", "mixamorig_", "mixamorig", "bip001 ", "bip001_", "bip01_", "bip01 ", "def-", "def_", "armature_", "rig_", "cc_base_", "j_adj_"]

# --- universal blendshape names (normalised: lowercase, no _ - . : space) ---
const MORPH_ALIASES := {
	"jawOpen": ["jawopen", "mouthopen", "openmouth", "jawdown"],
	"aa": ["aa", "a", "fclmtha", "visemeaa", "vrcvaa", "mouthaa", "あ", "moutha", "mouthanoteeth", "lipsync01"],
	"oh": ["oh", "o", "fclmtho", "visemeo", "vrcvoh", "mouthoh", "お", "moutho", "mouthshout"],
	"ee": ["ee", "e", "i", "fclmthi", "fclmthe", "visemee", "visemei", "vrcvih", "mouthee", "い", "え", "mouthe", "mouthi", "mouthwide"],
	"mouthFunnel": ["mouthfunnel", "u", "fclmthu", "visemeu", "mouthpucker", "mouthu", "う", "mouthkiss", "mouthnarrow"],
	"eyeBlinkLeft": ["eyeblinkleft", "blinkl", "blinkleft", "fcleyeclosel", "eyecloseleft", "winkleft", "ウィンク", "eyeclosel", "blink", "fcleyeclose", "まばたき", "eyesclosed"],
	"eyeBlinkRight": ["eyeblinkright", "blinkr", "blinkright", "fcleyecloser", "eyecloseright", "winkright", "ウィンク右", "eyecloser", "blink", "fcleyeclose", "まばたき", "eyesclosed"],
	"smile": ["smile", "joy", "fclalljoy", "mouthsmile", "mouthsmileleft", "mouthsmileright", "happy", "fun", "fclallfun", "笑い", "にこり", "mouthhappy", "mouthgrin", "mouthlaugh"],
	"angry": ["angry", "fclallangry", "怒り", "anger", "mouthangry", "eyeanger", "eyebrowsangry"],
	"sad": ["sad", "sorrow", "fclallsorrow", "困る", "mouthfrownleft", "mouthfrownright", "mouthsad", "eyebrowssad"],
	"surprised": ["surprised", "fclallsurprised", "びっくり", "eyewideleft", "eyewideright", "eyesurprise", "eyebrowssurprise"],
	"browUp": ["browup", "browinnerup", "browouterupleft", "browouterupright", "上", "eyebrowsup", "eyebrowshalfupl", "eyebrowshalfupr"],
	"browDown": ["browdown", "browdownleft", "browdownright", "fclbrodown", "下", "eyebrowsdown"],
}

var api: APIClient
var avatar_root: Node3D
var current: Dictionary = {}

var _slots: Array = []
var _loading := false
var _morphs: Dictionary = {}       # canonical -> Array[[MeshInstance3D, idx]]
var _morph_last: Dictionary = {}
var _fb: Dictionary = {}            # fallback face nodes
var _fb_state: Dictionary = {}
const VIS := ["jawOpen", "aa", "oh", "ee", "mouthFunnel"]
var _ov: Node3D = null
var _ov_mesh: MeshInstance3D = null
var _ov_inv := Transform3D.IDENTITY
var _ov_mouth := Vector3.ZERO
var _ov_h := 1.65


func setup(p_api: APIClient, p_avatar_root: Node3D) -> void:
	api = p_api
	avatar_root = p_avatar_root
	for d in [FEMALE_USER, MALE_USER, "user://tmp/"]:
		DirAccess.make_dir_recursive_absolute(d)
	refresh_slots()
	apply_facing()


# ================================================================= slots ====

func refresh_slots() -> void:
	_slots.clear()
	var used := {}
	for s in FEMALE_SLOTS:
		var path := _find_existing(s.file, "female")
		used[path] = true
		_slots.append({"id": s.id, "label": s.label, "gender": "female", "path": path,
			"available": path != "", "preset": true, "uid": s.uid, "source": s.source})
	var extra_f: Array = _scan_dir(FEMALE_USER) + _scan_dir(FEMALE_RES)
	for p in extra_f:
		if used.has(p):
			continue
		var base: String = p.get_file()
		if base == "female_1.glb" or base == "female_2.glb":
			continue
		used[p] = true
		_slots.append({"id": "female_x_" + base.get_basename(), "label": base.get_basename().replace("_", " "),
			"gender": "female", "path": p, "available": true, "preset": false})
	var extra_m: Array = _scan_dir(MALE_USER) + _scan_dir(MALE_RES)
	for p in extra_m:
		if used.has(p):
			continue
		used[p] = true
		var mb: String = p.get_file()
		_slots.append({"id": "male_" + mb.get_basename(), "label": mb.get_basename().replace("_", " "),
			"gender": "male", "path": p, "available": true, "preset": false})
	slots_changed.emit()


func get_slots() -> Array:
	return _slots


func get_slot(id: String) -> Dictionary:
	for s in _slots:
		if s.id == id:
			return s
	return {}


func _find_existing(file: String, kind: String) -> String:
	var user_path := (FEMALE_USER if kind == "female" else MALE_USER) + file
	if FileAccess.file_exists(user_path):
		return user_path
	var res_path := (FEMALE_RES if kind == "female" else MALE_RES) + file
	if ResourceLoader.exists(res_path) or FileAccess.file_exists(res_path):
		return res_path
	return ""


func _scan_dir(dir_path: String, depth: int = 0) -> Array:
	var out: Array = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if d.current_is_dir():
			var lf := f.to_lower()
			if depth < 2 and not f.begins_with(".") and lf != "textures" and lf != "tex":
				for p in _scan_dir(dir_path.path_join(f), depth + 1):
					if not out.has(p):
						out.append(p)
		else:
			var n := f
			if n.ends_with(".import"):
				n = n.trim_suffix(".import")
			elif n.ends_with(".remap"):
				n = n.trim_suffix(".remap")
			var low := n.to_lower()
			var is_fbx := low.ends_with(".fbx") and dir_path.begins_with("res://")
			var is_vrm := low.ends_with(".vrm") and not dir_path.begins_with("res://")
			if low.ends_with(".glb") or low.ends_with(".gltf") or is_fbx or is_vrm:
				var full: String = dir_path.path_join(n)
				if not out.has(full):
					out.append(full)
		f = d.get_next()
	d.list_dir_end()
	return out


func list_downloads() -> Array:
	var out: Array = []
	var dirs: Array = []
	var sys_dl := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if sys_dl != "":
		dirs.append(sys_dl)
	if OS.get_name() == "Android" and not dirs.has("/storage/emulated/0/Download"):
		dirs.append("/storage/emulated/0/Download")
	for d in dirs:
		for p in _scan_dir(d):
			if not out.has(p):
				out.append(p)
	return out


func download_dir() -> String:
	if OS.get_name() == "Android":
		return "/storage/emulated/0/Download"
	var d := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	return d if d != "" else OS.get_user_data_dir()


func sketchfab_page(slot: Dictionary) -> String:
	if slot.has("source"):
		return "https://sketchfab.com/3d-models/" + str(slot.source)
	return ""


# ================================================================= equip ====

func equip(id: String) -> void:
	var s := get_slot(id)
	if s.is_empty():
		model_failed.emit(id, "Unknown model slot")
		return
	await _equip_slot(s)


const YAW_FIX_DEFAULT := {"rose": -30.0}
const PREFERRED := ["gura", "mika", "wiz", "murasaki", "rose"]


func equip_best_available() -> void:
	var wanted: String = str(api.cfg.get("active_model", ""))
	var order: Array = []
	if wanted != "":
		var ws := get_slot(wanted)
		if not ws.is_empty() and ws.available:
			order.append(ws)
	for key in PREFERRED:
		for s in _slots:
			if s.available and str(s.id).contains(key) and not order.has(s):
				order.append(s)
	for s in _slots:
		if s.available and not order.has(s):
			order.append(s)
	for s in order:
		await _equip_slot(s)
		if not current.is_empty() and not current.get("fallback", false):
			return
	if current.is_empty():
		_install_fallback("female")


func equip_fallback(gender: String) -> void:
	_install_fallback(gender)


func _equip_slot(slot: Dictionary) -> void:
	if _loading:
		return
	if not slot.available:
		model_failed.emit(slot.id, "%s is not installed. Put the .glb in %s or use Import." % [slot.label, FEMALE_USER])
		return
	_loading = true
	busy_changed.emit("Loading %s ..." % slot.label)
	var root: Node3D = await _load_scene(slot.path)
	_loading = false
	busy_changed.emit("")
	if root == null:
		model_failed.emit(slot.id, "Could not load " + str(slot.path))
		return
	_install(root, slot)


func _load_scene(path: String) -> Node3D:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		if ResourceLoader.load_threaded_request(path) == OK:
			while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
			var res: Resource = ResourceLoader.load_threaded_get(path)
			if res is PackedScene:
				return res.instantiate() as Node3D
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var result := {"err": ERR_BUSY}
	var base_dir := path.get_base_dir()
	var th := Thread.new()
	th.start(func() -> void:
		result.err = doc.append_from_file(path, state, 0, base_dir))
	while th.is_alive():
		await get_tree().process_frame
	th.wait_to_finish()
	if result.err != OK:
		push_warning("GLTF load failed (%s): %s" % [path, error_string(result.err)])
		return null
	return doc.generate_scene(state) as Node3D


## Imported files can carry their own cameras / lights (they brighten the whole scene).
func _strip_foreign_nodes(root: Node) -> void:
	var junk: Array = []
	for cls in ["Camera3D", "Light3D", "WorldEnvironment", "AudioStreamPlayer3D"]:
		_find_nodes(root, cls, junk)
	for n in junk:
		if is_instance_valid(n) and n != root:
			n.get_parent().remove_child(n)
			n.queue_free()


## FBX importers often leave a white emission on every material -> everything glows white.
func _sanitize_materials(root: Node) -> void:
	var meshes: Array = []
	_find_nodes(root, "MeshInstance3D", meshes)
	var seen := {}
	for mi in meshes:
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		for si in m.mesh.get_surface_count():
			var mat := m.get_active_material(si)
			if mat is BaseMaterial3D and not seen.has(mat):
				seen[mat] = true
				var b: BaseMaterial3D = mat
				if b.emission_enabled and b.emission_texture == null:
					b.emission_enabled = false
				b.vertex_color_use_as_albedo = false


## Rotates the holder so the character faces +Z (towards the camera). The eyes sit
## in front of the head joint, so (eye midpoint - head joint) is the facing direction;
## falls back to the shoulder line (anatomical left on +X when facing +Z).
func _auto_orient(holder: Node3D) -> void:
	var skels: Array = []
	_find_nodes(holder, "Skeleton3D", skels)
	for sk in skels:
		var skel: Skeleton3D = sk
		var bm := build_bone_map(skel)
		if not bm.has("Head"):
			continue
		var inv := holder.global_transform.affine_inverse()
		var skx: Transform3D = inv * skel.global_transform
		var head_p: Vector3 = skx * skel.get_bone_global_pose(bm["Head"]).origin
		var eyes: Array = []
		for i in skel.get_bone_count():
			var low := skel.get_bone_name(i).to_lower()
			if low.contains("eye") and not low.contains("end") and not (low.contains("brow") or low.contains("lash") or low.contains("lid")):
				eyes.append(skx * skel.get_bone_global_pose(i).origin)
		var fwd := Vector3.ZERO
		if not eyes.is_empty():
			var mid := Vector3.ZERO
			for e in eyes:
				mid += e
			mid /= float(eyes.size())
			fwd = Vector3(mid.x - head_p.x, 0.0, mid.z - head_p.z)
		if fwd.length() < 0.004:
			# VRoid-style models: the mouth surface sits in front of the head joint
			var meshes: Array = []
			_find_nodes(holder, "MeshInstance3D", meshes)
			for mi in meshes:
				var m: MeshInstance3D = mi
				if m.mesh == null:
					continue
				for si in m.mesh.get_surface_count():
					var mat := m.get_active_material(si)
					if mat != null and mat.resource_name.to_lower().contains("mouth"):
						var verts: PackedVector3Array = m.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
						if verts.is_empty():
							continue
						var xf: Transform3D = inv * m.global_transform
						var c := Vector3.ZERO
						for v in verts:
							c += xf * v
						c /= float(verts.size())
						fwd = Vector3(c.x - head_p.x, 0.0, c.z - head_p.z)
		if fwd.length() < 0.004 and bm.has("LeftUpperArm") and bm.has("RightUpperArm"):
			var l: Vector3 = skx * skel.get_bone_global_pose(bm["LeftUpperArm"]).origin
			var r: Vector3 = skx * skel.get_bone_global_pose(bm["RightUpperArm"]).origin
			fwd = Vector3(l.x - r.x, 0.0, l.z - r.z).cross(Vector3.UP)
		if fwd.length() < 0.001:
			return
		fwd = fwd.normalized()
		holder.rotation.y = -atan2(fwd.x, fwd.z)
		return


## Runtime-loaded models carry uncompressed textures; shrink them on weaker phones.
func _downscale_textures(root: Node, max_px: int) -> void:
	var meshes: Array = []
	_find_nodes(root, "MeshInstance3D", meshes)
	var done := {}
	for mi in meshes:
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		for si in m.mesh.get_surface_count():
			var mat := m.get_active_material(si)
			if not (mat is BaseMaterial3D) or done.has(mat):
				continue
			done[mat] = true
			var b: BaseMaterial3D = mat
			for prop in ["albedo_texture", "normal_texture", "orm_texture", "emission_texture"]:
				var tex: Texture2D = b.get(prop)
				if tex == null or tex.get_width() <= max_px:
					continue
				var img := tex.get_image()
				if img == null or img.is_empty() or img.is_compressed():
					continue
				var f := float(max_px) / float(maxi(img.get_width(), img.get_height()))
				img.resize(maxi(1, int(img.get_width() * f)), maxi(1, int(img.get_height() * f)), Image.INTERPOLATE_BILINEAR)
				img.generate_mipmaps()
				b.set(prop, ImageTexture.create_from_image(img))


func _list_images(dir_path: String) -> Array:
	var out: Array = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for f in d.get_files():
		var n := f
		if n.ends_with(".import"):
			n = n.trim_suffix(".import")
		elif n.ends_with(".remap"):
			n = n.trim_suffix(".remap")
		var low := n.to_lower()
		if low.ends_with(".png") or low.ends_with(".jpg") or low.ends_with(".jpeg") or low.ends_with(".webp") or low.ends_with(".tga"):
			var full := dir_path.path_join(n)
			if not out.has(full):
				out.append(full)
	return out


## FBX files reference textures with the author's Windows paths; when the importer
## could not find them, look next to the model file and match by material name.
func _rescue_textures(root: Node, model_path: String) -> void:
	var base := model_path.get_base_dir()
	var files: Array = _list_images(base)
	for sub in ["Textures", "textures", "tex", "Tex"]:
		files.append_array(_list_images(base.path_join(sub)))
	if files.is_empty():
		return
	var meshes: Array = []
	_find_nodes(root, "MeshInstance3D", meshes)
	var done := {}
	for mi in meshes:
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		for si in m.mesh.get_surface_count():
			var mat := m.get_active_material(si)
			if not (mat is BaseMaterial3D) or (mat as BaseMaterial3D).albedo_texture != null:
				continue
			var key := mat.resource_name.to_lower().replace(" (instance)", "")
			if done.has(mat):
				continue
			done[mat] = true
			var pick := ""
			for pass_name in [key, key.rstrip("0123456789")]:
				if pass_name == "":
					continue
				for f in files:
					var fl := str(f).get_file().to_lower()
					if fl.contains(pass_name) and (pick == "" or (fl.contains("color") and not str(pick).get_file().to_lower().contains("color"))):
						pick = f
				if pick != "":
					break
			if pick != "":
				var tex: Texture2D = load(pick)
				if tex != null:
					(mat as BaseMaterial3D).albedo_texture = tex
					(mat as BaseMaterial3D).albedo_color = Color.WHITE


func _install(root: Node3D, slot: Dictionary) -> void:
	_clear_current()
	var holder := Node3D.new()
	holder.name = "ModelHolder"
	avatar_root.add_child(holder)
	holder.add_child(root)
	if str(slot.path).to_lower().ends_with(".fbx"):
		_rescue_textures(root, str(slot.path))
	_strip_foreign_nodes(root)
	if not str(slot.path).begins_with("res://") and str(api.cfg.get("quality", "auto")) != "high":
		_downscale_textures(root, 1024 if str(api.cfg.get("quality", "auto")) != "low" else 512)
	_sanitize_materials(root)
	_auto_orient(holder)
	holder.rotation.y += deg_to_rad(yaw_fix_for(str(slot.id)))
	var height := _normalize(holder)
	var info := _analyze(holder, root)
	info["id"] = slot.id
	info["label"] = slot.label
	info["gender"] = slot.gender
	info["height"] = height
	info["fallback"] = false
	current = info
	_setup_mouth_overlay(info)
	_build_outfit_parts()
	api.set_value("active_model", slot.id)
	apply_facing()
	model_equipped.emit(info)


func _clear_current() -> void:
	for c in avatar_root.get_children():
		c.queue_free()
	current = {}
	_morphs.clear()
	_morph_last.clear()
	_fb.clear()
	_fb_state.clear()
	_ov = null
	_ov_mesh = null
	_outfit_parts.clear()


func apply_facing() -> void:
	if avatar_root != null and api != null:
		avatar_root.rotation.y = PI if bool(api.cfg.get("flip_facing", false)) else 0.0


func _find_nodes(node: Node, type_name: String, out: Array) -> void:
	if node.is_class(type_name):
		out.append(node)
	for c in node.get_children():
		_find_nodes(c, type_name, out)


## Scales/places the model: feet on y=0, centred, TARGET_HEIGHT tall. Returns height.
## Uses skeleton bone positions when there is a skeleton (skinned mesh AABBs are unreliable).
func _normalize(holder: Node3D) -> float:
	var meshes: Array = []
	_find_nodes(holder, "MeshInstance3D", meshes)
	for mi in meshes:
		var m: MeshInstance3D = mi
		m.extra_cull_margin = 2.0
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var inv := holder.global_transform.affine_inverse()
	var skels: Array = []
	_find_nodes(holder, "Skeleton3D", skels)
	var best_skel: Skeleton3D = null
	for sk in skels:
		if best_skel == null or (sk as Skeleton3D).get_bone_count() > best_skel.get_bone_count():
			best_skel = sk
	var box := AABB()
	var ok := false
	if best_skel != null and best_skel.get_bone_count() > 8:
		var first := true
		var skx: Transform3D = inv * best_skel.global_transform
		for i in best_skel.get_bone_count():
			var p: Vector3 = skx * best_skel.get_bone_global_pose(i).origin
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
		if box.size.y > 0.05:
			# bones stop at the head joint: add the skull; feet joints sit on the floor
			var extra := box.size.y * 0.09
			box = AABB(box.position, Vector3(box.size.x, box.size.y + extra, box.size.z))
			ok = true
	if not ok:
		var first2 := true
		for mi2 in meshes:
			var m2: MeshInstance3D = mi2
			if not m2.visible or m2.mesh == null:
				continue
			var bb: AABB = (inv * m2.global_transform) * m2.get_aabb()
			box = bb if first2 else box.merge(bb)
			first2 = false
		if first2 or box.size.y < 0.001:
			return TARGET_HEIGHT
	var sc := TARGET_HEIGHT / box.size.y
	if absf(sc - 1.0) < 0.06:
		sc = 1.0
	holder.scale = Vector3.ONE * sc
	var c := box.position + box.size * 0.5
	holder.set_meta("center", Vector3(c.x, box.position.y, c.z))
	holder.position = -(holder.basis * Vector3(c.x, box.position.y, c.z))
	return box.size.y * sc


func _analyze(holder: Node3D, root: Node3D) -> Dictionary:
	var skels: Array = []
	_find_nodes(root, "Skeleton3D", skels)
	var skel: Skeleton3D = null
	var bone_map := {}
	var best := -1
	for s in skels:
		var m := build_bone_map(s)
		if m.size() > best:
			best = m.size()
			skel = s
			bone_map = m
	var meshes: Array = []
	_find_nodes(root, "MeshInstance3D", meshes)
	var auto_rigged := false
	if skel == null:
		var rig := _auto_rig(holder, meshes)
		if not rig.is_empty():
			skel = rig.skeleton
			bone_map = build_bone_map(skel)
			meshes = []
			_find_nodes(holder, "MeshInstance3D", meshes)
			auto_rigged = true
	_collect_morphs(meshes)
	var info := {"root": holder, "model": root, "skeleton": skel, "bone_map": bone_map, "meshes": meshes, "auto_rigged": auto_rigged}
	if skel == null or not bone_map.has("Head"):
		var pv := _make_head_pivot(holder, meshes)
		if pv != null:
			info["head_pivot"] = pv
	return info


## Rig-less T-pose models: build a humanoid skeleton + automatic skin weights
## for the body mesh so arms can be lowered, the head can move, etc.
func _auto_rig(holder: Node3D, meshes: Array) -> Dictionary:
	var body: MeshInstance3D = null
	var head_mi: MeshInstance3D = null
	for mi in meshes:
		var n := str((mi as Node).name).to_lower()
		if n.contains("body") and body == null:
			body = mi
		elif n.contains("head") and not n.contains("hair") and head_mi == null:
			head_mi = mi
	if body == null or body.mesh == null or body.skin != null:
		return {}
	var inv := holder.global_transform.affine_inverse()
	var bxf: Transform3D = inv * body.global_transform
	# --- measurements in holder space ---------------------------------------
	var minx := INF
	var maxx := -INF
	var miny := INF
	var maxy := -INF
	for si in body.mesh.get_surface_count():
		var arr := body.mesh.surface_get_arrays(si)
		for v in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var p: Vector3 = bxf * v
			minx = minf(minx, p.x)
			maxx = maxf(maxx, p.x)
			miny = minf(miny, p.y)
			maxy = maxf(maxy, p.y)
	var top_y := maxy
	var neck_y := 0.0
	if head_mi != null and head_mi.mesh != null:
		var hb: AABB = (inv * head_mi.global_transform) * head_mi.get_aabb()
		top_y = maxf(top_y, hb.end.y)
		neck_y = hb.position.y + hb.size.y * 0.08
	var H := top_y - miny
	if H < 0.1 or (maxx - minx) < H * 0.5:
		return {}                       # not a T-pose body
	if neck_y <= 0.0:
		neck_y = miny + H * 0.85
	var half_w := maxf(absf(minx), absf(maxx))
	var tip_sum := 0.0
	var tip_n := 0
	for si in body.mesh.get_surface_count():
		var arr2 := body.mesh.surface_get_arrays(si)
		for v in (arr2[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var p2: Vector3 = bxf * v
			if absf(p2.x) > half_w * 0.85:
				tip_sum += p2.y
				tip_n += 1
	var arm_y := tip_sum / float(tip_n) if tip_n > 0 else miny + H * 0.8
	var sx := H * 0.115
	var ex := half_w
	var hips_y := miny + H * 0.52
	var spine_y := miny + H * 0.60
	var chest_y := miny + H * 0.69
	var uchest_y := minf(arm_y - H * 0.02, neck_y - H * 0.03)
	var head_y := neck_y + H * 0.03
	# --- skeleton ---------------------------------------------------------------
	var skel := Skeleton3D.new()
	skel.name = "AutoSkeleton"
	holder.add_child(skel)
	var defs := [
		["Hips", "", Vector3(0, hips_y, 0)], ["Spine", "Hips", Vector3(0, spine_y, 0)],
		["Chest", "Spine", Vector3(0, chest_y, 0)], ["UpperChest", "Chest", Vector3(0, uchest_y, 0)],
		["Neck", "UpperChest", Vector3(0, neck_y, 0)], ["Head", "Neck", Vector3(0, head_y, 0)],
	]
	for sgn in [1.0, -1.0]:
		var sd := "Left" if sgn > 0.0 else "Right"
		var e1 := sx + (ex - sx) * 0.46
		var e2 := sx + (ex - sx) * 0.90
		defs.append([sd + "Shoulder", "UpperChest", Vector3(sgn * H * 0.03, arm_y, 0)])
		defs.append([sd + "UpperArm", sd + "Shoulder", Vector3(sgn * sx, arm_y, 0)])
		defs.append([sd + "ForeArm", sd + "UpperArm", Vector3(sgn * e1, arm_y, 0)])
		defs.append([sd + "Hand", sd + "ForeArm", Vector3(sgn * e2, arm_y, 0)])
	var gpos := {}
	for d in defs:
		var idx := skel.add_bone(d[0])
		gpos[d[0]] = d[2]
		if d[1] != "":
			skel.set_bone_parent(idx, skel.find_bone(d[1]))
			skel.set_bone_rest(idx, Transform3D(Basis.IDENTITY, d[2] - gpos[d[1]]))
		else:
			skel.set_bone_rest(idx, Transform3D(Basis.IDENTITY, d[2]))
	skel.reset_bone_poses()
	var bone_idx := {}
	for i in skel.get_bone_count():
		bone_idx[skel.get_bone_name(i)] = i
	# --- skinned copy of the body mesh -------------------------------------------
	var am := ArrayMesh.new()
	var bn := body.basis
	for si in body.mesh.get_surface_count():
		var arr3 := body.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr3[Mesh.ARRAY_VERTEX]
		var norms: Variant = arr3[Mesh.ARRAY_NORMAL]
		var nv := verts.size()
		var nverts := PackedVector3Array()
		nverts.resize(nv)
		var nnorms := PackedVector3Array()
		var bones := PackedInt32Array()
		bones.resize(nv * 4)
		var weights := PackedFloat32Array()
		weights.resize(nv * 4)
		if norms != null:
			nnorms.resize(nv)
		for i in nv:
			var p3: Vector3 = bxf * verts[i]
			nverts[i] = p3
			if norms != null:
				nnorms[i] = (bxf.basis * (norms as PackedVector3Array)[i]).normalized()
			var sg := 1.0 if p3.x >= 0.0 else -1.0
			var sd2 := "Left" if sg > 0.0 else "Right"
			var ax := absf(p3.x)
			var torso := "Hips"
			if p3.y >= chest_y:
				torso = "Chest"
			elif p3.y >= spine_y - H * 0.04:
				torso = "Spine"
			var arm_w := 0.0
			if absf(p3.y - arm_y) < H * 0.16 and ax > sx * 0.35:
				arm_w = smoothstep(sx * 0.35, sx * 1.5, ax)
			var ids := [bone_idx[torso], 0, 0, 0]
			var ws := [1.0, 0.0, 0.0, 0.0]
			if arm_w > 0.0:
				var t := (ax - sx) / maxf(ex - sx, 0.0001)
				var fore := smoothstep(0.40, 0.52, t)
				var hand := smoothstep(0.86, 0.93, t)
				ids = [bone_idx[sd2 + "UpperArm"], bone_idx[sd2 + "ForeArm"], bone_idx[sd2 + "Hand"], bone_idx[torso]]
				ws = [arm_w * (1.0 - fore), arm_w * fore * (1.0 - hand), arm_w * fore * hand, 1.0 - arm_w]
			for k in 4:
				bones[i * 4 + k] = ids[k]
				weights[i * 4 + k] = ws[k]
		arr3[Mesh.ARRAY_VERTEX] = nverts
		if norms != null:
			arr3[Mesh.ARRAY_NORMAL] = nnorms
		arr3[Mesh.ARRAY_TANGENT] = null
		arr3[Mesh.ARRAY_BONES] = bones
		arr3[Mesh.ARRAY_WEIGHTS] = weights
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr3)
		am.surface_set_material(am.get_surface_count() - 1, body.get_active_material(si))
	var skin := Skin.new()
	for i in skel.get_bone_count():
		skin.add_named_bind(skel.get_bone_name(i), skel.get_bone_global_pose(i).affine_inverse())
	var smi := MeshInstance3D.new()
	smi.name = "BodySkinned"
	smi.mesh = am
	smi.skin = skin
	smi.extra_cull_margin = 2.0
	holder.add_child(smi)
	smi.skeleton = smi.get_path_to(skel)
	body.visible = false
	# rigid parts follow bones: head/hair/eyes -> Head, everything else -> Chest
	var attach := {}
	for mi2 in meshes:
		var m2: MeshInstance3D = mi2
		if m2 == body:
			continue
		var nl := m2.name.to_lower()
		var bname := "Head" if (nl.contains("head") or nl.contains("hair") or nl.contains("eye") or nl.contains("face") or nl.contains("brow") or nl.contains("ear")) else "Chest"
		if not attach.has(bname):
			var ba := BoneAttachment3D.new()
			ba.name = "Attach_" + bname
			skel.add_child(ba)
			ba.bone_name = bname
			ba.transform = skel.get_bone_global_pose(skel.find_bone(bname))
			attach[bname] = ba
		m2.reparent(attach[bname], true)
	return {"skeleton": skel}


## Rig-less models (e.g. separate Head/Hair/Eyes meshes): build a pivot so the
## head can nod / look-at / talk like a bone would.
func _make_head_pivot(holder: Node3D, meshes: Array) -> Node3D:
	var head_mi: MeshInstance3D = null
	for mi in meshes:
		var n := str((mi as Node).name).to_lower()
		if n.contains("head") and not n.contains("hair") and not n.contains("phone"):
			head_mi = mi
	if head_mi == null or head_mi.mesh == null:
		return null
	var inv := holder.global_transform.affine_inverse()
	var bb: AABB = (inv * head_mi.global_transform) * head_mi.get_aabb()
	var pivot := Node3D.new()
	pivot.name = "HeadPivot"
	holder.add_child(pivot)
	pivot.position = Vector3(bb.position.x + bb.size.x * 0.5, bb.position.y + bb.size.y * 0.06, bb.position.z + bb.size.z * 0.5)
	pivot.set_meta("head_aabb", bb)
	for mi in meshes:
		var m: MeshInstance3D = mi
		var n2 := m.name.to_lower()
		if n2.contains("head") or n2.contains("hair") or n2.contains("eye") or n2.contains("face") or n2.contains("brow"):
			var gt := m.global_transform
			m.get_parent().remove_child(m)
			pivot.add_child(m)
			m.global_transform = gt
	return pivot


# ============================================================ bone mapper ====

static func canonical_bone(raw: String) -> String:
	if JP_BONES.has(raw):
		return JP_BONES[raw]
	var n := raw
	if n.contains("|"):
		n = n.get_slice("|", n.get_slice_count("|") - 1)
	var us := n.rfind("_")
	if us > 0 and us < n.length() - 1 and n.substr(us + 1).is_valid_int():
		n = n.substr(0, us)          # glTF importers append _NN to bone names
	var low := n.to_lower()
	var side := ""
	if low.begins_with("j_bip_l_"):
		side = "Left"
		low = low.substr(8)
	elif low.begins_with("j_bip_r_"):
		side = "Right"
		low = low.substr(8)
	elif low.begins_with("j_bip_c_"):
		low = low.substr(8)
	else:
		for p in BONE_PREFIXES:
			if low.begins_with(p):
				low = low.substr(p.length())
				break
	if side == "":
		if low.begins_with("left"):
			side = "Left"
			low = low.substr(4)
		elif low.begins_with("right"):
			side = "Right"
			low = low.substr(5)
		elif low.ends_with("left") and low.length() > 4:
			side = "Left"
			low = low.substr(0, low.length() - 4)
		elif low.ends_with("right") and low.length() > 5:
			side = "Right"
			low = low.substr(0, low.length() - 5)
		elif low.ends_with(".l") or low.ends_with("_l") or low.ends_with("-l"):
			side = "Left"
			low = low.substr(0, low.length() - 2)
		elif low.ends_with(".r") or low.ends_with("_r") or low.ends_with("-r"):
			side = "Right"
			low = low.substr(0, low.length() - 2)
		elif low.begins_with("l_") or low.begins_with("l.") or low.begins_with("l-"):
			side = "Left"
			low = low.substr(2)
		elif low.begins_with("r_") or low.begins_with("r.") or low.begins_with("r-"):
			side = "Right"
			low = low.substr(2)
	low = low.replace("_", "").replace(".", "").replace(" ", "").replace("-", "").replace(":", "")
	if not BONE_BASE.has(low):
		return ""
	var base: String = BONE_BASE[low]
	if SIDED.has(base):
		return (side + base) if side != "" else ""
	return base


static func build_bone_map(skel: Skeleton3D) -> Dictionary:
	var map := {}
	var rigify := false
	for i in skel.get_bone_count():
		if skel.get_bone_name(i).to_lower().begins_with("spine.001"):
			rigify = true
	for i in skel.get_bone_count():
		var bname := skel.get_bone_name(i)
		var c := canonical_bone(bname)
		if rigify and c == "Spine" and bname.to_lower().begins_with("spine") and not bname.contains("."):
			c = "Hips"                # Rigify: "spine" is the pelvis
		if c != "" and not map.has(c):
			map[c] = i
	return map


# ========================================================== blendshapes ====

static func _norm(s: String) -> String:
	return s.to_lower().replace("_", "").replace(" ", "").replace("-", "").replace(".", "").replace(":", "")


func _collect_morphs(meshes: Array) -> void:
	_morphs.clear()
	_morph_last.clear()
	for mi in meshes:
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		var count: int = m.get_blend_shape_count()
		for i in count:
			var nm := _norm(str(m.mesh.call("get_blend_shape_name", i)))
			for canon in MORPH_ALIASES.keys():
				if nm == _norm(canon) or MORPH_ALIASES[canon].has(nm):
					if not _morphs.has(canon):
						_morphs[canon] = []
					_morphs[canon].append([m, i])


func morph_count() -> int:
	return _morphs.size()


func set_morph(canon: String, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if absf(float(_morph_last.get(canon, -1.0)) - value) < 0.004:
		return
	_morph_last[canon] = value
	if _morphs.has(canon):
		for t in _morphs[canon]:
			(t[0] as MeshInstance3D).set_blend_shape_value(t[1], value)
	elif not _fb.is_empty():
		_fb_state[canon] = value
		_update_fallback_face()
	if _ov_mesh != null and VIS.has(canon):
		_update_overlay()


func get_morph(canon: String) -> float:
	return float(_morph_last.get(canon, 0.0))


func has_morph(canon: String) -> bool:
	return _morphs.has(canon)


func mouth_open() -> float:
	return maxf(get_morph("jawOpen"), maxf(get_morph("aa") * 0.9, maxf(get_morph("oh") * 0.8, get_morph("ee") * 0.45)))


# ============================================================= thumbnails ====

func yaw_fix_for(id: String) -> float:
	var all: Dictionary = api.cfg.get("yaw_fix", {})
	if all.has(id):
		return float(all[id])
	for k in YAW_FIX_DEFAULT.keys():
		if id.contains(k):
			return float(YAW_FIX_DEFAULT[k])
	return 0.0


func set_yaw_fix(deg: float) -> void:
	if current.is_empty():
		return
	var id := str(current.id)
	var all: Dictionary = api.cfg.get("yaw_fix", {})
	var before := yaw_fix_for(id)
	all[id] = deg
	api.set_value("yaw_fix", all)
	var h: Node3D = current.root
	h.rotation.y += deg_to_rad(deg - before)
	# keep the character centred after rotating
	var c: Vector3 = h.get_meta("center", Vector3.ZERO)
	if c != Vector3.ZERO:
		h.position = -(h.basis * c)


func thumb_key(slot: Dictionary) -> String:
	return str(slot.get("path", slot.get("id", ""))).get_file().get_basename()


func thumb_for(slot: Dictionary) -> Texture2D:
	var key := thumb_key(slot)
	if key == "":
		return null
	for path in ["user://thumbs/%s.png" % key, "res://models/thumbs/%s.png" % key]:
		if FileAccess.file_exists(path) or ResourceLoader.exists(path):
			if path.begins_with("user://"):
				var img := Image.load_from_file(path)
				if img != null and not img.is_empty():
					return ImageTexture.create_from_image(img)
			else:
				var tex: Texture2D = load(path)
				if tex != null:
					return tex
	return null


func has_thumb(slot: Dictionary) -> bool:
	return thumb_for(slot) != null


## Crops a square around head + torso from the rendered 3D view.
func crop_thumb(img: Image, cam: Camera3D) -> Image:
	var skel: Skeleton3D = current.get("skeleton")
	var bm: Dictionary = current.get("bone_map", {})
	if skel == null or not bm.has("Head"):
		return null
	var head_w: Vector3 = skel.global_transform * skel.get_bone_global_pose(bm["Head"]).origin
	var hips_w: Vector3 = head_w - Vector3(0, float(current.get("height", 1.65)) * 0.35, 0)
	var hp := cam.unproject_position(head_w)
	var bp := cam.unproject_position(hips_w)
	var span := absf(bp.y - hp.y)
	var side := span * 1.15
	var rect := Rect2(hp.x - side * 0.5, hp.y - side * 0.42, side, side)
	var iw := float(img.get_width())
	var ih := float(img.get_height())
	var vp := cam.get_viewport().get_visible_rect().size
	var sx := iw / vp.x
	var sy := ih / vp.y
	var r := Rect2i(int(rect.position.x * sx), int(rect.position.y * sy), int(rect.size.x * sx), int(rect.size.y * sy))
	r = r.intersection(Rect2i(0, 0, int(iw), int(ih)))
	if r.size.x < 16 or r.size.y < 16:
		return null
	var out := img.get_region(r)
	out.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	return out


# ============================================================== outfit ====
## Toggle separate mesh surfaces (shoes, outerwear, accessories ...). Models whose
## clothes are baked into one body mesh only expose what is really separate.

const OUTFIT_LLM_KEYS := ["shoe", "sock", "boot", "hat", "cap", "ribbon", "glass", "scarf", "glove", "bag", "accessor", "jacket", "coat", "hood", "parka", "cape", "mask", "bow", "band", "ear", "tail"]
const OUTFIT_PROTECTED := ["skin", "face", "eye", "brow", "mouth", "lash", "iris", "highlight", "tongue", "teeth"]
var _hidden_mat: ShaderMaterial = null
var _outfit_parts: Array = []


func _get_hidden_mat() -> ShaderMaterial:
	if _hidden_mat == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { discard; }\n"
		_hidden_mat = ShaderMaterial.new()
		_hidden_mat.shader = sh
	return _hidden_mat


func _pretty_part(mesh_name: String, mat_name: String) -> String:
	var n := mat_name if mat_name != "" else mesh_name
	n = n.replace(" (Instance)", "")
	var bits := n.split("_")
	var keep := PackedStringArray()
	for b in bits:
		var bl := b.to_lower()
		if b.is_valid_int() or bl == "n00" or bl == "cloth" or bl == "skin" or bl == "face" or bl == "hair" and bits.size() > 2:
			continue
		keep.append(b)
	var out := " ".join(keep).strip_edges()
	for junk in ["Instance", "instance", "Mat", "mat"]:
		if out.length() > 5:
			out = out.replace(junk, "")
	out = out.strip_edges().rstrip("0123456789. ")
	return out if out != "" else n


func _build_outfit_parts() -> void:
	_outfit_parts.clear()
	if current.is_empty():
		return
	for mi in current.get("meshes", []):
		var m: MeshInstance3D = mi
		if m.mesh == null or not is_instance_valid(m):
			continue
		for si in m.mesh.get_surface_count():
			var mat := m.get_active_material(si)
			var mname := mat.resource_name if mat != null else ""
			var low := (str(m.name) + " " + mname).to_lower()
			var core := false
			for k in OUTFIT_PROTECTED:
				if low.contains(k):
					core = true
			var llm := false
			for k2 in OUTFIT_LLM_KEYS:
				if low.contains(k2):
					llm = true
			_outfit_parts.append({"id": "%s#%d" % [m.name, si], "label": _pretty_part(str(m.name), mname),
				"mesh": m, "surface": si, "hidden": false, "core": core, "llm": llm and not core})
	var saved: Dictionary = api.cfg.get("outfit", {}).get(str(current.get("id", "")), {})
	for part in _outfit_parts:
		if saved.get(part.id, false):
			_apply_part(part, true)


func outfit_parts() -> Array:
	return _outfit_parts


func _apply_part(part: Dictionary, hidden: bool) -> void:
	var m: MeshInstance3D = part.mesh
	if not is_instance_valid(m):
		return
	m.set_surface_override_material(int(part.surface), _get_hidden_mat() if hidden else null)
	part["hidden"] = hidden


func set_part_hidden(id: String, hidden: bool) -> void:
	for part in _outfit_parts:
		if part.id == id:
			_apply_part(part, hidden)
	var all: Dictionary = api.cfg.get("outfit", {})
	var mid := str(current.get("id", ""))
	var cur: Dictionary = all.get(mid, {})
	cur[id] = hidden
	all[mid] = cur
	api.set_value("outfit", all)


func llm_outfit_names() -> PackedStringArray:
	var out := PackedStringArray()
	for part in _outfit_parts:
		if part.llm and not out.has(part.label.to_lower()):
			out.append(part.label.to_lower())
	return out


## arg "keyword|on" or "keyword|off". Only accessory / outerwear / footwear parts.
func llm_outfit(arg: String) -> bool:
	var bits := arg.split("|")
	if bits.size() < 1:
		return false
	var key := bits[0].strip_edges().to_lower()
	var state := bits[1].strip_edges().to_lower() if bits.size() > 1 else "toggle"
	var changed := false
	for part in _outfit_parts:
		if part.llm and key != "" and part.label.to_lower().contains(key):
			var hide: bool = (state == "off" or state == "remove" or state == "hide") if state != "toggle" else not part.hidden
			set_part_hidden(part.id, hide)
			changed = true
	return changed


# ====================================================== mouth overlay ====
## Models without blendshapes or a jaw bone get a small animated mouth placed on
## the face (auto-located from the mesh, user-adjustable in Settings > Avatar).

func _has_real_mouth() -> bool:
	return _morphs.has("jawOpen") or _morphs.has("aa") or _morphs.has("oh") or _morphs.has("ee")


func _scan_face(meshes: Array, inv: Transform3D, hp: Vector3, head_h: float) -> Vector3:
	var my := hp.y + head_h * 0.30
	var best_z := -INF
	for mi in meshes:
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		var xf: Transform3D = inv * m.global_transform
		for si in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(si)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p: Vector3 = xf * v
				if p.z > best_z and absf(p.x - hp.x) < head_h * 0.07 and absf(p.y - my) < head_h * 0.08:
					best_z = p.z
	if best_z == -INF:
		best_z = hp.z + head_h * 0.45
	return Vector3(hp.x, my, best_z + 0.001)


func _setup_mouth_overlay(info: Dictionary) -> void:
	_ov = null
	_ov_mesh = null
	if _has_real_mouth() or info.bone_map.has("Jaw") or info.get("fallback", false):
		return
	var holder: Node3D = info.root
	var skel: Skeleton3D = info.skeleton
	var inv := holder.global_transform.affine_inverse()
	_ov_h = float(info.get("height", 1.65)) / maxf(holder.scale.x, 0.0001)
	var head_h := _ov_h * 0.15
	var head_idx: int = info.bone_map.get("Head", -1)
	var parent: Node3D = null
	if skel != null and head_idx >= 0:
		var head_xf: Transform3D = inv * skel.global_transform * skel.get_bone_global_pose(head_idx)
		_ov_mouth = _scan_face(info.meshes, inv, head_xf.origin, head_h)
		var ba := BoneAttachment3D.new()
		ba.name = "MouthAttach"
		skel.add_child(ba)
		ba.bone_name = skel.get_bone_name(head_idx)
		parent = ba
		_ov_inv = head_xf.affine_inverse()
	elif info.has("head_pivot"):
		var pv: Node3D = info.head_pivot
		var bb: AABB = pv.get_meta("head_aabb")
		_ov_mouth = Vector3(bb.position.x + bb.size.x * 0.5, bb.position.y + bb.size.y * 0.27, bb.position.z + bb.size.z)
		parent = pv
		_ov_inv = Transform3D(Basis.IDENTITY, pv.position).affine_inverse()
	else:
		return
	_ov = Node3D.new()
	_ov.name = "MouthOverlay"
	parent.add_child(_ov)
	_ov_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 16
	sm.rings = 8
	_ov_mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.40, 0.05, 0.09)
	_ov_mesh.material_override = mat
	_ov_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ov_mesh.visible = false
	_ov.add_child(_ov_mesh)
	info["lipsync"] = "overlay"
	_apply_overlay_transform()


func get_mouth_cal() -> Array:
	var all: Dictionary = api.cfg.get("mouth_cal", {})
	var id := str(current.get("id", ""))
	return all.get(id, [0.0, 0.0, 0.0, 1.0])


func set_mouth_cal(x: float, y: float, z: float, sc: float) -> void:
	var all: Dictionary = api.cfg.get("mouth_cal", {})
	all[str(current.get("id", ""))] = [x, y, z, sc]
	api.set_value("mouth_cal", all)
	_apply_overlay_transform()


func _apply_overlay_transform() -> void:
	if _ov == null:
		return
	var c := get_mouth_cal()
	var off := Vector3(float(c[0]), float(c[1]), float(c[2])) * 0.05 * _ov_h
	_ov.transform = _ov_inv * Transform3D(Basis.IDENTITY, _ov_mouth + off)


func _update_overlay() -> void:
	var c := get_mouth_cal()
	var open := mouth_open()
	var w := _ov_h * 0.035 * float(c[3])
	var wid := w * (1.0 + get_morph("ee") * 0.35 - get_morph("oh") * 0.45 - get_morph("mouthFunnel") * 0.5)
	_ov_mesh.visible = open > 0.1
	_ov_mesh.scale = Vector3(maxf(wid, w * 0.4), w * (0.04 + open * 0.75), w * 0.12)


func rig_report() -> String:
	if current.is_empty():
		return "No model loaded."
	var skel: Skeleton3D = current.get("skeleton")
	var lines := PackedStringArray()
	if skel != null:
		var eyes := 0
		for i in skel.get_bone_count():
			if skel.get_bone_name(i).to_lower().contains("eye"):
				eyes += 1
		var bm: Dictionary = current.bone_map
		lines.append("Bones: %d total, %d humanoid-mapped (head %s, jaw %s, eye bones %d)" % [skel.get_bone_count(), bm.size(), "yes" if bm.has("Head") else "NO", "yes" if bm.has("Jaw") else "no", eyes])
	else:
		lines.append("Bones: none (rig-less model) - head pivot %s" % ("built from mesh" if current.has("head_pivot") else "unavailable"))
	lines.append("Blendshapes mapped: %d channels (visemes %s, blink %s, emotions %s)" % [_morphs.size(), "yes" if _has_real_mouth() else "no", "yes" if _morphs.has("eyeBlinkLeft") else "no", "yes" if _morphs.has("smile") or _morphs.has("angry") else "no"])
	var mode := "head bob only"
	if _has_real_mouth():
		mode = "blendshape visemes"
	elif current.has("bone_map") and current.bone_map.has("Jaw"):
		mode = "jaw bone"
	elif _ov_mesh != null:
		mode = "mouth overlay (adjust position below)"
	elif current.get("fallback", false):
		mode = "procedural mouth"
	lines.append("Lip-sync mode: " + mode)
	return "\n".join(lines)


# ============================================================== fallback ====

func _install_fallback(gender: String) -> void:
	_clear_current()
	var holder := Node3D.new()
	holder.name = "ModelHolder"
	avatar_root.add_child(holder)
	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	holder.add_child(skel)
	var female := gender == "female"
	var bones := [
		# name, parent, local position
		["Hips", "", Vector3(0, 0.92, 0)],
		["Spine", "Hips", Vector3(0, 0.10, 0)],
		["Chest", "Spine", Vector3(0, 0.16, 0)],
		["UpperChest", "Chest", Vector3(0, 0.14, 0)],
		["Neck", "UpperChest", Vector3(0, 0.14, 0)],
		["Head", "Neck", Vector3(0, 0.06, 0)],
		["LeftShoulder", "UpperChest", Vector3(0.05, 0.08, 0)],
		["LeftUpperArm", "LeftShoulder", Vector3(0.12, 0.0, 0)],
		["LeftForeArm", "LeftUpperArm", Vector3(0, -0.28, 0)],
		["LeftHand", "LeftForeArm", Vector3(0, -0.25, 0)],
		["RightShoulder", "UpperChest", Vector3(-0.05, 0.08, 0)],
		["RightUpperArm", "RightShoulder", Vector3(-0.12, 0.0, 0)],
		["RightForeArm", "RightUpperArm", Vector3(0, -0.28, 0)],
		["RightHand", "RightForeArm", Vector3(0, -0.25, 0)],
		["LeftUpperLeg", "Hips", Vector3(0.09, -0.05, 0)],
		["LeftLowerLeg", "LeftUpperLeg", Vector3(0, -0.42, 0)],
		["LeftFoot", "LeftLowerLeg", Vector3(0, -0.42, 0)],
		["RightUpperLeg", "Hips", Vector3(-0.09, -0.05, 0)],
		["RightLowerLeg", "RightUpperLeg", Vector3(0, -0.42, 0)],
		["RightFoot", "RightLowerLeg", Vector3(0, -0.42, 0)],
	]
	for b in bones:
		var idx := skel.add_bone(b[0])
		if b[1] != "":
			skel.set_bone_parent(idx, skel.find_bone(b[1]))
		skel.set_bone_rest(idx, Transform3D(Basis.IDENTITY, b[2]))
	skel.reset_bone_poses()

	var skin := Color(0.96, 0.78, 0.68) if female else Color(0.87, 0.68, 0.56)
	var cloth := Color(0.62, 0.45, 0.95) if female else Color(0.2, 0.34, 0.62)
	var cloth2 := Color(0.95, 0.5, 0.75) if female else Color(0.18, 0.2, 0.26)
	var hair := Color(0.95, 0.45, 0.7) if female else Color(0.1, 0.1, 0.16)

	var cap := func(r: float, h: float) -> CapsuleMesh:
		var m := CapsuleMesh.new()
		m.radius = r
		m.height = h
		m.radial_segments = 20
		m.rings = 6
		return m
	var sph := func(r: float) -> SphereMesh:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = 20
		m.rings = 10
		return m
	# [bone, mesh, offset, color]
	var parts := [
		["Hips", cap.call(0.15, 0.36), Vector3(0, 0.0, 0), cloth2],
		["Spine", cap.call(0.14, 0.34), Vector3(0, 0.08, 0), cloth],
		["Chest", cap.call(0.155 if female else 0.18, 0.38), Vector3(0, 0.07, 0), cloth],
		["Neck", cap.call(0.05, 0.16), Vector3(0, 0.05, 0), skin],
		["LeftUpperArm", cap.call(0.045, 0.34), Vector3(0, -0.13, 0), skin],
		["LeftForeArm", cap.call(0.04, 0.30), Vector3(0, -0.12, 0), skin],
		["LeftHand", sph.call(0.05), Vector3(0, -0.04, 0), skin],
		["RightUpperArm", cap.call(0.045, 0.34), Vector3(0, -0.13, 0), skin],
		["RightForeArm", cap.call(0.04, 0.30), Vector3(0, -0.12, 0), skin],
		["RightHand", sph.call(0.05), Vector3(0, -0.04, 0), skin],
		["LeftUpperLeg", cap.call(0.075, 0.5), Vector3(0, -0.2, 0), cloth2],
		["LeftLowerLeg", cap.call(0.055, 0.46), Vector3(0, -0.2, 0), skin],
		["LeftFoot", sph.call(0.065), Vector3(0, -0.02, 0.04), cloth],
		["RightUpperLeg", cap.call(0.075, 0.5), Vector3(0, -0.2, 0), cloth2],
		["RightLowerLeg", cap.call(0.055, 0.46), Vector3(0, -0.2, 0), skin],
		["RightFoot", sph.call(0.065), Vector3(0, -0.02, 0.04), cloth],
		["Head", sph.call(0.115), Vector3(0, 0.11, 0), skin],
		["Head", sph.call(0.125), Vector3(0, 0.125, -0.02), hair],
	]
	var attach := {}
	for p in parts:
		var bone_name: String = p[0]
		if not attach.has(bone_name):
			var ba := BoneAttachment3D.new()
			ba.name = "Attach_" + bone_name
			skel.add_child(ba)
			ba.bone_name = bone_name
			attach[bone_name] = ba
		var mi := MeshInstance3D.new()
		mi.mesh = p[1]
		mi.position = p[2]
		mi.material_override = _mat(p[3])
		(attach[bone_name] as BoneAttachment3D).add_child(mi)
	if female:
		for sx in [-1.0, 1.0]:
			var tail := MeshInstance3D.new()
			tail.mesh = sph.call(0.07)
			tail.position = Vector3(0.13 * sx, 0.1, -0.1)
			tail.material_override = _mat(hair)
			(attach["Head"] as BoneAttachment3D).add_child(tail)
	else:
		var fringe := MeshInstance3D.new()
		fringe.mesh = sph.call(0.1)
		fringe.position = Vector3(0, 0.2, 0.02)
		fringe.scale = Vector3(1.1, 0.5, 1.0)
		fringe.material_override = _mat(hair)
		(attach["Head"] as BoneAttachment3D).add_child(fringe)

	# face (on the head attachment)
	var head_att: BoneAttachment3D = attach["Head"]
	var eye_white := _mat(Color(1, 1, 1))
	var eye_dark := _mat(Color(0.08, 0.06, 0.14))
	var skin_mat := _mat(skin)
	var eyelids: Array = []
	var brows: Array = []
	for sx in [-1.0, 1.0]:
		var ew := MeshInstance3D.new()
		ew.mesh = sph.call(0.024)
		ew.position = Vector3(0.042 * sx, 0.125, 0.098)
		ew.material_override = eye_white
		head_att.add_child(ew)
		var pu := MeshInstance3D.new()
		pu.mesh = sph.call(0.013)
		pu.position = Vector3(0.042 * sx, 0.125, 0.118)
		pu.material_override = eye_dark
		head_att.add_child(pu)
		var lid := MeshInstance3D.new()
		lid.mesh = sph.call(0.027)
		lid.position = Vector3(0.042 * sx, 0.125, 0.1)
		lid.scale = Vector3(1, 0.02, 1)
		lid.material_override = skin_mat
		head_att.add_child(lid)
		eyelids.append(lid)
		var brow := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.007, 0.01)
		brow.mesh = bm
		brow.position = Vector3(0.042 * sx, 0.165, 0.105)
		brow.material_override = _mat(hair)
		head_att.add_child(brow)
		brows.append(brow)
	var mouth := MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 0.02
	mm.height = 0.04
	mouth.mesh = mm
	mouth.position = Vector3(0, 0.07, 0.11)
	mouth.scale = Vector3(1.2, 0.25, 0.5)
	mouth.material_override = _mat(Color(0.65, 0.16, 0.25))
	head_att.add_child(mouth)
	_fb = {"mouth": mouth, "lids": eyelids, "brows": brows}
	_fb_state.clear()
	_morphs.clear()

	var slot_id := "fallback_" + gender
	var info := {"root": holder, "model": skel, "skeleton": skel, "bone_map": build_bone_map(skel),
		"meshes": [], "id": slot_id, "label": "Procedural " + gender, "gender": gender,
		"height": 1.73, "fallback": true}
	current = info
	apply_facing()
	model_equipped.emit(info)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.75
	return m


func _update_fallback_face() -> void:
	var g := func(k: String) -> float: return float(_fb_state.get(k, 0.0))
	var mouth: MeshInstance3D = _fb.get("mouth")
	if mouth != null:
		var open: float = maxf(g.call("jawOpen"), maxf(g.call("aa") * 0.85, maxf(g.call("oh") * 0.7, g.call("ee") * 0.4)))
		var width: float = 1.2 + g.call("smile") * 0.6 + g.call("ee") * 0.4 - g.call("oh") * 0.5 - g.call("mouthFunnel") * 0.5
		mouth.scale = Vector3(maxf(width, 0.5), 0.25 + open * 3.2 + g.call("surprised") * 2.0, 0.5)
	var lids: Array = _fb.get("lids", [])
	if lids.size() == 2:
		(lids[0] as MeshInstance3D).scale.y = 0.02 + 0.98 * g.call("eyeBlinkRight")
		(lids[1] as MeshInstance3D).scale.y = 0.02 + 0.98 * g.call("eyeBlinkLeft")
	var brows: Array = _fb.get("brows", [])
	if brows.size() == 2:
		var tilt: float = g.call("angry") * 0.5 - g.call("sad") * 0.3
		var lift: float = (g.call("browUp") + g.call("surprised")) * 0.012 - g.call("browDown") * 0.01
		(brows[0] as MeshInstance3D).rotation.z = -tilt
		(brows[1] as MeshInstance3D).rotation.z = tilt
		for b in brows:
			(b as MeshInstance3D).position.y = 0.165 + lift


# ======================================================== import / convert ====

## target: "female_1" | "female_2" | "female_new" | "male". Returns the new slot id or "".
func import_file(src: String, target: String) -> String:
	if not FileAccess.file_exists(src):
		model_failed.emit("", "File not readable: %s (grant storage permission or use Scan Downloads)" % src)
		return ""
	var base := _safe_name(src.get_file().get_basename())
	var dest_dir := MALE_USER if target == "male" else FEMALE_USER
	var dest_name := base + ".glb"
	if target == "female_1" or target == "female_2":
		dest_name = target + ".glb"
	var dest := dest_dir + dest_name
	busy_changed.emit("Importing %s ..." % src.get_file())
	var ok := false
	if src.to_lower().ends_with(".glb") or src.to_lower().ends_with(".vrm"):   # VRM is a glTF binary
		var bytes := FileAccess.get_file_as_bytes(src)
		if bytes.size() > 12:
			var f := FileAccess.open(dest, FileAccess.WRITE)
			if f != null:
				f.store_buffer(bytes)
				f.close()
				ok = true
	else:
		ok = await _convert_to_glb(src, dest)
	busy_changed.emit("")
	if not ok:
		model_failed.emit("", "Import failed for " + src)
		return ""
	refresh_slots()
	var id: String
	if target == "female_1" or target == "female_2":
		id = target
	elif target == "male":
		id = "male_" + dest_name.get_basename()
	else:
		id = "female_x_" + dest_name.get_basename()
	await equip(id)
	return id


func _convert_to_glb(src_gltf: String, dest_glb: String) -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var result := {"err": ERR_BUSY}
	var base_dir := src_gltf.get_base_dir()
	var th := Thread.new()
	th.start(func() -> void:
		var e: int = doc.append_from_file(src_gltf, state, 0, base_dir)
		if e == OK:
			e = doc.write_to_filesystem(state, dest_glb)
		result.err = e)
	while th.is_alive():
		await get_tree().process_frame
	th.wait_to_finish()
	return result.err == OK


static func _safe_name(s: String) -> String:
	var out := ""
	for ch in s:
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "-" or ch == "_":
			out += ch
		else:
			out += "_"
	out = out.strip_edges()
	if out == "":
		out = "model"
	return out.substr(0, 48)


# =============================================================== Sketchfab ====

## Returns {ok, models: [{uid,name,faces,thumb,author,license}], next, error}
func sketchfab_search(query: String, next_url: String = "") -> Dictionary:
	var url := next_url
	if url == "":
		var q := query.strip_edges()
		if q == "":
			q = "anime boy character rigged"
		url = "https://api.sketchfab.com/v3/search?type=models&q=%s&downloadable=true&archives_flavours=false&max_face_count=%d&count=24&sort_by=-likeCount" % [q.uri_encode(), MAX_TRIS]
	var res: Dictionary = await api.request(url, HTTPClient.METHOD_GET, api.sketchfab_headers(), PackedByteArray(), 30.0)
	if not res.ok:
		return {"ok": false, "models": [], "next": "", "error": res.error}
	var data: Variant = api.parse_json(res.body)
	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "models": [], "next": "", "error": "Bad Sketchfab response"}
	var models: Array = []
	for r in data.get("results", []):
		var faces := int(r.get("faceCount", 0))
		if faces <= 0 or faces > MAX_TRIS:
			continue
		var thumb := ""
		var best_w := 0
		var imgs: Array = r.get("thumbnails", {}).get("images", [])
		for im in imgs:
			var w := int(im.get("width", 0))
			if thumb == "" or (w >= 200 and (best_w < 200 or w < best_w)):
				thumb = str(im.get("url", ""))
				best_w = w
		var user: Dictionary = r.get("user", {}) if typeof(r.get("user", {})) == TYPE_DICTIONARY else {}
		var lic: Dictionary = r.get("license", {}) if typeof(r.get("license", {})) == TYPE_DICTIONARY else {}
		models.append({"uid": str(r.get("uid", "")), "name": str(r.get("name", "Model")), "faces": faces,
			"thumb": thumb, "author": str(user.get("displayName", user.get("username", ""))),
			"license": str(lic.get("label", ""))})
	var nxt: Variant = data.get("next", "")
	return {"ok": true, "models": models, "next": "" if nxt == null else str(nxt), "error": ""}


func sketchfab_thumbnail(url: String) -> Texture2D:
	if url == "":
		return null
	var res: Dictionary = await api.request(url, HTTPClient.METHOD_GET, PackedStringArray(), PackedByteArray(), 30.0)
	if not res.ok:
		return null
	var b: PackedByteArray = res.body
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if b.size() > 4 and b[0] == 0xFF and b[1] == 0xD8:
		err = img.load_jpg_from_buffer(b)
	elif b.size() > 4 and b[0] == 0x89 and b[1] == 0x50:
		err = img.load_png_from_buffer(b)
	elif b.size() > 12 and b.slice(0, 4).get_string_from_ascii() == "RIFF":
		err = img.load_webp_from_buffer(b)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)


## Downloads (needs the user's Sketchfab token), converts to .glb in user://models/male/ and equips.
func sketchfab_download(uid: String, display_name: String) -> Dictionary:
	if str(api.cfg.sketchfab_key).strip_edges() == "":
		return {"ok": false, "error": "Sketchfab API token required for downloads (Settings > API > Sketchfab API Key)."}
	busy_changed.emit("Requesting download link ...")
	var info: Dictionary = await api.request("https://api.sketchfab.com/v3/models/%s/download" % uid,
			HTTPClient.METHOD_GET, api.sketchfab_headers(), PackedByteArray(), 30.0)
	if not info.ok:
		busy_changed.emit("")
		var hint := " (check your Sketchfab token)" if info.code == 401 or info.code == 403 else ""
		return {"ok": false, "error": str(info.error) + hint}
	var data: Variant = api.parse_json(info.body)
	var url := ""
	if typeof(data) == TYPE_DICTIONARY:
		for key in ["glb", "gltf"]:
			if data.has(key) and typeof(data[key]) == TYPE_DICTIONARY and str(data[key].get("url", "")) != "":
				url = str(data[key].url)
				break
	if url == "":
		busy_changed.emit("")
		return {"ok": false, "error": "Sketchfab offered no glTF/GLB download for this model"}
	busy_changed.emit("Downloading %s ..." % display_name)
	# The signed URL must NOT carry our Authorization header.
	var dl: Dictionary = await api.request(url, HTTPClient.METHOD_GET, PackedStringArray(), PackedByteArray(), 600.0)
	if not dl.ok:
		busy_changed.emit("")
		return {"ok": false, "error": dl.error}
	var bytes: PackedByteArray = dl.body
	var stem := "%s_%s" % [_safe_name(display_name), uid.substr(0, 6)]
	var out_glb := MALE_USER + stem + ".glb"
	var ok := false
	if bytes.size() > 4 and bytes.slice(0, 4).get_string_from_ascii() == "glTF":
		var f := FileAccess.open(out_glb, FileAccess.WRITE)
		if f != null:
			f.store_buffer(bytes)
			f.close()
			ok = true
	elif bytes.size() > 4 and bytes.slice(0, 2).get_string_from_ascii() == "PK":
		busy_changed.emit("Extracting archive ...")
		ok = await _extract_and_convert(bytes, uid, out_glb)
	busy_changed.emit("")
	if not ok:
		return {"ok": false, "error": "Downloaded archive did not contain a usable glTF model"}
	refresh_slots()
	var id := "male_" + stem
	await equip(id)
	return {"ok": true, "id": id, "error": ""}


func _extract_and_convert(zip_bytes: PackedByteArray, uid: String, out_glb: String) -> bool:
	var tmp_zip := "user://tmp/%s.zip" % uid
	var f := FileAccess.open(tmp_zip, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(zip_bytes)
	f.close()
	var zr := ZIPReader.new()
	if zr.open(tmp_zip) != OK:
		DirAccess.remove_absolute(tmp_zip)
		return false
	var tmp_dir := "user://tmp/m_%s/" % uid
	var glb_found := ""
	var gltf_found := ""
	for fn in zr.get_files():
		if fn.ends_with("/") or fn.contains("..") or fn.begins_with("/") or fn.contains("\\"):
			continue
		var dest := tmp_dir + fn
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var out := FileAccess.open(dest, FileAccess.WRITE)
		if out == null:
			continue
		out.store_buffer(zr.read_file(fn))
		out.close()
		var low := fn.to_lower()
		if low.ends_with(".glb") and glb_found == "":
			glb_found = dest
		elif low.ends_with(".gltf") and gltf_found == "":
			gltf_found = dest
	zr.close()
	var ok := false
	if glb_found != "":
		ok = DirAccess.copy_absolute(glb_found, out_glb) == OK
	elif gltf_found != "":
		ok = await _convert_to_glb(gltf_found, out_glb)
	_remove_dir(tmp_dir)
	DirAccess.remove_absolute(tmp_zip)
	return ok


func _remove_dir(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for file in d.get_files():
		d.remove(file)
	for sub in d.get_directories():
		_remove_dir(path.path_join(sub))
	DirAccess.remove_absolute(path)
