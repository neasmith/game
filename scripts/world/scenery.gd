class_name Scenery
extends Node3D
## Окружение: дорога (три полосы со стенками или одна широкая), бегущие полосы
## и бордюры, деревья, кусты и камни по сторонам.
##
## Движение создаётся двумя приёмами:
##   полосы, бордюры и газон лежат на одном узле, который сдвигается
##   на остаток от деления пройденного пути на PERIOD — бесконечная лента без
##   перерасчёта каждого объекта;
##   деревья разложены по плиткам длиной TILE_LENGTH; плитка, ушедшая за камеру,
##   переезжает в конец очереди и заново засаживается.

const PERIOD := 8.0
const ROAD_FROM := 16.0
const ROAD_TO := -130.0
const TILE_LENGTH := 40.0
const TILE_COUNT := 4

var rng := RandomNumberGenerator.new()
var _scroll := 0.0
var _belt: Node3D
var _tiles: Array[Node3D] = []
## Части дороги для режимов: «три полосы» и «одна полоса».
var _lanes_static: Node3D
var _road_static: Node3D
var _lanes_belt: Node3D
var _road_belt: Node3D


func setup() -> void:
	rng.seed = 7
	_build_static()
	_belt = Node3D.new()
	add_child(_belt)
	_build_belt()
	for i in TILE_COUNT:
		var tile := _make_tile()
		tile.position.z = -i * TILE_LENGTH
		add_child(tile)
		_tiles.append(tile)
		_plant(tile)


func set_lanes(on: bool) -> void:
	_lanes_static.visible = on
	_lanes_belt.visible = on
	_road_static.visible = not on
	_road_belt.visible = not on


func process(delta: float, speed: float) -> void:
	_scroll += speed * delta
	_belt.position.z = fmod(_scroll, PERIOD)
	for tile in _tiles:
		tile.position.z += speed * delta
		if tile.position.z > TILE_LENGTH + 12.0:
			tile.position.z -= TILE_COUNT * TILE_LENGTH
			_plant(tile)


# ---------- неподвижное ----------

func _build_static() -> void:
	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(120.0, 240.0)
	ground_mesh.material = Style.material(Style.GRASS, 0.95)
	ground.mesh = ground_mesh
	ground.position = Vector3(0.0, -0.02, -90.0)
	add_child(ground)

	var length := ROAD_FROM - ROAD_TO
	var center_z := (ROAD_FROM + ROAD_TO) * 0.5
	var side_width := Geo.ROAD_HALF - Geo.WALL_X
	_lanes_static = Node3D.new()
	add_child(_lanes_static)
	_road_static = Node3D.new()
	add_child(_road_static)
	_box(_road_static, Vector3(Geo.ROAD_HALF * 2.0, 0.1, length), Vector3(0.0, -0.05, center_z), Style.ROAD, 0.9)
	_box(_lanes_static, Vector3(Geo.WALL_X * 2.0, 0.1, length), Vector3(0.0, -0.05, center_z), Style.ROAD, 0.9)
	_box(_lanes_static, Vector3(side_width, 0.1, length), Vector3(Geo.lane_center(Geo.LANE_LEFT), -0.05, center_z), Style.LANE_GROW, 0.9)
	_box(_lanes_static, Vector3(side_width, 0.1, length), Vector3(Geo.lane_center(Geo.LANE_RIGHT), -0.05, center_z), Style.LANE_POWER, 0.9)

	# Стенки между полосами и столбики там, где они кончаются.
	var wall_length := Geo.WALL_END_Z - ROAD_TO
	var wall_z := (Geo.WALL_END_Z + ROAD_TO) * 0.5
	var wall_color := Color(0.96, 0.96, 1.0)
	for side in [-1.0, 1.0]:
		_box(_lanes_static, Vector3(Geo.WALL_HALF * 2.0, 0.42, wall_length), Vector3(side * Geo.WALL_X, 0.21, wall_z), wall_color, 0.5)
		var cap := MeshInstance3D.new()
		var cap_mesh := CylinderMesh.new()
		cap_mesh.top_radius = 0.14
		cap_mesh.bottom_radius = 0.16
		cap_mesh.height = 0.55
		cap_mesh.material = Style.material(Color(1.0, 0.45, 0.35), 0.5)
		cap.mesh = cap_mesh
		cap.position = Vector3(side * Geo.WALL_X, 0.275, Geo.WALL_END_Z)
		_lanes_static.add_child(cap)


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, roughness: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = Style.material(color, roughness)
	node.mesh = mesh
	node.position = pos
	parent.add_child(node)
	return node


