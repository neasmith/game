class_name Balance
extends Resource
## Все числа баланса в одном месте. У каждого режима свой файл:
## data/balance.tres — «три полосы», data/balance_road.tres — «одна полоса».
## Файлы можно открыть в Godot и менять числа в инспекторе. Бот
## (tools/balance_bot.gd) умеет их подменять.
##
## «Волна» — главный счётчик сложности. Волна длится wave_length секунд,
## в конце каждой — передышка, каждая boss_every-я волна кончается боссом.
##
## Оружие одно — луч фонаря на повозке. Он жжёт всех крыс, на которых лежит
## (урон в секунду каждой — «жар»). Чем больше людей тянет повозку, тем жарче,
## длиннее и шире луч.

@export_group("Толпа")
@export var start_count := 10
## Сколько жизни крысы «стоит» один человек. Дошедшая крыса забирает
## столько людей, сколько раз это число помещается в её остаток жизни (не меньше одного).
@export var soldier_value := 4.0
## Во сколько раз за волну растёт «цена» человека (после hp_knee — линейно).
@export var soldier_value_growth := 1.22
## Самая большая половина ширины толпы, м. Шире толпа не расходится,
## а вытягивается назад.
@export var crowd_half_width := 1.6
## Сколько людей рисуется. Если толпа больше, каждый стоит за нескольких.
@export var crowd_visible := 180
## Расстояние между людьми у маленькой толпы и у самой большой (теснее), м.
@export var crowd_spacing := 0.17
@export var crowd_spacing_dense := 0.13

@export_group("Луч")
## Жар: урон в секунду каждой крысе в луче при start_count людях.
@export var beam_heat := 6.5
## Жар растёт с толпой как (люди / start_count) ^ beam_heat_exponent.
@export var beam_heat_exponent := 0.5
## Длина луча от переднего края толпы, м, и сколько прибавляет толпа
## (на корень из числа людей сверх начальных).
@export var beam_reach := 13.0
@export var beam_reach_crowd := 0.25
@export var beam_reach_max := 24.0
## Половина ширины луча в дальнем конце, м, прибавка от толпы и предел.
@export var beam_width := 1.6
@export var beam_width_crowd := 0.02
@export var beam_width_max := 3.6
## Улучшения: жар умножается на heat_step за уровень, длина растёт на
## reach_step метров, ширина — на width_step метров.
@export var heat_step := 1.22
@export var heat_max_level := 6
@export var reach_step := 2.2
@export var reach_max_level := 5
@export var width_step := 0.4
## 0 — в этом режиме ширину не улучшают (в «трёх полосах» луч упирается в стенки).
@export var width_max_level := 4

@export_group("Волны")
@export var wave_length := 20.0
## Последние секунды волны — передышка: крысы не появляются.
@export var calm_length := 2.5
@export var boss_every := 3

@export_group("Крысы")
@export var enemy_hp := 0.65
## Во сколько раз за волну растёт жизнь крыс — до волны hp_knee (первая ночь).
@export var enemy_hp_growth := 1.33
## Дальше (вторая ночь и позже) жизнь растёт медленнее — hp_late_growth за
## волну: проигрыш приходит постепенно, от ошибок, а не стеной. Остальную
## сложность дают узоры стай, вторые стаи сразу и проклятия ночей.
@export var hp_knee := 11
@export var hp_late_growth := 1.15
## «Цена» человека после hp_knee растёт медленнее жизни крыс: поздние прорывы
## забирают больше людей.
@export var soldier_late_growth := 1.07
## Числа на дверях после hp_knee растут на эту долю за волну (не во сколько-то
## раз — иначе толпа растёт быстрее крыс).
@export var door_late_growth := 0.04
@export var enemy_speed := 7.0
## На сколько за волну растёт скорость крыс (0.04 = +4%) и её предел.
@export var enemy_speed_growth := 0.045
@export var enemy_speed_max := 2.0
## Пауза между стаями в первой волне, её предел и на сколько она короче с каждой волной.
@export var group_interval := 1.6
@export var group_interval_min := 0.9
@export var group_interval_step := 0.05
## Крыс в стае в первой волне, прибавка за волну и предел.
@export var group_size := 11.0
@export var group_size_growth := 3.6
@export var group_size_max := 84
## Во сколько раз больше крыс в стае (на широкой дороге их нужно больше).
@export var group_scale := 1.0
## Жизнь короля в жизнях обычной крысы той же волны (минимум).
@export var boss_hp := 18.0
## Жизнь короля не меньше, чем луч выжигает за столько секунд.
@export var boss_heat_seconds := 2.8

