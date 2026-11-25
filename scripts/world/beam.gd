class_name Beam
extends Node3D
## Луч фонаря — единственное оружие толпы.
##
## Луч лежит на дороге перед повозкой: начинается у её переднего края и тянется
## вперёд на reach метров. Это ровный конус: у фонаря NEAR от полной ширины,
## дальше расширяется равномерно до полной половины ширины half_width в конце.
## Все крысы в луче горят одновременно (урон в секунду каждой — heat у толпы,
## к дальнему концу луча слабее).
## Двери, панели и ящики луч проходит насквозь и «заряжает»: чем большая
## доля луча лежит на двери, тем быстрее она светлеет.
##
## В «трёх полосах» стенки низкие, и луч светит через них: встав у стенки,
## можно жечь крыс и одновременно качать панель или жечь ящик — но вполсилы.
##
## Как выглядит: освещённые камни дороги точно по форме луча (что в свете, то
## горит), прожектор, который освещает крыс, людей и двери, и сияющая линза.
## Чем жарче луч, тем он светлее и ярче.

const NEAR := 0.4
const RAMP := 1.0
## Жар в дальнем конце луча (доля от жара у толпы): свет слабеет с расстоянием.
const FAR_HEAT := 0.4
## Слой отрисовки дороги и земли: прожектор их не освещает.
const GROUND_LAYER := 2

## Свет луча на камнях считают сами шейдеры дороги, земли и стенок (так камни
## выглядят освещёнными, а не закрашенными). Размеры луча — в глобальных
## параметрах шейдеров (объявлены в project.godot, [shader_globals]):
##   beam_a = (x оси, z начала, длина, половина ширины)
##   beam_b = (доля ширины у толпы, доля длины до полного раскрытия, левый и правый край полосы)
##   beam_c = (цвет, сила)
const GLSL := """
global uniform vec4 beam_a;
global uniform vec4 beam_b;
global uniform vec4 beam_c;

// Сколько луча падает на точку земли w: 1 внутри, 0 снаружи, мягкий край.
// rim — тонкая светлая кайма по краю, чтобы граница луча читалась.
float beam_mask(vec3 w, out float rim) {
	float d = beam_a.y - w.z;
	float reach = beam_a.z;
	float t = clamp(d / max(beam_b.y * reach, 0.01), 0.0, 1.0);
	float hw = beam_a.w * (beam_b.x + (1.0 - beam_b.x) * t);
	float edge = abs(w.x - beam_a.x) / max(hw, 0.01);
	float side = 1.0 - smoothstep(0.88, 1.03, edge);
	float tip = 1.0 - smoothstep(reach - 2.0, reach + 0.2, d);
	float base = smoothstep(-0.6, 0.3, d);
	float clip = 1.0;
	if (w.z < -4.0) {
		clip = smoothstep(beam_b.z - 0.05, beam_b.z + 0.1, w.x) * (1.0 - smoothstep(beam_b.w - 0.1, beam_b.w + 0.05, w.x));
	}
	float m = side * tip * base * clip;
	rim = smoothstep(0.78, 0.95, edge) * (1.0 - smoothstep(0.95, 1.03, edge)) * tip * base * clip;
	// Ближе к фонарю свет ярче.
	return m * mix(1.0, 0.55, clamp(d / max(reach, 0.01), 0.0, 1.0));
}
"""

