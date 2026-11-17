class_name SaveData
extends RefCounted
## Рекорд, статистика и настройки. Хранятся на устройстве в user://save.cfg.

const PATH := "user://save.cfg"
## Версия баланса. Когда баланс меняется так, что старые рекорды ничего не значат,
## число растёт, и рекорды обнуляются. Настройки и пройденное обучение остаются.
const BALANCE_VERSION := 2

var best_distance := 0
var best_kills := 0
var runs := 0
var total_kills := 0
var sound := true
var vibration := true
var tutorial_done := false


static func load_or_new() -> SaveData:
	var data := SaveData.new()
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return data
	if int(file.get_value("best", "balance", 1)) == BALANCE_VERSION:
		data.best_distance = int(file.get_value("best", "distance", 0))
		data.best_kills = int(file.get_value("best", "kills", 0))
	data.runs = int(file.get_value("stats", "runs", 0))
	data.total_kills = int(file.get_value("stats", "kills", 0))
	data.sound = bool(file.get_value("settings", "sound", true))
	data.vibration = bool(file.get_value("settings", "vibration", true))
	data.tutorial_done = bool(file.get_value("tutorial", "done", false))
	return data


func save() -> void:
	var file := ConfigFile.new()
	file.set_value("best", "balance", BALANCE_VERSION)
	file.set_value("best", "distance", best_distance)
	file.set_value("best", "kills", best_kills)
	file.set_value("stats", "runs", runs)
	file.set_value("stats", "kills", total_kills)
	file.set_value("settings", "sound", sound)
	file.set_value("settings", "vibration", vibration)
	file.set_value("tutorial", "done", tutorial_done)
	file.save(PATH)