# ---------- бегущая лента ----------

func _build_belt() -> void:
	var stripes: Array[Transform3D] = []
	var stripe_colors: Array[Color] = []
	var road_stripes: Array[Transform3D] = []
	var road_colors: Array[Color] = []
	var curbs: Array[Transform3D] = []
	var curb_colors: Array[Color] = []
	var lawn: Array[Transform3D] = []
	var side_width := Geo.ROAD_HALF - Geo.WALL_X

	var z := ROAD_FROM
	var index := 0
	while z > ROAD_TO:
		# Поперечные полосы на дороге каждые 4 м.
		if index % 4 == 0:
			stripes.append(Transform3D(Basis.from_scale(Vector3(Geo.WALL_X * 2.0 - 0.3, 1.0, 0.45)), Vector3(0.0, 0.006, z)))
			stripe_colors.append(Style.ROAD.lightened(0.1))
			for lane in [Geo.LANE_LEFT, Geo.LANE_RIGHT]:
				stripes.append(Transform3D(Basis.from_scale(Vector3(side_width - 0.3, 1.0, 0.45)), Vector3(Geo.lane_center(lane), 0.006, z)))
				stripe_colors.append((Style.LANE_GROW if lane == Geo.LANE_LEFT else Style.LANE_POWER).lightened(0.12))
			road_stripes.append(Transform3D(Basis.from_scale(Vector3(Geo.ROAD_HALF * 2.0 - 0.4, 1.0, 0.45)), Vector3(0.0, 0.006, z)))
			road_colors.append(Style.ROAD.lightened(0.1))
		# На широкой дороге — пунктир вдоль краёв.
		if index % 2 == 0:
			for side in [-1.0, 1.0]:
				road_stripes.append(Transform3D(Basis.from_scale(Vector3(0.12, 1.0, 0.9)), Vector3(side * (Geo.ROAD_HALF - 0.35), 0.007, z)))
				road_colors.append(Style.ROAD.lightened(0.22))
		# Бордюры: красный — белый через метр.
		for side in [-1.0, 1.0]:
			curbs.append(Transform3D(Basis.from_scale(Vector3(0.3, 0.12, 0.98)), Vector3(side * (Geo.ROAD_HALF + 0.15), 0.06, z - 0.5)))
			curb_colors.append(Color(0.92, 0.3, 0.3) if index % 2 == 0 else Color(0.97, 0.97, 0.97))
		# Газон полосами по 4 м.
		if index % 8 == 0:
			for side in [-1.0, 1.0]:
				lawn.append(Transform3D(Basis.from_scale(Vector3(40.0, 1.0, 4.0)), Vector3(side * (Geo.ROAD_HALF + 0.3 + 20.0), 0.0, z - 2.0)))
		z -= 1.0
		index += 1

	_lanes_belt = _multimesh_node(_flat_box(), stripes, stripe_colors)
	_belt.add_child(_lanes_belt)
	_road_belt = _multimesh_node(_flat_box(), road_stripes, road_colors)
	_belt.add_child(_road_belt)
	var curb_mesh := BoxMesh.new()
	curb_mesh.material = Style.instance_color_material(0.6)
	_belt.add_child(_multimesh_node(curb_mesh, curbs, curb_colors))
	var lawn_colors: Array[Color] = []
	for i in lawn.size():
		lawn_colors.append(Style.GRASS.darkened(0.07))
	_belt.add_child(_multimesh_node(_flat_box(), lawn, lawn_colors))


