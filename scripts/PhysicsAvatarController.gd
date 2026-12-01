class_name PhysicsAvatarController
extends Node
## Procedural + physical avatar motion:
##  - AnimationTree state machine (Idle_1, Idle_2, Talking, Thinking, Angry, Shy)
##    drives the `pose_*` parameters below (anti T-pose: arms are re-aimed down)
##  - spring-damper secondary motion, breathing, blinking, look-at IK
##  - hybrid active ragdoll: PhysicalBone3D bodies PD-driven toward the pose
##  - screen poke / push raycasts that apply physical impulses

signal affection(kind: String)
signal touched(region: String, strength: float, world_pos: Vector3, emotion: String)

const RAGDOLL_BONES := ["Spine", "Chest", "UpperChest", "Neck", "Head", "LeftUpperArm", "RightUpperArm", "LeftForeArm", "RightForeArm"]
const PHYS_LAYER_BIT := 2        # collision layer value used only for picking
const KP_LIN := 480.0
const KD_LIN := 38.0
const KP_ANG := 380.0
const KD_ANG := 30.0

const ANIMS := {
	"Idle_1": {"len": 6.0, "tracks": {
		"pose_hip_roll": [[0.0, 0.0], [1.5, 0.02], [3.0, 0.0], [4.5, -0.02], [6.0, 0.0]],
		"pose_hip_yaw": [[0.0, 0.0], [3.0, 0.015], [6.0, 0.0]],
		"pose_head_roll": [[0.0, 0.0], [2.0, 0.03], [4.0, -0.03], [6.0, 0.0]],
		"pose_chest_pitch": [[0.0, 0.0], [3.0, 0.015], [6.0, 0.0]],
		"pose_arm_swing_l": [[0.0, 0.0], [3.0, 0.04], [6.0, 0.0]],
		"pose_arm_swing_r": [[0.0, 0.0], [3.0, 0.03], [6.0, 0.0]],
	}},
	"Idle_2": {"len": 4.5, "tracks": {
		"pose_hip_roll": [[0.0, 0.0], [1.1, 0.055], [2.25, 0.0], [3.4, -0.055], [4.5, 0.0]],
		"pose_hip_yaw": [[0.0, 0.0], [1.1, 0.04], [2.25, 0.0], [3.4, -0.04], [4.5, 0.0]],
		"pose_head_roll": [[0.0, 0.03], [2.25, -0.06], [4.5, 0.03]],
		"pose_head_yaw": [[0.0, 0.0], [1.1, 0.08], [2.25, 0.0], [3.4, -0.08], [4.5, 0.0]],
		"pose_head_pitch": [[0.0, -0.03], [2.25, -0.06], [4.5, -0.03]],
		"pose_arm_swing_l": [[0.0, 0.06], [2.25, 0.14], [4.5, 0.06]],
		"pose_arm_swing_r": [[0.0, 0.14], [2.25, 0.06], [4.5, 0.14]],
		"pose_forearm_l": [[0.0, 0.1], [2.25, 0.25], [4.5, 0.1]],
		"pose_forearm_r": [[0.0, 0.25], [2.25, 0.1], [4.5, 0.25]],
	}},
	"Talking": {"len": 2.4, "tracks": {
		"pose_head_pitch": [[0.0, 0.0], [0.6, 0.05], [1.2, -0.03], [1.8, 0.04], [2.4, 0.0]],
		"pose_head_yaw": [[0.0, 0.0], [0.6, 0.06], [1.2, -0.02], [1.8, -0.06], [2.4, 0.0]],
		"pose_head_roll": [[0.0, 0.0], [1.2, 0.04], [2.4, 0.0]],
		"pose_chest_pitch": [[0.0, 0.0], [1.2, 0.03], [2.4, 0.0]],
		"pose_arm_swing_l": [[0.0, 0.15], [1.2, 0.38], [2.4, 0.15]],
		"pose_arm_swing_r": [[0.0, 0.3], [1.2, 0.12], [2.4, 0.3]],
		"pose_forearm_l": [[0.0, 0.3], [1.2, 0.75], [2.4, 0.3]],
		"pose_forearm_r": [[0.0, 0.6], [1.2, 0.25], [2.4, 0.6]],
		"pose_hip_roll": [[0.0, 0.0], [1.2, 0.02], [2.4, 0.0]],
	}},
	"Thinking": {"len": 5.0, "tracks": {
		"pose_head_roll": [[0.0, 0.12], [2.5, 0.16], [5.0, 0.12]],
		"pose_head_pitch": [[0.0, -0.07], [2.5, -0.1], [5.0, -0.07]],
		"pose_head_yaw": [[0.0, 0.16], [2.5, 0.1], [5.0, 0.16]],
		"pose_arm_swing_r": [[0.0, 0.85], [2.5, 0.95], [5.0, 0.85]],
		"pose_forearm_r": [[0.0, 1.45], [2.5, 1.55], [5.0, 1.45]],
		"pose_arm_swing_l": [[0.0, 0.1], [5.0, 0.1]],
		"pose_hip_roll": [[0.0, 0.03], [2.5, 0.0], [5.0, 0.03]],
	}},
	"Angry": {"len": 1.2, "tracks": {
		"pose_head_pitch": [[0.0, 0.14], [0.6, 0.12], [1.2, 0.14]],
		"pose_head_roll": [[0.0, 0.02], [0.15, -0.02], [0.3, 0.02], [0.45, -0.02], [0.6, 0.02], [0.75, -0.02], [0.9, 0.02], [1.05, -0.02], [1.2, 0.02]],
		"pose_chest_pitch": [[0.0, -0.06], [1.2, -0.06]],
		"pose_shoulder_l": [[0.0, 0.14], [1.2, 0.14]],
		"pose_shoulder_r": [[0.0, 0.14], [1.2, 0.14]],
		"pose_arm_swing_l": [[0.0, 0.14], [0.6, 0.18], [1.2, 0.14]],
		"pose_arm_swing_r": [[0.0, 0.14], [0.6, 0.18], [1.2, 0.14]],
		"pose_forearm_l": [[0.0, 1.0], [1.2, 1.0]],
		"pose_forearm_r": [[0.0, 1.0], [1.2, 1.0]],
	}},
	"Surprised": {"len": 1.4, "tracks": {
		"pose_head_pitch": [[0.0, -0.14], [0.7, -0.1], [1.4, -0.14]],
		"pose_chest_pitch": [[0.0, -0.08], [1.4, -0.08]],
		"pose_shoulder_l": [[0.0, 0.12], [1.4, 0.12]],
		"pose_shoulder_r": [[0.0, 0.12], [1.4, 0.12]],
		"pose_arm_swing_l": [[0.0, 0.12], [0.7, 0.16], [1.4, 0.12]],
		"pose_arm_swing_r": [[0.0, 0.12], [0.7, 0.16], [1.4, 0.12]],
		"pose_forearm_l": [[0.0, 0.35], [1.4, 0.35]],
		"pose_forearm_r": [[0.0, 0.35], [1.4, 0.35]],
	}},
	"Happy": {"len": 1.6, "tracks": {
		"pose_hip_roll": [[0.0, 0.0], [0.4, 0.06], [0.8, 0.0], [1.2, -0.06], [1.6, 0.0]],
		"pose_head_roll": [[0.0, 0.08], [0.8, -0.08], [1.6, 0.08]],
		"pose_head_pitch": [[0.0, -0.03], [0.8, -0.07], [1.6, -0.03]],
		"pose_arm_swing_l": [[0.0, 0.15], [0.8, 0.3], [1.6, 0.15]],
		"pose_arm_swing_r": [[0.0, 0.3], [0.8, 0.15], [1.6, 0.3]],
		"pose_forearm_l": [[0.0, 0.5], [0.8, 0.8], [1.6, 0.5]],
		"pose_forearm_r": [[0.0, 0.8], [0.8, 0.5], [1.6, 0.8]],
		"pose_chest_pitch": [[0.0, 0.0], [0.4, -0.02], [0.8, 0.0], [1.2, -0.02], [1.6, 0.0]],
	}},
	"Wave": {"len": 1.2, "tracks": {
		"pose_arm_swing_r": [[0.0, 2.2], [1.2, 2.2]],
		"pose_forearm_r": [[0.0, 0.5], [0.3, 1.1], [0.6, 0.5], [0.9, 1.1], [1.2, 0.5]],
		"pose_shoulder_r": [[0.0, 0.12], [1.2, 0.12]],
		"pose_head_roll": [[0.0, 0.06], [1.2, 0.06]],
		"pose_head_pitch": [[0.0, -0.04], [1.2, -0.04]],
	}},
	"Nod": {"len": 1.2, "tracks": {
		"pose_head_pitch": [[0.0, 0.0], [0.3, 0.3], [0.6, 0.0], [0.9, 0.3], [1.2, 0.0]],
		"pose_chest_pitch": [[0.0, 0.0], [0.3, 0.04], [0.6, 0.0], [0.9, 0.04], [1.2, 0.0]],
	}},
	"ShakeHead": {"len": 1.2, "tracks": {
		"pose_head_yaw": [[0.0, 0.0], [0.15, 0.4], [0.45, -0.4], [0.75, 0.4], [1.05, -0.4], [1.2, 0.0]],
	}},
	"Bow": {"len": 2.0, "tracks": {
		"pose_chest_pitch": [[0.0, 0.0], [0.6, 0.7], [1.4, 0.7], [2.0, 0.0]],
		"pose_head_pitch": [[0.0, 0.0], [0.6, 0.25], [1.4, 0.25], [2.0, 0.0]],
		"pose_arm_swing_l": [[0.0, 0.0], [0.6, 0.12], [1.4, 0.12], [2.0, 0.0]],
		"pose_arm_swing_r": [[0.0, 0.0], [0.6, 0.12], [1.4, 0.12], [2.0, 0.0]],
	}},
	"Cheer": {"len": 1.0, "tracks": {
		"pose_arm_swing_l": [[0.0, 2.4], [0.5, 2.0], [1.0, 2.4]],
		"pose_arm_swing_r": [[0.0, 2.0], [0.5, 2.4], [1.0, 2.0]],
		"pose_forearm_l": [[0.0, 0.3], [1.0, 0.3]],
		"pose_forearm_r": [[0.0, 0.3], [1.0, 0.3]],
		"pose_hip_roll": [[0.0, 0.05], [0.5, -0.05], [1.0, 0.05]],
		"pose_head_pitch": [[0.0, -0.1], [1.0, -0.1]],
		"pose_chest_pitch": [[0.0, -0.05], [1.0, -0.05]],
	}},
	"Dance": {"len": 2.4, "tracks": {
		"pose_hip_roll": [[0.0, 0.0], [0.6, 0.12], [1.2, 0.0], [1.8, -0.12], [2.4, 0.0]],
		"pose_hip_yaw": [[0.0, 0.0], [0.6, 0.1], [1.2, 0.0], [1.8, -0.1], [2.4, 0.0]],
		"pose_head_roll": [[0.0, 0.0], [0.6, 0.1], [1.2, 0.0], [1.8, -0.1], [2.4, 0.0]],
		"pose_arm_swing_l": [[0.0, 0.8], [0.6, 1.6], [1.2, 0.8], [1.8, 0.2], [2.4, 0.8]],
		"pose_arm_swing_r": [[0.0, 0.8], [0.6, 0.2], [1.2, 0.8], [1.8, 1.6], [2.4, 0.8]],
		"pose_forearm_l": [[0.0, 0.6], [1.2, 1.0], [2.4, 0.6]],
		"pose_forearm_r": [[0.0, 1.0], [1.2, 0.6], [2.4, 1.0]],
		"pose_chest_pitch": [[0.0, 0.0], [0.6, -0.04], [1.2, 0.0], [1.8, -0.04], [2.4, 0.0]],
	}},
	"Shrug": {"len": 1.6, "tracks": {
		"pose_shoulder_l": [[0.0, 0.3], [1.6, 0.3]],
		"pose_shoulder_r": [[0.0, 0.3], [1.6, 0.3]],
		"pose_forearm_l": [[0.0, 0.9], [1.6, 0.9]],
		"pose_forearm_r": [[0.0, 0.9], [1.6, 0.9]],
		"pose_arm_swing_l": [[0.0, 0.2], [1.6, 0.2]],
		"pose_arm_swing_r": [[0.0, 0.2], [1.6, 0.2]],
		"pose_head_roll": [[0.0, 0.1], [1.6, 0.1]],
	}},
	"LookAround": {"len": 6.0, "tracks": {
		"pose_head_yaw": [[0.0, 0.0], [1.0, 0.55], [2.4, 0.55], [3.2, -0.5], [4.6, -0.5], [6.0, 0.0]],
		"pose_head_pitch": [[0.0, 0.0], [1.0, -0.06], [2.4, -0.06], [3.2, 0.04], [4.6, 0.04], [6.0, 0.0]],
		"pose_head_roll": [[0.0, 0.0], [1.0, 0.05], [3.2, -0.05], [6.0, 0.0]],
		"pose_spine_roll": [[0.0, 0.0], [1.0, -0.04], [3.2, 0.04], [6.0, 0.0]],
		"pose_hip_yaw": [[0.0, 0.0], [1.0, 0.08], [3.2, -0.08], [6.0, 0.0]],
	}},
	"Stretch": {"len": 4.5, "tracks": {
		"pose_arm_swing_l": [[0.0, 0.1], [1.2, 2.5], [3.0, 2.5], [4.5, 0.1]],
		"pose_arm_swing_r": [[0.0, 0.1], [1.2, 2.5], [3.0, 2.5], [4.5, 0.1]],
		"pose_forearm_l": [[0.0, 0.2], [1.2, 0.1], [3.0, 0.1], [4.5, 0.2]],
		"pose_forearm_r": [[0.0, 0.2], [1.2, 0.1], [3.0, 0.1], [4.5, 0.2]],
		"pose_chest_pitch": [[0.0, 0.0], [1.2, -0.14], [3.0, -0.14], [4.5, 0.0]],
		"pose_head_pitch": [[0.0, 0.0], [1.2, -0.2], [3.0, -0.2], [4.5, 0.0]],
		"pose_shoulder_l": [[0.0, 0.0], [1.2, 0.1], [3.0, 0.1], [4.5, 0.0]],
		"pose_shoulder_r": [[0.0, 0.0], [1.2, 0.1], [3.0, 0.1], [4.5, 0.0]],
	}},
	"Sway": {"len": 4.0, "tracks": {
		"pose_hip_roll": [[0.0, 0.0], [1.0, 0.09], [2.0, 0.0], [3.0, -0.09], [4.0, 0.0]],
		"pose_hip_yaw": [[0.0, 0.0], [1.0, 0.05], [2.0, 0.0], [3.0, -0.05], [4.0, 0.0]],
		"pose_head_roll": [[0.0, 0.0], [1.0, -0.06], [3.0, 0.06], [4.0, 0.0]],
		"pose_arm_swing_l": [[0.0, 0.05], [1.0, 0.25], [2.0, 0.05], [3.0, -0.1], [4.0, 0.05]],
		"pose_arm_swing_r": [[0.0, 0.05], [1.0, -0.1], [2.0, 0.05], [3.0, 0.25], [4.0, 0.05]],
		"pose_forearm_l": [[0.0, 0.15], [2.0, 0.3], [4.0, 0.15]],
		"pose_forearm_r": [[0.0, 0.3], [2.0, 0.15], [4.0, 0.3]],
	}},
	"Hug": {"len": 2.6, "tracks": {
		"pose_arm_swing_l": [[0.0, 0.1], [0.7, 1.25], [1.8, 1.25], [2.6, 0.1]],
		"pose_arm_swing_r": [[0.0, 0.1], [0.7, 1.25], [1.8, 1.25], [2.6, 0.1]],
		"pose_forearm_l": [[0.0, 0.2], [0.7, 0.75], [1.8, 0.75], [2.6, 0.2]],
		"pose_forearm_r": [[0.0, 0.2], [0.7, 0.75], [1.8, 0.75], [2.6, 0.2]],
		"pose_chest_pitch": [[0.0, 0.0], [0.7, 0.1], [1.8, 0.1], [2.6, 0.0]],
		"pose_head_roll": [[0.0, 0.0], [0.7, 0.1], [1.8, 0.1], [2.6, 0.0]],
		"pose_shoulder_l": [[0.0, 0.0], [0.7, 0.06], [2.6, 0.0]],
		"pose_shoulder_r": [[0.0, 0.0], [0.7, 0.06], [2.6, 0.0]],
	}},
	"Kiss": {"len": 2.6, "tracks": {
		"pose_arm_swing_r": [[0.0, 0.2], [0.5, 1.3], [1.0, 1.3], [1.5, 1.75], [2.6, 0.2]],
		"pose_forearm_r": [[0.0, 0.4], [0.5, 2.0], [1.0, 2.0], [1.5, 0.5], [2.6, 0.4]],
		"pose_head_roll": [[0.0, 0.0], [0.5, 0.1], [1.5, 0.12], [2.6, 0.0]],
		"pose_head_pitch": [[0.0, 0.0], [0.5, -0.04], [1.5, -0.08], [2.6, 0.0]],
		"pose_chest_pitch": [[0.0, 0.0], [1.5, -0.04], [2.6, 0.0]],
		"pose_hip_roll": [[0.0, 0.0], [1.0, 0.03], [2.6, 0.0]],
	}},
	"Shy": {"len": 5.0, "tracks": {
		"pose_head_pitch": [[0.0, 0.25], [2.5, 0.3], [5.0, 0.25]],
		"pose_head_roll": [[0.0, 0.12], [2.5, 0.07], [5.0, 0.12]],
		"pose_head_yaw": [[0.0, -0.16], [2.5, -0.1], [5.0, -0.16]],
		"pose_shoulder_l": [[0.0, 0.12], [5.0, 0.12]],
		"pose_shoulder_r": [[0.0, 0.12], [5.0, 0.12]],
		"pose_arm_swing_l": [[0.0, 0.28], [2.5, 0.22], [5.0, 0.28]],
		"pose_arm_swing_r": [[0.0, 0.28], [2.5, 0.22], [5.0, 0.28]],
		"pose_forearm_l": [[0.0, 1.3], [5.0, 1.3]],
		"pose_forearm_r": [[0.0, 1.3], [5.0, 1.3]],
		"pose_hip_roll": [[0.0, 0.0], [1.25, 0.045], [2.5, 0.0], [3.75, -0.045], [5.0, 0.0]],
	}},
}

