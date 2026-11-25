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
## Новые дома Матвея (лицом к +z, как предметы): путь, ширина фасада вдоль
## дороги и глубина от дороги, м.
const HOUSES_NEW := {
	"house_3": ["res://assets/models/env_house_3.glb", 2.3, 2.6],
	"house_4": ["res://assets/models/env_house_4.glb", 4.6, 3.6],
	"house_5": ["res://assets/models/env_house_5.glb", 2.4, 2.5],
	"house_6": ["res://assets/models/env_house_6.glb", 4.4, 3.4],
	"house_7": ["res://assets/models/env_house_7.glb", 3.5, 2.6],
	"house_8": ["res://assets/models/env_house_8.glb", 4.0, 3.4],
}
## Какие дома стоят в каждом районе: Предместье — хижины и сгоревшие дома,
## Рынок — лавки и фахверк, Кладбище — башни и руины, Собор — высокие дома.
const DISTRICT_HOUSES := [
	["house_1", "house_2", "house_4", "house_4", "house_7"],
	["house_8", "house_8", "house_5", "house_3", "house_1"],
	["house_7", "house_6", "house_4", "house_2", "house_7"],
	["house_3", "house_6", "house_5", "house_2", "house_3"],
]
const LAMP := "res://assets/models/env_lamp.glb"
const WALL := "res://assets/models/env_wall.glb"
const FENCE := "res://assets/models/env_fence.glb"
const GRAVES := "res://assets/models/env_graves.glb"
const ROAD_TEX := "res://assets/textures/road.png"
const GROUND_TEX := "res://assets/textures/ground.png"
const STONE_TEX := "res://assets/textures/wall.png"
const SKY_TEX := "res://assets/textures/sky.png"
## Вдали, за туманом: собор, колокольни и крыши (свой шейдер с дымкой).
const FAR_CATHEDRAL := "res://assets/models/far_cathedral.glb"
const FAR_BELLTOWER := "res://assets/models/far_belltower.glb"

## Предметы районов: путь, длина вдоль дороги и глубина (м, когда предмет
## повёрнут лицом к дороге), светятся ли тёплые места текстуры.
const PROPS := {
	"haystack": ["res://assets/models/env_haystack.glb", 2.1, 2.1, 0.0],
	"farm_cart": ["res://assets/models/env_farm_cart.glb", 2.4, 1.5, 0.0],
	"well": ["res://assets/models/env_well.glb", 1.9, 1.6, 0.0],
	"market_stall": ["res://assets/models/env_market_stall.glb", 2.6, 1.5, 1.0],
	"barrels": ["res://assets/models/env_barrels.glb", 1.5, 1.4, 0.0],
	"crypt": ["res://assets/models/env_crypt.glb", 2.2, 2.6, 0.0],
	"angel": ["res://assets/models/env_angel.glb", 1.0, 0.8, 0.0],
	"saint": ["res://assets/models/env_saint.glb", 0.9, 0.9, 1.0],
	"shrine": ["res://assets/models/env_shrine.glb", 0.9, 0.4, 1.0],
	"tree": ["res://assets/models/env_tree.glb", 5.0, 3.1, 0.0],
}
## Что стоит вдоль дороги в каждом районе: свои предметы на пустырях и доли
## кусков «ряд домов / кладбище / пустырь».
const DISTRICT_PROPS := [
	["haystack", "farm_cart", "well"],
	["market_stall", "barrels", "market_stall"],
	["crypt", "angel", "angel"],
	["saint", "shrine", "shrine"],
]
const DISTRICT_MIX := [
	[0.35, 0.15, 0.5],
	[0.55, 0.05, 0.4],
	[0.15, 0.65, 0.2],
	[0.5, 0.15, 0.35],
]

