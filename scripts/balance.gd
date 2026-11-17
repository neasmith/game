class_name Balance
extends Resource
## Все числа баланса в одном месте. У каждого режима свой файл:
## data/balance.tres — «три полосы», data/balance_road.tres — «одна полоса».
## Файлы можно открыть в Godot и менять числа в инспекторе. Бот
## (tools/balance_bot.gd) умеет их подменять.
##
## «Волна» — главный счётчик сложности. Волна длится wave_length секунд,
## в конце каждой — передышка, каждая boss_every-я волна кончается боссом.

@export_group("Отряд")
@export var start_count := 10
## Каждый боец стреляет раз в столько секунд.
@export var fire_interval := 0.4
@export var base_damage := 1.0
@export var bullet_speed := 42.0
## Сколько жизни врага «стоит» один боец. Дошедший враг забирает
## столько бойцов, сколько раз это число помещается в его остаток жизни.
@export var soldier_value := 5.0
## Во сколько раз за волну растёт «цена» бойца. Меньше роста жизни врагов,
## поэтому прорвавшиеся враги со временем опаснее.
@export var soldier_value_growth := 1.25
## Самая большая половина ширины толпы, м. Шире толпа не расходится,
## а вытягивается назад.
@export var crowd_half_width := 1.45
## Сколько бойцов рисуется. Если отряд больше, каждый стоит за нескольких.
@export var crowd_visible := 180
## Расстояние между бойцами у маленькой толпы и у самой большой (теснее), м.
@export var crowd_spacing := 0.165
@export var crowd_spacing_dense := 0.122
## Разброс пуль без улучшений, м/с вбок (на широкой дороге отряд бьёт веером).
@export var base_spread := 0.0

@export_group("Волны")
@export var wave_length := 20.0
## Последние секунды волны — передышка: враги не появляются.
@export var calm_length := 2.5
@export var boss_every := 3

@export_group("Враги")
@export var enemy_hp := 6.0
## Во сколько раз за волну растёт жизнь врагов.
@export var enemy_hp_growth := 1.62
@export var enemy_speed := 6.5
## На сколько за волну растёт скорость врагов (0.05 = +5%) и её предел.
@export var enemy_speed_growth := 0.05
@export var enemy_speed_max := 2.0
## Пауза между группами в первой волне.
@export var group_interval := 1.1
@export var group_interval_min := 0.55
## На сколько пауза короче с каждой волной.
@export var group_interval_step := 0.05
## Врагов в группе в первой волне.
@export var group_size := 1
## Сколько врагов в группе прибавляется за волну и предел размера группы.
@export var group_size_growth := 0.5
@export var group_size_max := 9
## Во сколько раз больше врагов в группе (на широкой дороге их нужно больше).
@export var group_scale := 1.0
## Жизнь босса в жизнях обычного врага той же волны (минимум).
@export var boss_hp := 70.0
## Жизнь босса не меньше, чем отряд выбивает за столько секунд непрерывной
## стрельбы. Так босс остаётся испытанием и для большого отряда.
@export var boss_dps_seconds := 5.0

@export_group("Панели роста (три полосы)")
## Максимум панели в первой волне.
@export var gate_max := 4.0
## Во сколько раз за волну растёт максимум. Меньше роста врагов.
@export var gate_growth := 1.25
## Цена панели: сколько жизней обычного врага этой волны надо выбить
## из панели, чтобы поднять её от начального минуса до максимума.
## Панель стоит огня, а не попаданий, поэтому большой отряд не качает её даром.
@export var gate_cost := 8.0
## И не меньше, чем отряд выбивает за столько секунд непрерывной стрельбы.
## Так панель стоит времени и большому отряду: забрать всё подряд не выйдет.
@export var gate_seconds := 1.0

@export_group("Ящики и улучшения")
## Жизнь ящика в жизнях обычного врага этой волны.
@export var crate_cost := 10.0
## И не меньше, чем отряд выбивает за столько секунд непрерывной стрельбы.
@export var crate_seconds := 3.0
## Во сколько раз ящик дорожает за каждое уже взятое улучшение.
@export var crate_cost_growth := 1.25
## +20% скорострельности за уровень.
@export var fire_rate_step := 0.2
@export var fire_rate_max_level := 5
## Урон умножается на это число за уровень.
@export var damage_step := 1.25
@export var damage_max_level := 6
## Боковая скорость пуль на уровень разброса, м/с.
@export var spread_per_level := 0.9
@export var spread_max_level := 3
## «Подмога»: бойцов в доле от максимума панели роста. Выпадает и тогда,
## когда все улучшения уже на максимуме.
@export var reinforce_share := 0.4
@export var reinforce_weight := 1.0

@export_group("Двери (одна полоса)")
## Пауза между рядами дверей.
@export var door_interval := 6.0
## Число на двери «+N» в первой волне и его рост за волну.
@export var door_add := 8.0
@export var door_add_growth := 1.25
## Цена двери: сколько секунд огня всего отряда нужно, чтобы расширить
## хорошую дверь до предела, и не меньше door_cost жизней врага этой волны.
@export var door_seconds := 1.5
@export var door_cost := 10.0
## Самая узкая и самая широкая доля дороги у одной двери.
@export var door_min_share := 0.1
@export var door_max_share := 0.8
## Доля случайных рядов с умножением (кроме награды за босса) и с улучшением оружия.
@export var door_mul_chance := 0.05
@export var door_upgrade_chance := 0.3
## Доля рядов из трёх дверей (остальные — из двух).
@export var door_three_chance := 0.45
## Предел прибавки у двери «×2» в числах «+N» этой волны.
@export var door_mul_cap := 4.0

@export_group("Темп")
## Скорость, с которой мир едет на отряд, м/с. Она же — скорость счёта дистанции.
@export var world_speed := 6.0
## На сколько за волну растёт скорость мира и её предел.
@export var world_speed_growth := 0.03
@export var world_speed_max := 1.5
## Пауза между событиями на боковых полосах.
@export var side_event_interval := 3.2

@export_group("Монеты")
## Монет за каждые 10 м и за каждого босса.
@export var coins_per_10m := 1.0
@export var coins_per_boss := 15.0


func enemy_hp_at(level: int) -> float:
	return enemy_hp * pow(enemy_hp_growth, level)


func soldier_value_at(level: int) -> float:
	return soldier_value * pow(soldier_value_growth, level)


func gate_max_at(level: int) -> float:
	return gate_max * pow(gate_growth, level)


## Сколько урона надо вложить в панель, чтобы поднять её от минуса до максимума.
func gate_cost_at(level: int, squad_dps: float) -> float:
	return maxf(gate_cost * enemy_hp_at(level), gate_seconds * squad_dps)


func crate_hp_at(level: int, upgrades_owned: int, squad_dps: float) -> float:
	var base := maxf(crate_cost * enemy_hp_at(level), crate_seconds * squad_dps)
	return base * pow(crate_cost_growth, upgrades_owned)


func door_add_at(level: int) -> float:
	return door_add * pow(door_add_growth, level)


## Сколько урона надо вложить в хорошую дверь, чтобы расширить её до предела.
func door_cost_at(level: int, squad_dps: float) -> float:
	return maxf(door_cost * enemy_hp_at(level), door_seconds * squad_dps)


func enemy_speed_at(level: int) -> float:
	return enemy_speed * minf(1.0 + enemy_speed_growth * level, enemy_speed_max)


func world_speed_at(level: int) -> float:
	return world_speed * minf(1.0 + world_speed_growth * level, world_speed_max)


func group_interval_at(level: int) -> float:
	return maxf(group_interval_min, group_interval - group_interval_step * level)
