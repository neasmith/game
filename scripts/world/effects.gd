class_name Effects
extends Node3D
## Эффекты: искры, пепел, вспышки и пыль (свои частицы на MultiMesh),
## подпалины на камнях там, где сгорела крыса, всплывающие надписи и тряска камеры.
##
## Частицы считаются в скрипте, а не на видеокарте: так их поведение
## одинаково на любом устройстве и в режиме без экрана, где работает бот.
## Крыс сгорает много сразу, поэтому у полного эффекта гибели есть предел
## на кадр: сверх него остаются только подпалина и пара искр.

const CAPACITY := 1400
const SCORCHES := 120
const TEXTS := 16
const GRAVITY := 20.0
## Сколько крыс в кадр сгорают с полным эффектом.
const FULL_DEATHS_PER_FRAME := 10

var camera: Camera3D

var _n := 0
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _life := PackedFloat32Array()
var _max_life := PackedFloat32Array()
var _size := PackedFloat32Array()
## Сила тяжести частицы: 1 — падает, меньше нуля — всплывает (искры, дым).
var _grav := PackedFloat32Array()
var _color := PackedColorArray()
var _buffer := PackedFloat32Array()
var _multimesh: MultiMesh

var _scorch_n := 0
var _scorch_pos := PackedVector3Array()
var _scorch_radius := PackedFloat32Array()
var _scorch_life := PackedFloat32Array()
var _scorch_buffer := PackedFloat32Array()
var _scorches: MultiMesh

var _texts: Array[Label3D] = []
var _text_life := PackedFloat32Array()
var _text_next := 0

var _deaths := 0
var _shake := 0.0
var _rng := RandomNumberGenerator.new()


func setup(camera_ref: Camera3D) -> void:
	camera = camera_ref
	_p.resize(CAPACITY)
	_v.resize(CAPACITY)
	_life.resize(CAPACITY)
	_max_life.resize(CAPACITY)
	_size.resize(CAPACITY)
	_grav.resize(CAPACITY)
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

	_scorch_pos.resize(SCORCHES)
	_scorch_radius.resize(SCORCHES)
	_scorch_life.resize(SCORCHES)
	_scorch_buffer.resize(SCORCHES * 16)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.01
	disc.radial_segments = 14
	disc.rings = 1
	disc.material = _scorch_material()
	_scorches = MultiMesh.new()
	_scorches.transform_format = MultiMesh.TRANSFORM_3D
	_scorches.use_colors = true
	_scorches.mesh = disc
	_scorches.instance_count = SCORCHES
	_scorches.visible_instance_count = 0
	var scorch_node := MultiMeshInstance3D.new()
	scorch_node.multimesh = _scorches
	scorch_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scorch_node)

	_text_life.resize(TEXTS)
	for i in TEXTS:
		var label := Style.label3d(120)
		label.visible = false
		add_child(label)
		_texts.append(label)


## Частица светится, если у её цвета альфа больше нуля (искры), иначе это пепел.
func _particle_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = Toon.code("""
shader_type spatial;
render_mode cull_back, shadows_disabled;
void fragment() {
	ALBEDO = COLOR.rgb * (1.0 - COLOR.a * 0.5);
	ROUGHNESS = 0.95;
	EMISSION = COLOR.rgb * COLOR.a * 3.2;
}
""")
	return mat