## Длина домов вдоль дороги (по моделям).
const HOUSE_DEPTH := {"house_1": 2.55, "house_2": 2.9}
const FENCE_LENGTH := 2.2
## Фонарь: столбик-постамент смещён от центра модели на LAMP_BASE, стекло
## фонаря — в точке LANTERN (в координатах фонаря; +x смотрит на дорогу).
const LAMP_BASE := 0.257
const LANTERN := Vector3(0.33, 1.72, 0.0)
## Цвет неба над картинкой (как её верхний край) и дымки у горизонта
## (как полоса дымки внизу картинки — туман того же цвета, шва нет).
const SKY_TOP := Color(0.137, 0.133, 0.247)
const HAZE := Color(0.3, 0.41, 0.455)
## Строка картинки неба (доля высоты сверху), которая стоит на уровне земли.
const SKY_GROUND_ROW := 0.8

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
global uniform vec4 world_tint;
// Развилка впереди: обычная дорога между этими z спрятана (там ветки развилки).
global uniform vec2 fork_cut;
varying vec3 wpos;
varying vec3 lpos;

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
	lpos = VERTEX;
}

void fragment() {
	if (wpos.z < fork_cut.x && wpos.z > fork_cut.y) { discard; } //CUT
	vec2 p = vec2(wpos.x, wpos.z - scroll) / tile; //UV
	vec3 col = texture(albedo_tex, p).rgb * world_tint.rgb;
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
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.5, road_half - abs(wpos.x))); //EDGE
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
global uniform vec4 world_tint;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(albedo_tex, vec2(wpos.x, wpos.z - scroll) / tile).rgb * 0.85 * world_tint.rgb;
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
global uniform vec4 world_tint;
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
	ALBEDO = texture(albedo_tex, p / tile).rgb * world_tint.rgb;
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
// 0 — модель не светится (солома, дерево), 1 — светятся окна и фонари.
uniform float glow = 1.0;
instance uniform float lamp_on = 1.0;
global uniform vec4 world_tint;
global uniform vec2 fork_cut;
varying vec3 wpos;
varying float v_lit;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_lit = COLOR.a;
}

void fragment() {
	if (wpos.z < fork_cut.x && wpos.z > fork_cut.y) { discard; } //CUT
	vec3 tex = texture(albedo_tex, UV).rgb;
	float glass = glow * smoothstep(0.6, 0.82, tex.r) * smoothstep(0.38, 0.6, tex.g) * (1.0 - smoothstep(0.42, 0.66, tex.b));
	float on = v_lit * lamp_on;
	// Оттенок района не трогает горящее стекло.
	ALBEDO = mix(tex * mix(world_tint.rgb, vec3(1.0), glass), vec3(0.05, 0.055, 0.08), glass * (1.0 - on));
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	float rim;
	float beam = beam_mask(vec3(wpos.x, 0.0, wpos.z), rim) * (1.0 - smoothstep(0.2, 1.6, wpos.y));
	EMISSION = vec3(1.0, 0.62, 0.25) * glass * on * 2.4 + ALBEDO * beam * beam_c.rgb * beam_c.a * 0.5;
}
"""

## Небо — готовая картинка с луной; верхний край тает в цвет неба.
const SKY_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 sky_top : source_color = vec3(0.067, 0.124, 0.256);
// Цвет района (и проклятия ночи): умножает небо, туман и дымку вдали вместе,
// поэтому шов между картинкой и туманом не появляется.
global uniform vec4 sky_tint;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	ALBEDO = mix(c, sky_top, smoothstep(0.04, 0.0, UV.y)) * sky_tint.rgb;
}
"""

