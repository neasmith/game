class_name Effects
extends Node3D
## Эффекты: пыль, щепки и искры (свои частицы на MultiMesh), подпалины на
## камнях там, где сгорела крыса, всплывающие надписи и тряска камеры.
##
## Частицы считаются в скрипте, а не на видеокарте: так их поведение
## одинаково на любом устройстве и в режиме без экрана, где работает бот.

const CAPACITY := 600
const PUDDLES := 60
const TEXTS := 16
const GRAVITY := 20.0

var camera: Camera3D

var _n := 0
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _life := PackedFloat32Array()
var _max_life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _color := PackedColorArray()
var _buffer := PackedFloat32Array()
var _multimesh: MultiMesh

var _puddle_n := 0
var _puddle_pos := PackedVector3Array()
var _puddle_radius := PackedFloat32Array()
var _puddle_life := PackedFloat32Array()
var _puddle_color := PackedColorArray()
var _puddle_buffer := PackedFloat32Array()
var _puddles: MultiMesh

var _texts: Array[Label3D] = []
var _text_life := PackedFloat32Array()
var _text_next := 0

var _shake := 0.0
var _rng := RandomNumberGenerator.new()


func setup(camera_ref: Camera3D) -> void:
	camera = camera_ref
	_p.resize(CAPACITY)
	_v.resize(CAPACITY)
	_life.resize(CAPACITY)
	_max_life.resize(CAPACITY)
	_size.resize(CAPACITY)
	_color.resize(CAPACITY)
	_buffer.resize(CAPACITY * 16)

	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = _particle_material()
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = mesh
	_multimesh.instance_count = CAPACITY
	_multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

	_puddle_pos.resize(PUDDLES)
	_puddle_radius.resize(PUDDLES)
	_puddle_life.resize(PUDDLES)
	_puddle_color.resize(PUDDLES)
	_puddle_buffer.resize(PUDDLES * 16)
	var puddle_mesh := CylinderMesh.new()
	puddle_mesh.top_radius = 1.0
	puddle_mesh.bottom_radius = 1.0
	puddle_mesh.height = 0.02
	puddle_mesh.radial_segments = 14
	puddle_mesh.rings = 1
	puddle_mesh.material = Style.instance_color_material(1.0)
	_puddles = MultiMesh.new()
	_puddles.transform_format = MultiMesh.TRANSFORM_3D
	_puddles.use_colors = true
	_puddles.mesh = puddle_mesh
	_puddles.instance_count = PUDDLES
	_puddles.visible_instance_count = 0
	var puddle_node := MultiMeshInstance3D.new()
	puddle_node.multimesh = _puddles
	puddle_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puddle_node)

	_text_life.resize(TEXTS)
	for i in TEXTS:
		var label := Style.label3d(120)
		label.visible = false
		add_child(label)
		_texts.append(label)