const EMOTION_MORPHS := {
	"neutral": {},
	"happy": {"smile": 0.85, "browUp": 0.2},
	"thinking": {"browUp": 0.35},
	"angry": {"angry": 0.9, "browDown": 0.8},
	"shy": {"smile": 0.35, "browUp": 0.25},
	"surprised": {"surprised": 0.9, "browUp": 0.8},
}
const EMOTION_CHANNELS := ["smile", "angry", "sad", "surprised", "browUp", "browDown"]

# ---- pose parameters (animated by the AnimationTree via value tracks) -------
var pose_hip_roll := 0.0
var pose_hip_yaw := 0.0
var pose_chest_pitch := 0.0
var pose_spine_roll := 0.0
var pose_head_pitch := 0.0
var pose_head_yaw := 0.0
var pose_head_roll := 0.0
var pose_arm_swing_l := 0.0
var pose_arm_swing_r := 0.0
var pose_forearm_l := 0.0
var pose_forearm_r := 0.0
var pose_shoulder_l := 0.0
var pose_shoulder_r := 0.0

var models: ModelManager
var api: APIClient
var tts: TTSAndLipSync
var camera: Camera3D

const GESTURES := {"wave": "Wave", "nod": "Nod", "shake": "ShakeHead", "shake_head": "ShakeHead", "no": "ShakeHead",
	"bow": "Bow", "cheer": "Cheer", "dance": "Dance", "shrug": "Shrug",
	"stretch": "Stretch", "look": "LookAround", "look_around": "LookAround", "sway": "Sway",
	"hug": "Hug", "kiss": "Kiss", "blow_kiss": "Kiss", "flying_kiss": "Kiss"}

