class_name Models
extends RefCounted
## Модели из GLB (сделаны в Meshy по картинкам Матвея, упрощены для телефона).
## Все модели одного размера (самая длинная сторона ≈ 1) и смотрят на +z.
## Для толп и стай из GLB берётся только сетка и текстура, а рисует их
## MultiMesh со своими шейдерами (движение и свечение считает видеокарта).

## Повозка: длина 1, фонарь спереди (+z), козлы посередине, перекладина сзади.
const CART := "res://assets/models/cart.glb"
## Герой-фонарщик: скелет, клип «сидит» (Meshy).
const HERO := "res://assets/models/hero.glb"
## Горожане толпы (Meshy, ~1000 треугольников, текстура 256, без скелета):
## молодая женщина, старик, молодой мужчина, старуха. Сверху толпа — масса
## людей, а полигоны нужны крысам. Рост 1, смотрят на +z.
const CROWD := [
	"res://assets/models/crowd_woman.glb",
	"res://assets/models/crowd_oldman.glb",
	"res://assets/models/crowd_man.glb",
	"res://assets/models/crowd_oldwoman.glb",
]
## Конец факела у каждого (в координатах модели) — там горит огонь.
const CROWD_TORCH := [
	Vector3(-0.158, 0.91, 0.077), Vector3(-0.151, 0.91, 0.05),
	Vector3(-0.145, 0.905, 0.1), Vector3(-0.139, 0.925, 0.061),
]
## Боссы: Крысиный король (без скелета, длина 1) и культист-шаман (скелет,
## клипы Walking и Running, рост 1,7).
const BOSS_KING := "res://assets/models/boss_king.glb"
const BOSS_CULTIST := "res://assets/models/boss_cultist.glb"
## Ворота дверей: деревянные створки (хорошие двери) и решётка (плохие).
## Ширина 1, стоят на земле. opening — проём (полуширина, высота).
const GATES := ["res://assets/models/gate_door.glb", "res://assets/models/gate_bars.glb"]
const GATE_OPENING := [Vector2(0.25, 0.76), Vector2(0.27, 0.68)]
## Крыса: длина 1, морда к +z, хвост к −z (сделана чуть толще модели — так
## стаю лучше видно сверху). Крысы-массовка — та же модель поменьше.
const RAT := "res://assets/models/rat_meshy.glb"
const RAT_SMALL := "res://assets/models/rat_meshy.glb"
## Та же крыса в 300 треугольников — для роя, где крыс вчетверо больше.
const RAT_LO := "res://assets/models/rat_meshy_lo.glb"
## Боссы-крысы без скелета (рисуются шейдером крыс): матка и таран.
const BOSS_MOTHER := "res://assets/models/boss_mother.glb"
const BOSS_RAM := "res://assets/models/boss_gravebreaker.glb"

## Крысы-массовка: каждая настоящая крыса тащит за собой ещё две, нарисованные
## той же записью MultiMesh (смещение, поворот, размер, оттенок в координатах крысы).
## В игре их нет — только на экране, чтобы стая выглядела массой.
const FILLERS := [
	[Vector3(-0.36, 0.0, -0.42), 0.35, 0.85, 0.85],
	[Vector3(0.34, 0.0, -0.18), -0.3, 0.8, 1.1],
]

## Где у крысы глаза (в координатах модели) — для светящихся точек.
const RAT_EYES := [Vector3(-0.045, 0.205, 0.4), Vector3(0.045, 0.205, 0.4)]

## Горожане: текстура × цвет экземпляра (одежда чуть разная) и спокойная
## «походка» без скелета: шаг вверх-вниз, перенос веса с боку на бок, поворот
## плеч (ступни стоят, верх качается). У каждого своя фаза (INSTANCE_CUSTOM.x)
## и чуть свой темп. Толкающие повозку налегают вперёд (INSTANCE_CUSTOM.y).
## Те же формулы повторяет Squad._torch_local для огня факела.
const PEOPLE_SHADER := """
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float run_amount = 1.0;
uniform float gait_time = 0.0;
// Немного собственного света, чтобы рисованные текстуры читались в темноте.
uniform float self_light = 0.1;

varying vec3 v_tint;

void vertex() {
	float speed = 1.0 + 0.15 * fract(INSTANCE_CUSTOM.x * 0.37);
	float t = gait_time * 5.2 * speed + INSTANCE_CUSTOM.x;
	float h = VERTEX.y;
	float step = sin(t);
	float tw = run_amount * 0.12 * step * h;
	VERTEX.xz = vec2(VERTEX.x * cos(tw) - VERTEX.z * sin(tw), VERTEX.x * sin(tw) + VERTEX.z * cos(tw));
	NORMAL.xz = vec2(NORMAL.x * cos(tw) - NORMAL.z * sin(tw), NORMAL.x * sin(tw) + NORMAL.z * cos(tw));
	VERTEX.x += run_amount * 0.03 * step * h;
	VERTEX.y += run_amount * 0.025 * abs(cos(t));
	// Толкающие налегают на повозку (к +z в модели — вперёд после поворота).
	VERTEX.z += INSTANCE_CUSTOM.y * 0.3 * h;
	v_tint = COLOR.rgb;
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	ALBEDO = tex * v_tint;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	RIM = 0.55;
	RIM_TINT = 0.75;
	EMISSION = tex * v_tint * self_light;
}
"""