## Собор, колокольни и крыши вдали: без тумана движка, но в своей дымке —
## у земли гуще, наверху реже (так их видно, а низ тает в тумане). Тёплые
## окна и красная роза собора светятся.
const FAR_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, shadows_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 haze : source_color = vec3(0.11, 0.335, 0.469);
uniform float haze_low = 0.85;
uniform float haze_high = 0.4;
uniform float haze_height = 28.0;
global uniform vec4 sky_tint;
global uniform vec4 world_tint;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	float warm = smoothstep(0.6, 0.82, tex.r) * smoothstep(0.38, 0.6, tex.g) * (1.0 - smoothstep(0.42, 0.66, tex.b));
	float red = smoothstep(0.12, 0.3, tex.r - max(tex.g, tex.b)) * step(0.45, tex.r);
	// Свет сверху-сбоку от луны: крыши и правые стены чуть светлее.
	float lit = 0.55 + 0.2 * step(0.3, dot(NORMAL, normalize((VIEW_MATRIX * vec4(0.4, 0.8, 0.3, 0.0)).xyz)));
	float k = mix(haze_low, haze_high, clamp(wpos.y / haze_height, 0.0, 1.0));
	vec3 col = mix(tex * lit * world_tint.rgb, haze * sky_tint.rgb, k);
	col += vec3(1.0, 0.62, 0.25) * warm * 1.8 + vec3(1.0, 0.16, 0.08) * red * 1.4;
	ALBEDO = col;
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
## Район пути (0–3): от него зависят предметы вдоль дороги на новых плитках.
var district := 0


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
	_replant()


## Меню: все фонари горят.
func show_menu() -> void:
	lit_until = INF
	district = 0
	_reset_lamps()
	_replant()