## Частица светится, если у её цвета альфа больше нуля (искры), иначе это пыль.
func _particle_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode cull_back, shadows_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	EMISSION = COLOR.rgb * COLOR.a * 3.0;
}
"""
	return mat


func reset() -> void:
	_n = 0
	_puddle_n = 0
	_multimesh.visible_instance_count = 0
	_puddles.visible_instance_count = 0
	for i in TEXTS:
		_texts[i].visible = false
		_text_life[i] = 0.0
	_shake = 0.0


# ---------- частицы ----------

## Разлёт частиц из точки. up — насколько сильно вверх. Светлые тёплые цвета
## (огонь, золото) светятся сами, остальное — пыль.
func burst(pos: Vector3, color: Color, count: int, speed := 4.0, size := 0.14, up := 4.0, life := 0.7) -> void:
	var glow := 1.0 if color.r > 0.85 and color.g > 0.45 and color.b < 0.75 else 0.0
	for i in count:
		if _n >= CAPACITY:
			return
		var angle := _rng.randf() * TAU
		var power := _rng.randf_range(0.4, 1.0) * speed
		_p[_n] = pos + Vector3(0.0, 0.25, 0.0)
		_v[_n] = Vector3(cos(angle) * power, _rng.randf_range(0.5, 1.0) * up, sin(angle) * power)
		_max_life[_n] = life * _rng.randf_range(0.7, 1.2)
		_life[_n] = _max_life[_n]
		_size[_n] = size * _rng.randf_range(0.6, 1.3)
		var c := color.lightened(_rng.randf_range(-0.1, 0.2))
		c.a = glow
		_color[_n] = c
		_n += 1


## Крыса сгорела: клочья шерсти и пепел, искры и подпалина на камнях.
func splat(pos: Vector3, color: Color, radius: float) -> void:
	burst(pos + Vector3(0.0, radius * 0.4, 0.0), color.lightened(0.15), int(6 + radius * 10), 3.0 + radius * 2.0, 0.09 + radius * 0.1, 3.5, 0.6)
	burst(pos + Vector3(0.0, radius * 0.4, 0.0), Style.FLAME, int(4 + radius * 6), 2.5 + radius * 2.0, 0.05 + radius * 0.04, 5.0, 0.5)
	if _puddle_n < PUDDLES:
		_puddle_pos[_puddle_n] = Vector3(pos.x, 0.012, pos.z)
		_puddle_radius[_puddle_n] = radius * 0.9
		_puddle_life[_puddle_n] = 1.4
		_puddle_color[_puddle_n] = Color(0.04, 0.035, 0.04)
		_puddle_n += 1


func process(delta: float, world_speed: float) -> void:
	var i := 0
	while i < _n:
		_life[i] -= delta
		if _life[i] <= 0.0:
			_n -= 1
			_p[i] = _p[_n]
			_v[i] = _v[_n]
			_life[i] = _life[_n]
			_max_life[i] = _max_life[_n]
			_size[i] = _size[_n]
			_color[i] = _color[_n]
			continue
		var v := _v[i]
		v.y -= GRAVITY * delta
		var p := _p[i] + v * delta
		p.z += world_speed * delta
		if p.y < 0.05:
			p.y = 0.05
			v.y = absf(v.y) * 0.25
			v.x *= 0.6
			v.z *= 0.6
		_p[i] = p
		_v[i] = v
		var fade := minf(1.0, _life[i] / (_max_life[i] * 0.4))
		var s := _size[i] * fade
		var b := i * 16
		_buffer[b] = s
		_buffer[b + 1] = 0.0
		_buffer[b + 2] = 0.0
		_buffer[b + 3] = p.x
		_buffer[b + 4] = 0.0
		_buffer[b + 5] = s
		_buffer[b + 6] = 0.0
		_buffer[b + 7] = p.y
		_buffer[b + 8] = 0.0
		_buffer[b + 9] = 0.0
		_buffer[b + 10] = s
		_buffer[b + 11] = p.z
		var c := _color[i]
		_buffer[b + 12] = c.r
		_buffer[b + 13] = c.g
		_buffer[b + 14] = c.b
		_buffer[b + 15] = c.a
		i += 1
	_multimesh.buffer = _buffer
	_multimesh.visible_instance_count = _n

	i = 0
	while i < _puddle_n:
		_puddle_life[i] -= delta
		if _puddle_life[i] <= 0.0:
			_puddle_n -= 1
			_puddle_pos[i] = _puddle_pos[_puddle_n]
			_puddle_radius[i] = _puddle_radius[_puddle_n]
			_puddle_life[i] = _puddle_life[_puddle_n]
			_puddle_color[i] = _puddle_color[_puddle_n]
			continue
		var pos := _puddle_pos[i]
		pos.z += world_speed * delta
		_puddle_pos[i] = pos
		var r := _puddle_radius[i] * minf(1.0, _puddle_life[i] / 0.6)
		var b := i * 16
		_puddle_buffer[b] = r
		_puddle_buffer[b + 1] = 0.0
		_puddle_buffer[b + 2] = 0.0
		_puddle_buffer[b + 3] = pos.x
		_puddle_buffer[b + 4] = 0.0
		_puddle_buffer[b + 5] = 1.0
		_puddle_buffer[b + 6] = 0.0
		_puddle_buffer[b + 7] = pos.y
		_puddle_buffer[b + 8] = 0.0
		_puddle_buffer[b + 9] = 0.0
		_puddle_buffer[b + 10] = r
		_puddle_buffer[b + 11] = pos.z
		var c := _puddle_color[i]
		_puddle_buffer[b + 12] = c.r
		_puddle_buffer[b + 13] = c.g
		_puddle_buffer[b + 14] = c.b
		_puddle_buffer[b + 15] = 1.0
		i += 1
	_puddles.buffer = _puddle_buffer
	_puddles.visible_instance_count = _puddle_n

	_process_texts(delta, world_speed)
	_process_shake(delta)


# ---------- надписи ----------

func text(message: String, pos: Vector3, color: Color, size_px := 120, duration := 0.9) -> void:
	var label := _texts[_text_next]
	_text_life[_text_next] = duration
	_text_next = (_text_next + 1) % TEXTS
	label.text = message
	label.font_size = size_px
	label.outline_size = maxi(10, size_px / 5)
	label.modulate = color
	label.outline_modulate = Style.OUTLINE
	label.position = pos
	label.scale = Vector3.ONE * 1.4
	label.set_meta("duration", duration)
	label.visible = true


func _process_texts(delta: float, world_speed: float) -> void:
	for i in TEXTS:
		if _text_life[i] <= 0.0:
			continue
		_text_life[i] -= delta
		var label := _texts[i]
		if _text_life[i] <= 0.0:
			label.visible = false
			continue
		var duration: float = label.get_meta("duration")
		var t := 1.0 - _text_life[i] / duration
		label.position.y += delta * 1.6
		label.position.z += world_speed * delta * 0.3
		label.scale = Vector3.ONE * lerpf(label.scale.x, 1.0, minf(1.0, delta * 14.0))
		var alpha := 1.0 if t < 0.65 else 1.0 - (t - 0.65) / 0.35
		label.modulate.a = alpha
		label.outline_modulate.a = alpha


# ---------- тряска ----------

func shake(amount: float) -> void:
	_shake = minf(_shake + amount, 0.7)


func _process_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake <= 0.0:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		return
	camera.h_offset = _rng.randf_range(-1.0, 1.0) * _shake * 0.25
	camera.v_offset = _rng.randf_range(-1.0, 1.0) * _shake * 0.25
	_shake = maxf(0.0, _shake - delta * 2.2)
