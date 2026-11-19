class_name Sound
extends Node
## Звук: короткие эффекты и музыка.
##
## Частые звуки (шипение луча, накачка панели) ограничены по частоте и играют
## на своих плеерах, чтобы не забивать остальные. Музыка идёт через шину
## Music с фильтром: в меню и на паузе она звучит приглушённо, «как из-за стены».
## Все звуки сгенерированы скриптом tools/gen_audio.py.

const NAMES := [
	"sizzle", "squeak", "ignite", "pump", "gate_good", "gate_bad", "crate_hit", "crate_break",
	"token", "loss", "boss_warn", "boss_die", "bomb", "tap", "game_over", "record", "wave",
]
## Звуки со своим плеером и минимальной паузой между повторами.
const DEDICATED := {"sizzle": 0.22, "pump": 0.07, "crate_hit": 0.09}
## Крыс горит много сразу: писк не чаще, чем раз в столько секунд.
const MIN_GAP := {"squeak": 0.07, "loss": 0.08, "ignite": 0.2}
const VOLUME := {
	"sizzle": -9.0, "squeak": -10.0, "ignite": -6.0, "pump": -10.0, "crate_hit": -7.0, "crate_break": -3.0,
	"gate_good": -3.0, "gate_bad": -3.0, "token": -2.0, "loss": -4.0, "tap": -6.0,
	"boss_warn": -2.0, "boss_die": 0.0, "bomb": 0.0, "game_over": -2.0, "record": -1.0, "wave": -5.0,
}
const SHARED_PLAYERS := 10

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _dedicated := {}
var _next := 0
var _last := {}
var _music: AudioStreamPlayer
var _music_bus := 0


func setup() -> void:
	_music_bus = _ensure_bus("Music", -7.0)
	_ensure_bus("SFX", 0.0)
	if AudioServer.get_bus_effect_count(_music_bus) == 0:
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = 650.0
		AudioServer.add_bus_effect(_music_bus, filter)

	for sound_name in NAMES:
		var path := "res://assets/sounds/%s.ogg" % sound_name
		if ResourceLoader.exists(path):
			_streams[sound_name] = load(path)
	for i in SHARED_PLAYERS:
		_players.append(_make_player("SFX"))
	for sound_name in DEDICATED:
		_dedicated[sound_name] = _make_player("SFX")

	_music = _make_player("Music")
	if ResourceLoader.exists("res://assets/sounds/music.ogg"):
		var stream: AudioStream = load("res://assets/sounds/music.ogg")
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		_music.stream = stream


func _ensure_bus(bus_name: String, volume_db: float) -> int:
	var index := AudioServer.get_bus_index(bus_name)
	if index == -1:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")
	AudioServer.set_bus_volume_db(index, volume_db)
	return index


func _make_player(bus_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus_name
	add_child(player)
	return player


func play(sound_name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if not _streams.has(sound_name):
		return
	var now := Time.get_ticks_msec() * 0.001
	var gap: float = DEDICATED.get(sound_name, MIN_GAP.get(sound_name, 0.0))
	if gap > 0.0 and now - float(_last.get(sound_name, -10.0)) < gap:
		return
	_last[sound_name] = now
	var player: AudioStreamPlayer
	if _dedicated.has(sound_name):
		player = _dedicated[sound_name]
	else:
		player = _players[_next]
		_next = (_next + 1) % SHARED_PLAYERS
	player.stream = _streams[sound_name]
	player.pitch_scale = pitch
	player.volume_db = float(VOLUME.get(sound_name, 0.0)) + volume_db
	player.play()


func start_music() -> void:
	if _music.stream != null and not _music.playing:
		_music.play()


func set_muffled(on: bool) -> void:
	if AudioServer.get_bus_effect_count(_music_bus) > 0:
		AudioServer.set_bus_effect_enabled(_music_bus, 0, on)


func set_enabled(on: bool) -> void:
	AudioServer.set_bus_mute(0, not on)
