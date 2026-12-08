extends MultiMeshInstance3D
class_name RainVeil

## 2 400 instanced rain streaks, driven per-frame through INSTANCE_CUSTOM.
##
## Every instance carries (seed, fall speed, streak length, brightness) as custom
## data. The director pushes one shared audio snapshot per frame; the veil then
## shears the whole field with the wind on kick hits and brightens it on the RMS
## curve, so the rain reads as part of the mix rather than as decoration.

const STREAK_SHADER_PATH := "res://entries/Qwen3.8 Omni Flash/shaders/rain_streak.gdshader"
const INSTANCE_COUNT := 2400
const RADIUS_MIN := 7.0
const RADIUS_MAX := 34.0
const HEIGHT := 26.0

var _seeds: PackedFloat32Array = PackedFloat32Array()
var _speeds: PackedFloat32Array = PackedFloat32Array()
var _lengths: PackedFloat32Array = PackedFloat32Array()
var _brights: PackedFloat32Array = PackedFloat32Array()
var _base_positions: PackedVector3Array = PackedVector3Array()
var _material: ShaderMaterial = null


func setup() -> bool:
	var shader: Shader = load(STREAK_SHADER_PATH)
	if shader == null:
		push_error("RainVeil: cannot load " + STREAK_SHADER_PATH)
		return false

	_material = ShaderMaterial.new()
	_material.shader = shader
	material_override = _material

	var quad := PlaneMesh.new()
	# a tall thin ribbon lying in XY so UV.y runs along the streak
	quad.size = Vector2(0.06, 2.4)
	quad.orientation = PlaneMesh.FACE_Z

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = INSTANCE_COUNT
	mm.mesh = quad
	multimesh = mm

	# Deterministic layout: a fixed stride over a golden-angle spiral, so the veil
	# is reproducible and never clusters by accident.
	_seeds.resize(INSTANCE_COUNT)
	_speeds.resize(INSTANCE_COUNT)
	_lengths.resize(INSTANCE_COUNT)
	_brights.resize(INSTANCE_COUNT)
	_base_positions.resize(INSTANCE_COUNT)

	var golden := 2.399963229728653
	for i in INSTANCE_COUNT:
		var t := float(i) / float(INSTANCE_COUNT - 1)
		var radius := lerpf(RADIUS_MIN, RADIUS_MAX, sqrt(t))
		var angle := float(i) * golden
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		var y := _frand_seed(hash(i * 7 + 13)) * HEIGHT - HEIGHT * 0.35
		_base_positions[i] = Vector3(x, y, z)
		_seeds[i] = _frand_seed(hash(i * 31 + 7))
		_speeds[i] = 0.55 + _frand_seed(hash(i * 17 + 3)) * 1.35
		_lengths[i] = 0.10 + _frand_seed(hash(i * 53 + 11)) * 0.22
		_brights[i] = 0.18 + _frand_seed(hash(i * 97 + 5)) * 0.42
		mm.set_instance_custom_data(i, Color(_seeds[i], _speeds[i], _lengths[i], _brights[i]))

	_apply_transforms(0.0, 0.0, 0.0)
	return true


func _frand_seed(h: int) -> float:
	return float(h % 1009) / 1009.0


## Called once per frame by the director with the current audio snapshot.
func tick(time: float, wind: float, rms: float, kick: float) -> void:
	if multimesh == null or _material == null:
		return
	_material.set_shader_parameter("u_time", time)
	_material.set_shader_parameter("u_wind", wind)
	_material.set_shader_parameter("u_rms", rms)
	_apply_transforms(time, wind, kick)


func set_act(act: float) -> void:
	if _material != null:
		_material.set_shader_parameter("u_act", act)


func instance_count() -> int:
	return multimesh.instance_count if multimesh != null else 0


func _apply_transforms(time: float, wind: float, kick: float) -> void:
	var fall_span := HEIGHT + 12.0
	for i in INSTANCE_COUNT:
		var base := _base_positions[i]
		# streaks fall, wrap around, and lean into the wind
		var y := base.y - fmod(time * _speeds[i] * 6.0 + _seeds[i] * fall_span, fall_span)
		var x := base.x + wind * (HEIGHT * 0.5 - y) * 0.22
		var stretch := 1.0 + kick * 1.4 * _brights[i]
		# billboard-ish: rotate the ribbon so it faces the mast at the origin
		var to_origin := Vector3(-x, 0.0, -base.z)
		var yaw := 0.0
		if to_origin.length_squared() > 0.0001:
			yaw = atan2(to_origin.z, to_origin.x)
		var basis := Basis(Vector3(0.0, 1.0, 0.0), yaw).scaled(Vector3(1.0, stretch, 1.0))
		multimesh.set_instance_transform(i, Transform3D(basis, Vector3(x, y, base.z)))
