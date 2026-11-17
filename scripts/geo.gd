class_name Geo
extends RefCounted
## Геометрия дороги. Все системы берут размеры отсюда.
##
## Два режима:
##   «Три полосы» — дорога разделена двумя стенками:
##     левая  (x < -WALL_X) — панели роста отряда;
##     центр  (|x| <= WALL_X) — враги;
##     правая (x > WALL_X)  — ящики с улучшениями.
##   «Одна полоса» — стенок нет, враги и ряды дверей идут по всей ширине.
## Отряд стоит на z = 0, мир едет к нему из глубины (z < 0).

const ROAD_HALF := 3.6
const WALL_X := 1.8
const WALL_HALF := 0.08
## Стенки кончаются здесь. Ближе к отряду полосы открыты, их можно свободно менять.
const WALL_END_Z := -4.0
const SPAWN_Z := -62.0
const BULLET_END_Z := -66.0

const LANE_LEFT := -1
const LANE_CENTER := 0
const LANE_RIGHT := 1

## Есть ли стенки (режим «три полосы»).
static var walls := true
## Половина ширины поля, по которому ходят враги.
static var field_half := WALL_X


static func set_lanes(on: bool) -> void:
	walls = on
	field_half = WALL_X if on else ROAD_HALF - 0.15


static func lane_of(x: float) -> int:
	if not walls:
		return LANE_CENTER
	if x < -WALL_X:
		return LANE_LEFT
	if x > WALL_X:
		return LANE_RIGHT
	return LANE_CENTER


## Середина полосы: -2.7, 0 или 2.7.
static func lane_center(lane: int) -> float:
	return lane * (WALL_X + ROAD_HALF) * 0.5
