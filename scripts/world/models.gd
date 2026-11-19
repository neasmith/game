class_name Models
extends RefCounted
## Модели из GLB (сделаны в Tripo по концепт-артам, упрощены для телефона):
## повозка с фонарём, горожанка, старик и крыса.
##
## Все модели одного размера (самая длинная сторона ≈ 1) и смотрят на +z.
## Для толп и стай из GLB берётся только сетка и текстура, а рисует их
## MultiMesh со своими шейдерами (движение и свечение считает видеокарта).

const CART := "res://assets/models/cart.glb"
const WOMAN := "res://assets/models/townswoman.glb"
const OLDMAN := "res://assets/models/oldman.glb"
## Горожанин из Meshy со скелетом. Анимации ходьбы и бега запечены в текстуру
## (tools/models/vat.py): в игре костей нет, позу каждого кадра берёт шейдер.
const TOWNSMAN := "res://assets/models/townsman.glb"
const TOWNSMAN_VAT := "res://assets/models/townsman_vat.res"
const RAT := "res://assets/models/rat.glb"
## Лёгкая крыса (300 треугольников) для массовки в стаях.
const RAT_SMALL := "res://assets/models/rat_small.glb"

## Крысы-массовка: каждая настоящая крыса тащит за собой ещё две, нарисованные
## той же записью MultiMesh (смещение, поворот, размер, оттенок в координатах крысы).
## В игре их нет — только на экране, чтобы стая выглядела массой.
const FILLERS := [
	[Vector3(-0.36, 0.0, -0.42), 0.35, 0.85, 0.85],
	[Vector3(0.34, 0.0, -0.18), -0.3, 0.8, 1.1],
]

## Где у крысы глаза (в координатах модели) — для светящихся точек.
const RAT_EYES := [Vector3(-0.036, 0.248, 0.398), Vector3(-0.111, 0.247, 0.397)]

## Горожане: текстура × цвет экземпляра (одежда чуть разная), покачивание
## при ходьбе и наклон вперёд у тех, кто тянет повозку (INSTANCE_CUSTOM.y).
## Тёплая подсветка контура — от фонаря.
const PEOPLE_SHADER := """
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float run_amount = 1.0;
// Немного собственного света, чтобы рисованные текстуры читались в темноте.
uniform float self_light = 0.2;

varying vec3 v_tint;

void vertex() {
	float t = TIME * 10.0 + INSTANCE_CUSTOM.x;
	float h = VERTEX.y;
	VERTEX.y += run_amount * 0.035 * abs(sin(t));
	VERTEX.x += run_amount * 0.025 * sin(t * 0.5) * h;
	// Тянущие повозку наклоняются вперёд (к -z после поворота модели — к +z в модели).
	VERTEX.z += INSTANCE_CUSTOM.y * 0.22 * h;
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

## Горожане с настоящей анимацией. Текстура анимации: столбец — вершина
## (её номер в UV2.x), строки — кадры: сначала положения всех клипов
## (ходьба, бег), потом нормали. cycle — сколько шагов пройдено (общий для всех),
## INSTANCE_CUSTOM.x — своя фаза человека, чтобы толпа не шагала в ногу.
## run_mix: 0 — ходьба, 1 — бег.
const PEOPLE_VAT_SHADER := """
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D vat_tex : filter_nearest, repeat_disable;
uniform float vat_width = 1.0;
uniform float vat_frames = 24.0;
uniform float vat_clips = 2.0;
uniform float cycle = 0.0;
uniform float run_mix = 1.0;
uniform float self_light = 0.2;

varying vec3 v_tint;

void sample_clip(int col, float clip, float ph, out vec3 p, out vec3 n) {
	float f = fract(ph) * vat_frames;
	float f0 = floor(f);
	float t = f - f0;
	float f1 = mod(f0 + 1.0, vat_frames);
	int r0 = int(clip * vat_frames + f0);
	int r1 = int(clip * vat_frames + f1);
	int nrm = int(vat_clips * vat_frames);
	p = mix(texelFetch(vat_tex, ivec2(col, r0), 0).xyz, texelFetch(vat_tex, ivec2(col, r1), 0).xyz, t);
	n = mix(texelFetch(vat_tex, ivec2(col, r0 + nrm), 0).xyz, texelFetch(vat_tex, ivec2(col, r1 + nrm), 0).xyz, t);
}

void vertex() {
	int col = int(UV2.x * vat_width);
	float ph = cycle + INSTANCE_CUSTOM.x * 0.15915;
	vec3 pw; vec3 nw; vec3 pr; vec3 nr;
	sample_clip(col, 0.0, ph, pw, nw);
	sample_clip(col, 1.0, ph, pr, nr);
	VERTEX = mix(pw, pr, run_mix);
	NORMAL = normalize(mix(nw, nr, run_mix));
	// Тянущие повозку наклоняются вперёд сильнее остальных.
	VERTEX.z += INSTANCE_CUSTOM.y * 0.12 * VERTEX.y;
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
	ALBEDO = texture(albedo_tex, UV).rgb;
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
	shader.code = code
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


## Сетка горожанина с запечённой анимацией. Рамка видимости шире позы
## первого кадра: на бегу руки и ноги выходят за неё.
static func vat_mesh(path: String, vat_path: String) -> Mesh:
	var mesh := mesh_with(path, PEOPLE_VAT_SHADER) as ArrayMesh
	var vat := load(vat_path) as Texture2D
	var mat := mesh.surface_get_material(0) as ShaderMaterial
	mat.set_shader_parameter("vat_tex", vat)
	mat.set_shader_parameter("vat_width", float(vat.get_width()))
	mat.set_shader_parameter("vat_frames", float(vat.get_meta("frames", 24)))
	mat.set_shader_parameter("vat_clips", float(vat.get_meta("clips", 2)))
	mesh.custom_aabb = AABB(Vector3(-0.5, -0.05, -0.6), Vector3(1.0, 1.2, 1.2))
	return mesh


## Настоящая крыса не рисуется здесь — только две крысы-массовки вокруг неё
## одной сеткой. Фаза бега каждой — в альфе цвета вершин.
static func rat_fillers_mesh() -> ArrayMesh:
	var model := load_model(RAT_SMALL)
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
	sphere.radius = 0.042
	sphere.height = 0.084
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