var edit_mode := false                  # pose editor: animation frozen, manual bone control
var _manual: Dictionary = {}            # bone idx -> Vector3 (bend x, turn y, tilt z) in radians
var _idle_timer := 6.0
var _gesture := ""
var _gesture_t := 0.0
var _turn_tween: Tween
var emotion := "neutral"
var speaking := false
var ragdoll_running := false

var _info: Dictionary = {}
var _holder: Node3D
var _skel: Skeleton3D
var _bone_map: Dictionary = {}
var _rest: Array = []                 # Transform3D local neutral pose per bone (pose at load)
var _rest_g: Array = []               # Transform3D global neutral pose per bone (skeleton space)
var _rest_q: Array = []               # Quaternion local rest per bone
var _parent: PackedInt32Array = PackedInt32Array()
var _lax: Dictionary = {}             # bone idx -> [axisX, axisY, axisZ] in bone-local space
var _arm_base: Dictionary = {}        # bone idx -> Basis (anti T-pose)
var _a2s := Basis.IDENTITY            # skeleton-space -> avatar-space basis
var _side: Dictionary = {}            # canonical -> +1/-1 (on +X / -X of avatar)
var _eye_bones: Array = []
var _eye_mask: Dictionary = {}        # eye bone idx -> axis mask used to squash it (blink)
var _blink_value := 0.0
var _offsets: Dictionary = {}         # bone idx -> Basis (latest frame)

var _player: AnimationPlayer
var _tree: AnimationTree
var _state := ""
var _idle_swap := 8.0

var _sim: PhysicalBoneSimulator3D
var _pbs: Array = []
var _proxy: StaticBody3D
var springs := SpringBones.new()
var spring_interval := 0.0          # 0 = every frame; quality manager raises it on weak phones
var _spring_acc := 0.0
var _ragdoll_cooldown := 0.0

var _sec: Dictionary = {}             # canonical -> {"p": Vector3, "v": Vector3}
var _prev_hip := 0.0
var _prev_chest := 0.0
var _t := 0.0
var _breath_boost := 0.0
var _startle := 0.0
var _fl: Dictionary = {}              # current flinch (touch reaction) offsets
var _fl_tgt: Dictionary = {}
var _fl_hold := 0.0
var _last_react := -10.0
var _react_blink := 0.0
var _react_blink_tgt := 0.0
var _react_t := 0.0
var _shake_t := 0.0
var _blink_t := -1.0
var _next_blink := 3.0
var _look_target := Vector3.ZERO
var _look_hold := 0.0
var _look := Vector2.ZERO             # yaw, pitch (smoothed)
var _look_v := Vector2.ZERO
var _em: Dictionary = {}
var _temp_emotion := ""
var _temp_timer := 0.0
var _sway := Vector2.ZERO             # proxy-only holder sway
var _sway_v := Vector2.ZERO


func _ready() -> void:
	_build_animation()
	for c in EMOTION_CHANNELS:
		_em[c] = 0.0
	_next_blink = randf_range(2.5, 5.0)


func setup(p_models: ModelManager, p_api: APIClient, p_tts: TTSAndLipSync, p_camera: Camera3D) -> void:
	models = p_models
	api = p_api
	tts = p_tts
	camera = p_camera
	tts.speech_started.connect(func(_txt: String) -> void: _set_speaking(true))
	tts.speech_finished.connect(func(_c: bool) -> void: _set_speaking(false))
	tts.sentence_finished.connect(func() -> void: _breath_boost = 1.0)


# ============================================================ animation ====

func _build_animation() -> void:
	_player = AnimationPlayer.new()
	_player.name = "AnimationPlayer"
	add_child(_player)
	var lib := AnimationLibrary.new()
	for aname in ANIMS.keys():
		var spec: Dictionary = ANIMS[aname]
		var anim := Animation.new()
		anim.length = float(spec.len)
		anim.loop_mode = Animation.LOOP_LINEAR
		for prop in spec.tracks.keys():
			var ti := anim.add_track(Animation.TYPE_VALUE)
			anim.track_set_path(ti, NodePath(".:" + str(prop)))
			anim.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
			for key in spec.tracks[prop]:
				anim.track_insert_key(ti, float(key[0]), float(key[1]))
		lib.add_animation(aname, anim)
	_player.add_animation_library("", lib)

	var sm := AnimationNodeStateMachine.new()
	for aname in ANIMS.keys():
		var node := AnimationNodeAnimation.new()
		node.animation = StringName(aname)
		sm.add_node(StringName(aname), node)
	var names: Array = ANIMS.keys()
	var start := AnimationNodeStateMachineTransition.new()
	start.xfade_time = 0.0
	sm.add_transition(&"Start", &"Idle_1", start)
	for a in names:
		for b in names:
			if a == b:
				continue
			var tr := AnimationNodeStateMachineTransition.new()
			tr.xfade_time = 0.4
			tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
			sm.add_transition(StringName(a), StringName(b), tr)
	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	add_child(_tree)
	_tree.tree_root = sm
	_tree.anim_player = NodePath("../AnimationPlayer")
	_tree.active = true
	var pb: AnimationNodeStateMachinePlayback = _tree.get("parameters/playback")
	if pb != null:
		pb.start(&"Idle_1")
	_state = "Idle_1"


func _travel(state: String) -> void:
	if state == _state or _tree == null:
		return
	var pb: AnimationNodeStateMachinePlayback = _tree.get("parameters/playback")
	if pb == null:
		return
	pb.travel(StringName(state))
	_state = state


func gesture_names() -> Array:
	return ["wave", "nod", "shake", "bow", "cheer", "dance", "shrug", "stretch", "look", "hug", "kiss"]


## Body control: play a named gesture (loops for ~2 cycles unless seconds is given).
func play_gesture(gname: String, seconds: float = -1.0) -> bool:
	var key: String = GESTURES.get(gname.strip_edges().to_lower().replace(" ", "_"), "")
	if key == "" or not ANIMS.has(key):
		return false
	if key == "Hug" or key == "Kiss":
		affection.emit(key.to_lower())
	_gesture = key
	_gesture_t = seconds if seconds > 0.0 else float(ANIMS[key].len) * (1.0 if key == "Bow" else 2.0)
	return true


