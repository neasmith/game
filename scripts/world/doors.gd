class_name Doors
extends Node3D
## Ряды дверей в режиме «одна полоса».
##
## Ряд — 2 или 3 двери поперёк всей дороги, без зазоров. Каждая дверь действует
## на ту часть толпы, которая через неё прошла:
##   Срабатывает дверь, через которую проехала повозка, — для всей толпы:
##   +N — приводит N новых людей;
##   ×2 — удваивает толпу (только в первой локации: дальше толпа большая,
##        и ×2 с пределом превращался в мелкую прибавку);
##   -N — забирает N людей;
##   ÷2 — делит толпу пополам, но потеря не больше предела на двери;
##   улучшение луча (ЖАР, ШИРИНА, ДАЛЬНОСТЬ) — сначала заперта, её надо
##        прожечь, как ящик.
##
## Луч фонаря проходит двери насквозь и всегда работает в пользу игрока:
## освещённая хорошая дверь расширяется (за счёт плохих) и растит своё число
## (до door_grow), освещённая плохая сужается и слабеет (до door_weaken).
## Цена освещения — время луча, который в это время не жжёт крыс.
##
## Выглядят как каменные ворота (модели Матвея): хорошие — с деревянными
## створками, плохие — с решёткой. Проём светится цветом двери и просвечивает.

## ROUTE — ворота развилки: на них район и особенность этапа; луч их не меняет.
enum Kind { ADD, MUL, SUB, DIV, HEAT, WIDTH, REACH, ROUTE }

const HEIGHT := 2.2
const DEPTH := 0.3
const NAMES := ["", "", "", "", "HEAT", "WIDTH", "REACH", ""]
const GOOD_COLOR := Color(1.0, 0.74, 0.3)
const BAD_COLOR := Color(0.86, 0.2, 0.13)


class Door:
	var kind := 0
	## Число на двери сейчас и в начале.
	var value := 0
	var value0 := 0
	## Предел у ×2 и ÷2: «×2, но не больше +cap», «÷2, но не больше −cap».
	var cap := 0
	var cap0 := 0
	## Сколько света дверь уже набрала: от 0 до 1.
	var charge := 0.0
	## Дверь-улучшение заперта, пока замок не прожжён.
	var locked := false
	var lock_hp := 0.0
	## Доля ширины дороги: настоящая (для игры) и показанная (догоняет плавно).
	var share := 0.5
	var shown_share := 0.5
	## Ворота двери (имя осталось от витража).
	var panel: MeshInstance3D
	var material: ShaderMaterial
	var base_color := Color.WHITE
	var alpha := 0.5
	var label: Label3D
	var icon: Sprite3D
	var note: Label3D
	var pulse := 0.0
	## Светит ли на дверь луч (для свечения стекла).
	var lit := 0.0


class Row:
	var node: Node3D
	var doors: Array = []
	var posts: Array = []
	var bar: MeshInstance3D
	## Сколько «урона» луча нужно, чтобы осветить дверь до предела.
	var cost := 1.0
	var crossed := false
	var fade := 1.0
	## Развилка: двое ворот с районами, срабатывает та, через которую проехала повозка.
	var fork := false
	## Ряды, поставленные близко (после босса), проявляются плавно: 0 → 1.
	var shown := 1.0


var game  # Game
var balance: Balance
var rows: Array = []
## Следующий ряд — награда за короля: умножение и прибавка, без плохих дверей.
var reward_next := false

var _gate_meshes: Array[Mesh] = []
var _gate_textures: Array[Texture2D] = []
var _gate_shader: Shader
var _icons: Array[Texture2D] = []


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	for path in Lanes.REWARD_ICONS:
		_icons.append(load(path))
	for path in Models.GATES:
		var model := Models.load_model(path)
		_gate_meshes.append(model["mesh"])
		_gate_textures.append(model.get("texture"))
	_gate_shader = Shader.new()
	_gate_shader.code = Toon.code(Models.GATE_SHADER)


func reset() -> void:
	for row in rows:
		row.node.queue_free()
	rows.clear()
	reward_next = false


static func is_good(kind: int) -> bool:
	return kind != Kind.SUB and kind != Kind.DIV


static func is_upgrade(kind: int) -> bool:
	return kind >= Kind.HEAT and kind <= Kind.REACH


## Какая награда из ящиков соответствует двери-улучшению.
static func reward_of(kind: int) -> int:
	match kind:
		Kind.HEAT:
			return Lanes.Reward.HEAT
		Kind.WIDTH:
			return Lanes.Reward.WIDTH
	return Lanes.Reward.REACH


static func text_of(kind: int, value: int) -> String:
	match kind:
		Kind.ADD:
			return "+%d" % value
		Kind.MUL:
			return "×2"
		Kind.SUB:
			return "-%d" % value
		Kind.DIV:
			return "÷2"
	return NAMES[kind]


