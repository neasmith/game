class_name Scenery
extends Node3D
## Ночной город в мультяшном стиле (по концепту «дорога»): мощёная дорога между
## низкими каменными стенками, фонари на столбах стенок, за стенками — дома
## с горящими окнами и кладбища за чугунной оградой, вдали — город с собором
## и луной (готовая картинка).
##
## Движение создаётся тремя приёмами:
##   камни дороги, земля и кладка стенок между полосами — текстуры, которые
##   шейдер сдвигает на пройденный путь (сама дорога стоит на месте);
##   стенки вдоль дороги лежат на «ленте», которая сдвигается на остаток от
##   деления пути на PERIOD (в PERIOD ровно 5 звеньев стенки);
##   дома, ограды, могилы и деревья разложены по плиткам длиной TILE_LENGTH;
##   плитка, ушедшая за камеру, переезжает в конец очереди и застраивается заново.
##
## Фонари стоят по настоящим метрам дороги: до рекорда они горят, дальше —
## тёмные, и отряд зажигает их, проходя мимо. Так видно, куда ты ещё не доходил.

const PERIOD := 8.0
const ROAD_FROM := 16.0
const ROAD_TO := -130.0
const TILE_LENGTH := 40.0
const TILE_COUNT := 4
const LAMP_STEP := 7.0
const LAMP_POOL := 14

## Сколько метров дороги занимает одна картинка камней, земли и кладки.
const ROAD_TILE := 3.0
const GROUND_TILE := 6.0
const STONE_TILE := 1.4

## Звено стенки вдоль дороги: длина (модель уже такой длины) и сжатие по высоте.
const WALL_LENGTH := 1.6
const WALL_SQUASH := 0.87
const WALL_THICK := 0.365
## Ось стенки: сразу за краем дороги.
const WALL_LINE := Geo.ROAD_HALF + 0.18
## Дальше этого стенки не нужны: там уже сплошной туман.
const BELT_TO := -66.0

const HOUSE_1 := "res://assets/models/env_house_1.glb"
const HOUSE_2 := "res://assets/models/env_house_2.glb"
const LAMP := "res://assets/models/env_lamp.glb"
const WALL := "res://assets/models/env_wall.glb"
const FENCE := "res://assets/models/env_fence.glb"
const GRAVES := "res://assets/models/env_graves.glb"
const ROAD_TEX := "res://assets/textures/road.png"
const GROUND_TEX := "res://assets/textures/ground.png"
const STONE_TEX := "res://assets/textures/wall.png"
const BACKDROP_TEX := "res://assets/textures/backdrop.png"

## Длина домов вдоль дороги (по моделям).
const HOUSE_DEPTH := {"house_1": 2.55, "house_2": 2.9}
const FENCE_LENGTH := 2.2
## Фонарь: столбик-постамент смещён от центра модели на LAMP_BASE, стекло
## фонаря — в точке LANTERN (в координатах фонаря; +x смотрит на дорогу).
const LAMP_BASE := 0.257
const LANTERN := Vector3(0.33, 1.72, 0.0)
## Цвет неба над картинкой города (как верхний край картинки).
const SKY_TOP := Color(0.088, 0.197, 0.288)

const ROAD_SHADER := """
shader_type spatial;
render_mode cull_back;
#BEAM

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 3.0;
uniform float scroll = 0.0;
uniform float lanes_on = 1.0;
uniform float wall_x = 1.8;
uniform float road_half = 3.6;
varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Плавный шум, замкнутый по z с периодом period клеток (иначе при сбросе
// scroll пятна прыгали бы).
float noise(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(vec2(i.x, mod(i.y, period)));
	float b = hash(vec2(i.x + 1.0, mod(i.y, period)));
	float c = hash(vec2(i.x, mod(i.y + 1.0, period)));
	float d = hash(vec2(i.x + 1.0, mod(i.y + 1.0, period)));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(wpos.x, wpos.z - scroll) / tile;
	vec3 col = texture(albedo_tex, p).rgb;
	// Крупные светлые и тёмные пятна прячут повтор картинки (период — 8 картинок,
	// как у сдвига scroll).
	col *= 0.86 + 0.26 * noise(p * 0.5, 4.0);
	if (lanes_on > 0.5) {
		if (wpos.x < -wall_x) {
			col *= vec3(0.85, 0.98, 1.05);
		} else if (wpos.x > wall_x) {
			col *= vec3(1.08, 0.93, 0.85);
		}
	}
	// У самых стенок дорога чуть темнее.
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.5, road_half - abs(wpos.x)));
	float rim;
	float lit = beam_mask(wpos, rim);
	// В луче синий ночной свет почти гаснет — камни горят чистым оранжевым.
	ALBEDO = col * (1.0 - 0.55 * lit);
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	EMISSION = (col * lit + rim * 0.05) * beam_c.rgb * beam_c.a;
}
"""

