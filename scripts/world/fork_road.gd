class_name ForkRoad
extends Node3D
## Настоящая развилка («одна полоса»). Впереди дорога расходится на две ветки
## (после маяка — на три) под углом; где ветки расходятся, стоит указатель
## (на перекрёстке ночи — памятники). Над каждой веткой — название, внизу
## экрана — карточки веток; подсвечена та, с какой стороны едет повозка.
## За DECIDE_Z до развилки выбор фиксируется, и всё, что впереди, плавно
## поворачивается так, что выбранная ветка становится прямой дорогой — это
## и есть поворот. Остальные ветки уходят в сторону и остаются позади.
##
## Пока развилка впереди, обычная дорога, стенки, дома и фонари за ней спрятаны
## (Scenery.set_cut): на их месте ветки со своими стенками и домами (дома —
## из района ветки). Когда развилка уехала за камеру, всё возвращается.

const ANGLE_2 := 0.33
const ANGLE_3 := 0.42
const LENGTH := 70.0
const DECIDE_Z := -7.0
const TURN_TIME := 0.9
const EDGE := Scenery.WALL_LINE
const SIGNPOST := "res://assets/models/env_signpost.glb"
const MONUMENT := "res://assets/models/env_monument.glb"

var game  # Game
var active := false
var decided := false
var choice := 0
var _angles: Array[float] = []
var _districts: Array[int] = []
var _pick := -1
var _turn := 1.0
var _turn_to := 0.0
var _road_mat: Material
var _wall: Mesh
var _houses := {}
var _signpost: Mesh
var _monument: Mesh
var _rng := RandomNumberGenerator.new()


func setup(game_ref) -> void:
	game = game_ref
	var scenery: Scenery = game.scenery
	_road_mat = scenery.branch_road_material()
	_wall = scenery.model_mesh(Scenery.WALL, false)
	_houses["house_1"] = scenery.model_mesh(Scenery.HOUSE_1, false, 1.0)
	_houses["house_2"] = scenery.model_mesh(Scenery.HOUSE_2, false, 1.0)
	for key in Scenery.HOUSES_NEW:
		_houses[key] = scenery.model_mesh(Scenery.HOUSES_NEW[key][0], false, 1.0)
	_signpost = scenery.model_mesh(SIGNPOST, false, 1.0)
	_monument = scenery.model_mesh(MONUMENT, false, 1.0)
	visible = false


func reset() -> void:
	_clear()
	active = false
	decided = false
	game.scenery.set_cut(-100000.0, -100000.0)


func _clear() -> void:
	for child in get_children():
		child.queue_free()
	visible = false


## options: [{district, title, color}], 2 или 3 ветки, слева направо.
## night — перекрёсток после маяка (крупнее, с памятниками).
func start(options: Array, night: bool) -> void:
	_clear()
	_rng.seed = game.rng.randi()
	active = true
	decided = false
	visible = true
	_pick = -1
	_turn = 1.0
	rotation = Vector3.ZERO
	position = Vector3(0.0, 0.0, Geo.SPAWN_Z - 2.0)
	var count := options.size()
	var a := ANGLE_3 if count == 3 else ANGLE_2
	_angles.clear()
	if count == 3:
		_angles.append_array([a, 0.0, -a])
	else:
		_angles.append_array([a, -a])
	_districts.clear()
	for i in count:
		_districts.append(options[i].district)
		_branch(i, options[i])
	for i in count - 1:
		_island(i, night)


## Где ветки i и i+1 расходятся: дальше этого между ними уже земля.
func _cross(i: int) -> float:
	var a1 := _angles[i]
	var a2 := _angles[i + 1]
	return EDGE * (cos(a1) + cos(a2)) / (sin(a1) - sin(a2))


