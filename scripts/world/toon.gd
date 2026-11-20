class_name Toon
extends RefCounted
## Мультяшный вид всей игры.
##
## Свет ступеньками: вместо плавного перехода от света к тени у каждой
## поверхности две-три ровные заливки (как в мультфильме). Это делает функция
## light(), которую Toon.code() дописывает в каждый освещаемый шейдер, а у
## обычных материалов Godot — режим DIFFUSE_TOON.
##
## Чёрный контур: один прямоугольник на весь экран читает глубину кадра и
## рисует линию там, где предмет резко стоит перед тем, что за ним. Линия
## тоньше и бледнее вдали, чтобы толпа крыс не слипалась в чёрное месиво.
##
## Глубину кадра мобильный рендер отдаёт только без MSAA, поэтому сглаживание
## в проекте — FXAA (anti_aliasing/quality/screen_space_aa).

const LINE := Color("120f14")

const LIGHT := """
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.02, 0.06, ndl) * 0.62 + smoothstep(0.42, 0.5, ndl) * 0.38;
	DIFFUSE_LIGHT += band * ATTENUATION * LIGHT_COLOR / PI;
}
"""

const OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 line_color : source_color = vec3(0.07, 0.06, 0.08);
uniform float fade_from = 16.0;
uniform float fade_to = 42.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	// Толщина линии — около 3 точек на экране телефона, 1 точка в маленьком окне.
	vec2 px = vec2(max(1.0, VIEWPORT_SIZE.x / 360.0)) / VIEWPORT_SIZE;
	float c = texture(depth_tex, SCREEN_UV).r;
	if (c <= 0.0) {
		discard;
	}
	float l = texture(depth_tex, SCREEN_UV - vec2(px.x, 0.0)).r;
	float r = texture(depth_tex, SCREEN_UV + vec2(px.x, 0.0)).r;
	float u = texture(depth_tex, SCREEN_UV - vec2(0.0, px.y)).r;
	float b = texture(depth_tex, SCREEN_UV + vec2(0.0, px.y)).r;
	// Глубина в буфере обратная (ближе — больше), а на ровной плоскости она
	// меняется по экрану линейно: сумма соседей там ровно 4c. Если рядом
	// что-то заметно дальше, сумма меньше — значит, мы на краю ближнего предмета.
	float jump = (4.0 * c - l - r - u - b) / c;
	float edge = smoothstep(0.012, 0.035, jump);
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, c, 1.0);
	float dist = -view.z / view.w;
	ALBEDO = line_color;
	ALPHA = edge * (1.0 - smoothstep(fade_from, fade_to, dist)) * 0.92;
}
"""

static var _shaded_cache := {}


## Код шейдера со ступенчатым светом (неосвещаемые шейдеры не трогаются).
static func code(src: String) -> String:
	if src.contains("unshaded") or src.contains("void light("):
		return src
	return src + LIGHT


## Обычный материал Godot переводится на ступенчатый свет.
static func material(mat: BaseMaterial3D) -> void:
	if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.roughness = 0.12
	mat.metallic = 0.0


## Все материалы загруженной модели (герой, культист) — на ступенчатый свет.
static func scene(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D:
				if not _shaded_cache.has(mat):
					var copy := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					material(copy)
					_shaded_cache[mat] = copy
				mi.set_surface_override_material(s, _shaded_cache[mat])


## Контур на весь экран: прямоугольник при камере, который никогда не отсекается.
static func add_outline(camera: Camera3D) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = OUTLINE_SHADER
	mat.shader = shader
	mat.set_shader_parameter("line_color", LINE)
	# Раньше всех прозрачных: огонь, луч и вспышки рисуются поверх линий.
	mat.render_priority = Material.RENDER_PRIORITY_MIN
	quad.material = mat
	var node := MeshInstance3D.new()
	node.name = "Outline"
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-100000, -100000, -100000), Vector3(200000, 200000, 200000))
	camera.add_child(node)
	return node
