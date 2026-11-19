class_name Scenery
extends Node3D
## Ночной город: мощёная дорога, каменные стенки между полосами, фонари вдоль
## дороги, дома с окнами, мёртвые деревья, кладбища и силуэт города под луной.
##
## Движение создаётся тремя приёмами:
##   камни дороги, земля и кладка стенок рисуются шейдером, который сдвигает
##   узор на пройденный путь (дорога сама стоит на месте);
##   бордюр лежит на «ленте», которая сдвигается на остаток от деления пути на PERIOD;
##   дома и деревья разложены по плиткам длиной TILE_LENGTH; плитка, ушедшая
##   за камеру, переезжает в конец очереди и заново застраивается.
##
## Фонари стоят по настоящим метрам дороги: до рекорда они горят, дальше —
## тёмные, и отряд зажигает их, проходя мимо. Так видно, куда ты ещё не доходил.

const PERIOD := 8.0
## Узор камней повторяется через столько метров (сдвиг берётся по модулю,
## чтобы числа в шейдере не росли бесконечно).
const PATTERN := 40.0
const ROAD_FROM := 16.0
const ROAD_TO := -130.0
const TILE_LENGTH := 40.0
const TILE_COUNT := 4
const LAMP_STEP := 7.0
const LAMP_POOL := 14

const ROAD_SHADER := """
shader_type spatial;
render_mode cull_back;
#BEAM

uniform float scroll = 0.0;
uniform float lanes_on = 1.0;
uniform float wall_x = 1.8;
uniform float road_half = 3.6;
varying vec3 wpos;

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 4 камня на метр вдоль дороги: за 40 м ровно 160 рядов, узор замыкается.
	vec2 p = vec2(wpos.x * 3.4, (wpos.z - scroll) * 4.0);
	vec2 n = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 id = vec2(0.0);
	vec2 rel = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cell = n + g;
			cell.y = mod(cell.y, 160.0);
			vec2 o = 0.2 + 0.6 * hash2(cell);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = cell;
				rel = r;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float edge = sqrt(d2) - sqrt(d1);
	float stone = smoothstep(0.025, 0.09, edge);
	float h = hash1(id);
	vec3 warm = vec3(0.2, 0.185, 0.175);
	vec3 cool = vec3(0.16, 0.17, 0.19);
	vec3 col = mix(cool, warm, h) * (0.72 + 0.36 * hash1(id + 7.3));
	if (lanes_on > 0.5) {
		if (wpos.x < -wall_x) {
			col *= vec3(0.8, 0.98, 1.05);
		} else if (wpos.x > wall_x) {
			col *= vec3(1.1, 0.9, 0.8);
		}
	}
	float to_edge = road_half - abs(wpos.x);
	col *= mix(0.55, 1.0, smoothstep(0.0, 0.6, to_edge));
	ALBEDO = mix(vec3(0.03, 0.03, 0.035), col, stone);
	ROUGHNESS = mix(1.0, 0.75, stone);
	float rim;
	float lit = beam_mask(wpos, rim);
	EMISSION = (ALBEDO * lit + rim * 0.05) * beam_c.rgb * beam_c.a;
	vec2 slope = -rel * (1.0 - smoothstep(0.0, 0.35, edge)) * 1.2 * stone;
	vec3 nw = normalize(vec3(slope.x / 3.4, 1.0, slope.y / 4.0) * vec3(3.4, 1.0, 4.0) * vec3(0.3, 1.0, 0.3));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
"""

const GROUND_SHADER := """
shader_type spatial;
render_mode cull_back;
#BEAM

uniform float scroll = 0.0;
varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Шум, замкнутый по z с периодом period клеток.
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
	vec2 p = vec2(wpos.x, wpos.z - scroll);
	float n = noise(p * 0.35, 14.0) * 0.6 + noise(p * 1.3, 52.0) * 0.4;
	vec3 dirt = vec3(0.07, 0.063, 0.06);
	vec3 moss = vec3(0.045, 0.08, 0.077);
	vec3 col = mix(dirt, moss, smoothstep(0.38, 0.68, n));
	col *= 0.8 + 0.35 * noise(p * 4.0, 160.0);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	float rim;
	EMISSION = col * beam_mask(wpos, rim) * beam_c.rgb * beam_c.a;
}
"""