## Turn the whole body: left / right / front / back / spin.
func turn(direction: String) -> bool:
	if _holder == null or _holder.get_parent() == null:
		return false
	var root_node: Node3D = _holder.get_parent()
	var base := PI if bool(api.cfg.get("flip_facing", false)) else 0.0
	var target := base
	match direction.strip_edges().to_lower():
		"left":
			target = base + 1.0
		"right":
			target = base - 1.0
		"back":
			target = base + PI
		"spin":
			target = root_node.rotation.y + TAU
		"front":
			target = base
		_:
			return false
	if _turn_tween != null and _turn_tween.is_valid():
		_turn_tween.kill()
	_turn_tween = create_tween()
	_turn_tween.tween_property(root_node, "rotation:y", target, 1.1 if direction.to_lower() == "spin" else 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return true


func _desired_state() -> String:
	if _gesture != "":
		return _gesture
	var e := _temp_emotion if _temp_emotion != "" else emotion
	match e:
		"thinking":
			return "Thinking"
		"angry":
			return "Angry"
		"shy":
			return "Shy"
		"surprised":
			return "Surprised"
		"happy":
			return "Talking" if speaking else "Happy"
		_:
			if speaking:
				return "Talking"
			return "Idle_2" if int(_t / _idle_swap) % 2 == 1 else "Idle_1"


## While she just stands, a visible idle life: look around, sway, stretch ...
func _idle_scheduler(delta: float) -> void:
	var e := _temp_emotion if _temp_emotion != "" else emotion
	if speaking or _gesture != "" or e != "neutral" or _skel == null:
		_idle_timer = maxf(_idle_timer, 4.0)
		return
	_idle_timer -= delta
	if _idle_timer > 0.0:
		return
	_idle_timer = randf_range(7.0, 13.0)
	var pick := ["LookAround", "Sway", "Idle_2", "LookAround", "Stretch", "Sway"]
	var name: String = pick[randi() % pick.size()]
	_gesture = name
	_gesture_t = float(ANIMS[name].len) + 0.2


func set_edit_mode(on: bool) -> void:
	edit_mode = on
	if _tree == null:
		return
	_tree.active = not on
	if on:
		for p in ["pose_hip_roll", "pose_hip_yaw", "pose_chest_pitch", "pose_spine_roll", "pose_head_pitch", "pose_head_yaw",
				"pose_head_roll", "pose_arm_swing_l", "pose_arm_swing_r", "pose_forearm_l", "pose_forearm_r", "pose_shoulder_l", "pose_shoulder_r"]:
			set(p, 0.0)
		_fl_tgt = {}
		_fl = {}
	else:
		var pb: AnimationNodeStateMachinePlayback = _tree.get("parameters/playback")
		if pb != null:
			pb.start(&"Idle_1")
		_state = "Idle_1"


# ---- manual pose (every bone that has rigging) --------------------------------

## Humanoid parts that exist on this rig: [{label, idx}]
func pose_parts() -> Array:
	var order := [["Head", "Head"], ["Neck", "Neck"], ["UpperChest", "Upper chest"], ["Chest", "Chest"], ["Spine", "Spine"], ["Hips", "Hips"],
		["LeftShoulder", "L shoulder"], ["LeftUpperArm", "L arm"], ["LeftForeArm", "L forearm"], ["LeftHand", "L hand"],
		["RightShoulder", "R shoulder"], ["RightUpperArm", "R arm"], ["RightForeArm", "R forearm"], ["RightHand", "R hand"],
		["LeftUpperLeg", "L thigh"], ["LeftLowerLeg", "L shin"], ["LeftFoot", "L foot"],
		["RightUpperLeg", "R thigh"], ["RightLowerLeg", "R shin"], ["RightFoot", "R foot"], ["Jaw", "Jaw"]]
	var out: Array = []
	for o in order:
		if _bone_map.has(o[0]):
			out.append({"label": o[1], "idx": int(_bone_map[o[0]])})
	return out


## Every other bone (fingers, ears, tails ...) except the ones the spring physics drives.
func other_bones() -> Array:
	var out: Array = []
	if _skel == null:
		return out
	var humanoid := {}
	for k in _bone_map.keys():
		humanoid[_bone_map[k]] = true
	var spring := {}
	for e in springs.bones:
		spring[e.i] = true
	for i in _skel.get_bone_count():
		if humanoid.has(i) or spring.has(i) or not _lax.has(i):
			continue
		var low := _skel.get_bone_name(i).to_lower()
		if low.ends_with("end") or low.contains("root") or low.contains("_end"):
			continue
		out.append({"label": _skel.get_bone_name(i), "idx": i})
	return out


func get_manual(idx: int) -> Vector3:
	return _manual.get(idx, Vector3.ZERO)


func set_manual(idx: int, v: Vector3) -> void:
	v = Vector3(clampf(v.x, -1.9, 1.9), clampf(v.y, -1.9, 1.9), clampf(v.z, -1.9, 1.9))
	if v.length() < 0.0005:
		_manual.erase(idx)
	else:
		_manual[idx] = v


func clear_manual() -> void:
	_manual.clear()


func export_manual() -> Dictionary:
	var out := {}
	for i in _manual.keys():
		var v: Vector3 = _manual[i]
		out[_skel.get_bone_name(i)] = [v.x, v.y, v.z]
	return out


func import_manual(d: Dictionary) -> void:
	_manual.clear()
	if _skel == null:
		return
	for bn in d.keys():
		var i := _skel.find_bone(str(bn))
		if i >= 0 and d[bn] is Array and d[bn].size() >= 3:
			set_manual(i, Vector3(float(d[bn][0]), float(d[bn][1]), float(d[bn][2])))


func set_emotion(e: String) -> void:
	if not EMOTION_MORPHS.has(e):
		e = "neutral"
	emotion = e


func react_temporarily(e: String, seconds: float) -> void:
	_temp_emotion = e
	_temp_timer = seconds


func _set_speaking(v: bool) -> void:
	speaking = v
	if not v:
		_breath_boost = 1.0


# ========================================================= model attach ====

func attach_model(info: Dictionary) -> void:
	_teardown()
	_info = info
	_holder = info.root
	_skel = info.skeleton
	_bone_map = info.bone_map
	_sec.clear()
	for c in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftUpperArm", "RightUpperArm"]:
		_sec[c] = {"p": Vector3.ZERO, "v": Vector3.ZERO}
	if _skel == null or _bone_map.is_empty() or not _bone_map.has("Head"):
		_build_proxy()
		return
	var n := _skel.get_bone_count()
	_rest.clear()
	_rest_q.clear()
	_parent = PackedInt32Array()
	_rest_g.clear()
	for i in n:
		var r := _skel.get_bone_pose(i)      # the pose the mesh is displayed in at load
		_rest_g.append(_skel.get_bone_global_pose(i))
		_rest.append(r)
		_rest_q.append(r.basis.orthonormalized().get_rotation_quaternion())
		_parent.append(_skel.get_bone_parent(i))
	_a2s = _holder.global_transform.basis.orthonormalized().inverse() * _skel.global_transform.basis.orthonormalized()
	_prepare_axes()
	_compute_arm_bases()
	_find_eye_bones()
	if bool(api.cfg.get("ragdoll", false)):
		_build_ragdoll()               # physics bodies only when the (experimental) ragdoll is on
	springs.setup(_skel)


func _teardown() -> void:
	springs.clear()
	ragdoll_running = false
	_pbs.clear()
	_sim = null
	_proxy = null
	_rest.clear()
	_rest_g.clear()
	_rest_q.clear()
	_lax.clear()
	_arm_base.clear()
	_offsets.clear()
	_eye_bones.clear()
	_skel = null
	_holder = null
	_sway = Vector2.ZERO
	_sway_v = Vector2.ZERO


## Bone-local rotation axes for avatar-space X/Y/Z, so every pose rotation is
## expressed in a convention-independent way (works for Mixamo/VRoid/Sketchfab).
func _prepare_axes() -> void:
	var s2a_inv := _a2s.inverse()
	for i in _skel.get_bone_count():
		var g: Basis = (_rest_g[i] as Transform3D).basis.orthonormalized()
		_lax[i] = _axes_for(g, s2a_inv)


func _axes_for(conj: Basis, s2a_inv: Basis) -> Array:
	var ci := conj.inverse()
	return [
		(ci * (s2a_inv * Vector3.RIGHT)).normalized(),
		(ci * (s2a_inv * Vector3.UP)).normalized(),
		(ci * (s2a_inv * Vector3.BACK)).normalized(),
	]


func _rest_global_origin_av(i: int) -> Vector3:
	return _a2s * (_rest_g[i] as Transform3D).origin


func _compute_arm_bases() -> void:
	var s2a_inv := _a2s.inverse()
	var hips_x := 0.0
	if _bone_map.has("Hips"):
		hips_x = _rest_global_origin_av(_bone_map["Hips"]).x
	for side_name in ["Left", "Right"]:
		var ui: int = _bone_map.get(side_name + "UpperArm", -1)
		var fi: int = _bone_map.get(side_name + "ForeArm", -1)
		if ui < 0 or fi < 0:
			continue
		var pu := _rest_global_origin_av(ui)
		var pf := _rest_global_origin_av(fi)
		var sgn := 1.0 if pu.x >= hips_x else -1.0
		_side[side_name] = sgn
		var dir_u := (pf - pu).normalized()
		var down_ang := 0.62 if bool(_info.get("auto_rigged", false)) else 0.2   # rig-less models: milder (less skin stretching)
		var target_u := Vector3(sgn * sin(down_ang), -cos(down_ang), 0.0)
		var q_u := Quaternion(dir_u, target_u)
		var ang_u := q_u.get_angle()
		var axis_u_av := q_u.get_axis()
		var r_u_s := Basis.IDENTITY
		if ang_u > 0.004 and axis_u_av.is_finite():
			var axis_u_s := (s2a_inv * axis_u_av).normalized()
			var bg_u: Basis = (_rest_g[ui] as Transform3D).basis.orthonormalized()
			_arm_base[ui] = Basis((bg_u.inverse() * axis_u_s).normalized(), ang_u)
			r_u_s = Basis(axis_u_s, ang_u)
		# forearm: slight natural elbow bend, aimed in avatar space
		var hi: int = _bone_map.get(side_name + "Hand", -1)
		var bg_f: Basis = (_rest_g[fi] as Transform3D).basis.orthonormalized()
		var conj_f: Basis = (r_u_s * bg_f).orthonormalized()
		_lax[fi] = _axes_for(conj_f, s2a_inv)
		if hi >= 0:
			var ph := _rest_global_origin_av(hi)
			var dir_f_av := (_a2s * (r_u_s * (s2a_inv * (ph - pf)))).normalized()
			var target_f := Vector3(sgn * 0.10, -0.9, 0.42).normalized()
			var q_f := Quaternion(dir_f_av, target_f)
			var ang_f := q_f.get_angle()
			var axis_f_av := q_f.get_axis()
			if ang_f > 0.004 and axis_f_av.is_finite():
				var axis_f_s := (s2a_inv * axis_f_av).normalized()
				_arm_base[fi] = Basis((conj_f.inverse() * axis_f_s).normalized(), ang_f)


func _find_eye_bones() -> void:
	_eye_bones.clear()
	_eye_mask.clear()
	for i in _skel.get_bone_count():
		var low := _skel.get_bone_name(i).to_lower()
		if low.contains("eye") and not low.contains("end") and not (low.contains("brow") or low.contains("lash") or low.contains("lid") or low.contains("blow")):
			_eye_bones.append(i)
			var a: Vector3 = _lax[i][1]
			var k := 0
			if absf(a.y) > absf(a[k]):
				k = 1
			if absf(a.z) > absf(a[k]):
				k = 2
			var mask := Vector3.ZERO
			mask[k] = 1.0
			_eye_mask[i] = mask


# ============================================================== ragdoll ====

func _build_ragdoll() -> void:
	_pbs.clear()
	_sim = PhysicalBoneSimulator3D.new()
	_sim.name = "PhysicalBoneSimulator3D"
	_skel.add_child(_sim)
	for canon in RAGDOLL_BONES:
		if not _bone_map.has(canon):
			continue
		var idx: int = _bone_map[canon]
		var length := 0.12
		var dir_local := Vector3.UP
		var child := _first_child(idx)
		if child >= 0:
			var co: Vector3 = (_rest[child] as Transform3D).origin
			if co.length() > 0.001:
				length = co.length()
				dir_local = co.normalized()
		var radius := clampf(length * 0.7, 0.05, 0.13)
		if canon == "Spine" or canon == "Chest" or canon == "UpperChest":
			radius = maxf(radius, 0.11)
		elif canon == "Head":
			radius = maxf(radius, 0.1)
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + canon
		pb.set_meta("canon", canon)
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.mass = 1.0
		pb.gravity_scale = 0.0
		pb.linear_damp = 4.0
		pb.angular_damp = 4.0
		pb.collision_layer = PHYS_LAYER_BIT
		pb.collision_mask = 0
		var shape := CapsuleShape3D.new()
		shape.radius = radius
		shape.height = maxf(length, radius * 2.2)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var q := Quaternion(Vector3.UP, dir_local) if absf(dir_local.dot(Vector3.UP)) < 0.999 else (Quaternion.IDENTITY if dir_local.y > 0.0 else Quaternion(Vector3.RIGHT, PI))
		cs.transform = Transform3D(Basis(q), dir_local * length * 0.5)
		pb.add_child(cs)
		_sim.add_child(pb)
		pb.bone_name = _skel.get_bone_name(idx)
		pb.set("joint_constraints/swing_span", 35.0)
		pb.set("joint_constraints/twist_span", 25.0)
		_pbs.append({"pb": pb, "idx": idx, "canon": canon})
	# the processing order of arms/spine needs the lax axes for forearms etc. (done)
	_start_ragdoll_deferred()


func _first_child(idx: int) -> int:
	var best := -1
	for i in _skel.get_bone_count():
		if _skel.get_bone_parent(i) == idx:
			var name_c := ModelManager.canonical_bone(_skel.get_bone_name(i))
			if best < 0 or name_c != "":
				best = i
				if name_c != "":
					break
	return best


func _start_ragdoll_deferred() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	set_ragdoll_enabled(bool(api.cfg.get("ragdoll", false)))


func set_ragdoll_enabled(on: bool) -> void:
	Engine.physics_ticks_per_second = 60 if on else 30
	if on and _sim == null and _skel != null and not _bone_map.is_empty():
		_build_ragdoll()
		return
	if _sim == null or _pbs.is_empty():
		ragdoll_running = false
		return
	if on and not ragdoll_running:
		var names: Array[StringName] = []
		for e in _pbs:
			names.append(StringName(e.pb.bone_name))
		_sim.physical_bones_start_simulation(names)
		ragdoll_running = true
	elif not on and ragdoll_running:
		_sim.physical_bones_stop_simulation()
		ragdoll_running = false


func _build_proxy() -> void:
	# Models without a mappable humanoid skeleton still get touch + sway.
	_proxy = StaticBody3D.new()
	_proxy.collision_layer = PHYS_LAYER_BIT
	_proxy.collision_mask = 0
	var h: float = float(_info.get("height", 1.65))
	var shape := CapsuleShape3D.new()
	shape.radius = h * 0.17
	shape.height = h * 0.95
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0, h * 0.5, 0)
	_proxy.add_child(cs)
	_holder.get_parent().add_child(_proxy)