## Подпалина: чёрное пятно с мягким краем; пока свежая, по краю тлеет огонь
## (сила — в альфе цвета экземпляра).
func _scorch_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
varying vec2 v_local;
void vertex() {
	v_local = VERTEX.xz;
}
void fragment() {
	// Неровный край: радиус чуть «гуляет» по углу (зерно — в зелёном канале цвета).
	float ang = atan(v_local.y, v_local.x);
	float wobble = 0.82 + 0.1 * sin(ang * 5.0 + COLOR.g * 40.0) + 0.06 * sin(ang * 11.0 - COLOR.g * 17.0);
	float r = length(v_local) / wobble;
	float ring = smoothstep(0.3, 0.85, r);
	ALBEDO = mix(vec3(0.015, 0.013, 0.013), vec3(0.05, 0.045, 0.04), ring);
	ROUGHNESS = 1.0;
	float fresh = clamp(COLOR.a, 0.0, 1.0);
	EMISSION = vec3(1.0, 0.33, 0.07) * fresh * (0.2 + 1.8 * ring * (1.0 - smoothstep(0.8, 1.0, r)));
	ALPHA = (1.0 - smoothstep(0.45, 1.0, r)) * 0.7 * min(1.0, COLOR.r * 2.0);
}
"""
	return mat


func reset() -> void:
	_n = 0
	_scorch_n = 0
	_multimesh.visible_instance_count = 0
	_scorches.visible_instance_count = 0
	for i in TEXTS:
		_texts[i].visible = false
		_text_life[i] = 0.0
	_shake = 0.0


# ---------- частицы ----------

func _add(pos: Vector3, vel: Vector3, life: float, size: float, color: Color, grav: float) -> void:
	if _n >= CAPACITY:
		return
	_p[_n] = pos
	_v[_n] = vel
	_max_life[_n] = life
	_life[_n] = life
	_size[_n] = size
	_color[_n] = color
	_grav[_n] = grav
	_n += 1


## Разлёт частиц из точки. up — насколько сильно вверх. Светлые тёплые цвета
## (огонь, золото) светятся сами, остальное — пыль.
func burst(pos: Vector3, color: Color, count: int, speed := 4.0, size := 0.14, up := 4.0, life := 0.7) -> void:
	var glow := 1.0 if color.r > 0.85 and color.g > 0.45 and color.b < 0.75 else 0.0
	for i in count:
		var angle := _rng.randf() * TAU
		var power := _rng.randf_range(0.4, 1.0) * speed
		var c := color.lightened(_rng.randf_range(-0.1, 0.2))
		c.a = glow
		_add(pos + Vector3(0.0, 0.25, 0.0), Vector3(cos(angle) * power, _rng.randf_range(0.5, 1.0) * up, sin(angle) * power),
			life * _rng.randf_range(0.7, 1.2), size * _rng.randf_range(0.6, 1.3), c, 1.0)


## Искра от горящей крысы: всплывает и гаснет.
func ember(pos: Vector3, spread: float) -> void:
	var c := Color(1.0, _rng.randf_range(0.45, 0.75), 0.15, 1.0)
	_add(pos + Vector3(_rng.randf_range(-spread, spread) * 0.5, 0.0, _rng.randf_range(-spread, spread) * 0.5),
		Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(1.2, 2.4), _rng.randf_range(-0.4, 0.4)),
		_rng.randf_range(0.5, 0.9), _rng.randf_range(0.035, 0.06), c, -0.05)


## Крыса сгорела: вспышка, рой искр, клуб пепла и тлеющая подпалина.
## size — длина крысы, м.
## Искра от факела, летящая к фонарю (долетает за ~0,55 с).
func spark(from: Vector3, to: Vector3) -> void:
	var life := _rng.randf_range(0.45, 0.65)
	var vel := (to - from) / life + Vector3(_rng.randf_range(-0.4, 0.4), 0.6, 0.0)
	_add(from, vel, life, _rng.randf_range(0.03, 0.05), Color(1.0, _rng.randf_range(0.55, 0.8), 0.2, 1.0), 0.0)


func burn_death(pos: Vector3, ash: Color, size: float) -> void:
	_deaths += 1
	var full := _deaths <= FULL_DEATHS_PER_FRAME or size > 1.2
	var mid := pos + Vector3(0.0, size * 0.25, 0.0)
	if full:
		_add(mid, Vector3.ZERO, 0.14, size * 0.55, Color(1.0, 0.45, 0.15, 0.55), 0.0)
	var sparks := int(5 + size * 6) if full else 2
	for i in sparks:
		var angle := _rng.randf() * TAU
		var power := _rng.randf_range(0.3, 1.0) * (1.2 + size)
		var c := Color(1.0, _rng.randf_range(0.4, 0.8), _rng.randf_range(0.08, 0.25), 1.0)
		_add(mid, Vector3(cos(angle) * power, _rng.randf_range(1.5, 3.5) * (0.7 + size * 0.4), sin(angle) * power),
			_rng.randf_range(0.5, 1.0), _rng.randf_range(0.035, 0.07) * (0.8 + size * 0.3), c, 0.12)
	if full:
		for i in int(2 + size * 2):
			var c := ash.darkened(_rng.randf_range(0.0, 0.4))
			c.a = 0.0
			_add(mid + Vector3(_rng.randf_range(-0.15, 0.15) * size, 0.0, _rng.randf_range(-0.15, 0.15) * size),
				Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.6, 1.4), _rng.randf_range(-0.5, 0.5)),
				_rng.randf_range(0.6, 1.0), _rng.randf_range(0.14, 0.26) * size, c, -0.03)
	scorch(pos, size * 0.33)


## Подпалина на камнях.
func scorch(pos: Vector3, radius: float) -> void:
	var i := _scorch_n
	if _scorch_n < SCORCHES:
		_scorch_n += 1
	else:
		# Все места заняты — заменяем самую старую.
		i = 0
		for k in SCORCHES:
			if _scorch_life[k] < _scorch_life[i]:
				i = k
	_scorch_pos[i] = Vector3(pos.x, 0.015, pos.z)
	_scorch_radius[i] = radius
	_scorch_life[i] = 2.4


func process(delta: float, world_speed: float) -> void:
	_deaths = 0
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
			_grav[i] = _grav[_n]
			continue
		var v := _v[i]
		v.y -= GRAVITY * _grav[i] * delta
		if _grav[i] <= 0.0:
			# Искры и пепел вязнут в воздухе.
			v *= maxf(0.0, 1.0 - delta * 1.6)
		var p := _p[i] + v * delta
		p.z += world_speed * delta
		if p.y < 0.05:
			p.y = 0.05
			v.y = absf(v.y) * 0.25
			v.x *= 0.6
			v.z *= 0.6
		_p[i] = p
		_v[i] = v
		var t := _life[i] / _max_life[i]
		var fade := minf(1.0, t / 0.4)
		var s := _size[i] * fade
		var c := _color[i]
		if c.a <= 0.0:
			# Пепел расползается, пока тает.
			s = _size[i] * (1.6 - 0.6 * t)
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
		_buffer[b + 12] = c.r
		_buffer[b + 13] = c.g
		_buffer[b + 14] = c.b
		_buffer[b + 15] = c.a * minf(1.0, t * 1.5)
		i += 1
	_multimesh.buffer = _buffer
	_multimesh.visible_instance_count = _n

	i = 0
	while i < _scorch_n:
		_scorch_life[i] -= delta
		if _scorch_life[i] <= 0.0:
			_scorch_n -= 1
			_scorch_pos[i] = _scorch_pos[_scorch_n]
			_scorch_radius[i] = _scorch_radius[_scorch_n]
			_scorch_life[i] = _scorch_life[_scorch_n]
			continue
		var pos := _scorch_pos[i]
		pos.z += world_speed * delta
		_scorch_pos[i] = pos
		var life := _scorch_life[i]
		var r := _scorch_radius[i] * minf(1.0, (2.4 - life) * 8.0 + 0.3)
		var b := i * 16
		_scorch_buffer[b] = r
		_scorch_buffer[b + 1] = 0.0
		_scorch_buffer[b + 2] = 0.0
		_scorch_buffer[b + 3] = pos.x
		_scorch_buffer[b + 4] = 0.0
		_scorch_buffer[b + 5] = 1.0
		_scorch_buffer[b + 6] = 0.0
		_scorch_buffer[b + 7] = pos.y
		_scorch_buffer[b + 8] = 0.0
		_scorch_buffer[b + 9] = 0.0
		_scorch_buffer[b + 10] = r
		_scorch_buffer[b + 11] = pos.z
		# r — непрозрачность (тает в конце), a — тление (первые полсекунды).
		_scorch_buffer[b + 12] = minf(1.0, life / 1.2)
		_scorch_buffer[b + 13] = fposmod(_scorch_pos[i].x * 7.13 + _scorch_radius[i] * 3.7, 1.0)
		_scorch_buffer[b + 14] = 0.0
		_scorch_buffer[b + 15] = clampf((life - 1.7) / 0.7, 0.0, 1.0)
		i += 1
	_scorches.buffer = _scorch_buffer
	_scorches.visible_instance_count = _scorch_n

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