const WALL_SHADER := """
shader_type spatial;
render_mode cull_back;
#BEAM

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
		p = vec2((wpos.z - scroll) * 2.2, wpos.x * 3.0 + 0.5);
	} else {
		p = vec2((wpos.z - scroll) * 2.2, wpos.y * 5.0);
	}
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5;
	vec2 f = fract(p);
	vec2 id = vec2(mod(floor(p.x), 88.0), row);
	float m = smoothstep(0.0, 0.07, f.x) * smoothstep(1.0, 0.93, f.x) * smoothstep(0.0, 0.12, f.y) * smoothstep(1.0, 0.88, f.y);
	float h = fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 stone = vec3(0.4, 0.4, 0.45) * (0.72 + 0.4 * h);
	ALBEDO = mix(vec3(0.07, 0.07, 0.08), stone, m);
	ROUGHNESS = 0.9;
	float rim;
	EMISSION = ALBEDO * beam_mask(vec3(wpos.x, 0.0, wpos.z), rim) * beam_c.rgb * beam_c.a * 0.6;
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
	_build_skyline()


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
	var scroll := fmod(travel, PATTERN)
	_road_mat.set_shader_parameter("scroll", scroll)
	_ground_mat.set_shader_parameter("scroll", scroll)
	_wall_mat.set_shader_parameter("scroll", scroll)
	_belt.position.z = fmod(travel, PERIOD)
	for tile in _tiles:
		tile.position.z += speed * delta
		if tile.position.z > TILE_LENGTH + 12.0:
			tile.position.z -= TILE_COUNT * TILE_LENGTH
			_plant(tile)
	_update_lamps()


# ---------- модели ----------

func _build_meshes() -> void:
	_meshes.cottage = _cottage()
	_meshes.tall = _tall_house()
	_meshes.ruin = _ruin()
	_meshes.tower = _tower()
	_meshes.tree = _dead_tree()
	_meshes.slab = _grave_slab()
	_meshes.cross = _grave_cross()
	_meshes.fence = _fence()
	var rock := MeshKit.new()
	rock.add(MeshKit.ball(1.0, 6, 3), Transform3D.IDENTITY, Style.STONE_DARK)
	_meshes.rock = rock.build()
	_meshes.lamp_lit = _lamp(true)
	_meshes.lamp_dark = _lamp(false)


func _cottage() -> ArrayMesh:
	var k := MeshKit.new()
	var plaster := Color(0.5, 0.46, 0.41)
	k.add(MeshKit.box(Vector3(2.8, 1.0, 3.4)), MeshKit.at(Vector3(0, 0.5, 0)), Style.STONE)
	k.add(MeshKit.box(Vector3(2.7, 1.4, 3.3)), MeshKit.at(Vector3(0, 1.7, 0)), plaster)
	k.add(MeshKit.prism(Vector3(3.5, 1.8, 3.9)), MeshKit.at(Vector3(0, 3.3, 0)), Style.ROOF)
	k.add(MeshKit.box(Vector3(0.45, 1.3, 0.45)), MeshKit.at(Vector3(-0.6, 3.6, 1.0)), Style.STONE_DARK)
	k.add(MeshKit.box(Vector3(0.08, 1.3, 0.75)), MeshKit.at(Vector3(1.38, 0.65, -0.95)), Style.WOOD_DARK)
	_window(k, Vector3(1.37, 1.75, 0.15), Vector2(0.5, 0.55))
	_window(k, Vector3(1.37, 1.75, 1.05), Vector2(0.5, 0.55))
	for z: float in [-1.62, 1.62]:
		k.add(MeshKit.box(Vector3(0.1, 2.4, 0.12)), MeshKit.at(Vector3(1.38, 1.2, z)), Style.WOOD_DARK)
	k.add(MeshKit.box(Vector3(0.1, 0.12, 3.4)), MeshKit.at(Vector3(1.38, 1.0, 0)), Style.WOOD_DARK)
	return k.build()


func _tall_house() -> ArrayMesh:
	var k := MeshKit.new()
	var plaster := Color(0.55, 0.5, 0.43)
	k.add(MeshKit.box(Vector3(2.6, 1.6, 2.8)), MeshKit.at(Vector3(0, 0.8, 0)), Style.STONE)
	k.add(MeshKit.box(Vector3(2.9, 2.3, 3.1)), MeshKit.at(Vector3(0.12, 2.75, 0)), plaster)
	k.add(MeshKit.prism(Vector3(3.4, 2.4, 3.5)), MeshKit.at(Vector3(0.12, 5.1, 0)), Style.ROOF)
	k.add(MeshKit.box(Vector3(0.08, 1.2, 0.7)), MeshKit.at(Vector3(1.32, 0.6, 0.6)), Style.WOOD_DARK)
	_window(k, Vector3(1.32, 0.95, -0.6), Vector2(0.45, 0.5))
	_window(k, Vector3(1.6, 2.9, -0.7), Vector2(0.5, 0.6))
	_window(k, Vector3(1.6, 2.9, 0.7), Vector2(0.5, 0.6))
	# Фахверк: тёмные балки по фасаду второго этажа.
	for z: float in [-1.5, 0.0, 1.5]:
		k.add(MeshKit.box(Vector3(0.1, 2.3, 0.12)), MeshKit.at(Vector3(1.6, 2.75, z)), Style.WOOD_DARK)
	k.add(MeshKit.box(Vector3(0.1, 0.12, 3.1)), MeshKit.at(Vector3(1.6, 1.66, 0)), Style.WOOD_DARK)
	k.add(MeshKit.box(Vector3(0.1, 0.12, 3.1)), MeshKit.at(Vector3(1.6, 3.85, 0)), Style.WOOD_DARK)
	for s: float in [-1.0, 1.0]:
		k.add(MeshKit.box(Vector3(0.08, 1.5, 0.1)), MeshKit.at(Vector3(1.61, 2.2, s * 0.7), Vector3(s * 0.65, 0, 0)), Style.WOOD_DARK)
	return k.build()


func _ruin() -> ArrayMesh:
	var k := MeshKit.new()
	k.add(MeshKit.box(Vector3(0.45, 3.2, 3.4)), MeshKit.at(Vector3(-1.2, 1.6, 0)), Style.STONE)
	k.add(MeshKit.box(Vector3(2.6, 2.1, 0.45)), MeshKit.at(Vector3(0.0, 1.05, 1.5)), Style.STONE)
	k.add(MeshKit.box(Vector3(1.5, 1.0, 0.45)), MeshKit.at(Vector3(0.4, 0.5, -1.5)), Style.STONE_DARK)
	k.add(MeshKit.box(Vector3(0.5, 0.6, 1.1)), MeshKit.at(Vector3(-1.2, 3.5, 0.9)), Style.STONE)
	k.add(MeshKit.box(Vector3(0.14, 0.14, 3.2)), MeshKit.at(Vector3(-0.3, 2.3, 0.1), Vector3(0.35, 0, 0.2)), Style.WOOD_DARK)
	k.add(MeshKit.box(Vector3(0.14, 0.14, 2.6)), MeshKit.at(Vector3(0.5, 1.4, -0.2), Vector3(-0.5, 0, 0)), Style.WOOD_DARK)
	for i in 5:
		var s := 0.25 + 0.08 * i
		k.add(MeshKit.box(Vector3(s, s * 0.7, s)), MeshKit.at(Vector3(0.9 - i * 0.35, s * 0.3, -0.4 + (i % 2) * 0.7), Vector3(0, i * 0.7, 0.2)), Style.STONE_DARK)
	# Свеча в развалинах: кто-то здесь ещё держится.
	k.add(MeshKit.cyl(0.04, 0.045, 0.22, 6), MeshKit.at(Vector3(-0.85, 0.11, 0.4)), Color(0.9, 0.85, 0.7))
	k.add(MeshKit.cyl(0.0, 0.045, 0.12, 6), MeshKit.at(Vector3(-0.85, 0.28, 0.4)), Style.FLAME, 0, MeshKit.FLAME)
	return k.build()


func _tower() -> ArrayMesh:
	var k := MeshKit.new()
	k.add(MeshKit.box(Vector3(2.2, 5.6, 2.2)), MeshKit.at(Vector3(0, 2.8, 0)), Style.STONE)
	for x: float in [-0.95, 0.95]:
		for z: float in [-0.95, 0.95]:
			k.add(MeshKit.box(Vector3(0.3, 1.5, 0.3)), MeshKit.at(Vector3(x, 6.35, z)), Style.STONE)
	k.add(MeshKit.box(Vector3(2.4, 0.25, 2.4)), MeshKit.at(Vector3(0, 7.2, 0)), Style.STONE_DARK)
	k.add(MeshKit.cyl(0.0, 1.75, 2.2, 4), MeshKit.at(Vector3(0, 8.4, 0), Vector3(0, PI / 4.0, 0)), Style.ROOF)
	k.add(MeshKit.cyl(0.2, 0.42, 0.6, 8), MeshKit.at(Vector3(0, 6.3, 0)), Color(0.55, 0.42, 0.22))
	_window(k, Vector3(1.11, 3.6, 0.0), Vector2(0.4, 0.8))
	k.add(MeshKit.box(Vector3(0.08, 1.5, 0.9)), MeshKit.at(Vector3(1.11, 0.75, 0)), Style.WOOD_DARK)
	return k.build()


## Окно: тёплое стекло (светится, если дом жилой) и тёмный переплёт.
func _window(k: MeshKit, pos: Vector3, size: Vector2) -> void:
	if size.x <= 0.0:
		return
	k.add(MeshKit.box(Vector3(0.06, size.y, size.x)), MeshKit.at(pos), Style.WINDOW, 0, MeshKit.GLOW)
	k.add(MeshKit.box(Vector3(0.07, size.y + 0.08, 0.06)), MeshKit.at(pos + Vector3(0.02, 0, 0)), Style.WOOD_DARK)
	k.add(MeshKit.box(Vector3(0.07, 0.06, size.x + 0.08)), MeshKit.at(pos + Vector3(0.02, 0, 0)), Style.WOOD_DARK)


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


func _grave_slab() -> ArrayMesh:
	var k := MeshKit.new()
	var stone := Color(0.44, 0.45, 0.48)
	k.add(MeshKit.box(Vector3(0.5, 0.55, 0.13)), MeshKit.at(Vector3(0, 0.27, 0)), stone)
	k.add(MeshKit.cyl(0.25, 0.25, 0.13, 10), MeshKit.at(Vector3(0, 0.55, 0), Vector3(PI / 2.0, 0, 0)), stone)
	k.add(MeshKit.box(Vector3(0.62, 0.1, 0.3)), MeshKit.at(Vector3(0, 0.04, 0)), Style.STONE_DARK)
	return k.build()


func _grave_cross() -> ArrayMesh:
	var k := MeshKit.new()
	var stone := Color(0.4, 0.41, 0.45)
	k.add(MeshKit.box(Vector3(0.1, 0.85, 0.1)), MeshKit.at(Vector3(0, 0.42, 0)), stone)
	k.add(MeshKit.box(Vector3(0.45, 0.1, 0.1)), MeshKit.at(Vector3(0, 0.6, 0)), stone)
	return k.build()


func _fence() -> ArrayMesh:
	var k := MeshKit.new()
	for y: float in [0.3, 0.85]:
		k.add(MeshKit.box(Vector3(0.04, 0.04, 2.0)), MeshKit.at(Vector3(0, y, 0)), Style.IRON)
	for i in 9:
		var z := -0.9 + i * 0.225
		k.add(MeshKit.box(Vector3(0.035, 1.0, 0.035)), MeshKit.at(Vector3(0, 0.5, z)), Style.IRON)
		k.add(MeshKit.cyl(0.0, 0.035, 0.14, 4), MeshKit.at(Vector3(0, 1.07, z)), Style.IRON)
	return k.build()


## Уличный фонарь: столб, кронштейн к дороге и фонарь (горит или тёмный).
func _lamp(lit: bool) -> ArrayMesh:
	var k := MeshKit.new()
	k.add(MeshKit.cyl(0.12, 0.17, 0.3, 6), MeshKit.at(Vector3(0, 0.15, 0)), Style.IRON)
	k.add(MeshKit.cyl(0.045, 0.06, 2.6, 6), MeshKit.at(Vector3(0, 1.45, 0)), Style.IRON)
	k.add(MeshKit.box(Vector3(0.75, 0.05, 0.05)), MeshKit.at(Vector3(0.36, 2.72, 0)), Style.IRON)
	k.add(MeshKit.box(Vector3(0.025, 0.12, 0.025)), MeshKit.at(Vector3(0.68, 2.64, 0)), Style.IRON)
	var c := Vector3(0.68, 2.37, 0)
	if lit:
		k.add(MeshKit.box(Vector3(0.22, 0.26, 0.22)), MeshKit.at(c), Style.WINDOW, 0, MeshKit.GLOW)
	else:
		k.add(MeshKit.box(Vector3(0.22, 0.26, 0.22)), MeshKit.at(c), Color(0.1, 0.11, 0.13))
	k.add(MeshKit.cyl(0.0, 0.2, 0.16, 4), MeshKit.at(c + Vector3(0, 0.21, 0), Vector3(0, PI / 4.0, 0)), Style.IRON)
	k.add(MeshKit.box(Vector3(0.26, 0.05, 0.26)), MeshKit.at(c - Vector3(0, 0.15, 0)), Style.IRON)
	for x: float in [-0.11, 0.11]:
		for z: float in [-0.11, 0.11]:
			k.add(MeshKit.box(Vector3(0.03, 0.28, 0.03)), MeshKit.at(c + Vector3(x, 0, z)), Style.IRON)
	return k.build()


# ---------- неподвижное ----------

func _shader_material(code: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = code.replace("#BEAM", Beam.GLSL)
	mat.shader = shader
	return mat


func _build_static() -> void:
	_ground_mat = _shader_material(GROUND_SHADER)
	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(160.0, 260.0)
	ground_mesh.material = _ground_mat
	ground.mesh = ground_mesh
	ground.position = Vector3(0.0, -0.03, -100.0)
	ground.layers = Beam.GROUND_LAYER
	add_child(ground)

	_road_mat = _shader_material(ROAD_SHADER)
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
	_wall_mat = _shader_material(WALL_SHADER)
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


# ---------- бегущая лента: бордюр ----------

func _build_belt() -> void:
	var curbs: Array[Transform3D] = []
	var colors: Array[Color] = []
	var z := ROAD_FROM
	var index := 0
	while z > ROAD_TO:
		for side: float in [-1.0, 1.0]:
			# Узор повторяется каждые 8 камней, как и лента.
			var h := fposmod(sin((index % 8) * 12.9898 + side * 3.0) * 43758.5453, 1.0)
			var height := 0.14 + 0.06 * h
			curbs.append(Transform3D(Basis.from_scale(Vector3(0.34, height, 0.92)), Vector3(side * (Geo.ROAD_HALF + 0.15), height * 0.5, z - 0.5)))
			var g := 0.3 + 0.12 * h
			colors.append(Color(g, g, g + 0.035))
		z -= 1.0
		index += 1
	var curb_mesh := BoxMesh.new()
	curb_mesh.material = Style.instance_color_material(0.9)
	_belt.add_child(_multimesh_node(curb_mesh, curbs, colors))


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


# ---------- плитки: дома, деревья, кладбища ----------

## Сколько экземпляров каждой модели помещается на одной плитке.
const TILE_SLOTS := {
	"cottage": 4, "tall": 4, "ruin": 3, "tower": 1, "tree": 10,
	"slab": 10, "cross": 6, "fence": 6, "rock": 10,
}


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
		var big: bool = key in ["cottage", "tall", "ruin", "tower", "tree"]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.add_child(node)
	return tile


func _plant(tile: Node3D) -> void:
	var used := {}
	for key in TILE_SLOTS:
		used[key] = 0
		var mm: MultiMesh = (tile.get_node(key) as MultiMeshInstance3D).multimesh
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	for side: float in [-1.0, 1.0]:
		# Дома: два места на сторону, повёрнуты к дороге.
		for slot in 2:
			var roll := rng.randf()
			var key := "cottage" if roll < 0.38 else ("tall" if roll < 0.7 else ("ruin" if roll < 0.92 else "tower"))
			if used[key] >= TILE_SLOTS[key]:
				key = "ruin" if used.ruin < TILE_SLOTS.ruin else "cottage"
			if used[key] >= TILE_SLOTS[key]:
				continue
			var x := side * (Geo.ROAD_HALF + 3.3 + rng.randf_range(0.0, 3.5))
			var z := -(slot * 20.0 + rng.randf_range(4.0, 14.0))
			var yaw := (0.0 if side < 0.0 else PI) + rng.randf_range(-0.12, 0.12)
			var s := rng.randf_range(0.9, 1.15)
			var lit := 1.0 if rng.randf() < 0.6 else 0.0
			_put(tile, key, used, Transform3D(Basis.from_euler(Vector3(0, yaw, 0)) * Basis.from_scale(Vector3.ONE * s), Vector3(x, 0, z)), Color(1, 1, 1, lit))
		# Мёртвые деревья у дороги и за домами.
		for t in 5:
			var near := t < 3
			var x := side * (Geo.ROAD_HALF + (rng.randf_range(1.3, 2.6) if near else rng.randf_range(9.0, 15.0)))
			var s := rng.randf_range(0.8, 1.35)
			_put(tile, "tree", used, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, 0)) * Basis.from_scale(Vector3.ONE * s), Vector3(x, 0, -rng.randf_range(0.0, TILE_LENGTH))), Color.WHITE)
		# Иногда — маленькое кладбище за оградой.
		if rng.randf() < 0.55:
			var gz := -rng.randf_range(4.0, TILE_LENGTH - 6.0)
			for f in 2:
				_put(tile, "fence", used, Transform3D(Basis.IDENTITY, Vector3(side * (Geo.ROAD_HALF + 0.95), 0, gz - f * 2.0)), Color.WHITE)
			for g in rng.randi_range(3, 5):
				var key := "slab" if rng.randf() < 0.65 else "cross"
				var pos := Vector3(side * (Geo.ROAD_HALF + rng.randf_range(1.5, 3.0)), 0, gz - rng.randf_range(-0.8, 4.5))
				var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.15, 0.15), side * PI * 0.5 + rng.randf_range(-0.3, 0.3), rng.randf_range(-0.12, 0.12)))
				_put(tile, key, used, Transform3D(tilt * Basis.from_scale(Vector3.ONE * rng.randf_range(0.85, 1.2)), pos), Color.WHITE)
		for r in 4:
			var size := rng.randf_range(0.18, 0.5)
			var pos := Vector3(side * (Geo.ROAD_HALF + rng.randf_range(0.7, 8.0)), size * 0.15, -rng.randf_range(0.0, TILE_LENGTH))
			_put(tile, "rock", used, Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)) * Basis.from_scale(Vector3(size * 1.3, size * 0.7, size)), pos), Color.WHITE)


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
	pool_mesh.material = Style.light_pool_material(Style.LIGHT_WARM, 0.32)
	for i in LAMP_POOL:
		var node := Node3D.new()
		var lit := MeshInstance3D.new()
		lit.mesh = _meshes.lamp_lit
		node.add_child(lit)
		var dark := MeshInstance3D.new()
		dark.mesh = _meshes.lamp_dark
		node.add_child(dark)
		var pool := MeshInstance3D.new()
		pool.mesh = pool_mesh
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(pool)
		add_child(node)
		_lamps.append({"node": node, "lit_mesh": lit, "dark_mesh": dark, "pool": pool, "index": 0, "lit": true})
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
	node.position.x = side * (Geo.ROAD_HALF + 0.38)
	var pool: Node3D = lamp.pool
	# Пятно света лежит на дороге под фонарём (в своих координатах фонаря).
	pool.position = Vector3(0.9, 0.025, 0.0)
	_set_lit(lamp, _lamp_distance(index) <= lit_until)


func _set_lit(lamp: Dictionary, on: bool) -> void:
	lamp.lit = on
	(lamp.lit_mesh as Node3D).visible = on
	(lamp.dark_mesh as Node3D).visible = not on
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
				on_lamp_lit.call(node.global_transform * Vector3(0.68, 2.37, 0.0))


# ---------- город вдали и луна ----------

func _build_skyline() -> void:
	var k := MeshKit.new()
	var dark := Color(0.08, 0.1, 0.12)
	# Собор со шпилями.
	var cx := -14.0
	var cz := -118.0
	k.add(MeshKit.box(Vector3(10, 8, 8)), MeshKit.at(Vector3(cx, 4, cz)), dark)
	k.add(MeshKit.prism(Vector3(10.5, 3.5, 8.5)), MeshKit.at(Vector3(cx, 9.75, cz)), dark)
	for x: float in [-4.5, 4.5]:
		k.add(MeshKit.box(Vector3(2.6, 12, 2.6)), MeshKit.at(Vector3(cx + x, 6, cz + 4)), dark)
		k.add(MeshKit.cyl(0.0, 1.9, 6.5, 4), MeshKit.at(Vector3(cx + x, 15.25, cz + 4), Vector3(0, PI / 4.0, 0)), dark)
	# Колокольня с огоньком.
	var bx := 16.0
	var bz := -112.0
	k.add(MeshKit.box(Vector3(4, 12, 4)), MeshKit.at(Vector3(bx, 6, bz)), dark)
	for x: float in [-1.65, 1.65]:
		k.add(MeshKit.box(Vector3(0.7, 3, 0.7)), MeshKit.at(Vector3(bx + x, 13.5, bz + 1.65)), dark)
		k.add(MeshKit.box(Vector3(0.7, 3, 0.7)), MeshKit.at(Vector3(bx + x, 13.5, bz - 1.65)), dark)
	k.add(MeshKit.box(Vector3(4.6, 0.7, 4.6)), MeshKit.at(Vector3(bx, 15.3, bz)), dark)
	k.add(MeshKit.cyl(0.0, 3.2, 4.0, 4), MeshKit.at(Vector3(bx, 17.6, bz), Vector3(0, PI / 4.0, 0)), dark)
	# Крыши, стены и мёртвые деревья вдоль горизонта.
	var rng_sky := RandomNumberGenerator.new()
	rng_sky.seed = 11
	var x := -70.0
	while x < 70.0:
		var w := rng_sky.randf_range(4.0, 8.0)
		var h := rng_sky.randf_range(3.0, 7.0)
		var z := -100.0 - rng_sky.randf_range(0.0, 14.0)
		if absf(x - cx) > 7.0 and absf(x - bx) > 4.0:
			k.add(MeshKit.box(Vector3(w, h, 5)), MeshKit.at(Vector3(x, h * 0.5, z)), dark)
			if rng_sky.randf() < 0.7:
				k.add(MeshKit.prism(Vector3(w + 0.6, h * 0.45, 5.4)), MeshKit.at(Vector3(x, h + h * 0.225, z)), dark)
		x += w + rng_sky.randf_range(-1.0, 3.0)
	for i in 8:
		var tx := rng_sky.randf_range(-60.0, 60.0)
		var tz := -95.0 - rng_sky.randf_range(0.0, 10.0)
		var s := rng_sky.randf_range(2.2, 3.6)
		k.add(MeshKit.cyl(0.3 * s * 0.25, 0.6 * s * 0.25, 2.2 * s, 5), MeshKit.at(Vector3(tx, 1.1 * s, tz)), dark)
		for b in 3:
			var rot := Vector3(rng_sky.randf_range(-0.5, 0.5), 0, rng_sky.randf_range(-1.0, 1.0))
			_branch(k, Vector3(tx, s * rng_sky.randf_range(1.2, 2.0), tz), rot, s * 1.1, 0.05, 0.2, dark)
	var skyline := MeshInstance3D.new()
	skyline.mesh = k.build()
	skyline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(skyline)

	# Огонёк в колокольне — его видно сквозь туман.
	var beacon := MeshInstance3D.new()
	var beacon_mesh := BoxMesh.new()
	beacon_mesh.size = Vector3(1.6, 2.2, 0.3)
	beacon_mesh.material = Style.beacon_material(Style.FLAME, 1.6)
	beacon.mesh = beacon_mesh
	beacon.position = Vector3(bx, 13.4, bz + 2.2)
	add_child(beacon)

	var moon := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(44.0, 44.0)
	var moon_mat := _shader_material("""
shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float disc = smoothstep(0.36, 0.345, d);
	float spots = noise(p * 6.0) * 0.6 + noise(p * 14.0) * 0.4;
	vec3 moon = mix(vec3(0.62, 0.86, 0.92), vec3(0.85, 0.97, 1.0), smoothstep(0.35, 0.75, spots));
	moon *= 1.0 - 0.25 * smoothstep(0.1, 0.36, d);
	float halo = pow(clamp(1.0 - (d - 0.34) / 0.66, 0.0, 1.0), 2.4) * 0.45;
	ALBEDO = mix(vec3(0.3, 0.62, 0.7), moon, disc);
	ALPHA = max(disc, halo);
}
""")
	quad.material = moon_mat
	moon.mesh = quad
	moon.position = Vector3(26.0, 20.0, -150.0)
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon)