func _target_skel(i: int, memo: Dictionary) -> Transform3D:
	if memo.has(i):
		return memo[i]
	var local: Transform3D = _rest[i]
	if _offsets.has(i):
		local = Transform3D(local.basis * (_offsets[i] as Basis), local.origin)
	var p := _parent[i]
	var g: Transform3D = local if p < 0 else _target_skel(p, memo) * local
	memo[i] = g
	return g


func _physics_process(delta: float) -> void:
	_ragdoll_cooldown = maxf(0.0, _ragdoll_cooldown - delta)
	if not ragdoll_running or _skel == null or _pbs.is_empty():
		return
	var memo := {}
	var sk_xf := _skel.global_transform
	for e in _pbs:
		var pb: PhysicalBone3D = e.pb
		if not is_instance_valid(pb):
			continue
		var tgt: Transform3D = sk_xf * _target_skel(e.idx, memo)
		var cur := pb.global_transform
		var pe := tgt.origin - cur.origin
		if pe.length() > 0.6 and _ragdoll_cooldown <= 0.0:
			_reset_ragdoll()
			return
		var lv := pb.linear_velocity
		lv += (pe * KP_LIN - lv * KD_LIN) * delta
		pb.linear_velocity = lv.limit_length(5.0)
		var qe := (tgt.basis.orthonormalized() * cur.basis.orthonormalized().inverse()).get_rotation_quaternion()
		if qe.w < 0.0:
			qe = -qe
		var ang := 2.0 * acos(clampf(qe.w, -1.0, 1.0))
		var sn := sqrt(maxf(0.0, 1.0 - qe.w * qe.w))
		var axis := Vector3(qe.x, qe.y, qe.z) / sn if sn > 0.0001 else Vector3.ZERO
		var av := pb.angular_velocity
		av += (axis * ang * KP_ANG - av * KD_ANG) * delta
		pb.angular_velocity = av.limit_length(12.0)


func _reset_ragdoll() -> void:
	_ragdoll_cooldown = 1.0
	if _sim == null:
		return
	_sim.physical_bones_stop_simulation()
	ragdoll_running = false
	await get_tree().process_frame
	if _sim != null:
		set_ragdoll_enabled(bool(api.cfg.get("ragdoll", false)))


# ======================================================= touch / poke ====

func _ray(cam: Camera3D, screen_pos: Vector2) -> Dictionary:
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 30.0, PHYS_LAYER_BIT)
	q.collide_with_bodies = true
	q.collide_with_areas = false
	var space := cam.get_world_3d().direct_space_state
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		hit["ray_dir"] = dir
	return hit


# ---- full-body picking: ray vs. capsule segments along the rig ---------------
const SEG_DEFS := [
	["Head", "", 0.115, 0.2], ["Neck", "Head", 0.05, 0.0], ["UpperChest", "Neck", 0.14, 0.0],
	["Chest", "UpperChest", 0.145, 0.0], ["Spine", "Chest", 0.145, 0.0], ["Hips", "Spine", 0.15, 0.0],
	["LeftShoulder", "LeftUpperArm", 0.055, 0.0], ["LeftUpperArm", "LeftForeArm", 0.058, 0.0],
	["LeftForeArm", "LeftHand", 0.048, 0.0], ["LeftHand", "", 0.055, 0.09],
	["RightShoulder", "RightUpperArm", 0.055, 0.0], ["RightUpperArm", "RightForeArm", 0.058, 0.0],
	["RightForeArm", "RightHand", 0.048, 0.0], ["RightHand", "", 0.055, 0.09],
	["LeftUpperLeg", "LeftLowerLeg", 0.09, 0.0], ["LeftLowerLeg", "LeftFoot", 0.065, 0.0], ["LeftFoot", "", 0.06, 0.12],
	["RightUpperLeg", "RightLowerLeg", 0.09, 0.0], ["RightLowerLeg", "RightFoot", 0.065, 0.0], ["RightFoot", "", 0.06, 0.12],
]


func _bone_world(canon: String) -> Vector3:
	var idx: int = _bone_map.get(canon, -1)
	if idx < 0 or _skel == null:
		return Vector3.INF
	return _skel.global_transform * _skel.get_bone_global_pose(idx).origin