const GROUND_SHADER := """
shader_type spatial;
render_mode cull_back;
#BEAM

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 6.0;
uniform float scroll = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(albedo_tex, vec2(wpos.x, wpos.z - scroll) / tile).rgb * 0.85;
	float rim;
	float lit = beam_mask(wpos, rim);
	ALBEDO = col * (1.0 - 0.55 * lit);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = col * lit * beam_c.rgb * beam_c.a;
}
"""

## Стенки между полосами: кладка с картинки, на верх и на бока своя проекция.
const WALL_SHADER := """
shader_type spatial;
render_mode cull_back;
#BEAM

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 1.4;
uniform float scroll = 0.0;
varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 p;
	if (abs(wnormal.y) > 0.5) {
		p = vec2(wpos.z - scroll, wpos.x);
	} else {
		p = vec2(wpos.z - scroll, -wpos.y);
	}
	ALBEDO = texture(albedo_tex, p / tile).rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	float rim;
	EMISSION = ALBEDO * beam_mask(vec3(wpos.x, 0.0, wpos.z), rim) * beam_c.rgb * beam_c.a * 0.6;
}
"""

## Модели окружения из Meshy: своя текстура, тёплое стекло окон и фонарей
## светится (если окно горит — COLOR.a экземпляра; фонарь — lamp_on),
## низ рядом с дорогой подсвечивается лучом.
const PROP_SHADER := """
shader_type spatial;
render_mode cull_back;
#BEAM

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
instance uniform float lamp_on = 1.0;
varying vec3 wpos;
varying float v_lit;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_lit = COLOR.a;
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	float glass = smoothstep(0.6, 0.82, tex.r) * smoothstep(0.38, 0.6, tex.g) * (1.0 - smoothstep(0.42, 0.66, tex.b));
	float on = v_lit * lamp_on;
	ALBEDO = mix(tex, vec3(0.05, 0.055, 0.08), glass * (1.0 - on));
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	float rim;
	float beam = beam_mask(vec3(wpos.x, 0.0, wpos.z), rim) * (1.0 - smoothstep(0.2, 1.6, wpos.y));
	EMISSION = vec3(1.0, 0.62, 0.25) * glass * on * 2.4 + ALBEDO * beam * beam_c.rgb * beam_c.a * 0.5;
}
"""