@export_group("Панели роста (три полосы)")
## Максимум панели в первой волне.
@export var gate_max := 6.0
## Во сколько раз за волну растёт максимум.
@export var gate_growth := 1.1
## Цена панели: сколько жизней обычной крысы этой волны надо выжечь
## из панели, чтобы поднять её от начального минуса до максимума.
@export var gate_cost := 4.4
## И не меньше, чем луч выжигает за столько секунд.
@export var gate_seconds := 0.6

@export_group("Ящики и улучшения")
## Жизнь ящика в жизнях обычной крысы этой волны.
@export var crate_cost := 6.6
## И не меньше, чем луч выжигает за столько секунд.
@export var crate_seconds := 1.0
## Во сколько раз ящик дорожает за каждое уже взятое улучшение.
@export var crate_cost_growth := 1.2
## «Подмога»: людей в доле от максимума панели роста. Выпадает и тогда,
## когда все улучшения уже на максимуме.
@export var reinforce_share := 0.5
@export var reinforce_weight := 1.0

@export_group("Двери (одна полоса)")
## Пауза между рядами дверей.
@export var door_interval := 12.0
## Число на двери «+N» в первой волне и его рост за волну.
@export var door_add := 8.0
@export var door_add_growth := 1.06
## Свет на хорошей двери растит её число: полностью освещённая дверь
## даёт в (1 + door_grow) раз больше. Плохая слабеет до door_weaken от начального.
@export var door_grow := 0.6
@export var door_weaken := 0.3
## Цена двери: сколько секунд полного луча нужно, чтобы осветить её до предела,
## и не меньше door_cost жизней крысы этой волны.
@export var door_seconds := 2.2
@export var door_cost := 17.6
## Самая узкая и самая широкая доля дороги у одной двери.
@export var door_min_share := 0.12
@export var door_max_share := 0.78
## Доля рядов с умножением (кроме награды за короля) и с улучшением луча.
@export var door_mul_chance := 0.12
@export var door_upgrade_chance := 0.19
## Доля рядов из трёх дверей (остальные — из двух).
@export var door_three_chance := 0.5
## Предел прибавки у двери «×2» в числах «+N» этой волны (растёт от света вдвое).
@export var door_mul_cap := 2.0

@export_group("Темп")
## Скорость, с которой мир едет на толпу, м/с. Она же — скорость счёта дистанции.
@export var world_speed := 7.0
## На сколько за волну растёт скорость мира и её предел.
@export var world_speed_growth := 0.035
@export var world_speed_max := 1.7
## Пауза между событиями на боковых полосах.
@export var side_event_interval := 3.6

@export_group("Монеты")
## Свечей за каждые 10 м и за каждого короля.
@export var coins_per_10m := 1.0
@export var coins_per_boss := 15.0


func enemy_hp_at(level: int) -> float:
	return enemy_hp * _curve(enemy_hp_growth, hp_late_growth, level)


## Рост по волнам: до hp_knee — в growth раз за волну, дальше — в late раз.
func _curve(growth: float, late: float, level: int) -> float:
	if level <= hp_knee:
		return pow(growth, level)
	return pow(growth, hp_knee) * pow(late, level - hp_knee)


func soldier_value_at(level: int) -> float:
	return soldier_value * _curve(soldier_value_growth, soldier_late_growth, level)


func gate_max_at(level: int) -> float:
	return gate_max * pow(gate_growth, level)


## Сколько «урона» надо вложить в панель, чтобы поднять её от минуса до максимума.
func gate_cost_at(level: int, heat: float) -> float:
	return maxf(gate_cost * enemy_hp_at(level), gate_seconds * heat)


func crate_hp_at(level: int, upgrades_owned: int, heat: float) -> float:
	var base := maxf(crate_cost * enemy_hp_at(level), crate_seconds * heat)
	return base * pow(crate_cost_growth, upgrades_owned)


func door_add_at(level: int) -> float:
	if level <= hp_knee:
		return door_add * pow(door_add_growth, level)
	return door_add * pow(door_add_growth, hp_knee) * (1.0 + door_late_growth * (level - hp_knee))


## Сколько «урона» надо вложить в дверь, чтобы осветить её до предела.
func door_cost_at(level: int, heat: float) -> float:
	return maxf(door_cost * enemy_hp_at(level), door_seconds * heat)


func enemy_speed_at(level: int) -> float:
	return enemy_speed * minf(1.0 + enemy_speed_growth * level, enemy_speed_max)


func world_speed_at(level: int) -> float:
	return world_speed * minf(1.0 + world_speed_growth * level, world_speed_max)


func group_interval_at(level: int) -> float:
	return maxf(group_interval_min, group_interval - group_interval_step * level)


func group_size_at(level: int) -> int:
	return maxi(1, roundi(minf(group_size + group_size_growth * level, group_size_max) * group_scale))
