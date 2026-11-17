class_name Lanes
extends Node3D
## Боковые полосы.
##   Слева — панели роста: начинаются с минуса, попадания поднимают число до
##   максимума панели. Срабатывают, если отряд стоит в левой полосе, когда панель доезжает.
##   Справа — ящики с улучшениями: что внутри, видно заранее. Разбитый ящик
##   оставляет жетон, его надо забрать, стоя в правой полосе.

enum Reward { FIRE_RATE, DAMAGE, SPREAD, BOMB, REINFORCE }

const REWARD_NAMES := ["СКОРОСТЬ", "УРОН", "РАЗБРОС", "БОМБА", "ПОДМОГА"]
const REWARD_COLORS := [
	Color(1.0, 0.78, 0.1),
	Color(1.0, 0.4, 0.26),
	Color(0.2, 0.8, 0.9),
	Color(0.58, 0.45, 1.0),
	Color(0.35, 0.6, 1.0),
]
const REWARD_ICONS := [
	"res://assets/icons/fire_rate.svg",
	"res://assets/icons/damage.svg",
	"res://assets/icons/spread.svg",
	"res://assets/icons/bomb.svg",
	"res://assets/icons/squad.svg",
]

const GATE_WIDTH := 1.62
const GATE_HEIGHT := 1.5
const GATE_DEPTH := 0.22
const CRATE_DEPTH := 0.5


class Gate:
	var node: Node3D
	var panel: MeshInstance3D
	var material: StandardMaterial3D
	var label: Label3D
	var max_label: Label3D
	var value := 0.0
	var top := 0.0
	## На сколько растёт число за единицу урона.
	var per_damage := 0.0
	var shown := -999999
	var full := false
	var pulse := 0.0


class Crate:
	var node: Node3D
	var body: Node3D
	var label: Label3D
	var icon: Sprite3D
	var name_label: Label3D
	var ring: MeshInstance3D
	var hp := 0.0
	var max_hp := 0.0
	var reward := 0
	var broken := false
	var shake := 0.0
	var shown := -1


var game  # Game
var balance: Balance
var gates: Array = []
var crates: Array = []

var _icons: Array[Texture2D] = []
var _time := 0.0
var _post_mesh: CylinderMesh
var _bar_mesh: BoxMesh
var _panel_mesh: BoxMesh
var _crate_mesh: BoxMesh
var _band_mesh: BoxMesh
var _ring_mesh: TorusMesh


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	for path in REWARD_ICONS:
		_icons.append(load(path))

	_post_mesh = CylinderMesh.new()
	_post_mesh.top_radius = 0.07
	_post_mesh.bottom_radius = 0.08
	_post_mesh.height = 1.95
	_post_mesh.radial_segments = 8
	_post_mesh.material = Style.material(Color(0.95, 0.95, 0.98), 0.35)

	_bar_mesh = BoxMesh.new()
	_bar_mesh.size = Vector3(GATE_WIDTH + 0.22, 0.14, 0.14)
	_bar_mesh.material = _post_mesh.material

	_panel_mesh = BoxMesh.new()
	_panel_mesh.size = Vector3(GATE_WIDTH, GATE_HEIGHT, 0.06)

	_crate_mesh = BoxMesh.new()
	_crate_mesh.size = Vector3(1.4, 1.0, 0.9)
	_crate_mesh.material = Style.material(Color(0.78, 0.55, 0.3), 0.8)

	_band_mesh = BoxMesh.new()
	_band_mesh.size = Vector3(1.44, 0.13, 0.94)
	_band_mesh.material = Style.material(Color(0.5, 0.32, 0.16), 0.8)

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.42
	_ring_mesh.outer_radius = 0.56
	_ring_mesh.rings = 24
	_ring_mesh.ring_segments = 6


func reset() -> void:
	for g in gates:
		g.node.queue_free()
	for c in crates:
		c.node.queue_free()
	gates.clear()
	crates.clear()


# ---------- панели роста ----------

func spawn_gate(level: int, z := Geo.SPAWN_Z) -> void:
	var g := Gate.new()
	g.top = balance.gate_max_at(level)
	g.value = -g.top * game.rng.randf_range(0.3, 0.7)
	g.per_damage = (g.top - g.value) / balance.gate_cost_at(level, game.squad.dps())
	g.node = Node3D.new()
	g.node.position = Vector3(Geo.lane_center(Geo.LANE_LEFT), 0.0, z)
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.mesh = _post_mesh
		post.position = Vector3(side * (GATE_WIDTH * 0.5 + 0.05), 0.975, 0.0)
		g.node.add_child(post)
	var bar := MeshInstance3D.new()
	bar.mesh = _bar_mesh
	bar.position.y = 1.95
	g.node.add_child(bar)

	g.material = StandardMaterial3D.new()
	g.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g.panel = MeshInstance3D.new()
	g.panel.mesh = _panel_mesh
	g.panel.material_override = g.material
	g.panel.position.y = 0.95
	g.panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.node.add_child(g.panel)

	g.label = Style.label3d(220)
	g.label.position = Vector3(0.0, 0.95, 0.1)
	g.node.add_child(g.label)
	g.max_label = Style.label3d(80, Style.GOLD)
	g.max_label.text = "МАКС"
	g.max_label.position = Vector3(0.0, 2.35, 0.0)
	g.node.add_child(g.max_label)

	add_child(g.node)
	gates.append(g)
	_update_gate(g, true)