func _branch(i: int, opt: Dictionary) -> void:
	var count := _angles.size()
	var branch := Node3D.new()
	branch.rotation.y = _angles[i]
	add_child(branch)
	var strip := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(Geo.ROAD_HALF * 2.0, LENGTH)
	strip.mesh = plane
	strip.material_override = _road_mat
	strip.position = Vector3(0.0, 0.004 + 0.002 * i, -LENGTH * 0.5)
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	branch.add_child(strip)
	# Стенки вдоль краёв. Между соседними ветками — только там, где они уже разошлись.
	var walls: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var outer := (side < 0.0 and i == 0) or (side > 0.0 and i == count - 1)
		var t := 0.0
		if not outer:
			t = _cross(i if side > 0.0 else i - 1) + 1.0
		while t < LENGTH - 1.0:
			var basis := Basis(Vector3.UP, side * -PI * 0.5).scaled(Vector3(1.0, Scenery.WALL_SQUASH, 1.0))
			walls.append(Transform3D(basis, Vector3(side * EDGE, 0.0, -t - Scenery.WALL_LENGTH * 0.5)))
			t += Scenery.WALL_LENGTH
		# Снаружи крайних веток — дома района этой ветки.
		if outer:
			var kinds: Array = Scenery.DISTRICT_HOUSES[opt.district]
			var z := -2.0
			while z > -LENGTH + 6.0:
				var key: String = kinds[_rng.randi_range(0, kinds.size() - 1)]
				var s := _rng.randf_range(0.9, 1.1)
				_put(branch, _houses[key], Scenery.house_transform(key, side, z, s, _rng.randf_range(0.0, 0.8), _rng.randf_range(-0.06, 0.06)))
				z -= Scenery.house_along(key) * s + _rng.randf_range(0.3, 1.2)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _wall
	mm.instance_count = walls.size()
	for k in walls.size():
		mm.set_instance_transform(k, walls[k])
	var mm_node := MultiMeshInstance3D.new()
	mm_node.multimesh = mm
	mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	branch.add_child(mm_node)
	var label := Style.label3d(170, opt.color)
	label.text = opt.title
	label.position = Vector3(0.0, 3.6, -11.0)
	branch.add_child(label)


## Земля между ветками i и i+1: на её носу — указатель (или памятник на
## перекрёстке ночи), дальше — дома.
func _island(i: int, night: bool) -> void:
	var a1 := _angles[i]
	var a2 := _angles[i + 1]
	var island := Node3D.new()
	island.rotation.y = (a1 + a2) * 0.5
	add_child(island)
	var nose := _cross(i)
	var center := MeshInstance3D.new()
	center.mesh = _monument if night else _signpost
	center.position = Vector3(0.0, 0.0, -(nose + (2.5 if night else 1.2)))
	center.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	island.add_child(center)
	var spread := sin(a1) - sin(a2)
	var t := nose + 6.0 / spread
	var kinds: Array = Scenery.DISTRICT_HOUSES[_districts[i]]
	while t < LENGTH - 4.0:
		var key: String = kinds[_rng.randi_range(0, kinds.size() - 1)]
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.3, 0.3)), Vector3(0.0, 0.0, -t))
		_put(island, _houses[key], xf)
		t += _rng.randf_range(6.0, 9.0)


func _put(parent: Node3D, mesh: Mesh, xf: Transform3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = xf
	parent.add_child(node)


## Какая ветка сейчас выбрана по тому, где повозка.
func _pick_for(x: float) -> int:
	if _angles.size() == 3:
		return 0 if x < -1.2 else (2 if x > 1.2 else 1)
	return 0 if x < 0.0 else 1


func process(delta: float, speed: float) -> void:
	if not active:
		return
	position.z += speed * delta
	if not decided:
		var pick := _pick_for(game.squad.cart_x)
		if pick != _pick:
			_pick = pick
			game.ui.set_fork_pick(pick)
		game.scenery.set_cut(position.z, -100000.0)
		if position.z >= DECIDE_Z:
			decided = true
			choice = _pick
			_turn = 0.0
			_turn_to = -_angles[choice]
			game.on_fork_decided(choice)
		return
	if _turn < 1.0:
		_turn = minf(1.0, _turn + delta / TURN_TIME)
		rotation.y = lerpf(0.0, _turn_to, smoothstep(0.0, 1.0, _turn))
	# Выбранная ветка теперь прямо впереди: обычный город прячется только там, где она.
	game.scenery.set_cut(position.z, position.z - LENGTH)
	if position.z - LENGTH > 16.0:
		reset()
