class_name Style
extends RefCounted
## Общие цвета, шрифты и материалы. Палитра в одном месте, чтобы всё выглядело
## «сделанным одной рукой».

const SQUAD := Color(0.22, 0.5, 0.98)
const SQUAD_DARK := Color(0.13, 0.27, 0.55)
const SKIN := Color(0.98, 0.8, 0.66)
const GUN := Color(0.17, 0.17, 0.2)
const BULLET := Color(1.0, 0.82, 0.3)

const GOOD := Color(0.35, 0.95, 0.45)
const BAD := Color(1.0, 0.33, 0.3)
const GOLD := Color(1.0, 0.8, 0.2)
const TEXT := Color(1.0, 1.0, 1.0)
const OUTLINE := Color(0.07, 0.05, 0.15)

const GRASS := Color(0.36, 0.62, 0.3)
const ROAD := Color(0.4, 0.41, 0.48)
const LANE_GROW := Color(0.3, 0.52, 0.38)
const LANE_POWER := Color(0.6, 0.46, 0.26)

const FONT_DISPLAY := "res://assets/fonts/RussoOne-Regular.ttf"
const FONT_BODY := "res://assets/fonts/Rubik-Variable.ttf"

static var _display: Font
static var _bodies := {}


static func display_font() -> Font:
	if _display == null:
		_display = load(FONT_DISPLAY)
	return _display


## Rubik — шрифт с переменной толщиной: 400 обычный, 700 жирный.
static func body_font(weight := 600) -> Font:
	if not _bodies.has(weight):
		var variation := FontVariation.new()
		variation.base_font = load(FONT_BODY)
		variation.variation_opentype = {"wght": weight}
		_bodies[weight] = variation
	return _bodies[weight]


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
	label.render_priority = 10
	label.outline_render_priority = 9
	label.pixel_size = 0.0045
	return label


static func material(color: Color, roughness := 0.65) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


## Материал для MultiMesh с цветом на каждый экземпляр.
static func instance_color_material(roughness := 0.5) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = roughness
	return mat


static func glow_material(color: Color, energy := 2.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