func _segments() -> Array:
	var out: Array = []
	var fwd := _holder.global_transform.basis.orthonormalized() * Vector3.BACK
	for d in SEG_DEFS:
		var a := _bone_world(d[0])
		if a == Vector3.INF:
			continue
		var b := Vector3.INF
		if d[1] != "":
			b = _bone_world(d[1])
		if b == Vector3.INF:
			var idx: int = _bone_map[d[0]]
			var par := _skel.get_bone_parent(idx)
			var dir := Vector3.UP
			if str(d[0]).ends_with("Foot"):
				dir = (fwd - Vector3.UP * 0.2).normalized()
			elif par >= 0:
				var pp: Vector3 = _skel.global_transform * _skel.get_bone_global_pose(par).origin
				dir = (a - pp).normalized()
			b = a + dir * float(d[3]) * maxf(_holder.scale.x, 0.01)
		out.append({"canon": d[0], "a": a, "b": b, "r": float(d[2]) * maxf(_holder.scale.x, 0.5)})
	# pelvis: between the hip joint and the middle of the thighs
	var h := _bone_world("Hips")
	var l := _bone_world("LeftUpperLeg")
	var r2 := _bone_world("RightUpperLeg")
	if h != Vector3.INF and l != Vector3.INF and r2 != Vector3.INF:
		out.append({"canon": "Hips", "a": h, "b": (l + r2) * 0.5, "r": 0.15 * maxf(_holder.scale.x, 0.5)})
	return out


func _ray_seg(o: Vector3, u: Vector3, a: Vector3, b: Vector3) -> Dictionary:
	var v := b - a
	var r := o - a
	var bb := u.dot(v)
	var cc := v.dot(v)
	var dd := u.dot(r)
	var ee := v.dot(r)
	var den := cc - bb * bb
	var sp := 0.0
	if den > 0.000001:
		sp = clampf((ee - bb * dd) / den, 0.0, 1.0)
	elif cc > 0.000001:
		sp = clampf(ee / cc, 0.0, 1.0)
	var t := maxf(0.0, sp * bb - dd)
	var q := a + v * sp
	var p := o + u * t
	return {"dist": p.distance_to(q), "t": t, "s": sp, "q": q, "p": p}


## Which part of the body is under the finger? {} when nothing.
func _pick(cam: Camera3D, screen_pos: Vector2) -> Dictionary:
	if _skel == null or _holder == null or _bone_map.is_empty():
		return {}
	var o := cam.project_ray_origin(screen_pos)
	var u := cam.project_ray_normal(screen_pos)
	var fwd := _holder.global_transform.basis.orthonormalized() * Vector3.BACK
	var best := {}
	var best_score := INF
	for seg in _segments():
		var res := _ray_seg(o, u, seg.a, seg.b)
		var r: float = seg.r
		if res.dist > r * 1.4:
			continue
		var score: float = res.t + (0.6 if res.dist > r else 0.0)
		if score < best_score:
			best_score = score
			var q: Vector3 = res.q
			var outward: Vector3 = ((res.p as Vector3) - q).normalized() if res.dist > 0.0001 else (o - q).normalized()
			best = {"canon": seg.canon, "s": res.s, "r": r, "q": q, "normal": outward, "position": q + outward * minf(res.dist, r),
				"front": (o - q).dot(fwd) > 0.0, "ray_dir": u}
	return best


func pick(cam: Camera3D, screen_pos: Vector2) -> bool:
	if _skel != null and not _bone_map.is_empty():
		return not _pick(cam, screen_pos).is_empty()
	return not _ray(cam, screen_pos).is_empty()


func pick_part(cam: Camera3D, screen_pos: Vector2) -> int:
	var hit := _pick(cam, screen_pos)
	if hit.is_empty():
		return -1
	return int(_bone_map.get(hit.canon, -1))


func _classify(hit: Dictionary) -> String:
	var canon: String = hit.canon
	var s: float = hit.s
	var front: bool = hit.front
	match canon:
		"Head":
			if s > 0.72:
				return "headpat"
			if not front:
				return "hair"
			var lateral := absf(_holder.to_local(hit.position).x - _holder.to_local(hit.q).x)
			return "cheek" if lateral > float(hit.r) * 0.5 else "face"
		"Neck":
			return "neck"
		"LeftShoulder", "RightShoulder":
			return "shoulder"
		"UpperChest", "Chest":
			return "chest" if front else "back"
		"Spine":
			return "belly" if front else "back"
		"Hips":
			return "waist"
		"LeftUpperArm", "RightUpperArm":
			return "arm"
		"LeftForeArm", "RightForeArm":
			return "forearm"
		"LeftHand", "RightHand":
			return "hand"
		"LeftUpperLeg", "RightUpperLeg":
			return "thigh"
		"LeftLowerLeg", "RightLowerLeg":
			return "shin"
		"LeftFoot", "RightFoot":
			return "foot"
	return "body"


## swipe: screen-space drag delta (px). Returns the hit info or {}.
func poke_screen(cam: Camera3D, screen_pos: Vector2, swipe: Vector2, strength: float, notify: bool = true) -> Dictionary:
	if _skel == null or _bone_map.is_empty():
		return _poke_legacy(cam, screen_pos, swipe, strength, notify)
	var hit := _pick(cam, screen_pos)
	if hit.is_empty():
		return {}
	var react := _classify(hit)
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_react < 0.35:                  # a swipe / double tap must not stack reactions
		return {"region": _region_label(react, hit), "bone": hit.canon, "position": hit.position}
	_last_react = now
	var local := _holder.to_local(hit.position)
	var side := 1.0 if local.x >= 0.0 else -1.0
	if str(hit.canon).begins_with("Left"):
		side = 1.0
	elif str(hit.canon).begins_with("Right"):
		side = -1.0
	var emo := _trigger_reaction(react, side, strength, hit)
	var region := _region_label(react, hit)
	if bool(api.cfg.get("haptics", true)):
		Input.vibrate_handheld(int(16 + clampf(strength, 0.5, 2.0) * 14.0))
	if notify:
		touched.emit(region, strength, hit.position, emo)
	return {"region": region, "bone": hit.canon, "position": hit.position, "reaction": react}


func _region_label(react: String, hit: Dictionary) -> String:
	var canon: String = hit.canon
	var sd := ""
	if canon.begins_with("Left"):
		sd = "left "
	elif canon.begins_with("Right"):
		sd = "right "
	match react:
		"headpat":
			return "the top of her head (a headpat)"
		"hair":
			return "her hair"
		"cheek":
			return "her cheek"
		"face":
			return "her face"
		"neck":
			return "her neck"
		"shoulder":
			return sd + "shoulder"
		"arm":
			return sd + "upper arm"
		"forearm":
			return sd + "forearm"
		"hand":
			return sd + "hand"
		"chest":
			return "her chest"
		"belly":
			return "her stomach"
		"back":
			return "her back"
		"waist":
			return "her waist"
		"thigh":
			return sd + "thigh"
		"shin":
			return sd + "shin"
		"foot":
			return sd + "foot"
	return "her body"


## Different touch -> different, bounded humanoid reaction. Returns the emotion it shows.
func _trigger_reaction(react: String, side: float, strength: float, hit: Dictionary) -> String:
	var s := clampf(strength, 0.7, 1.4)
	var left := side > 0.0
	var A := "al" if left else "ar"      # arm swing (this side)
	var F := "fl" if left else "fr"      # forearm bend
	var S := "shl" if left else "shr"    # shoulder raise
	var L := "ll" if left else "lr"      # leg lift
	var K := "kl" if left else "kr"      # knee bend
	var t := {}
	var emo := "surprised"
	var blink := 0.0
	var hold := 0.45
	var shake := 0.0
	var hair_kick := 0.0
	match react:
		"headpat":
			t = {"hp": 0.15, "hr": 0.05 * side, "shl": -0.04, "shr": -0.04, "cp": 0.03, "hip": 0.02 * side}
			emo = "shy"
			blink = 0.95
			hold = 1.3
			hair_kick = 0.25
		"hair":
			t = {"hy": side * 0.38, "hr": side * 0.08, "hp": 0.03}
			emo = "shy"
			hair_kick = 0.8
		"cheek":
			t = {"hy": -side * 0.24, "hr": side * 0.18, "hp": 0.06, A: 0.35 * s, F: 1.25}
			emo = "shy"
			blink = 0.5
			hold = 0.8
		"face":
			t = {"hp": -0.1, "hy": -side * 0.12, "cp": -0.04}
			blink = 0.85
		"neck":
			t = {"shl": 0.28, "shr": 0.28, "hr": side * 0.24, "hy": -side * 0.1}
			emo = "happy"
			blink = 0.6
			shake = 0.7
			hold = 0.7
		"shoulder":
			t = {"hy": side * 0.45, "hp": 0.04, S: 0.14, "sr": -side * 0.05}
		"arm":
			t = {A: 0.18 * s, F: 0.55 * s, "hy": side * 0.3, S: 0.06}
		"forearm":
			t = {F: 0.95 * s, A: 0.1, "hy": side * 0.25, "hp": 0.05}
		"hand":
			t = {A: 0.55, F: 1.05, "hy": side * 0.2, "hr": side * 0.06}
			emo = "happy"
			hold = 0.8
		"chest":
			t = {"cp": -0.08 * s, "fl": 0.95, "fr": 0.95, "al": 0.3, "ar": 0.3, "shl": 0.12, "shr": 0.12, "hp": -0.04}
		"back":
			t = {"hy": side * 0.55, "sr": side * 0.1, "cp": 0.06, "shl": 0.1, "shr": 0.1}
			hold = 0.6
		"belly":
			t = {"cp": 0.2, "shl": 0.1, "shr": 0.1, "fl": 0.55, "fr": 0.55, "hp": 0.08}
			emo = "happy"
			shake = 0.9
			hold = 0.7
			blink = 0.4
		"waist":
			t = {"hip": -side * 0.14, "sr": side * 0.08, "hy": side * 0.25, "cp": 0.02}
			emo = "shy"
		"thigh":
			t = {"hip": side * 0.1, L: 0.35, "hp": 0.18, "hy": side * 0.2}
			emo = "shy"
		"shin":
			t = {K: 0.7, L: 0.2, "hp": 0.2, "hip": side * 0.06}
		"foot":
			t = {K: 1.0, L: 0.45, "hp": 0.2, "al": 0.12, "ar": 0.12, "hip": side * 0.08}
			emo = "happy"
			shake = 0.5
			blink = 0.3
		_:
			t = {"cp": -0.05 * s, "shl": 0.08, "shr": 0.08}
	_fl_tgt = t
	_fl_hold = hold
	_react_blink_tgt = blink
	_react_t = hold + 0.5
	_shake_t = shake
	_look_hold = maxf(_look_hold, 1.6)
	if hair_kick > 0.0 and springs != null:
		var dir := (_holder.global_transform.basis.orthonormalized() * Vector3(side, 0.15, -0.6)).normalized()
		springs.kick(dir, hair_kick, "hair")
	return emo


