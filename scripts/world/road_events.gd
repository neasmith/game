class_name RoadEvents
extends Node3D
## События на дороге («одна полоса»). Едут к толпе вместе с дорогой.
##
##   Туша — мелкие крысы сбегаются к ней и лезут горой (вся логика кучи — в
##     Enemies). Гору можно сжечь целиком: стоит лучу задеть кого-то на ней,
##     загорается вся. Не сожгли — ближе RELEASE_Z гора срывается на толпу.
##   Бочка с порохом — луч нагревает её (KEG_HEAT секунд луча), фитиль, взрыв:
##     крысы в радиусе KEG_R сгорают. Под бочкой — оранжевое пятно: так видно,
##     докуда достанет взрыв.
##   Люк — ближе OPEN_Z крышка слетает, и из люка лезет стая. Если заранее
##     посветить на крышку (SEAL_HEAT секунд луча), её приваривает.
##
## Туша, бочка и крышка люка — заглушки, пока нет моделей Матвея (CARCASS_MODEL,
## KEG_MODEL, MANHOLE_MODEL: если файл есть, берётся он).

enum Kind { CARCASS, KEG, MANHOLE }

const RELEASE_Z := -10.0
const KEG_HEAT := 0.45
const KEG_FUSE := 0.35
const KEG_R := 2.6
const KEG_DAMAGE := 2.6
const KEG_BURN := 2.0
const OPEN_Z := -15.0
const SEAL_HEAT := 0.35
const CARCASS_MODEL := "res://assets/models/env_carcass.glb"
const KEG_MODEL := "res://assets/models/env_keg.glb"
const MANHOLE_MODEL := "res://assets/models/env_manhole.glb"
const KEG_RING := Color(1.0, 0.45, 0.12)
const HATCH_RING := Color(0.45, 0.85, 0.5)


class Event:
	var kind := 0
	var node: Node3D
	var body: Node3D
	var ring: MeshInstance3D
	var x := 0.0
	var z := 0.0
	var heat := 0.0
	var fuse := -1.0
	var done := false
	var sealed := false
	var lit := false
	var bait := -1
	var puff := 0.0


var game  # Game
var events: Array = []

var _carcass_mesh: Mesh
var _keg_mesh: Mesh
var _hatch_mesh: Mesh
var _keg_ring: Material
var _hatch_ring: Material
var _ring_mesh: PlaneMesh


func setup(game_ref) -> void:
	game = game_ref
	var scenery: Scenery = game.scenery
	_carcass_mesh = scenery.model_mesh(CARCASS_MODEL) if ResourceLoader.exists(CARCASS_MODEL) else _carcass_placeholder()
	_keg_mesh = scenery.model_mesh(KEG_MODEL) if ResourceLoader.exists(KEG_MODEL) else scenery.prop_mesh("barrels")
	_hatch_mesh = scenery.model_mesh(MANHOLE_MODEL) if ResourceLoader.exists(MANHOLE_MODEL) else _hatch_placeholder()
	_ring_mesh = PlaneMesh.new()
	_ring_mesh.size = Vector2(1.0, 1.0)
	_keg_ring = Style.light_pool_material(KEG_RING, 0.35)
	_hatch_ring = Style.light_pool_material(HATCH_RING, 0.3)


func reset() -> void:
	for e in events:
		e.node.queue_free()
	events.clear()


## Туша: тёмное мясо и светлые рёбра. Под горой крыс её почти не видно.
func _carcass_placeholder() -> Mesh:
	var k := MeshKit.new()
	var meat := Color(0.3, 0.1, 0.09)
	var bone := Color(0.72, 0.66, 0.56)
	k.add(MeshKit.cyl(0.36, 0.42, 1.5, 9), MeshKit.at(Vector3(0, 0.3, 0), Vector3(PI / 2.0, 0, 0), Vector3(1.0, 1.0, 0.7)), meat)
	k.add(MeshKit.ball(0.28, 8, 5), MeshKit.at(Vector3(0, 0.28, 0.85), Vector3.ZERO, Vector3(0.9, 0.8, 1.1)), meat.darkened(0.2))
	for i in 4:
		var z := -0.45 + i * 0.28
		k.add(MeshKit.cyl(0.035, 0.035, 0.7, 5), MeshKit.at(Vector3(0.2, 0.55, z), Vector3(0, 0, 0.6)), bone)
		k.add(MeshKit.cyl(0.035, 0.035, 0.7, 5), MeshKit.at(Vector3(-0.2, 0.55, z), Vector3(0, 0, -0.6)), bone)
	return k.build()


