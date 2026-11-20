class_name Style
extends RefCounted
## Общие цвета, шрифты и материалы. Палитра «Последнего огня» в одном месте:
## тёплый свет — наши, холодная тьма — мир и крысы.

# ---------- палитра из UI-кита ----------
const NIGHT := Color("1a2b48")
const BLACK := Color("120f14")
const TEAL := Color("2d818e")
const ASH := Color("69717d")
const ORANGE := Color("eb6113")
const GOLD := Color("fda819")
const CANDLE := Color("ffdc71")
const RUST := Color("a23b29")
const PARCHMENT := Color("e9c98f")

# ---------- смысловые цвета ----------
## Хорошее — тёплое (свеча), плохое — ржаво-красное, но светлее, чтобы читалось на тёмном.
const GOOD := Color("ffd45c")
const BAD := Color("ff5236")
const TEXT := Color("f7ead0")
const OUTLINE := Color("120f14")
const MUTED := Color("9aa3b0")
const COLD := Color("6fd3dc")

# ---------- мир ----------
const FLAME := Color("ffb341")
const FLAME_CORE := Color("ffe9a6")
const LIGHT_WARM := Color(1.0, 0.72, 0.48)
const STONE := Color(0.4, 0.4, 0.44)
const STONE_DARK := Color(0.25, 0.25, 0.29)
const WOOD := Color(0.33, 0.22, 0.15)
const WOOD_DARK := Color(0.2, 0.14, 0.11)
const IRON := Color(0.17, 0.17, 0.2)
const ROOF := Color(0.24, 0.19, 0.22)
const WINDOW := Color(1.0, 0.68, 0.32)
const SKIN := Color(0.93, 0.74, 0.58)
const RAT := Color(0.2, 0.19, 0.23)
const RAT_PINK := Color(0.66, 0.4, 0.43)
const RAT_EYE := Color(1.0, 0.86, 0.3)
const BULLET := Color(1.0, 0.72, 0.28)

## Заголовки — Grenze Gotisch (готический, но читаемый), текст — Alegreya Sans.
## Временно, до рисованного интерфейса.
const FONT_DISPLAY := "res://assets/fonts/GrenzeGotisch-Bold.ttf"
const FONT_BODY := "res://assets/fonts/AlegreyaSans-Medium.ttf"
const FONT_BODY_BOLD := "res://assets/fonts/AlegreyaSans-ExtraBold.ttf"

static var _display: Font
static var _bodies := {}


static func display_font() -> Font:
	if _display == null:
		_display = load(FONT_DISPLAY)
	return _display


## Текст: обычный (до 600) или жирный (от 700).
static func body_font(weight := 600) -> Font:
	var path := FONT_BODY_BOLD if weight >= 700 else FONT_BODY
	if not _bodies.has(path):
		_bodies[path] = load(path)
	return _bodies[path]


## Надпись в 3D, всегда повёрнутая к камере и видная поверх всего.
static func label3d(size_px: int, color := TEXT) -> Label3D:
	var label := Label3D.new()
	label.font = display_font()
	label.font_size = size_px
	label.outline_size = maxi(10, size_px / 5)
	label.outline_modulate = OUTLINE
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.render_priority = 10
	label.outline_render_priority = 9
	label.pixel_size = 0.0045
	return label


static func material(color: Color, roughness := 0.65) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	Toon.material(mat)
	return mat


## Материал для MultiMesh с цветом на каждый экземпляр.
static func instance_color_material(roughness := 0.5) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = roughness
	Toon.material(mat)
	return mat


static func glow_material(color: Color, energy := 2.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Светящееся сквозь туман (глаза крыс, огоньки вдали).
static func beacon_material(color: Color, energy := 2.5) -> StandardMaterial3D:
	var mat := glow_material(color, energy)
	mat.disable_fog = true
	return mat


## Мягкое пятно света на земле: прозрачный квадрат, который прибавляет цвет.
static func light_pool_material(color: Color, strength := 0.6) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _light_pool_shader()
	mat.set_shader_parameter("tint", Vector3(color.r, color.g, color.b))
	mat.set_shader_parameter("strength", strength)
	return mat


static var _pool_shader: Shader
static var _glass_shader: Shader


## Витраж: полупрозрачное стекло с тёмной свинцовой решёткой ромбами.
## Решётка считается в мировых координатах, поэтому не растягивается, когда
## дверь расширяется.
static func glass_material(color: Color) -> ShaderMaterial:
	if _glass_shader == null:
		_glass_shader = Shader.new()
		_glass_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.75, 0.3, 0.5);
uniform float bright = 1.0;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = vec2(wpos.x + wpos.y, wpos.x - wpos.y) * 2.4;
	vec2 f = fract(p);
	vec2 id = floor(p);
	float line = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float lead = 1.0 - smoothstep(0.03, 0.08, line);
	float h = fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 col = tint.rgb * (0.82 + 0.36 * h) * bright;
	ALBEDO = mix(col, vec3(0.06, 0.05, 0.06), lead * 0.85);
	ALPHA = clamp(mix(tint.a, 0.9, lead * 0.8), 0.0, 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _glass_shader
	mat.set_shader_parameter("tint", color)
	return mat


static func _light_pool_shader() -> Shader:
	if _pool_shader == null:
		_pool_shader = Shader.new()
		_pool_shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec3 tint = vec3(1.0, 0.6, 0.3);
uniform float strength = 0.6;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = pow(clamp(1.0 - d, 0.0, 1.0), 1.8);
	float fade = 1.0 - smoothstep(18.0, 55.0, length(VERTEX));
	ALBEDO = tint * a * strength * fade * COLOR.a;
}
"""
	return _pool_shader
