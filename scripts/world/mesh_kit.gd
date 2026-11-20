class_name MeshKit
extends RefCounted
## Сборщик моделей из простых фигур (цилиндры, шары, коробки) в одну модель
## с цветами вершин. Так сделаны горожане, крысы, дома, фонари и двери:
## одна модель — один вызов отрисовки, а MultiMesh рисует сотни копий.
##
## В UV хранятся служебные метки, текстуры не нужны:
##   UV.x — номер варианта (0 — общая часть; шейдер прячет чужие варианты);
##   UV.y — свечение: 0 — обычная поверхность, GLOW — ровный свет (окна,
##          стекло фонаря), от FLAME до FLAME + 0.5 — пламя (дрожит сильнее к кончику).
## Альфа цвета вершины — «слот окраски»: 1 — свой цвет, COAT и HAT — цвет
## одежды берётся из палитры экземпляра (у горожан).

const GLOW := 0.5
const FLAME := 1.0
const COAT := 0.8
const HAT := 0.6

## Общий шейдер для неподвижных и простых моделей: гранёный вид (нормаль грани),
## цвет вершин, свечение окон и огня.
const SHADER := """
shader_type spatial;
render_mode cull_back;

uniform float glow_energy = 1.9;
uniform float flame_energy = 2.1;
uniform float roughness_value = 0.85;
varying float v_light;

void vertex() {
	v_light = UV.y;
	if (UV.y >= 1.0) {
		float h = UV.y - 1.0;
		float seed = MODEL_MATRIX[3].x * 3.1 + MODEL_MATRIX[3].z * 1.7;
		VERTEX.x += sin(TIME * 19.0 + seed + VERTEX.y * 9.0) * 0.06 * h;
		VERTEX.z += cos(TIME * 15.0 + seed * 1.3) * 0.05 * h;
		VERTEX.y *= 1.0 + 0.12 * h * sin(TIME * 23.0 + seed);
	}
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, NORMAL) < 0.0) { n = -n; }
	NORMAL = n;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness_value;
	if (v_light > 0.4) {
		EMISSION = COLOR.rgb * (v_light >= 1.0 ? flame_energy : glow_energy);
	}
}
"""

static var _material: ShaderMaterial

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()


## Общий материал (один на всю игру, чтобы не плодить шейдеры).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = Toon.code(SHADER)
		_material.shader = shader
	return _material


## Добавляет фигуру. light: 0, GLOW или FLAME (для пламени высота считается сама).
func add(mesh: PrimitiveMesh, xf: Transform3D, color: Color, variant := 0, light := 0.0) -> MeshKit:
	var arrays := mesh.get_mesh_arrays()
	var pv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var pn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var pi: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	var base := _verts.size()
	var y_min := INF
	var y_max := -INF
	if light >= FLAME:
		for v in pv:
			y_min = minf(y_min, v.y)
			y_max = maxf(y_max, v.y)
	for k in pv.size():
		_verts.append(xf * pv[k])
		_normals.append((nb * pn[k]).normalized())
		_colors.append(color)
		var code := light
		if light >= FLAME:
			code = FLAME + 0.5 * clampf(inverse_lerp(y_min, y_max, pv[k].y), 0.0, 1.0)
		_uvs.append(Vector2(variant, code))
	# Зеркальное преобразование выворачивает треугольники — разворачиваем обратно.
	var flip := xf.basis.determinant() < 0.0
	for k in range(0, pi.size(), 3):
		_indices.append(base + pi[k])
		_indices.append(base + pi[k + 2] if flip else base + pi[k + 1])
		_indices.append(base + pi[k + 1] if flip else base + pi[k + 2])
	return self


func build(mat: Material = null) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat if mat != null else material())
	return mesh


func vertex_count() -> int:
	return _verts.size()


# ---------- готовые фигуры ----------

static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func cyl(top: float, bottom: float, height: float, segments := 7) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = segments
	m.rings = 1
	return m


static func ball(radius: float, segments := 8, rings := 4) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = segments
	m.rings = rings
	return m


static func prism(size: Vector3) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = size
	return m


## Преобразование: сдвиг, повороты (в радианах, порядок YXZ) и масштаб.
static func at(pos: Vector3, rot := Vector3.ZERO, scale := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot) * Basis.from_scale(scale), pos)