func _poke_legacy(cam: Camera3D, screen_pos: Vector2, swipe: Vector2, strength: float, notify: bool) -> Dictionary:
	var hit := _ray(cam, screen_pos)
	if hit.is_empty():
		return {}
	var dir: Vector3 = hit.ray_dir
	if swipe.length() > 1.0:
		var cb := cam.global_transform.basis
		dir = (cb.x * swipe.x - cb.y * swipe.y).normalized()
	var pos: Vector3 = hit.position
	var region := _region_name("Spine", pos, hit.get("normal", Vector3.BACK), hit.collider)
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_react > 0.35:
		_last_react = now
		_apply_impulse("Spine", pos, dir, strength)
		if notify:
			touched.emit(region, strength, pos, "surprised")
	return {"region": region, "bone": "Spine", "position": pos}


func _update_flinch(delta: float) -> void:
	if _fl_hold > 0.0:
		_fl_hold -= delta
	else:
		for k in _fl_tgt.keys():
			_fl_tgt[k] = float(_fl_tgt[k]) * exp(-delta * 6.0)
	for k in ["hp", "hy", "hr", "cp", "sr", "shl", "shr", "al", "ar", "fl", "fr", "hip", "ll", "lr", "kl", "kr"]:
		var tg := float(_fl_tgt.get(k, 0.0))
		var cur := float(_fl.get(k, 0.0))
		var rate := 16.0 if absf(tg) > absf(cur) else 6.0
		_fl[k] = lerpf(cur, tg, 1.0 - exp(-delta * rate))
	if _react_t > 0.0:
		_react_t -= delta
		_react_blink = lerpf(_react_blink, _react_blink_tgt, 1.0 - exp(-delta * 18.0))
	else:
		_react_blink = lerpf(_react_blink, 0.0, 1.0 - exp(-delta * 8.0))
	_shake_t = maxf(0.0, _shake_t - delta)


func _n(seed_v: float, speed: float = 1.0) -> float:
	# organic, never-repeating idle motion (sum of incommensurate sines), roughly -1..1
	var t := _t * speed + seed_v * 17.0
	return (sin(t * 0.9) + sin(t * 1.7 + 1.3) * 0.6 + sin(t * 0.37 + 2.1) * 0.8) / 2.4


func _apply_impulse(canon: String, pos: Vector3, dir: Vector3, strength: float) -> void:
	if ragdoll_running and not _pbs.is_empty():
		for e in _pbs:
			var pb: PhysicalBone3D = e.pb
			if not is_instance_valid(pb):
				continue
			var d := pb.global_position.distance_to(pos)
			var w := 1.0 if e.canon == canon else exp(-d / 0.45) * 0.45
			if w < 0.05:
				continue
			pb.apply_central_impulse(dir * strength * 1.6 * w * pb.mass)
			var r := pos - pb.global_position
			pb.angular_velocity += r.cross(dir) * strength * 14.0 * w
		return
	if _proxy != null:
		var dl := _holder.global_transform.basis.orthonormalized().inverse() * dir
		_sway_v += Vector2(dl.z * strength * 3.0, -dl.x * strength * 3.0)
		return


func _region_name(canon: String, pos: Vector3, _normal: Vector3, _collider: Object) -> String:
	var local := _holder.to_local(pos) if _holder != null else Vector3.ZERO
	var front := local.z > 0.0
	match canon:
		"Head":
			return "face" if front else "back of the head"
		"Neck":
			return "neck"
		"Spine":
			return "stomach" if front else "lower back"
		"Chest":
			return "chest" if front else "back"
		"UpperChest":
			return "upper chest" if front else "upper back"
		"LeftUpperArm":
			return "left upper arm"
		"RightUpperArm":
			return "right upper arm"
		"LeftForeArm":
			return "left forearm"
		"RightForeArm":
			return "right forearm"
		_:
			if _proxy != null and _holder != null:
				var f: float = local.y / maxf(0.5, float(_info.get("height", 1.65)))
				if f > 0.85:
					return "head"
				if f > 0.7:
					return "shoulder"
				if f > 0.5:
					return "chest" if front else "back"
				return "waist"
			return "body"


func set_look_target_screen(cam: Camera3D, screen_pos: Vector2) -> void:
	var d := 2.4
	if _holder != null:
		d = maxf(1.0, cam.global_position.distance_to(_holder.global_position))
	_look_target = cam.project_position(screen_pos, d * 0.9)
	_look_hold = 3.0


# ============================================================== per frame ====

func _spring(x: float, v: float, target: float, k: float, c: float, dt: float) -> Vector2:
	v += (k * (target - x) - c * v) * dt
	x += v * dt
	return Vector2(x, v)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_t += delta
	_breath_boost = maxf(0.0, _breath_boost - delta * 0.6)
	_startle = maxf(0.0, _startle - delta * 1.4)
	_update_flinch(delta)
	if _temp_timer > 0.0:
		_temp_timer -= delta
		if _temp_timer <= 0.0:
			_temp_emotion = ""
	if _gesture_t > 0.0:
		_gesture_t -= delta
		if _gesture_t <= 0.0:
			_gesture = ""
	if edit_mode:
		_gesture = ""
		_gesture_t = 0.0
	else:
		_idle_scheduler(delta)
	_travel(_desired_state())
	_update_face(delta)
	if _holder == null:
		return
	if _proxy != null:
		_update_proxy(delta)
		return
	if _skel == null or _rest.is_empty():
		return
	_update_look(delta)
	_update_secondary(delta)
	_compose_offsets()
	if not ragdoll_running:
		_apply_pose_all()
	else:
		_apply_pose_nonphysical()
	_apply_eye_blink()
	springs.enabled = bool(api.cfg.get("springs", true))
	springs.strength = float(api.cfg.get("spring_strength", 1.0))
	_spring_acc += delta
	if _spring_acc >= spring_interval:
		springs.step(_spring_acc)
		_spring_acc = 0.0


func _update_proxy(delta: float) -> void:
	var ax := _spring(_sway.x, _sway_v.x, 0.0, 70.0, 7.0, delta)
	var ay := _spring(_sway.y, _sway_v.y, 0.0, 70.0, 7.0, delta)
	_sway = Vector2(ax.x, ay.x)
	_sway_v = Vector2(ax.y, ay.y)
	var breathe := sin(_t * TAU * 0.22) * 0.008
	_holder.rotation = Vector3(_sway.x, _holder.rotation.y, _sway.y + breathe)
	_update_look(delta)
	var pv: Node3D = _info.get("head_pivot")
	if pv != null:
		var talk := models.mouth_open() * 0.07
		pv.rotation = Vector3(pose_head_pitch + _look.y * 0.7 + talk - _startle * 0.2,
			pose_head_yaw + _look.x * 0.7, pose_head_roll + sin(_t * 0.9) * 0.01)


func _update_face(delta: float) -> void:
	if models == null:
		return
	# emotion blend-shapes
	var e := _temp_emotion if _temp_emotion != "" else emotion
	var want: Dictionary = EMOTION_MORPHS.get(e, {})
	for c in EMOTION_CHANNELS:
		var tgt := float(want.get(c, 0.0))
		_em[c] = lerpf(float(_em[c]), tgt, clampf(delta * 6.0, 0.0, 1.0))
		models.set_morph(c, float(_em[c]))
	# blinking every 2.5 - 5.0 s
	_next_blink -= delta
	if _blink_t < 0.0 and _next_blink <= 0.0:
		_blink_t = 0.0
		_next_blink = randf_range(2.5, 5.0)
	var blink := 0.0
	if _blink_t >= 0.0:
		_blink_t += delta / 0.16
		blink = sin(clampf(_blink_t, 0.0, 1.0) * PI)
		if _blink_t >= 1.0:
			_blink_t = -1.0
	var half := 0.0
	if e == "shy" or e == "happy":
		half = 0.18
	var b := maxf(maxf(blink, half), _react_blink)
	_blink_value = b
	models.set_morph("eyeBlinkLeft", b)
	models.set_morph("eyeBlinkRight", b)