## Ворота двери: камень по текстуре, а проём (створки или решётка) светится
## цветом двери и просвечивает — крыс за воротами видно. tint.a — прозрачность
## проёма, fade — исчезание всего ряда после прохода.
const GATE_SHADER := """
shader_type spatial;
render_mode depth_prepass_alpha, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0, 0.75, 0.3, 0.5);
uniform float bright = 1.0;
uniform float fade = 1.0;
uniform vec2 opening = vec2(0.25, 0.76);

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	float inside = step(abs(v_local.x), opening.x) * step(v_local.y, opening.y);
	vec3 glow = tint.rgb * bright;
	ALBEDO = mix(tex, tex * 0.6 + glow * 0.4, inside);
	EMISSION = glow * inside * (0.15 + 0.35 * tex.r) * bright + tex * 0.12;
	ALPHA = mix(1.0, tint.a * 0.9, inside) * fade;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
"""

## Аура культиста: тёмный фиолетовый круг на земле с медленной пульсацией.
const AURA_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float ring = smoothstep(0.82, 0.95, d) * (1.0 - smoothstep(0.95, 1.0, d));
	float fill = (1.0 - smoothstep(0.2, 1.0, d)) * 0.35;
	float pulse = 0.75 + 0.25 * sin(TIME * 3.0 - d * 6.0);
	ALBEDO = vec3(0.35, 0.1, 0.5) * (ring * 1.4 + fill * 0.4) * pulse;
	ALPHA = clamp(ring * 0.9 + fill, 0.0, 1.0) * pulse;
}
"""

## Крысы. COLOR.rgb — окраска вида, INSTANCE_CUSTOM: x — фаза бега,
## y — сила бега, z — жар (крыса в луче: тлеет и чернеет), w — вспышка.
## Лапы и хвост двигает вершинный шейдер.
const RAT_SHADER := """
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;

varying vec3 v_tint;
varying float v_burn;
varying float v_flash;
varying vec3 v_pos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	// COLOR.a — сдвиг фазы бега у крыс-массовки, чтобы они не шагали в ногу.
	float t = TIME * 15.0 + INSTANCE_CUSTOM.x + COLOR.a * 6.0;
	float run = INSTANCE_CUSTOM.y;
	VERTEX.y += run * 0.03 * abs(sin(t));
	float tail = clamp((-VERTEX.z - 0.2) * 3.0, 0.0, 1.0);
	VERTEX.x += tail * sin(TIME * 9.0 + INSTANCE_CUSTOM.x + VERTEX.z * 6.0) * 0.07;
	float leg = clamp((0.11 - VERTEX.y) * 12.0, 0.0, 1.0);
	float side = VERTEX.x > -0.06 ? 1.0 : -1.0;
	float front = VERTEX.z > 0.0 ? 1.0 : -1.0;
	VERTEX.z += leg * run * 0.07 * sin(t + side * front * 1.5708);
	v_tint = COLOR.rgb;
	v_burn = INSTANCE_CUSTOM.z;
	v_flash = INSTANCE_CUSTOM.w;
	v_pos = VERTEX;
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	float burn = clamp(v_burn, 0.0, 1.0);
	// Горит: шерсть чернеет и чуть светится снизу огнём (сами языки пламени — отдельно).
	float flicker = 0.75 + 0.25 * sin(TIME * 23.0 + v_pos.x * 31.0 + v_pos.z * 17.0);
	float low = 1.0 - smoothstep(0.05, 0.4, v_pos.y);
	ALBEDO = tex * v_tint * (1.0 - 0.6 * burn);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	RIM = 0.35;
	RIM_TINT = 0.4;
	EMISSION = vec3(1.0, 0.33, 0.07) * burn * flicker * (0.12 + 0.35 * low) + vec3(1.0, 0.3, 0.12) * v_flash * 1.4;
}
"""

## Глаза: светятся сквозь туман — издалека в темноте видно только их.
const EYE_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_back;

void vertex() {
	float t = TIME * 15.0 + INSTANCE_CUSTOM.x + COLOR.a * 6.0;
	VERTEX.y += INSTANCE_CUSTOM.y * 0.03 * abs(sin(t));
}

void fragment() {
	ALBEDO = COLOR.rgb * 2.6;
}
"""

## Языки пламени на горящих крысах: плоская картинка, всегда повёрнутая
## к камере и стоящая вертикально. INSTANCE_CUSTOM.x — зерно, y — сила огня.
const FLAME_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