func _flat_box() -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 0.004, 1.0)
	mesh.material = Style.instance_color_material(0.95)
	return mesh


func _multimesh_node(mesh: Mesh, transforms: Array[Transform3D], colors: Array[Color]) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
		multimesh.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# ---------- деревья, кусты, камни ----------

const TREES_PER_SIDE := 7
const ROCKS_PER_SIDE := 3
const BUSHES_PER_SIDE := 5


func _make_tile() -> Node3D:
	var tile := Node3D.new()
	var count_trees := TREES_PER_SIDE * 2

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.1
	trunk.bottom_radius = 0.15
	trunk.height = 1.0
	trunk.radial_segments = 6
	trunk.material = Style.material(Color(0.5, 0.33, 0.2), 0.9)
	tile.add_child(_empty_multimesh("trunks", trunk, count_trees, false))

	var round_crown := SphereMesh.new()
	round_crown.radial_segments = 10
	round_crown.rings = 6
	round_crown.material = Style.instance_color_material(0.85)
	tile.add_child(_empty_multimesh("crowns", round_crown, count_trees, true))

	var rock := SphereMesh.new()
	rock.radial_segments = 6
	rock.rings = 3
	rock.material = Style.instance_color_material(0.9)
	tile.add_child(_empty_multimesh("rocks", rock, ROCKS_PER_SIDE * 2, true))

	var bush := SphereMesh.new()
	bush.radial_segments = 8
	bush.rings = 4
	bush.material = Style.instance_color_material(0.9)
	tile.add_child(_empty_multimesh("bushes", bush, BUSHES_PER_SIDE * 2, true))
	return tile


func _empty_multimesh(node_name: String, mesh: Mesh, count: int, colors: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = colors
	multimesh.mesh = mesh
	multimesh.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	return node


func _side_x(side: float, near: float, far: float) -> float:
	return side * (Geo.ROAD_HALF + rng.randf_range(near, far))


func _plant(tile: Node3D) -> void:
	var trunks: MultiMesh = tile.get_node("trunks").multimesh
	var crowns: MultiMesh = tile.get_node("crowns").multimesh
	var rocks: MultiMesh = tile.get_node("rocks").multimesh
	var bushes: MultiMesh = tile.get_node("bushes").multimesh
	var i := 0
	for side in [-1.0, 1.0]:
		for t in TREES_PER_SIDE:
			var x := _side_x(side, 1.4, 12.0)
			var z := -rng.randf_range(0.0, TILE_LENGTH)
			var height := rng.randf_range(0.8, 1.4)
			trunks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, height, 1.0)), Vector3(x, height * 0.5, z)))
			var radius := rng.randf_range(0.8, 1.3)
			var stretch := rng.randf_range(1.0, 1.5)
			crowns.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(radius, radius * stretch, radius)), Vector3(x, height + radius * stretch * 0.75, z)))
			crowns.set_instance_color(i, Color.from_hsv(rng.randf_range(0.25, 0.36), rng.randf_range(0.45, 0.65), rng.randf_range(0.48, 0.7)))
			i += 1
	i = 0
	for side in [-1.0, 1.0]:
		for r in ROCKS_PER_SIDE:
			var size := rng.randf_range(0.25, 0.6)
			rocks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size * 1.3, size * 0.7, size)), Vector3(_side_x(side, 0.8, 8.0), size * 0.2, -rng.randf_range(0.0, TILE_LENGTH))))
			var grey := rng.randf_range(0.55, 0.72)
			rocks.set_instance_color(i, Color(grey, grey, grey + 0.04))
			i += 1
	i = 0
	for side in [-1.0, 1.0]:
		for b in BUSHES_PER_SIDE:
			var size := rng.randf_range(0.3, 0.55)
			bushes.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size * 1.2, size, size * 1.2)), Vector3(_side_x(side, 0.7, 6.0), size * 0.5, -rng.randf_range(0.0, TILE_LENGTH))))
			bushes.set_instance_color(i, Color.from_hsv(rng.randf_range(0.27, 0.34), 0.55, rng.randf_range(0.5, 0.62)))
			i += 1