# ---------- появление ----------

func spawn_row(level: int, z := Geo.SPAWN_Z) -> void:
	var row := Row.new()
	row.shown = 0.0 if z > Geo.SPAWN_Z + 10.0 else 1.0
	row.node = Node3D.new()
	row.node.position.z = z
	add_child(row.node)
	var heat: float = game.squad.heat()
	row.cost = balance.door_cost_at(level, heat)
	var specs := _compose(level)
	var share := 1.0 / specs.size()
	var add := balance.door_add_at(level)
	for spec in specs:
		var d := _make_door(row, spec[0], spec[1], share)
		if is_upgrade(d.kind):
			d.locked = true
			d.lock_hp = balance.crate_hp_at(level, game.squad.upgrade_levels(), heat)
			_show_lock(d)
		if d.kind == Kind.DIV:
			var k := balance.door_mul_cap * 1.2
			d.cap0 = maxi(4, roundi(add * k))
			d.cap = d.cap0
			d.note = Style.label3d(70, Style.GOOD if d.kind == Kind.MUL else Style.BAD)
			d.note.position.y = 0.45
			row.node.add_child(d.note)
			_update_text(d)
		row.doors.append(d)
	rows.append(row)
	_layout(row)
	if row.shown < 1.0:
		_set_alpha(row, 0.0)


## Развилка: gates — [название района, особенность, цвет, рискованная ли].
func spawn_fork(gates: Array, z: float) -> void:
	var row := Row.new()
	row.fork = true
	row.shown = 0.0
	row.node = Node3D.new()
	row.node.position.z = z
	add_child(row.node)
	for g in gates:
		var d := _make_door(row, Kind.ROUTE, 0, 1.0 / gates.size())
		d.base_color = g[2]
		d.material.set_shader_parameter("tint", Color(d.base_color, 0.5))
		d.label.text = g[0]
		d.label.modulate = g[2]
		d.note = Style.label3d(64, Style.GOLD if g[3] else Style.TEXT)
		d.note.text = g[1]
		d.note.position.y = 0.45
		row.node.add_child(d.note)
		row.doors.append(d)
	rows.append(row)
	_layout(row)
	if row.shown < 1.0:
		_set_alpha(row, 0.0)


func _make_door(row: Row, kind: int, value: int, share: float) -> Door:
	var d := Door.new()
	d.kind = kind
	d.value = value
	d.value0 = value
	d.share = share
	d.shown_share = share
	if is_upgrade(kind):
		d.base_color = Lanes.REWARD_COLORS[reward_of(kind)]
	else:
		d.base_color = GOOD_COLOR if is_good(kind) else BAD_COLOR
	var gate := 0 if is_good(kind) else 1
	d.material = ShaderMaterial.new()
	d.material.shader = _gate_shader
	d.material.set_shader_parameter("albedo_tex", _gate_textures[gate])
	d.material.set_shader_parameter("opening", Models.GATE_OPENING[gate])
	d.material.set_shader_parameter("tint", Color(d.base_color, 0.5))
	d.panel = MeshInstance3D.new()
	d.panel.mesh = _gate_meshes[gate]
	d.panel.material_override = d.material
	d.panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	row.node.add_child(d.panel)
	if is_upgrade(kind):
		d.icon = Sprite3D.new()
		d.icon.texture = _icons[reward_of(kind)]
		d.icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		d.icon.pixel_size = 0.0065
		d.icon.no_depth_test = true
		d.icon.render_priority = 8
		d.icon.position.y = 1.45
		row.node.add_child(d.icon)
		d.label = Style.label3d(80, d.base_color)
		d.label.position.y = 0.65
	elif kind == Kind.ROUTE:
		d.label = Style.label3d(110, d.base_color)
		d.label.position.y = 1.25
	else:
		d.label = Style.label3d(210)
		d.label.position.y = 1.1
	d.label.text = text_of(kind, value)
	row.node.add_child(d.label)
	return d


func _show_lock(d: Door) -> void:
	if d.locked:
		d.label.text = str(ceili(d.lock_hp))
		d.label.modulate = Style.TEXT
		d.label.font_size = 120
		d.alpha = 0.3
		d.material.set_shader_parameter("tint", Color(d.base_color.darkened(0.45), d.alpha))
	else:
		d.label.text = NAMES[d.kind]
		d.label.modulate = d.base_color
		d.label.font_size = 80
		d.alpha = 0.5
		d.material.set_shader_parameter("tint", Color(d.base_color, d.alpha))


func _update_text(d: Door) -> void:
	if d.locked or is_upgrade(d.kind):
		return
	d.label.text = text_of(d.kind, d.value)
	if d.note:
		d.note.text = ("up to +%d" % d.cap) if d.kind == Kind.MUL else ("max -%d" % d.cap)


