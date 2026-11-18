class_name Meta
extends RefCounted
## Прогрессия между забегами: свечи за забег и постоянные улучшения в лавке.
## (В коде валюта по-прежнему зовётся coins.)
##
## Честное правило: следующий уровень любого улучшения стоит примерно 1–3 забега.
## Цены растут плавно, без стены и без «двух валют»; всё можно купить игрой.

const ITEMS := [
	{"id": "squad", "name": "Толпа", "icon": "squad", "max": 10, "price": 40, "growth": 1.38},
	{"id": "fire", "name": "Скорострельность", "icon": "fire_rate", "max": 10, "price": 50, "growth": 1.38},
	{"id": "damage", "name": "Урон", "icon": "damage", "max": 10, "price": 50, "growth": 1.38},
	{"id": "income", "name": "Доход", "icon": "coin", "max": 10, "price": 60, "growth": 1.38},
]


static func item(item_id: String) -> Dictionary:
	for it in ITEMS:
		if it.id == item_id:
			return it
	return {}


## Цена следующего уровня (уровень level → level + 1), кратна пяти.
static func price(item_id: String, level: int) -> int:
	var it := item(item_id)
	return int(round(it.price * pow(it.growth, level) / 5.0)) * 5


static func squad_bonus(level: int) -> int:
	return 2 * level


static func fire_mult(level: int) -> float:
	return 1.0 + 0.06 * level


static func damage_mult(level: int) -> float:
	return 1.0 + 0.08 * level


static func income_mult(level: int) -> float:
	return 1.0 + 0.1 * level


## Что даёт улучшение на этом уровне — для магазина.
static func describe(item_id: String, level: int) -> String:
	match item_id:
		"squad":
			return "+%d человек в начале" % squad_bonus(level)
		"fire":
			return "+%d%% скорострельности" % roundi((fire_mult(level) - 1.0) * 100.0)
		"damage":
			return "+%d%% урона" % roundi((damage_mult(level) - 1.0) * 100.0)
		"income":
			return "+%d%% свечей" % roundi((income_mult(level) - 1.0) * 100.0)
	return ""


## Свечи за забег: за дистанцию и за королей, с учётом «Дохода».
static func coins_for(balance: Balance, distance: float, bosses: int, income_level: int) -> int:
	var base := distance / 10.0 * balance.coins_per_10m + bosses * balance.coins_per_boss
	return roundi(base * income_mult(income_level))
