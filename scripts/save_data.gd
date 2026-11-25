class_name SaveData
extends RefCounted
## Рекорды, монеты, покупки в магазине, статистика и настройки.
## Хранятся на устройстве в user://save.cfg.

const PATH := "user://save.cfg"
## Раньше игра называлась так; на компьютере папка сохранений зависит от имени,
## поэтому при переименовании забираем сохранение из старой папки (новые — первыми).
const LEGACY_NAMES := ["Последний огонь", "Squad vs Slime"]
## Версия баланса. Когда баланс меняется так, что старые рекорды ничего не значат,
## число растёт, и рекорды обнуляются. Настройки, монеты и покупки остаются.
const BALANCE_VERSION := 7
const MODES := ["lanes", "road"]

## Рекорд дистанции по режимам.
var best := {"lanes": 0, "road": 0}
var best_kills := 0
var runs := 0
var total_kills := 0
var sound := true
var vibration := true
## Опыт «рой»: крыс вчетверо больше, они мельче (переключатель в настройках).
var swarm := false
## Пройдено ли обучение в каждом режиме.
var tutorial := {"lanes": false, "road": false}
var coins := 0
## Уровни постоянных улучшений (см. Meta.ITEMS).
var shop := {}
## Последний выбранный режим (новые игроки начинают с пути).
var mode := "road"
## Последняя выбранная линза и сколько раз зажжён маяк.
var lens := "clear"
var beacons := 0


static func load_or_new() -> SaveData:
	var data := SaveData.new()
	var file := ConfigFile.new()
	# После переименования игры на компьютере забираем старое сохранение.
	var path := PATH
	if not FileAccess.file_exists(PATH):
		for legacy in LEGACY_NAMES:
			var old_path := OS.get_user_data_dir().get_base_dir().path_join(legacy).path_join("save.cfg")
			if FileAccess.file_exists(old_path):
				path = old_path
				break
	if file.load(path) != OK:
		return data
	if int(file.get_value("best", "balance", 1)) == BALANCE_VERSION:
		for m in MODES:
			data.best[m] = int(file.get_value("best", m, 0))
		data.best_kills = int(file.get_value("best", "kills", 0))
	data.runs = int(file.get_value("stats", "runs", 0))
	data.total_kills = int(file.get_value("stats", "kills", 0))
	data.sound = bool(file.get_value("settings", "sound", true))
	data.vibration = bool(file.get_value("settings", "vibration", true))
	data.swarm = bool(file.get_value("settings", "swarm", false))
	data.mode = str(file.get_value("settings", "mode", "road"))
	if not data.mode in MODES:
		data.mode = "road"
	data.lens = str(file.get_value("settings", "lens", "clear"))
	data.beacons = int(file.get_value("stats", "beacons", 0))
	for m in MODES:
		data.tutorial[m] = bool(file.get_value("tutorial", m, false))
	# Старое сохранение: обучение пройдено в «трёх полосах».
	if bool(file.get_value("tutorial", "done", false)):
		data.tutorial["lanes"] = true
	data.coins = int(file.get_value("meta", "coins", 0))
	for item in Meta.ITEMS:
		data.shop[item.id] = int(file.get_value("meta", item.id, 0))
	return data


func level(item_id: String) -> int:
	return int(shop.get(item_id, 0))


func save() -> void:
	var file := ConfigFile.new()
	file.set_value("best", "balance", BALANCE_VERSION)
	for m in MODES:
		file.set_value("best", m, best[m])
	file.set_value("best", "kills", best_kills)
	file.set_value("stats", "runs", runs)
	file.set_value("stats", "kills", total_kills)
	file.set_value("settings", "sound", sound)
	file.set_value("settings", "vibration", vibration)
	file.set_value("settings", "swarm", swarm)
	file.set_value("settings", "mode", mode)
	file.set_value("settings", "lens", lens)
	file.set_value("stats", "beacons", beacons)
	for m in MODES:
		file.set_value("tutorial", m, tutorial[m])
	file.set_value("meta", "coins", coins)
	for item in Meta.ITEMS:
		file.set_value("meta", item.id, level(item.id))
	file.save(PATH)
