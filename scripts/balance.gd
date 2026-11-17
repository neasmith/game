class_name Balance
extends Resource
## Все числа баланса в одном месте. Файл data/balance.tres можно открыть в Godot
## и менять числа в инспекторе. Бот (tools/balance_bot.gd) умеет их подменять.
##
## «Волна» — главный счётчик сложности. Волна длится wave_length секунд,
## в конце каждой — передышка, каждая boss_every-я волна кончается боссом.

@export_group("Отряд")
@export var start_count := 10
## Каждый боец стреляет раз в столько секунд.
@export var fire_interval := 0.4
@export var base_damage := 1.0
@export var bullet_speed := 42.0
## Сколько жизни слизня «стоит» один боец. Дошедший слизень забирает
## столько бойцов, сколько раз это число помещается в его остаток жизни.
@export var soldier_value := 5.0
## Во сколько раз за волну растёт «цена» бойца. Меньше роста жизни слизней,
## поэтому прорвавшиеся слизни со временем опаснее.
@export var soldier_value_growth := 1.25

@export_group("Волны")
@export var wave_length := 20.0
## Последние секунды волны — передышка: слизни не появляются.
@export var calm_length := 2.5
@export var boss_every := 3

@export_group("Слизни")
@export var enemy_hp := 5.0
## Во сколько раз за волну растёт жизнь слизней.
@export var enemy_hp_growth := 1.5
@export var enemy_speed := 6.5
## На сколько за волну растёт скорость слизней (0.03 = +3%).
@export var enemy_speed_growth := 0.03
@export var enemy_speed_max := 1.6
## Пауза между группами в первой волне.
@export var group_interval := 1.1
@export var group_interval_min := 0.6
## На сколько пауза короче с каждой волной.
@export var group_interval_step := 0.05
## Слизней в группе в первой волне.
@export var group_size := 1
## Сколько слизней в группе прибавляется за волну и предел размера группы.
@export var group_size_growth := 0.5
@export var group_size_max := 9
## Жизнь босса в жизнях обычного слизня той же волны (минимум).
@export var boss_hp := 70.0
## Жизнь босса не меньше, чем отряд выбивает за столько секунд непрерывной
## стрельбы. Так босс остаётся испытанием и для большого отряда.
@export var boss_dps_seconds := 5.0

@export_group("Панели роста (слева)")
## Максимум панели в первой волне.
@export var gate_max := 4.0
## Во сколько раз за волну растёт максимум. Меньше роста слизней.
@export var gate_growth := 1.25
## Цена панели: сколько жизней обычного слизня этой волны надо выбить
## из панели, чтобы поднять её от начального минуса до максимума.
## Панель стоит огня, а не попаданий, поэтому большой отряд не качает её даром.
@export var gate_cost := 8.0
## И не меньше, чем отряд выбивает за столько секунд непрерывной стрельбы.
## Так панель стоит времени и большому отряду: забрать всё подряд не выйдет.
@export var gate_seconds := 1.0

@export_group("Ящики улучшений (справа)")
## Жизнь ящика в жизнях обычного слизня этой волны.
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
## Вес бомбы при выборе награды (у улучшений 2–3). Не чаще одной бомбы за волну.
@export var bomb_weight := 0.8
## Урон бомбы каждому слизню, в жизнях обычного слизня той же волны.
@export var bomb_damage := 3.0
## «Подмога»: бойцов в доле от максимума панели роста. Выпадает и тогда,
## когда все улучшения уже на максимуме.
@export var reinforce_share := 0.4
@export var reinforce_weight := 1.0

@export_group("Темп")
## Скорость, с которой мир едет на отряд, м/с. Она же — скорость счёта дистанции.
@export var world_speed := 6.0
## Пауза между событиями на боковых полосах.
@export var side_event_interval := 3.2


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


func enemy_speed_at(level: int) -> float:
	return enemy_speed * minf(1.0 + enemy_speed_growth * level, enemy_speed_max)


func group_interval_at(level: int) -> float:
	return maxf(group_interval_min, group_interval - group_interval_step * level)