## Состав ряда. Хорошая дверь есть всегда, плохая — почти всегда.
## Умножение редкое: если ×2 приходит часто, толпа растёт быстрее крыс.
func _compose(level: int) -> Array:
	var rng: RandomNumberGenerator = game.rng
	var base := balance.door_add_at(level)
	# Дар «Bold doors» делает хорошие двери щедрее.
	var add := maxi(3, roundi(base * game.door_bonus * rng.randf_range(0.85, 1.2)))
	var sub := maxi(3, roundi(base * rng.randf_range(0.9, 1.35)))
	var three := level >= 1 and rng.randf() < balance.door_three_chance
	var upgrades := _available_upgrades()
	var roll := rng.randf()
	var specs := []
	if reward_next:
		# Награда за босса: две хорошие двери, большая и поменьше.
		reward_next = false
		specs = [[Kind.ADD, roundi(add * 2.5)], [Kind.ADD, roundi(add * 1.4)]]
	elif level >= 1 and game.bosses == 0 and roll < balance.door_mul_chance:
		specs = [[Kind.MUL, 2], [Kind.DIV, 2] if rng.randf() < 0.5 else [Kind.SUB, sub]]
		if three:
			specs.append([Kind.ADD, add])
	elif roll < balance.door_mul_chance + balance.door_upgrade_chance and not upgrades.is_empty():
		var upgrade: int = upgrades[rng.randi_range(0, upgrades.size() - 1)]
		# Выбор: улучшение луча или люди; иногда — улучшение или потеря.
		if rng.randf() < 0.5:
			specs = [[upgrade, 1], [Kind.ADD, add]]
		else:
			specs = [[upgrade, 1], [Kind.SUB, sub]]
		if three:
			specs.append([Kind.DIV, 2] if rng.randf() < 0.4 else [Kind.SUB, roundi(sub * 0.7)])
	else:
		specs = [[Kind.ADD, add], [Kind.SUB, sub] if rng.randf() < 0.7 else [Kind.DIV, 2]]
		if three:
			specs.append([Kind.ADD, maxi(3, roundi(add * 0.6))] if rng.randf() < 0.5 else [Kind.SUB, roundi(sub * 0.8)])
	for i in range(specs.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = specs[i]
		specs[i] = specs[j]
		specs[j] = tmp
	return specs


func _available_upgrades() -> Array:
	var squad: Squad = game.squad
	var result := []
	if squad.heat_level < balance.heat_max_level:
		result.append(Kind.HEAT)
	if squad.width_level < balance.width_max_level:
		result.append(Kind.WIDTH)
	if squad.reach_level < balance.reach_max_level:
		result.append(Kind.REACH)
	return result


# ---------- ширина дверей ----------

## Границы дверей по x для игры: [левая, правая] подряд для каждой двери.
func row_edges(row: Row) -> PackedFloat32Array:
	var edges := PackedFloat32Array()
	var x := -Geo.ROAD_HALF
	var width := Geo.ROAD_HALF * 2.0
	for d in row.doors:
		edges.append(x)
		x += d.share * width
		edges.append(x)
	return edges


func _layout(row: Row) -> void:
	var x := -Geo.ROAD_HALF
	var width := Geo.ROAD_HALF * 2.0
	for i in row.doors.size():
		var d: Door = row.doors[i]
		var w := d.shown_share * width
		var center := x + w * 0.5
		var pulse := 1.0 + 0.06 * d.pulse
		d.panel.position.x = center
		# Ворота растут целиком, без растяжения: высота растёт вместе с шириной.
		var gate := maxf(w - 0.05, 0.05)
		d.panel.scale = Vector3(gate, gate * pulse, gate)
		d.label.position.x = center
		var fit := clampf(w / 1.7, 0.45, 1.0)
		d.label.scale = Vector3.ONE * fit * pulse
		if d.icon:
			d.icon.position.x = center
			d.icon.scale = Vector3.ONE * fit
		if d.note:
			d.note.position.x = center
			d.note.scale = Vector3.ONE * fit
		x += w


# ---------- свет луча ----------

## Луч светит на двери ближайших рядов: каждая дверь получает свою долю луча.
func apply_beam(beam: Beam, delta: float) -> void:
	for row in rows:
		if row.crossed or row.fork:
			continue
		var z: float = row.node.position.z
		var span := beam.span_at(z)
		if span.x >= span.y:
			continue
		var edges := row_edges(row)
		for i in row.doors.size():
			var share := beam.share_on(z, edges[i * 2], edges[i * 2 + 1])
			if share <= 0.0:
				continue
			_light(row, row.doors[i], beam.heat * delta * share * game.light_bonus)


func _light(row: Row, d: Door, amount: float) -> void:
	d.lit = 1.0
	if d.locked:
		d.lock_hp -= amount
		d.pulse = maxf(d.pulse, 0.5)
		if d.lock_hp <= 0.0:
			d.locked = false
			d.charge = 0.0
			game.on_door_unlocked(d.panel.global_position)
		_show_lock(d)
		game.on_door_hit(true, 0.3)
		return
	var step := amount / maxf(row.cost, 0.001)
	var before := d.charge
	d.charge = minf(1.0, d.charge + step)
	var gained := d.charge - before
	var good := is_good(d.kind)
	# За весь свет дверь доходит от начальной доли до предела.
	var start := 1.0 / row.doors.size()
	if good:
		_transfer(row, d, gained * (balance.door_max_share - start))
	else:
		_transfer_from(row, d, gained * (start - balance.door_min_share))
	match d.kind:
		Kind.ADD:
			d.value = roundi(d.value0 * (1.0 + balance.door_grow * d.charge))
		Kind.MUL:
			d.cap = roundi(d.cap0 * (1.0 + balance.door_grow * d.charge))
		Kind.SUB:
			d.value = maxi(1, roundi(d.value0 * lerpf(1.0, balance.door_weaken, d.charge)))
		Kind.DIV:
			d.cap = maxi(1, roundi(d.cap0 * lerpf(1.0, balance.door_weaken, d.charge)))
	_update_text(d)
	if gained > 0.0:
		d.pulse = maxf(d.pulse, 0.6)
		game.on_door_hit(good, d.charge)


## Хорошая дверь d растёт на amount: сначала за счёт плохих дверей, потом остальных хороших.
func _transfer(row: Row, d: Door, amount: float) -> void:
	amount = minf(amount, balance.door_max_share - d.share)
	if amount <= 0.0:
		return
	for pass_good in [false, true]:
		var donors := []
		var room := 0.0
		for o in row.doors:
			if o != d and is_good(o.kind) == pass_good:
				var spare: float = o.share - balance.door_min_share
				if spare > 0.0:
					donors.append(o)
					room += spare
		if room <= 0.0:
			continue
		var take := minf(amount, room)
		for o in donors:
			o.share -= take * (o.share - balance.door_min_share) / room
		d.share += take
		amount -= take
		if amount <= 0.0:
			return


## Плохая дверь d сужается на amount; доля уходит хорошим дверям.
func _transfer_from(row: Row, d: Door, amount: float) -> void:
	amount = minf(amount, d.share - balance.door_min_share)
	if amount <= 0.0:
		return
	var takers := []
	var room := 0.0
	for o in row.doors:
		if o != d and is_good(o.kind):
			var space: float = balance.door_max_share - o.share
			if space > 0.0:
				takers.append(o)
				room += space
	if room <= 0.0:
		return
	var give := minf(amount, room)
	for o in takers:
		o.share += give * (balance.door_max_share - o.share) / room
	d.share -= give


# ---------- движение ----------

func process(delta: float, speed: float) -> void:
	for i in range(rows.size() - 1, -1, -1):
		var row: Row = rows[i]
		row.node.position.z += speed * delta
		for d in row.doors:
			d.shown_share = move_toward(d.shown_share, d.share, delta * 1.6)
			d.pulse = maxf(0.0, d.pulse - delta * 6.0)
			d.lit = maxf(0.0, d.lit - delta * 5.0)
			if not row.crossed:
				d.material.set_shader_parameter("bright", 1.0 + 0.7 * d.lit + 0.5 * d.charge)
		_layout(row)
		if row.shown < 1.0 and not row.crossed:
			row.shown = minf(1.0, row.shown + delta * 1.5)
			_set_alpha(row, row.shown)
		if not row.crossed and row.node.position.z >= 0.0:
			row.crossed = true
			game.on_doors_crossed(row)
		if row.crossed:
			row.fade = minf(row.fade, row.shown)
			row.fade = maxf(0.0, row.fade - delta * 2.2)
			_set_alpha(row, row.fade)
			if row.fade <= 0.0 or row.node.position.z > 10.0:
				row.node.queue_free()
				rows.remove_at(i)


func _set_alpha(row: Row, a: float) -> void:
	for d in row.doors:
		d.material.set_shader_parameter("fade", a)
		d.label.modulate.a = a
		d.label.outline_modulate.a = a
		if d.icon:
			d.icon.modulate.a = a
		if d.note:
			d.note.modulate.a = a
			d.note.outline_modulate.a = a


## Ближайший ряд, который ещё не прошёл через толпу, или null.
func next_row() -> Row:
	var best: Row = null
	for row in rows:
		if row.crossed:
			continue
		if best == null or row.node.position.z > best.node.position.z:
			best = row
	return best
