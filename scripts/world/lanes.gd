class_name Lanes
extends Node3D
## Боковые полосы.
## Только для режима «три полосы».
##   Слева — панели роста: начинаются с минуса, луч поднимает число до
##   максимума панели. Срабатывают, если центр толпы в левой полосе, когда панель доезжает.
##   Справа — ящики с улучшениями: что внутри, видно заранее. Прожжённый ящик
##   оставляет жетон, его надо забрать, стоя в правой полосе.
## Луч светит только в той полосе, где повозка: пока качаешь панель или жжёшь
## ящик, крысы в середине идут без огня.

enum Reward { REACH, HEAT, WIDTH, REINFORCE }

const REWARD_NAMES := ["REACH", "HEAT", "WIDTH", "PEOPLE"]
const REWARD_COLORS := [
	Color("ff9a2e"),
	Color("ff5a3a"),
	Color("ffd45c"),
	Color("f7ead0"),
]
const REWARD_ICONS := [
	"res://assets/icons/fire_rate.svg",
	"res://assets/icons/damage.svg",
	"res://assets/icons/spread.svg",
	"res://assets/icons/squad.svg",
]

const GATE_WIDTH := 1.62
const GATE_HEIGHT := 1.5
const GATE_DEPTH := 0.22
const CRATE_DEPTH := 0.5


class Gate:
	var node: Node3D
	var panel: MeshInstance3D
	var material: ShaderMaterial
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
var _frame_mesh: ArrayMesh
var _panel_mesh: BoxMesh
var _chest_mesh: ArrayMesh
var _ring_mesh: TorusMesh


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	for path in REWARD_ICONS:
		_icons.append(load(path))

	_frame_mesh = _build_frame()
	_panel_mesh = BoxMesh.new()
	_panel_mesh.size = Vector3(GATE_WIDTH, GATE_HEIGHT, 0.06)
	_chest_mesh = _build_chest()

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.42
	_ring_mesh.outer_radius = 0.56
	_ring_mesh.rings = 24
	_ring_mesh.ring_segments = 6


## Арка-часовенка: каменные столбы со свечами и перекладина с крышей-щипцом.
func _build_frame() -> ArrayMesh:
	var k := MeshKit.new()
	for side: float in [-1.0, 1.0]:
		var x := side * (GATE_WIDTH * 0.5 + 0.1)
		k.add(MeshKit.box(Vector3(0.24, 1.95, 0.26)), MeshKit.at(Vector3(x, 0.975, 0)), Style.STONE)
		k.add(MeshKit.box(Vector3(0.32, 0.1, 0.32)), MeshKit.at(Vector3(x, 0.05, 0)), Style.STONE_DARK)
		k.add(MeshKit.cyl(0.045, 0.05, 0.18, 6), MeshKit.at(Vector3(x, 2.23, 0)), Color(0.92, 0.86, 0.7))
		k.add(MeshKit.cyl(0.0, 0.05, 0.14, 6), MeshKit.at(Vector3(x, 2.39, 0)), Style.FLAME, 0, MeshKit.FLAME)
	k.add(MeshKit.box(Vector3(GATE_WIDTH + 0.56, 0.2, 0.3)), MeshKit.at(Vector3(0, 2.04, 0)), Style.STONE_DARK)
	k.add(MeshKit.prism(Vector3(0.8, 0.42, 0.3)), MeshKit.at(Vector3(0, 2.35, 0)), Style.ROOF)
	return k.build()