## Застроить все плитки заново (новый забег начинается с Предместья).
func _replant() -> void:
	for tile in _tiles:
		_plant(tile)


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
	for key in HOUSES_NEW:
		_meshes[key] = Models.mesh_with(HOUSES_NEW[key][0], code)
	_meshes.lamp = Models.mesh_with(LAMP, code)
	_meshes.wall = Models.mesh_with(WALL, code)
	_meshes.fence = Models.mesh_with(FENCE, code)
	_meshes.graves = Models.mesh_with(GRAVES, code)
	for key in PROPS:
		var mesh: Mesh = Models.mesh_with(PROPS[key][0], code)
		# Солома, дерево и камень не светятся, даже если на текстуре есть жёлтое.
		(mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("glow", PROPS[key][3])
		_meshes[key] = mesh
	for key in ["wall", "fence", "graves"]:
		((_meshes[key] as Mesh).surface_get_material(0) as ShaderMaterial).set_shader_parameter("glow", 0.0)


## Сетка предмета окружения по ключу (бочки, телега…) — для событий на дороге.
func prop_mesh(key: String) -> Mesh:
	return _meshes[key]


## Модель в стиле окружения (тот же шейдер: луч, оттенок района). cut — прятать
## ли её за развилкой (как обычные дома); glow — светятся ли тёплые места.
func model_mesh(path: String, cut := true, glow := 0.0) -> Mesh:
	var code := PROP_SHADER.replace("#BEAM", Beam.GLSL)
	if not cut:
		code = _no_cut(code)
	var mesh: Mesh = Models.mesh_with(path, code)
	(mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("glow", glow)
	return mesh


static func _no_cut(code: String) -> String:
	var lines := code.split("\n")
	var out := PackedStringArray()
	for line in lines:
		if not line.ends_with("//CUT"):
			out.append(line)
	return "\n".join(out)


## Мостовая для веток развилки: узор камней идёт вдоль самой ветки (координаты
## полосы, а не мира), без сдвига — ветка едет вместе с развилкой.
func branch_road_material() -> ShaderMaterial:
	var code := _no_cut(ROAD_SHADER)
	code = code.replace("vec2 p = vec2(wpos.x, wpos.z - scroll) / tile; //UV", "vec2 p = vec2(lpos.x, lpos.z) / tile;")
	code = code.replace("road_half - abs(wpos.x))); //EDGE", "road_half - abs(lpos.x)));")
	var mat := _shader_material(code, ROAD_TEX)
	mat.set_shader_parameter("tile", ROAD_TILE)
	mat.set_shader_parameter("lanes_on", 0.0)
	mat.set_shader_parameter("road_half", Geo.ROAD_HALF)
	return mat


## Спрятать обычную дорогу, стенки, дома и фонари между z = near и z = far
## (там стоит развилка со своими). near < far отключает.
var cut_near := -100000.0
var cut_far := -100000.0

func set_cut(near: float, far: float) -> void:
	cut_near = near
	cut_far = far
	RenderingServer.global_shader_parameter_set("fork_cut", Vector2(near, far))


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
const TILE_SLOTS := {
	"house_1": 8, "house_2": 8, "house_3": 6, "house_4": 6, "house_5": 6, "house_6": 6, "house_7": 6, "house_8": 6, "fence": 14, "graves": 14, "tree": 6,
	"haystack": 4, "farm_cart": 3, "well": 2, "market_stall": 5, "barrels": 5,
	"crypt": 4, "angel": 5, "saint": 4, "shrine": 5,
}
## Самые большие и высокие модели отбрасывают тени.
const SHADOWS := ["house_1", "house_2", "house_3", "house_4", "house_5", "house_6", "house_7", "house_8", "tree", "crypt", "market_stall"]


func _make_tile() -> Node3D:
	var tile := Node3D.new()
	for key in TILE_SLOTS:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _meshes[key]
		multimesh.instance_count = TILE_SLOTS[key]
		multimesh.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.name = key
		node.multimesh = multimesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key in SHADOWS else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.add_child(node)
	return tile


## Вдоль каждой стороны плитки по очереди: ряд домов, кладбище за оградой
## или пустырь с предметами района (стога и телеги в Предместье, лавки и бочки
## на Рынке, склепы и ангелы на Кладбище, святые и часовенки у Собора).
## Два одинаковых куска подряд не ставятся. Район — тот, где отряд сейчас:
## новые плитки появляются далеко впереди, так что смена видна не сразу.
func _plant(tile: Node3D) -> void:
	var used := {}
	for key in TILE_SLOTS:
		used[key] = 0
	var mix: Array = DISTRICT_MIX[district]
	for side: float in [-1.0, 1.0]:
		var z := -rng.randf_range(0.0, 2.0)
		var last := ""
		while z > -TILE_LENGTH + 1.5:
			var roll := rng.randf()
			if roll < mix[0] and last != "houses":
				z = _house_row(tile, used, side, z, rng.randi_range(2, 4))
				last = "houses"
			elif roll < mix[0] + mix[1] and last != "graves":
				z = _graveyard(tile, used, side, z, rng.randi_range(3, 5))
				last = "graves"
			elif last != "props":
				z = _props(tile, used, side, z)
				last = "props"
			else:
				z -= rng.randf_range(1.5, 3.0)
				last = ""
		# Деревья за домами — тёмные силуэты.
		_put(tile, "tree", used, _tree_at(Vector3(side * (Geo.ROAD_HALF + rng.randf_range(10.0, 15.0)), 0.0, -rng.randf_range(0.0, TILE_LENGTH))), Color.WHITE)
	for key in TILE_SLOTS:
		(tile.get_node(key) as MultiMeshInstance3D).multimesh.visible_instance_count = used[key]


## Дома вплотную друг к другу за стенкой, окнами к дороге (набор домов —
## свой у района). Возвращает, где ряд кончился.
func _house_row(tile: Node3D, used: Dictionary, side: float, z: float, count: int) -> float:
	var kinds: Array = DISTRICT_HOUSES[district]
	for n in count:
		var key: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		var s := rng.randf_range(0.9, 1.1)
		var lit := 1.0 if rng.randf() < 0.65 else 0.0
		var xf := house_transform(key, side, z, s, rng.randf_range(0.0, 0.9), rng.randf_range(-0.06, 0.06))
		var along := house_along(key) * s
		if z - along < -TILE_LENGTH:
			break
		_put(tile, key, used, xf, Color(1, 1, 1, lit))
		z -= along + rng.randf_range(0.1, 0.7)
	return z - rng.randf_range(0.5, 1.5)


## Сколько метров дороги занимает дом.
static func house_along(key: String) -> float:
	return HOUSE_DEPTH[key] if HOUSE_DEPTH.has(key) else HOUSES_NEW[key][1]


## Дом key лицом к дороге на стороне side, передний край на z.
static func house_transform(key: String, side: float, z: float, s: float, back: float, turn: float) -> Transform3D:
	var along := house_along(key) * s
	if HOUSE_DEPTH.has(key):
		# Лицо старых домов в модели смотрит в -x: слева от дороги его надо развернуть.
		var x := side * (WALL_LINE + WALL_THICK * 0.5 + 0.3 + 0.97 * s + back)
		return Transform3D(Basis(Vector3.UP, (PI if side < 0.0 else 0.0) + turn).scaled(Vector3.ONE * s), Vector3(x, 0.0, z - along * 0.5))
	# Новые смотрят в +z: поворачиваем лицом к дороге, как предметы.
	var depth: float = HOUSES_NEW[key][2] * s
	var x2 := side * (WALL_LINE + WALL_THICK * 0.5 + 0.3 + depth * 0.5 + back)
	return Transform3D(Basis(Vector3.UP, side * -PI * 0.5 + turn).scaled(Vector3.ONE * s), Vector3(x2, 0.0, z - along * 0.5))


## Кладбище: чугунная ограда сразу за стенкой, за ней надгробия и деревья.
## В районе Кладбища среди могил стоят склепы и плачущие ангелы.
func _graveyard(tile: Node3D, used: Dictionary, side: float, z: float, segments: int) -> float:
	segments = mini(segments, floori((z + TILE_LENGTH) / FENCE_LENGTH))
	if segments < 2:
		return z - 1.5
	var length := segments * FENCE_LENGTH
	var fence_x := side * (WALL_LINE + WALL_THICK * 0.5 + 0.35)
	for f in segments:
		_put(tile, "fence", used, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(fence_x, 0.0, z - FENCE_LENGTH * (f + 0.5))), Color.WHITE)
	var face := side * -PI * 0.5
	for g in segments + rng.randi_range(0, 2):
		var pos := Vector3(side * (Geo.ROAD_HALF + rng.randf_range(1.9, 5.2)), 0.0, z - rng.randf_range(0.8, length - 0.8))
		var key := "graves"
		if district == 2 and rng.randf() < 0.35:
			key = "angel"
		# Надгробия лицом (+z модели) к дороге, слегка вразнобой.
		var turn := Basis(Vector3.UP, face + rng.randf_range(-0.3, 0.3))
		var tilt := Basis(Vector3.FORWARD, rng.randf_range(-0.06, 0.06))
		_put(tile, key, used, Transform3D((turn * tilt).scaled(Vector3.ONE * rng.randf_range(0.85, 1.15)), pos), Color.WHITE)
	if district == 2:
		var crypt := Vector3(side * (Geo.ROAD_HALF + rng.randf_range(5.5, 7.0)), 0.0, z - length * rng.randf_range(0.3, 0.7))
		_put(tile, "crypt", used, Transform3D(Basis(Vector3.UP, face + rng.randf_range(-0.15, 0.15)), crypt), Color.WHITE)
	_put(tile, "tree", used, _tree_at(Vector3(side * (Geo.ROAD_HALF + rng.randf_range(7.0, 9.0)), 0.0, z - rng.randf_range(1.0, length - 1.0))), Color.WHITE)
	return z - length - rng.randf_range(0.5, 1.5)


## Пустырь с одним-тремя предметами района лицом к дороге.
func _props(tile: Node3D, used: Dictionary, side: float, z: float) -> float:
	var kinds: Array = DISTRICT_PROPS[district]
	for n in rng.randi_range(1, 3):
		var key: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		var info: Array = PROPS[key]
		var along: float = info[1]
		if z - along < -TILE_LENGTH:
			break
		var x: float = side * (WALL_LINE + WALL_THICK * 0.5 + 0.3 + info[2] * 0.5 + rng.randf_range(0.0, 1.2))
		var yaw := side * -PI * 0.5 + rng.randf_range(-0.2, 0.2)
		_put(tile, key, used, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rng.randf_range(0.9, 1.1)), Vector3(x, 0.0, z - along * 0.5)), Color.WHITE)
		z -= along + rng.randf_range(0.4, 1.4)
	if rng.randf() < 0.5:
		_put(tile, "tree", used, _tree_at(Vector3(side * (Geo.ROAD_HALF + rng.randf_range(6.5, 9.0)), 0.0, z + 1.5)), Color.WHITE)
	return z - rng.randf_range(0.5, 1.5)