## Город вдали — готовая картинка. Красные и тёплые окна чуть светятся,
## верхний край тает в цвет неба.
const BACKDROP_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 sky_top : source_color = vec3(0.088, 0.197, 0.288);

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float warm = smoothstep(0.08, 0.3, c.r - max(c.g, c.b));
	c *= 1.0 + warm * 1.6;
	ALBEDO = mix(c, sky_top, smoothstep(0.05, 0.0, UV.y));
}
"""

var rng := RandomNumberGenerator.new()
## Сколько метров проехала дорога (в забеге — то же, что пройденный путь).
var travel := 0.0
## Фонари до этой отметки горят с самого начала (рекорд).
var lit_until := INF
## Вызывается, когда отряд зажёг новый фонарь: func(pos: Vector3).
var on_lamp_lit: Callable

var _belt: Node3D
var _tiles: Array[Node3D] = []
var _lanes_static: Node3D
var _road_mat: ShaderMaterial
var _ground_mat: ShaderMaterial
var _wall_mat: ShaderMaterial
var _meshes := {}
var _lamps: Array[Dictionary] = []
var _next_lamp := 0


func setup() -> void:
	rng.seed = 7
	_build_meshes()
	_build_static()
	_belt = Node3D.new()
	add_child(_belt)
	_build_belt()
	for i in TILE_COUNT:
		var tile := _make_tile()
		tile.position.z = -i * TILE_LENGTH
		add_child(tile)
		_tiles.append(tile)
		_plant(tile)
	_build_lamps()
	_build_backdrop()


func set_lanes(on: bool) -> void:
	_lanes_static.visible = on
	_road_mat.set_shader_parameter("lanes_on", 1.0 if on else 0.0)


## Новый забег: дорога начинается с нуля, фонари горят до рекорда.
func start_run(record: float) -> void:
	travel = 0.0
	lit_until = record
	_reset_lamps()


## Меню: все фонари горят.
func show_menu() -> void:
	lit_until = INF
	_reset_lamps()


func process(delta: float, speed: float) -> void:
	travel += speed * delta
	# Сдвиг узора берётся по модулю 8 картинок, чтобы числа в шейдере не росли.
	_road_mat.set_shader_parameter("scroll", fmod(travel, ROAD_TILE * 8.0))
	_ground_mat.set_shader_parameter("scroll", fmod(travel, GROUND_TILE * 8.0))
	_wall_mat.set_shader_parameter("scroll", fmod(travel, STONE_TILE * 8.0))
	_belt.position.z = fmod(travel, PERIOD)
	for tile in _tiles:
		tile.position.z += speed * delta
		if tile.position.z > TILE_LENGTH + 12.0:
			tile.position.z -= TILE_COUNT * TILE_LENGTH
			_plant(tile)
	_update_lamps()


# ---------- модели ----------

func _build_meshes() -> void:
	var code := PROP_SHADER.replace("#BEAM", Beam.GLSL)
	_meshes.house_1 = Models.mesh_with(HOUSE_1, code)
	_meshes.house_2 = Models.mesh_with(HOUSE_2, code)
	_meshes.lamp = Models.mesh_with(LAMP, code)
	_meshes.wall = Models.mesh_with(WALL, code)
	_meshes.fence = Models.mesh_with(FENCE, code)
	_meshes.graves = Models.mesh_with(GRAVES, code)
	_meshes.tree = _dead_tree()


func _dead_tree() -> ArrayMesh:
	var k := MeshKit.new()
	var bark := Color(0.13, 0.12, 0.13)
	k.add(MeshKit.cyl(0.09, 0.2, 2.2, 6), MeshKit.at(Vector3(0, 1.1, 0)), bark)
	var tip1 := _branch(k, Vector3(0, 1.8, 0), Vector3(0, 0, -0.85), 1.2, 0.02, 0.07, bark)
	_branch(k, tip1, Vector3(0.4, 0, -0.2), 0.6, 0.01, 0.03, bark)
	var tip2 := _branch(k, Vector3(0, 1.5, 0), Vector3(0, 0, 0.9), 1.0, 0.02, 0.07, bark)
	_branch(k, tip2, Vector3(-0.3, 0, 0.3), 0.5, 0.01, 0.03, bark)
	_branch(k, Vector3(0, 2.1, 0), Vector3(0.7, 0, 0.1), 0.9, 0.015, 0.05, bark)
	_branch(k, Vector3(0, 1.2, 0), Vector3(-0.9, 0, -0.2), 0.7, 0.015, 0.05, bark)
	_branch(k, Vector3(0, 2.2, 0), Vector3(-0.2, 0, 0.25), 0.8, 0.01, 0.05, bark)
	return k.build()


## Ветка от точки start в направлении поворота rot; возвращает её кончик.
func _branch(k: MeshKit, start: Vector3, rot: Vector3, length: float, r_top: float, r_bottom: float, color: Color) -> Vector3:
	var dir := Basis.from_euler(rot) * Vector3.UP
	k.add(MeshKit.cyl(r_top, r_bottom, length, 5), MeshKit.at(start + dir * length * 0.5, rot), color)
	return start + dir * length


# ---------- неподвижное ----------

func _shader_material(code: String, texture_path := "") -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = Toon.code(code.replace("#BEAM", Beam.GLSL))
	mat.shader = shader
	if texture_path != "":
		mat.set_shader_parameter("albedo_tex", load(texture_path))
	return mat


func _build_static() -> void:
	_ground_mat = _shader_material(GROUND_SHADER, GROUND_TEX)
	_ground_mat.set_shader_parameter("tile", GROUND_TILE)
	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(160.0, 260.0)
	ground_mesh.material = _ground_mat
	ground.mesh = ground_mesh
	ground.position = Vector3(0.0, -0.03, -100.0)
	ground.layers = Beam.GROUND_LAYER
	add_child(ground)

	_road_mat = _shader_material(ROAD_SHADER, ROAD_TEX)
	_road_mat.set_shader_parameter("tile", ROAD_TILE)
	_road_mat.set_shader_parameter("wall_x", Geo.WALL_X)
	_road_mat.set_shader_parameter("road_half", Geo.ROAD_HALF)
	var road := MeshInstance3D.new()
	var road_mesh := PlaneMesh.new()
	road_mesh.size = Vector2(Geo.ROAD_HALF * 2.0, ROAD_FROM - ROAD_TO)
	road_mesh.material = _road_mat
	road.mesh = road_mesh
	road.position = Vector3(0.0, 0.0, (ROAD_FROM + ROAD_TO) * 0.5)
	road.layers = Beam.GROUND_LAYER
	add_child(road)

	# Стенки между полосами: кладка рисуется шейдером и едет вместе с дорогой.
	_lanes_static = Node3D.new()
	add_child(_lanes_static)
	_wall_mat = _shader_material(WALL_SHADER, STONE_TEX)
	_wall_mat.set_shader_parameter("tile", STONE_TILE)
	var wall_length := Geo.WALL_END_Z - ROAD_TO
	var wall_z := (Geo.WALL_END_Z + ROAD_TO) * 0.5
	for side: float in [-1.0, 1.0]:
		var wall := MeshInstance3D.new()
		var wall_mesh := BoxMesh.new()
		wall_mesh.size = Vector3(Geo.WALL_HALF * 2.0 + 0.1, 0.46, wall_length)
		wall_mesh.material = _wall_mat
		wall.mesh = wall_mesh
		wall.position = Vector3(side * Geo.WALL_X, 0.23, wall_z)
		wall.layers = Beam.GROUND_LAYER
		_lanes_static.add_child(wall)
		# Столбик с фонариком там, где стенка кончается.
		var post := MeshKit.new()
		post.add(MeshKit.box(Vector3(0.36, 0.7, 0.36)), MeshKit.at(Vector3(0, 0.35, 0)), Style.STONE)
		post.add(MeshKit.box(Vector3(0.44, 0.08, 0.44)), MeshKit.at(Vector3(0, 0.74, 0)), Style.STONE_DARK)
		post.add(MeshKit.box(Vector3(0.18, 0.22, 0.18)), MeshKit.at(Vector3(0, 0.9, 0)), Style.WINDOW, 0, MeshKit.GLOW)
		post.add(MeshKit.cyl(0.0, 0.16, 0.14, 4), MeshKit.at(Vector3(0, 1.08, 0), Vector3(0, PI / 4.0, 0)), Style.IRON)
		var post_node := MeshInstance3D.new()
		post_node.mesh = post.build()
		post_node.position = Vector3(side * Geo.WALL_X, 0.0, Geo.WALL_END_Z)
		_lanes_static.add_child(post_node)


# ---------- бегущая лента: стенки вдоль дороги ----------

func _build_belt() -> void:
	var walls: Array[Transform3D] = []
	var colors: Array[Color] = []
	var z := ROAD_FROM
	while z > BELT_TO:
		for side: float in [-1.0, 1.0]:
			# Длина модели идёт вдоль дороги, лицо (+z модели) смотрит на дорогу.
			var basis := Basis(Vector3.UP, side * -PI * 0.5).scaled(Vector3(1.0, WALL_SQUASH, 1.0))
			walls.append(Transform3D(basis, Vector3(side * WALL_LINE, 0.0, z - WALL_LENGTH * 0.5)))
			colors.append(Color.WHITE)
		z -= WALL_LENGTH
	_belt.add_child(_multimesh_node(_meshes.wall, walls, colors))


func _multimesh_node(mesh: Mesh, transforms: Array[Transform3D], colors: Array[Color]) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
		multimesh.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# ---------- плитки: дома, кладбища, деревья ----------

## Сколько экземпляров каждой модели помещается на одной плитке.
const TILE_SLOTS := {"house_1": 8, "house_2": 8, "fence": 14, "graves": 14, "tree": 12}


func _make_tile() -> Node3D:
	var tile := Node3D.new()
	for key in TILE_SLOTS:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _meshes[key]
		multimesh.instance_count = TILE_SLOTS[key]
		var node := MultiMeshInstance3D.new()
		node.name = key
		node.multimesh = multimesh
		var big: bool = key in ["house_1", "house_2", "tree"]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.add_child(node)
	return tile


## Вдоль каждой стороны плитки по очереди: ряд домов, кладбище за оградой
## или пустырь с мёртвым деревом. Два одинаковых куска подряд не ставятся.
func _plant(tile: Node3D) -> void:
	var used := {}
	for key in TILE_SLOTS:
		used[key] = 0
		var mm: MultiMesh = (tile.get_node(key) as MultiMeshInstance3D).multimesh
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	for side: float in [-1.0, 1.0]:
		var z := -rng.randf_range(0.0, 2.0)
		var last := ""
		while z > -TILE_LENGTH + 1.5:
			var roll := rng.randf()
			if roll < 0.5 and last != "houses":
				z = _house_row(tile, used, side, z, rng.randi_range(2, 4))
				last = "houses"
			elif roll < 0.82 and last != "graves":
				z = _graveyard(tile, used, side, z, rng.randi_range(3, 5))
				last = "graves"
			else:
				var gap := rng.randf_range(3.0, 6.0)
				_put(tile, "tree", used, _tree_at(Vector3(side * (Geo.ROAD_HALF + rng.randf_range(1.8, 3.5)), 0.0, z - gap * 0.5)), Color.WHITE)
				z -= gap
				last = "gap"
		# Деревья за домами — тёмные силуэты.
		for t in 2:
			_put(tile, "tree", used, _tree_at(Vector3(side * (Geo.ROAD_HALF + rng.randf_range(9.0, 15.0)), 0.0, -rng.randf_range(0.0, TILE_LENGTH))), Color.WHITE)


## Дома вплотную друг к другу за стенкой, окнами к дороге. Возвращает, где ряд кончился.
func _house_row(tile: Node3D, used: Dictionary, side: float, z: float, count: int) -> float:
	for n in count:
		var key := "house_1" if rng.randf() < 0.5 else "house_2"
		var s := rng.randf_range(0.9, 1.1)
		var depth: float = HOUSE_DEPTH[key] * s
		if z - depth < -TILE_LENGTH:
			break
		var x := side * (WALL_LINE + WALL_THICK * 0.5 + 0.3 + 0.97 * s + rng.randf_range(0.0, 0.9))
		# Лицо дома в модели смотрит в -x: слева от дороги его надо развернуть.
		var yaw := (PI if side < 0.0 else 0.0) + rng.randf_range(-0.06, 0.06)
		var lit := 1.0 if rng.randf() < 0.65 else 0.0
		_put(tile, key, used, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(x, 0.0, z - depth * 0.5)), Color(1, 1, 1, lit))
		z -= depth + rng.randf_range(0.1, 0.7)
	return z - rng.randf_range(0.5, 1.5)


## Кладбище: чугунная ограда сразу за стенкой, за ней надгробия и деревья.
func _graveyard(tile: Node3D, used: Dictionary, side: float, z: float, segments: int) -> float:
	segments = mini(segments, floori((z + TILE_LENGTH) / FENCE_LENGTH))
	if segments < 2:
		return z - 1.5
	var length := segments * FENCE_LENGTH
	var fence_x := side * (WALL_LINE + WALL_THICK * 0.5 + 0.35)
	for f in segments:
		_put(tile, "fence", used, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(fence_x, 0.0, z - FENCE_LENGTH * (f + 0.5))), Color.WHITE)
	for g in segments + rng.randi_range(0, 2):
		var pos := Vector3(side * (Geo.ROAD_HALF + rng.randf_range(1.9, 5.2)), 0.0, z - rng.randf_range(0.8, length - 0.8))
		# Надгробия лицом (+z модели) к дороге, слегка вразнобой.
		var turn := Basis(Vector3.UP, side * -PI * 0.5 + rng.randf_range(-0.3, 0.3))
		var tilt := Basis(Vector3.FORWARD, rng.randf_range(-0.06, 0.06))
		_put(tile, "graves", used, Transform3D((turn * tilt).scaled(Vector3.ONE * rng.randf_range(0.85, 1.15)), pos), Color.WHITE)
	for t in rng.randi_range(1, 2):
		_put(tile, "tree", used, _tree_at(Vector3(side * (Geo.ROAD_HALF + rng.randf_range(4.5, 7.5)), 0.0, z - rng.randf_range(1.0, length - 1.0))), Color.WHITE)
	return z - length - rng.randf_range(0.5, 1.5)


func _tree_at(pos: Vector3) -> Transform3D:
	var s := rng.randf_range(1.05, 1.6)
	return Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, 0)).scaled(Vector3.ONE * s), pos)


func _put(tile: Node3D, key: String, used: Dictionary, xf: Transform3D, color: Color) -> void:
	var i: int = used[key]
	if i >= TILE_SLOTS[key]:
		return
	var mm: MultiMesh = (tile.get_node(key) as MultiMeshInstance3D).multimesh
	mm.set_instance_transform(i, xf)
	mm.set_instance_color(i, color)
	used[key] = i + 1


# ---------- фонари вдоль дороги ----------

func _build_lamps() -> void:
	var pool_mesh := PlaneMesh.new()
	pool_mesh.size = Vector2(5.5, 5.5)
	pool_mesh.material = Style.light_pool_material(Style.LIGHT_WARM, 0.38)
	for i in LAMP_POOL:
		var node := Node3D.new()
		var lamp := MeshInstance3D.new()
		lamp.mesh = _meshes.lamp
		# Стекло у модели в -x: разворачиваем, чтобы фонарь висел над дорогой (+x).
		lamp.rotation.y = PI
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(lamp)
		var pool := MeshInstance3D.new()
		pool.mesh = pool_mesh
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(pool)
		add_child(node)
		_lamps.append({"node": node, "lamp": lamp, "pool": pool, "index": 0, "lit": true})
	_reset_lamps()


func _reset_lamps() -> void:
	_next_lamp = -1
	for lamp in _lamps:
		_assign_lamp(lamp, _next_lamp)
		_next_lamp += 1
	_update_lamps()


func _lamp_distance(index: int) -> float:
	return index * LAMP_STEP + 3.5


func _assign_lamp(lamp: Dictionary, index: int) -> void:
	lamp.index = index
	var side := -1.0 if index % 2 == 0 else 1.0
	var node: Node3D = lamp.node
	node.rotation.y = 0.0 if side < 0.0 else PI
	# Постамент фонаря стоит прямо на стенке.
	node.position.x = side * (WALL_LINE - LAMP_BASE)
	var pool: Node3D = lamp.pool
	# Пятно света лежит на дороге под фонарём (в своих координатах фонаря).
	pool.position = Vector3(LANTERN.x + 0.45, 0.025, 0.0)
	_set_lit(lamp, _lamp_distance(index) <= lit_until)


func _set_lit(lamp: Dictionary, on: bool) -> void:
	lamp.lit = on
	(lamp.lamp as GeometryInstance3D).set_instance_shader_parameter("lamp_on", 1.0 if on else 0.0)
	(lamp.pool as Node3D).visible = on


func _update_lamps() -> void:
	for lamp in _lamps:
		var z := travel - _lamp_distance(lamp.index)
		if z > 12.0:
			_assign_lamp(lamp, _next_lamp)
			_next_lamp += 1
			z = travel - _lamp_distance(lamp.index)
		(lamp.node as Node3D).position.z = z
		# Отряд проходит мимо тёмного фонаря — и тот загорается.
		if not lamp.lit and z > -0.6:
			_set_lit(lamp, true)
			if on_lamp_lit.is_valid():
				var node: Node3D = lamp.node
				on_lamp_lit.call(node.global_transform * LANTERN)


# ---------- город вдали ----------

## Картинка города стоит стеной за концом тумана. Её низ (туман) уходит под
## землю там, где земля уже целиком в тумане того же цвета, поэтому шва
## не видно; верх тает в цвет неба.
func _build_backdrop() -> void:
	var mat := _shader_material(BACKDROP_SHADER, BACKDROP_TEX)
	mat.set_shader_parameter("sky_top", SKY_TOP)
	var quad := QuadMesh.new()
	var width := 126.0
	var height := width * 684.0 / 2048.0
	quad.size = Vector2(width, height)
	quad.material = mat
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Строка картинки на 80% высоты (полоса тумана) — на уровне земли.
	node.position = Vector3(0.0, height * 0.5 - height * 0.2, -124.0)
	add_child(node)