## Сияние линзы: круг с мягким краем, видно сквозь туман.
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 color = vec3(1.0, 0.7, 0.35);
uniform float strength = 1.0;

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = pow(clamp(1.0 - d, 0.0, 1.0), 2.2);
	ALBEDO = color * a * strength;
}
"""

var origin_x := 0.0
var start_z := Squad.FRONT_Z
var reach := 15.0
var half_width := 1.6
var heat := 5.0
## Полоса, где стоит повозка, и края, за которые луч не светит (сейчас — нигде).
var lane := Geo.LANE_CENTER
var clip_lo := -100.0
var clip_hi := 100.0
## Уровень жара от 0 до 1 — для цвета и яркости.
## Жар в дальнем конце луча (доля): FAR_HEAT или больше с даром.
var far_heat := FAR_HEAT
var glow := 0.0
## «Вспышка» героя: луч на всю ширину дороги от самой повозки, без ослабления.
var flashing := false
var _near := NEAR

var _time := 0.0
var _lens := Vector3.ZERO
var _glow_mat: ShaderMaterial
var _flare_mat: ShaderMaterial
var _glow: MeshInstance3D
var _flare: MeshInstance3D
var _spot: SpotLight3D
var _shown_reach := 15.0
var _shown_width := 1.6


func setup() -> void:
	_glow_mat = _material(GLOW_SHADER)
	_glow = MeshInstance3D.new()
	var glow_mesh := QuadMesh.new()
	glow_mesh.size = Vector2(1.0, 1.0)
	glow_mesh.material = _glow_mat
	_glow.mesh = glow_mesh
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)

	_flare_mat = _material(GLOW_SHADER)
	_flare = MeshInstance3D.new()
	var flare_mesh := QuadMesh.new()
	flare_mesh.size = Vector2(1.0, 1.0)
	flare_mesh.material = _flare_mat
	_flare.mesh = flare_mesh
	_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flare)

	_spot = SpotLight3D.new()
	_spot.shadow_enabled = false
	# Дорогу и землю луч освещает в их шейдерах; прожектор светит на всё остальное.
	_spot.light_cull_mask = 0xFFFFF & ~GROUND_LAYER
	_spot.spot_attenuation = 0.6
	_spot.spot_angle_attenuation = 1.6
	add_child(_spot)


func _material(code: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = code
	return mat


# ---------- геометрия ----------

## Берёт размеры луча у толпы. Вызывается каждый кадр до урона.
func update_from(squad: Squad) -> void:
	origin_x = squad.cart_x
	start_z = Squad.FRONT_Z
	reach = squad.reach()
	half_width = squad.beam_half_width()
	heat = squad.heat()
	_lens = squad.lens_position()
	# Стенки низкие: луч светит через них на всё, что накрывает. lane — где повозка.
	lane = Geo.lane_of(origin_x)
	clip_lo = -100.0
	clip_hi = 100.0
	var levels := float(squad.heat_level) / maxf(squad.balance.heat_max_level, 1.0)
	glow = clampf(0.25 * log(maxf(heat / squad.balance.beam_heat, 1.0)) / log(2.0) * 0.5 + 0.6 * levels, 0.0, 1.0)


## Включает и выключает «Вспышку» (после update_from, каждый кадр).
func set_flash(amount: float) -> void:
	flashing = amount > 0.0
	_near = 1.0 if flashing else NEAR
	if flashing:
		half_width = Geo.ROAD_HALF + 0.3
		glow = 1.0


func half_width_at(d: float) -> float:
	var t := clampf(d / maxf(RAMP * reach, 0.01), 0.0, 1.0)
	return half_width * (_near + (1.0 - _near) * t)


## Отрезок по x, который луч освещает на глубине z. Пустой, если x > y.
func span_at(z: float) -> Vector2:
	var d := start_z - z
	if d < 0.0 or d > reach:
		return Vector2(1.0, -1.0)
	var hw := half_width_at(d)
	var lo := origin_x - hw
	var hi := origin_x + hw
	if z < Geo.WALL_END_Z:
		lo = maxf(lo, clip_lo)
		hi = minf(hi, clip_hi)
	return Vector2(lo, hi)


## Лежит ли луч на предмете в точке (x, z) с полуразмером r.
func covers(x: float, z: float, r: float) -> bool:
	var d := start_z - z
	if d < -r or d > reach + r:
		return false
	var hw := half_width_at(clampf(d, 0.0, reach))
	if absf(x - origin_x) > hw + r * 0.6:
		return false
	if z < Geo.WALL_END_Z and (x + r * 0.5 < clip_lo or x - r * 0.5 > clip_hi):
		return false
	return true


## Жар на глубине z: у толпы полный, к концу луча слабеет до far_heat
## (дар «Searing reach» делает его полным до конца).
func heat_at(z: float) -> float:
	var d := clampf(start_z - z, 0.0, reach)
	return heat * lerpf(1.0, 1.0 if flashing else far_heat, d / maxf(reach, 0.01))


## Какая доля луча на глубине z падает на отрезок [lo, hi] (для дверей и панелей).
func share_on(z: float, lo: float, hi: float) -> float:
	var span := span_at(z)
	if span.x >= span.y:
		return 0.0
	var overlap := minf(hi, span.y) - maxf(lo, span.x)
	return clampf(overlap / (span.y - span.x), 0.0, 1.0)


# ---------- вид ----------

func render(delta: float, on: bool) -> void:
	_time += delta
	visible = on
	if not on:
		RenderingServer.global_shader_parameter_set("beam_c", Vector4(1.0, 0.5, 0.2, 0.0))
		return
	# Размеры на экране догоняют настоящие плавно.
	_shown_reach = move_toward(_shown_reach, reach, delta * 12.0)
	_shown_width = move_toward(_shown_width, half_width, delta * (14.0 if flashing else 3.0))
	var color := Color(1.0, 0.45, 0.13).lerp(Color(1.0, 0.68, 0.32), glow)
	var c := Vector3(color.r, color.g, color.b)
	var flicker := 1.0 + 0.04 * sin(_time * 17.0) + 0.03 * sin(_time * 31.0 + 0.7)
	RenderingServer.global_shader_parameter_set("beam_a", Vector4(origin_x, start_z, _shown_reach, _shown_width))
	RenderingServer.global_shader_parameter_set("beam_b", Vector4(_near, RAMP, clip_lo, clip_hi))
	RenderingServer.global_shader_parameter_set("beam_c", Vector4(color.r, color.g, color.b, (3.2 + 1.4 * glow) * flicker))

	# Линза смотрит вперёд, вспышка — в камеру.
	var lens_front := _lens + Vector3(0.0, 0.0, -0.05)
	_glow.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.95), lens_front)
	_glow_mat.set_shader_parameter("color", c)
	_glow_mat.set_shader_parameter("strength", (1.0 + 0.5 * glow) * flicker)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var flare_basis := cam.global_transform.basis.scaled(Vector3.ONE * (2.4 + 1.2 * glow))
		_flare.global_transform = Transform3D(flare_basis, lens_front + Vector3(0.0, 0.0, -0.1))
	_flare_mat.set_shader_parameter("color", c)
	_flare_mat.set_shader_parameter("strength", (0.35 + 0.25 * glow) * flicker)

	var target := Vector3(origin_x, 0.0, start_z - _shown_reach * 0.55)
	_spot.global_position = _lens + Vector3(0.0, 0.1, -0.1)
	_spot.look_at(target, Vector3.UP)
	var dist := _spot.global_position.distance_to(target)
	_spot.spot_range = _spot.global_position.distance_to(Vector3(origin_x, 0.0, start_z - _shown_reach)) + 2.0
	_spot.spot_angle = clampf(rad_to_deg(atan2(_shown_width * 1.15, dist)) + 6.0, 10.0, 70.0)
	_spot.light_color = color
	_spot.light_energy = (1.8 + 1.0 * glow) * flicker