func _tree_at(pos: Vector3) -> Transform3D:
	var s := rng.randf_range(0.8, 1.2)
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), pos)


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
		(lamp.pool as Node3D).visible = lamp.lit and not (z < cut_near and z > cut_far)
		# Отряд проходит мимо тёмного фонаря — и тот загорается.
		if not lamp.lit and z > -0.6:
			_set_lit(lamp, true)
			if on_lamp_lit.is_valid():
				var node: Node3D = lamp.node
				on_lamp_lit.call(node.global_transform * LANTERN)


# ---------- даль: небо, собор, колокольни, крыши ----------

## Небо — картинка за всем. Строка картинки на 66% высоты (полоса дымки) — на
## уровне земли: ниже неё картинку закрывает земля, уже целиком в тумане того
## же цвета, поэтому шва не видно. Верх тает в цвет неба.
## Перед небом, за концом тумана, стоят собор (в конце дороги), две колокольни
## и ряд крыш — настоящие модели в своей дымке, поэтому они в том же стиле,
## что и всё вокруг.
func _build_backdrop() -> void:
	var mat := _shader_material(SKY_SHADER, SKY_TEX)
	mat.set_shader_parameter("sky_top", SKY_TOP)
	var quad := QuadMesh.new()
	var width := 140.0
	var height := width * 1152.0 / 2048.0
	quad.size = Vector2(width, height)
	quad.material = mat
	var sky := MeshInstance3D.new()
	sky.mesh = quad
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.position = Vector3(0.0, height * 0.5 - height * (1.0 - SKY_GROUND_ROW), -134.0)
	add_child(sky)

	_far_model(FAR_CATHEDRAL, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -112.0)))
	_far_model(FAR_BELLTOWER, Transform3D(Basis(Vector3.UP, 0.4), Vector3(27.0, 0.0, -104.0)))
	_far_model(FAR_BELLTOWER, Transform3D(Basis(Vector3.UP, -0.3).scaled(Vector3.ONE * 0.8), Vector3(-31.0, 0.0, -110.0)))
	# Ряд крыш по обе стороны от собора: те же дома, только крупнее и в дымке.
	var far_rng := RandomNumberGenerator.new()
	far_rng.seed = 21
	var houses: Array[Array] = [[], []]
	var x := -58.0
	while x < 58.0:
		if absf(x) > 17.0:
			var which := far_rng.randi_range(0, 1)
			var s := far_rng.randf_range(1.8, 2.6)
			var z := -96.0 - far_rng.randf_range(0.0, 10.0)
			var yaw := far_rng.randf_range(-0.4, 0.4) + (PI * 0.5 if far_rng.randf() < 0.5 else -PI * 0.5)
			houses[which].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(x, 0.0, z)))
		x += far_rng.randf_range(4.5, 7.5)
	for which in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _far_mesh(HOUSE_1 if which == 0 else HOUSE_2)
		mm.instance_count = houses[which].size()
		for i in houses[which].size():
			mm.set_instance_transform(i, houses[which][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


func _far_model(path: String, xf: Transform3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _far_mesh(path)
	node.transform = xf
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


var _far_meshes := {}

func _far_mesh(path: String) -> Mesh:
	if not _far_meshes.has(path):
		var mesh: Mesh = Models.mesh_with(path, FAR_SHADER)
		(mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("haze", HAZE)
		_far_meshes[path] = mesh
	return _far_meshes[path]