## Сундук: тёмное дерево, железные полосы, золотой замок.
func _build_chest() -> ArrayMesh:
	var k := MeshKit.new()
	var wood := Color(0.42, 0.27, 0.16)
	k.add(MeshKit.box(Vector3(1.3, 0.72, 0.86)), MeshKit.at(Vector3(0, 0.36, 0)), wood)
	k.add(MeshKit.cyl(0.43, 0.43, 1.3, 10), MeshKit.at(Vector3(0, 0.72, 0), Vector3(0, 0, PI / 2.0)), wood.darkened(0.1))
	for x: float in [-0.45, 0.45]:
		k.add(MeshKit.box(Vector3(0.1, 0.74, 0.88)), MeshKit.at(Vector3(x, 0.37, 0)), Style.IRON)
		k.add(MeshKit.cyl(0.445, 0.445, 0.1, 10), MeshKit.at(Vector3(x, 0.72, 0), Vector3(0, 0, PI / 2.0)), Style.IRON)
	k.add(MeshKit.box(Vector3(1.34, 0.08, 0.9)), MeshKit.at(Vector3(0, 0.05, 0)), Style.IRON)
	k.add(MeshKit.box(Vector3(0.22, 0.26, 0.05)), MeshKit.at(Vector3(0, 0.66, 0.44)), Style.GOLD)
	k.add(MeshKit.box(Vector3(0.05, 0.09, 0.02)), MeshKit.at(Vector3(0, 0.64, 0.47)), Color(0.08, 0.05, 0.03))
	return k.build()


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
	g.value = -g.top * game.rng.randf_range(0.2, 0.5)
	g.per_damage = (g.top - g.value) / balance.gate_cost_at(level, game.squad.heat())
	g.node = Node3D.new()
	g.node.position = Vector3(Geo.lane_center(Geo.LANE_LEFT), 0.0, z)
	var frame := MeshInstance3D.new()
	frame.mesh = _frame_mesh
	g.node.add_child(frame)

	g.material = Style.glass_material(Color(0.5, 0.5, 0.55, 0.45))
	g.panel = MeshInstance3D.new()
	g.panel.mesh = _panel_mesh
	g.panel.material_override = g.material
	g.panel.position.y = 0.95
	g.panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.node.add_child(g.panel)

	g.label = Style.label3d(220)
	g.label.position = Vector3(0.0, 0.95, 0.1)
	g.node.add_child(g.label)
	g.max_label = Style.label3d(80, Style.CANDLE)
	g.max_label.text = "MAX"
	g.max_label.position = Vector3(0.0, 2.8, 0.0)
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
		color = Color(1.0, 0.82, 0.38, 0.72)
	elif shown > 0:
		color = Color(1.0, 0.7, 0.28, 0.55)
	elif shown < 0:
		color = Color(0.82, 0.2, 0.12, 0.55)
	else:
		color = Color(0.45, 0.5, 0.58, 0.45)
	g.material.set_shader_parameter("tint", color)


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
	c.max_hp = balance.crate_hp_at(level, game.squad.upgrade_levels(), game.squad.heat())
	c.hp = c.max_hp
	c.node = Node3D.new()
	c.node.position = Vector3(Geo.lane_center(Geo.LANE_RIGHT), 0.0, z)

	c.body = Node3D.new()
	c.node.add_child(c.body)
	var box := MeshInstance3D.new()
	box.mesh = _chest_mesh
	c.body.add_child(box)

	c.label = Style.label3d(170)
	c.label.position = Vector3(0.0, 0.6, 0.6)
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
	c.ring.material_override = Style.glow_material(REWARD_COLORS[c.reward], 2.0)
	c.ring.position.y = 0.08
	c.node.add_child(c.ring)
	game.on_crate_broken(c.reward, c.node.position)


# ---------- попадания и движение ----------

## Луч качает панели и жжёт ящики в своей полосе.
func apply_beam(beam: Beam, delta: float) -> void:
	for g in gates:
		var gz: float = g.node.position.z
		var gx: float = g.node.position.x
		var share := beam.share_on(gz, gx - GATE_WIDTH * 0.5, gx + GATE_WIDTH * 0.5)
		if share > 0.0:
			_pump(g, beam.heat * delta * share * game.light_bonus)
	for c in crates:
		if c.broken:
			continue
		var cz: float = c.node.position.z
		var cx: float = c.node.position.x
		var share := beam.share_on(cz, cx - 0.7, cx + 0.7)
		if share > 0.0:
			_damage_crate(c, beam.heat * delta * share * game.light_bonus)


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