func _update_gate(g: Gate, force := false) -> void:
	var shown := floori(g.value)
	var full := g.value >= g.top - 0.001
	if shown == g.shown and full == g.full and not force:
		return
	g.shown = shown
	g.full = full
	g.label.text = ("+%d" % shown) if shown > 0 else str(shown)
	g.max_label.visible = full
	var color: Color
	if full:
		color = Color(0.3, 1.0, 0.45, 0.78)
	elif shown > 0:
		color = Color(0.25, 0.85, 0.4, 0.55)
	elif shown < 0:
		color = Color(1.0, 0.25, 0.25, 0.55)
	else:
		color = Color(0.7, 0.7, 0.75, 0.5)
	g.material.albedo_color = color


func _pump(g: Gate, damage: float) -> void:
	if g.full:
		g.pulse = maxf(g.pulse, 0.3)
		return
	g.value = minf(g.value + damage * g.per_damage, g.top)
	g.pulse = 1.0
	_update_gate(g)
	game.on_gate_pumped(clampf((g.value + g.top) / (2.0 * g.top), 0.0, 1.0))


# ---------- ящики ----------

func spawn_crate(level: int, reward: int, z := Geo.SPAWN_Z) -> void:
	var c := Crate.new()
	c.reward = reward
	c.max_hp = balance.crate_hp_at(level, game.squad.upgrade_levels(), game.squad.dps())
	c.hp = c.max_hp
	c.node = Node3D.new()
	c.node.position = Vector3(Geo.lane_center(Geo.LANE_RIGHT), 0.0, z)

	c.body = Node3D.new()
	c.node.add_child(c.body)
	var box := MeshInstance3D.new()
	box.mesh = _crate_mesh
	box.position.y = 0.5
	c.body.add_child(box)
	for y in [0.2, 0.8]:
		var band := MeshInstance3D.new()
		band.mesh = _band_mesh
		band.position.y = y
		c.body.add_child(band)

	c.label = Style.label3d(170)
	c.label.position = Vector3(0.0, 0.55, 0.55)
	c.node.add_child(c.label)

	c.icon = Sprite3D.new()
	c.icon.texture = _icons[reward]
	c.icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	c.icon.pixel_size = 0.0058
	c.icon.no_depth_test = true
	c.icon.render_priority = 8
	c.icon.position.y = 1.6
	c.node.add_child(c.icon)

	c.name_label = Style.label3d(66, REWARD_COLORS[reward])
	c.name_label.text = REWARD_NAMES[reward]
	c.name_label.position.y = 2.15
	c.node.add_child(c.name_label)

	add_child(c.node)
	crates.append(c)
	_update_crate(c)


func _update_crate(c: Crate) -> void:
	var shown := ceili(c.hp)
	if shown != c.shown:
		c.shown = shown
		c.label.text = str(shown)


func _damage_crate(c: Crate, damage: float) -> void:
	c.hp -= damage
	c.shake = 1.0
	if c.hp <= 0.0:
		_break_crate(c)
	else:
		_update_crate(c)
		game.on_crate_hit()


func _break_crate(c: Crate) -> void:
	c.broken = true
	c.body.visible = false
	c.label.visible = false
	c.icon.pixel_size = 0.0075
	c.icon.position.y = 1.0
	c.name_label.position.y = 1.75
	c.ring = MeshInstance3D.new()
	c.ring.mesh = _ring_mesh
	c.ring.material_override = Style.glow_material(REWARD_COLORS[c.reward], 1.6)
	c.ring.position.y = 0.08
	c.node.add_child(c.ring)
	game.on_crate_broken(c.reward, c.node.position)


# ---------- попадания и движение ----------

func hit_test(lane: int, _x: float, old_z: float, new_z: float, damage: float) -> bool:
	if lane == Geo.LANE_LEFT:
		for g in gates:
			var gz: float = g.node.position.z
			if new_z <= gz + GATE_DEPTH and old_z >= gz - GATE_DEPTH:
				_pump(g, damage)
				return true
		return false
	for c in crates:
		if c.broken:
			continue
		var cz: float = c.node.position.z
		if new_z <= cz + CRATE_DEPTH and old_z >= cz - CRATE_DEPTH:
			_damage_crate(c, damage)
			return true
	return false


func process(delta: float, speed: float, squad_x: float) -> void:
	_time += delta
	var lane := Geo.lane_of(squad_x)
	for i in range(gates.size() - 1, -1, -1):
		var g: Gate = gates[i]
		g.node.position.z += speed * delta
		g.pulse = maxf(0.0, g.pulse - delta * 6.0)
		g.panel.scale = Vector3.ONE * (1.0 + 0.07 * g.pulse)
		if g.node.position.z >= 0.0:
			if lane == Geo.LANE_LEFT:
				game.on_gate_taken(g.shown, g.node.position)
			g.node.queue_free()
			gates.remove_at(i)
	for i in range(crates.size() - 1, -1, -1):
		var c: Crate = crates[i]
		c.node.position.z += speed * delta
		var z := c.node.position.z
		if not c.broken:
			c.shake = maxf(0.0, c.shake - delta * 8.0)
			c.body.position.x = sin(_time * 70.0) * 0.06 * c.shake
			if z >= 0.0:
				c.node.queue_free()
				crates.remove_at(i)
			continue
		c.icon.position.y = 1.0 + 0.12 * sin(_time * 4.0 + i)
		c.ring.rotation.y = _time * 2.5
		if z >= -0.4 and lane == Geo.LANE_RIGHT:
			game.on_token_taken(c.reward, c.node.position)
			c.node.queue_free()
			crates.remove_at(i)
		elif z >= 1.2:
			c.node.queue_free()
			crates.remove_at(i)


## Ближайшая к отряду панель или null.
func nearest_gate() -> Gate:
	var best: Gate = null
	for g in gates:
		if best == null or g.node.position.z > best.node.position.z:
			best = g
	return best


## Ближайший ящик или жетон или null.
func nearest_crate() -> Crate:
	var best: Crate = null
	for c in crates:
		if best == null or c.node.position.z > best.node.position.z:
			best = c
	return best