## Чугунная крышка люка с решёткой.
func _hatch_placeholder() -> Mesh:
	var k := MeshKit.new()
	k.add(MeshKit.cyl(0.62, 0.66, 0.05, 14), MeshKit.at(Vector3(0, 0.025, 0)), Style.STONE_DARK)
	k.add(MeshKit.cyl(0.52, 0.54, 0.07, 14), MeshKit.at(Vector3(0, 0.05, 0)), Style.IRON)
	for i in 3:
		k.add(MeshKit.box(Vector3(0.9, 0.04, 0.06)), MeshKit.at(Vector3(0, 0.09, -0.25 + i * 0.25)), Style.IRON.lightened(0.15))
	return k.build()


# ---------- появление ----------

## Туша с горой из count крыс (сразу собранной).
func spawn_carcass(x: float, count: int) -> void:
	var bait: int = game.enemies.add_bait(x, Geo.SPAWN_Z)
	if bait < 0:
		return
	var e := _make(Kind.CARCASS, x, _carcass_mesh, null, 0.0)
	e.body.rotation.y = game.rng.randf_range(-0.6, 0.6)
	e.bait = bait
	game.enemies.fill_bait(bait, count, game.level)


func spawn_keg(x: float) -> void:
	var e := _make(Kind.KEG, x, _keg_mesh, _keg_ring, _keg_r() * 2.0)
	e.body.scale = Vector3.ONE * 0.8
	e.body.rotation.y = game.rng.randf() * TAU


func spawn_manhole(x: float) -> void:
	_make(Kind.MANHOLE, x, _hatch_mesh, _hatch_ring, 2.4)


func _make(kind: int, x: float, mesh: Mesh, ring_mat: Material, ring_size: float) -> Event:
	var e := Event.new()
	e.kind = kind
	e.x = x
	e.z = Geo.SPAWN_Z
	e.node = Node3D.new()
	e.node.position = Vector3(x, 0.0, e.z)
	add_child(e.node)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.node.add_child(body)
	e.body = body
	if ring_mat != null:
		e.ring = MeshInstance3D.new()
		e.ring.mesh = _ring_mesh
		e.ring.material_override = ring_mat
		e.ring.scale = Vector3(ring_size, 1.0, ring_size)
		e.ring.position.y = 0.03
		e.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.node.add_child(e.ring)
	events.append(e)
	return e


## Убрать события дальше z (перед поворотом на развилке).
func clear_ahead(z: float) -> void:
	for i in range(events.size() - 1, -1, -1):
		var e: Event = events[i]
		if e.z < z:
			if e.bait >= 0:
				game.enemies.release_bait(e.bait)
			e.node.queue_free()
			events.remove_at(i)


## Есть ли событие ближе gap метров к точке z (чтобы не ставить два друг на друга).
func near(z: float, gap: float) -> bool:
	for e in events:
		if absf(e.z - z) < gap:
			return true
	return false


# ---------- ход ----------

func process(delta: float, speed: float, beam: Beam, beam_on: bool) -> void:
	for i in range(events.size() - 1, -1, -1):
		var e: Event = events[i]
		e.z += speed * delta
		e.node.position.z = e.z
		match e.kind:
			Kind.CARCASS:
				_carcass(e)
			Kind.KEG:
				_keg(e, delta, beam, beam_on)
			Kind.MANHOLE:
				_manhole(e, delta, beam, beam_on)
		if e.z > 8.0:
			if e.bait >= 0:
				game.enemies.release_bait(e.bait)
			e.node.queue_free()
			events.remove_at(i)