func _update_look(delta: float) -> void:
	_look_hold = maxf(0.0, _look_hold - delta)
	var target_world := _look_target
	if _look_hold <= 0.0 and camera != null:
		target_world = camera.global_position + Vector3(sin(_t * 0.37) * 0.25, cos(_t * 0.29) * 0.12, 0.0)
	var head_idx: int = _bone_map.get("Head", -1)
	var head_w := Vector3.ZERO
	var pv: Node3D = _info.get("head_pivot")
	if _skel != null and head_idx >= 0:
		head_w = _skel.global_transform * (_rest_g[head_idx] as Transform3D).origin
	elif pv != null:
		head_w = pv.global_position
	else:
		return
	var d := _holder.global_transform.affine_inverse() * target_world - _holder.global_transform.affine_inverse() * head_w
	var yaw := clampf(atan2(d.x, d.z), -0.9, 0.9)
	var pitch := clampf(atan2(-d.y, Vector2(d.x, d.z).length()), -0.5, 0.5)
	if d.z < 0.0:
		yaw = 0.0
	var sy := _spring(_look.x, _look_v.x, yaw, 90.0, 17.0, delta)
	var sp := _spring(_look.y, _look_v.y, pitch, 90.0, 17.0, delta)
	_look = Vector2(sy.x, sp.x)
	_look_v = Vector2(sy.y, sp.y)


func _update_secondary(delta: float) -> void:
	# inertia: head/neck lag behind hip roll / chest pitch velocity
	var hv := (pose_hip_roll - _prev_hip) / maxf(delta, 0.0001)
	var cv := (pose_chest_pitch - _prev_chest) / maxf(delta, 0.0001)
	_prev_hip = pose_hip_roll
	_prev_chest = pose_chest_pitch
	for key in _sec.keys():
		var s: Dictionary = _sec[key]
		if key == "Head" or key == "Neck":
			s.v += Vector3(-cv * 0.6, 0.0, -hv * 0.8) * delta * 6.0
		var p: Vector3 = s.p
		var v: Vector3 = s.v
		v += (-60.0 * p - 7.0 * v) * delta
		p += v * delta
		s.p = p.limit_length(0.6)
		s.v = v.limit_length(8.0)


func _rot_add(canon_or_idx: Variant, rx: float, ry: float, rz: float) -> void:
	var idx: int = canon_or_idx if typeof(canon_or_idx) == TYPE_INT else int(_bone_map.get(canon_or_idx, -1))
	if idx < 0 or not _lax.has(idx):
		return
	var ax: Array = _lax[idx]
	var b: Basis = _offsets.get(idx, Basis.IDENTITY)
	if absf(rz) > 0.00001:
		b = Basis(ax[2], rz) * b
	if absf(ry) > 0.00001:
		b = Basis(ax[1], ry) * b
	if absf(rx) > 0.00001:
		b = Basis(ax[0], rx) * b
	_offsets[idx] = b


func _sec_p(canon: String) -> Vector3:
	return (_sec[canon].p as Vector3) if _sec.has(canon) else Vector3.ZERO


func _compose_offsets() -> void:
	_offsets.clear()
	for k in _arm_base.keys():
		_offsets[k] = _arm_base[k]
	var amp := 1.0 + (0.45 if speaking else 0.0) + _breath_boost * 0.9
	var breath := sin(_t * TAU * 0.24) * 0.5 + 0.5
	var chest_b := -0.022 * breath * amp
	var st := 0.0
	var fl := _fl
	var ls := float(_side.get("Left", 1.0))
	var rs := float(_side.get("Right", -1.0))

	var nm := 0.0 if edit_mode else 1.0
	var n1 := _n(1.0, 0.8) * nm
	var n2 := _n(2.0, 0.7) * nm
	var n3 := _n(3.0, 0.9) * nm
	var talk := models.mouth_open() * 0.04
	_rot_add("Hips", _sec_p("Hips").x, pose_hip_yaw + _sec_p("Hips").y + 0.012 * n2, pose_hip_roll + _sec_p("Hips").z + 0.012 * n1 + float(fl.get("hip", 0.0)) + sin(_t * 38.0) * 0.035 * clampf(_shake_t / 0.7, 0.0, 1.0))
	var cp := pose_chest_pitch + float(fl.get("cp", 0.0))
	var sroll := pose_spine_roll + float(fl.get("sr", 0.0))
	_rot_add("Spine", 0.4 * cp + chest_b * 0.4 + 0.008 * n2 + _sec_p("Spine").x, _sec_p("Spine").y, sroll * 0.5 + _sec_p("Spine").z - pose_hip_roll * 0.6 + 0.01 * n3)
	_rot_add("Chest", 0.6 * cp + chest_b * 0.6 + _sec_p("Chest").x, _sec_p("Chest").y, sroll * 0.5 + _sec_p("Chest").z - pose_hip_roll * 0.3)
	_rot_add("UpperChest", chest_b * 0.5 - st * 0.08 + _sec_p("UpperChest").x, _sec_p("UpperChest").y, _sec_p("UpperChest").z)
	# head + neck: animation pose + look-at IK + springs
	var look_w := 0.0 if edit_mode else 1.0
	var yaw := pose_head_yaw + _look.x * look_w + float(fl.get("hy", 0.0)) + 0.04 * n1
	var pitch := pose_head_pitch + _look.y * look_w + float(fl.get("hp", 0.0)) + 0.025 * n2 + talk
	_rot_add("Neck", pitch * 0.4 + _sec_p("Neck").x, yaw * 0.4 + _sec_p("Neck").y, (pose_head_roll + float(fl.get("hr", 0.0)) + 0.025 * n3) * 0.4 + _sec_p("Neck").z)
	_rot_add("Head", pitch * 0.6 + _sec_p("Head").x, yaw * 0.6 + _sec_p("Head").y, (pose_head_roll + float(fl.get("hr", 0.0)) + 0.025 * n3) * 0.6 + _sec_p("Head").z)
	for ei in _eye_bones:
		_rot_add(ei, _look.y * 0.5, _look.x * 0.5, 0.0)
	# jaw bone follows the lip-sync mouth-open amount (if the rig has one)
	_rot_add("Jaw", models.mouth_open() * 0.38, 0.0, 0.0)
	# shoulders (raise = rotate about Z, sign by side)
	var shl_t := pose_shoulder_l + float(fl.get("shl", 0.0)) + breath * 0.01 + 0.015 * n1
	var shr_t := pose_shoulder_r + float(fl.get("shr", 0.0)) + breath * 0.01 + 0.015 * n2
	_rot_add("LeftShoulder", 0.0, 0.0, ls * shl_t)
	_rot_add("RightShoulder", 0.0, 0.0, rs * shr_t)
	# arms: swing forward = negative rotation about X
	_rot_add("LeftUpperArm", -(pose_arm_swing_l + float(fl.get("al", 0.0)) + 0.025 * n2) + _sec_p("LeftUpperArm").x, 0.0, _sec_p("LeftUpperArm").z - ls * shl_t * 0.9)
	_rot_add("RightUpperArm", -(pose_arm_swing_r + float(fl.get("ar", 0.0)) + 0.025 * n3) + _sec_p("RightUpperArm").x, 0.0, _sec_p("RightUpperArm").z - rs * shr_t * 0.9)
	_rot_add("LeftForeArm", -(pose_forearm_l + float(fl.get("fl", 0.0)) + 0.03 * n1), 0.0, 0.0)
	_rot_add("RightForeArm", -(pose_forearm_r + float(fl.get("fr", 0.0)) + 0.03 * n2), 0.0, 0.0)
	# legs (reactions to touches on thighs / shins / feet)
	_rot_add("LeftUpperLeg", -float(fl.get("ll", 0.0)), 0.0, 0.0)
	_rot_add("RightUpperLeg", -float(fl.get("lr", 0.0)), 0.0, 0.0)
	_rot_add("LeftLowerLeg", float(fl.get("kl", 0.0)), 0.0, 0.0)
	_rot_add("RightLowerLeg", float(fl.get("kr", 0.0)), 0.0, 0.0)
	# manual pose from the editor (works for every bone that exists on the rig)
	for mi in _manual.keys():
		var mv: Vector3 = _manual[mi]
		_rot_add(int(mi), mv.x, mv.y, mv.z)


func _apply_eye_blink() -> void:
	if models.has_morph("eyeBlinkLeft") or _eye_mask.is_empty():
		return
	for idx in _eye_mask.keys():
		_skel.set_bone_pose_scale(idx, Vector3.ONE - (_eye_mask[idx] as Vector3) * _blink_value * 0.92)


func _apply_pose_all() -> void:
	for idx in _offsets.keys():
		var off: Basis = _offsets[idx]
		_skel.set_bone_pose_rotation(idx, (_rest_q[idx] as Quaternion) * off.get_rotation_quaternion())


func _apply_pose_nonphysical() -> void:
	var physical := {}
	for e in _pbs:
		physical[e.idx] = true
	for idx in _offsets.keys():
		if physical.has(idx):
			continue
		var off: Basis = _offsets[idx]
		_skel.set_bone_pose_rotation(idx, (_rest_q[idx] as Quaternion) * off.get_rotation_quaternion())