varying float v_seed;
varying float v_power;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = normalize(cross(right, vec3(0.0, 1.0, 0.0)));
	float sc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sc, 0.0), vec4(0.0, sc, 0.0, 0.0), vec4(fwd * sc, 0.0), MODEL_MATRIX[3]);
	v_seed = INSTANCE_CUSTOM.x;
	v_power = INSTANCE_CUSTOM.y;
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0;
	float t = TIME * 2.6 + v_seed;
	float n = noise(vec2(x * 2.2 + v_seed, y * 3.0 - t * 2.4));
	float n2 = noise(vec2(x * 5.0 - v_seed, y * 6.0 - t * 3.7));
	float width = (1.0 - y) * (0.55 + 0.45 * n) * 0.95;
	float body = 1.0 - smoothstep(width * 0.55, width, abs(x + (n2 - 0.5) * 0.25 * y));
	float top = 1.0 - smoothstep(0.35, 0.95, y + (n - 0.5) * 0.5);
	float shape = body * top * smoothstep(0.0, 0.08, y);
	float core = smoothstep(0.45, 1.0, shape) * (1.0 - y);
	vec3 col = mix(vec3(0.95, 0.2, 0.03), vec3(1.0, 0.82, 0.38), core);
	ALBEDO = col * shape * v_power * 1.6;
}
"""

## Тёмная «шерстяная подложка» под крысами: мягкие пятна сливаются в массу,
## между крысами не просвечивают камни.
const CARPET_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p * vec2(1.0, 0.7));
	float fur = 0.75 + 0.25 * hash(floor(UV * 24.0));
	ALBEDO = vec3(0.035, 0.03, 0.032) * fur;
	ALPHA = (1.0 - smoothstep(0.35, 1.0, d)) * 0.8;
}
"""

## Повозка: текстура, тёплый отсвет снизу от фонаря.
const CART_SHADER := """
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	ALBEDO = tex;
	// Горящее стекло фонаря (светлые тёплые места текстуры) светится само,
	// а вся повозка чуть подсвечена — она главная на экране.
	float glass = smoothstep(0.62, 0.85, tex.r) * smoothstep(0.45, 0.65, tex.g) * (1.0 - smoothstep(0.45, 0.7, tex.b));
	EMISSION = tex * 0.12 + vec3(1.0, 0.62, 0.25) * glass * 2.2;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	RIM = 0.4;
	RIM_TINT = 0.8;
}
"""

static var _cache := {}


## Сетка и текстура модели: {"mesh": Mesh, "texture": Texture2D}.
static func load_model(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var root: Node = (load(path) as PackedScene).instantiate()
	var result := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		result["mesh"] = mi.mesh
		var mat := mi.get_active_material(0)
		if mat is BaseMaterial3D:
			result["texture"] = (mat as BaseMaterial3D).albedo_texture
		break
	root.free()
	_cache[path] = result
	return result


static func shader_material(code: String, texture: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = Toon.code(code)
	mat.shader = shader
	if texture != null:
		mat.set_shader_parameter("albedo_tex", texture)
	return mat


## Копия сетки модели со своим материалом (для MultiMesh материал задаётся у сетки).
## В копию добавляется белый цвет вершин: шейдеры красят модель цветом экземпляра,
## а он умножается на цвет вершин.
static func mesh_with(path: String, code: String) -> Mesh:
	var model := load_model(path)
	var src: Mesh = model["mesh"]
	var arrays := src.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_COLOR] == null:
		var colors := PackedColorArray()
		colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		colors.fill(Color.WHITE)
		arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, shader_material(code, model.get("texture")))
	return mesh


## Настоящая крыса не рисуется здесь — только две крысы-массовки вокруг неё
## одной сеткой. Фаза бега каждой — в альфе цвета вершин.
static func rat_fillers_mesh(path := RAT_SMALL) -> ArrayMesh:
	var model := load_model(path)
	var src: Mesh = model["mesh"]
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var copy := 0
	for f in FILLERS:
		var xf := Transform3D(Basis.from_euler(Vector3(0.0, f[1], 0.0)).scaled(Vector3.ONE * f[2]), f[0])
		var shade: float = f[3]
		for i in indices:
			st.set_color(Color(shade, shade, shade, 0.3 + 0.35 * copy))
			st.set_normal(xf.basis * normals[i])
			st.set_uv(uvs[i])
			st.add_vertex(xf * verts[i])
		copy += 1
	var mesh := st.commit()
	mesh.surface_set_material(0, shader_material(RAT_SHADER, model.get("texture")))
	return mesh


## Две светящиеся точки глаз крысы. fillers — глаза крыс-массовки вместо настоящей.
static func rat_eyes_mesh(fillers := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sphere := SphereMesh.new()
	sphere.radius = 0.036
	sphere.height = 0.072
	sphere.radial_segments = 6
	sphere.rings = 3
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if fillers:
		var copy := 0
		for f in FILLERS:
			var xf := Transform3D(Basis.from_euler(Vector3(0.0, f[1], 0.0)).scaled(Vector3.ONE * f[2]), f[0])
			st.set_color(Color(1, 1, 1, 0.3 + 0.35 * copy))
			for eye: Vector3 in RAT_EYES:
				for i in indices:
					st.add_vertex(xf * (verts[i] * 0.8 + eye))
			copy += 1
	else:
		st.set_color(Color.WHITE)
		for eye: Vector3 in RAT_EYES:
			for i in indices:
				st.add_vertex(verts[i] + eye)
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = EYE_SHADER
	mesh.surface_set_material(0, mat)
	return mesh