func _carcass(e: Event) -> void:
	if e.bait < 0:
		return
	var enemies: Enemies = game.enemies
	enemies.move_bait(e.bait, e.x, e.z)
	if enemies.bait_fire[e.bait] and not e.lit:
		e.lit = true
		game.on_heap_lit(Vector3(e.x, 0.6, e.z))
	if e.z > RELEASE_Z:
		var live: int = enemies.bait_live[e.bait]
		enemies.release_bait(e.bait)
		e.bait = -1
		if live > 0 and not e.lit:
			game.on_heap_rush(Vector3(e.x, 0.6, e.z))


## Сколько жара луча попало на точку за кадр (0, если луч мимо).
func _beam_on(beam: Beam, beam_on: bool, x: float, z: float, r: float, delta: float) -> float:
	if not beam_on or not beam.covers(x, z, r):
		return 0.0
	return beam.heat * game.flash_heat() * delta


func _keg(e: Event, delta: float, beam: Beam, beam_on: bool) -> void:
	if e.done:
		return
	var need: float = game.squad.heat() * KEG_HEAT
	if e.fuse < 0.0:
		var got := _beam_on(beam, beam_on, e.x, e.z, 0.6, delta)
		if got > 0.0:
			e.heat += got
			if game.rng.randf() < delta * 14.0:
				game.effects.ember(Vector3(e.x, 0.7, e.z), 0.5)
			if e.heat >= need:
				e.fuse = KEG_FUSE
				game.sound.play("ignite", 0.8)
		var warm := clampf(e.heat / maxf(need, 0.001), 0.0, 1.0)
		e.body.scale = Vector3.ONE * 0.8 * (1.0 + 0.05 * warm * sin(Time.get_ticks_msec() * 0.03))
		return
	e.fuse -= delta
	e.body.scale = Vector3.ONE * 0.8 * (1.0 + 0.12 * absf(sin(Time.get_ticks_msec() * 0.05)))
	if e.fuse <= 0.0:
		e.done = true
		e.body.visible = false
		e.ring.visible = false
		game.on_keg_blast(Vector3(e.x, 0.0, e.z), _keg_r(), game.squad.heat() * KEG_DAMAGE, KEG_BURN)


## Радиус взрыва бочки (дар «Powder monkey» — шире).
func _keg_r() -> float:
	return KEG_R * (1.4 if game.keg_bonus else 1.0)


func _manhole(e: Event, delta: float, beam: Beam, beam_on: bool) -> void:
	if e.done:
		return
	if not e.sealed:
		e.heat += _beam_on(beam, beam_on, e.x, e.z, 0.6, delta)
		if e.heat >= game.squad.heat() * SEAL_HEAT:
			e.sealed = true
			e.done = true
			e.ring.visible = false
			e.body.position.y = 0.0
			game.on_manhole_sealed(Vector3(e.x, 0.3, e.z))
			return
	# Чем ближе, тем сильнее крышку трясёт и тем чаще из-под неё валит пар.
	if e.z > OPEN_Z - 14.0:
		var close := clampf(1.0 - (OPEN_Z - e.z) / 14.0, 0.0, 1.0)
		e.body.position.y = 0.03 * close * absf(sin(Time.get_ticks_msec() * 0.04))
		e.puff -= delta
		if e.puff <= 0.0:
			e.puff = lerpf(0.5, 0.15, close)
			game.effects.burst(Vector3(e.x, 0.05, e.z), Color(0.42, 0.5, 0.44), 3, 0.7, 0.16, 1.6, 0.7)
	if e.z >= OPEN_Z:
		e.done = true
		e.ring.visible = false
		e.body.position = Vector3(0.9, 0.0, 0.3)
		e.body.rotation.z = 0.3
		game.on_manhole_open(e.x, e.z)
