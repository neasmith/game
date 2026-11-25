class_name GameUI
extends CanvasLayer
## Интерфейс: меню, HUD, пауза, итоги забега, подсказки.
## Собирается в коде. Все надписи — здесь и в game.gd, чтобы потом было легко перевести.

signal start_requested
signal pause_requested
signal resume_requested
signal restart_requested
signal menu_requested
signal sound_toggled(on: bool)
signal vibration_toggled(on: bool)
signal mode_selected(mode: int)
signal purchase_requested(item_id: String)
signal shop_opened
signal boon_chosen(index: int)
signal lens_chosen(index: int)
signal flash_requested

## Картинки интерфейса (временные, до рисованного интерфейса).
const UI := ["button_primary", "button_secondary", "button_dark", "panel", "tile", "tile_blue", "bar_frame", "rat_king"]
const ICONS := [
	"fire_rate", "damage", "spread", "squad", "rat", "crown", "coin",
	"pause", "sound_on", "sound_off", "vibration_on", "vibration_off", "settings",
]
## Герой: описание для экрана героя.
const HERO_TEXT := [
	"The Lamplighter",
	"Rides the lantern cart and keeps the flame alive.",
	"Passive: the beam burns 15% hotter.",
	"Flash: for 2 seconds the beam covers the whole road and burns 1.5× hotter. Recharges in 20 s.",
]
const MODE_TITLES := ["THREE LANES", "JOURNEY"]
const MODE_HINTS := [
	"Chapels on the left, chests on the right, rats in the middle",
	"Four districts, four monsters. Light the beacon",
]
## Тёмно-коричневый для надписей на пергаменте.
const INK := Color("2b1a12")

var hud: Control
var menu: Control
var pause_menu: Control
var over_menu: Control
var boon_menu: Control
var _boon_buttons: Array[Button] = []
var _boon_title: Label
var _boon_map: HBoxContainer
var _lens_buttons: Array[Button] = []
var _location: Label
var _boss_title: Label
var _flash_button: Button
var _flash_state := ""

var _safe_top := 0.0
var _safe_bottom := 0.0
var _icons := {}
var _ui := {}
var _time := 0.0

var _distance: Label
var _best: Label
var _upgrade_items: Array[Control] = []
var _upgrade_labels: Array[Label] = []
var _boss_box: Control
var _boss_fill: ColorRect
var _boss_shine: ColorRect
var _boss_ratio := 1.0
var _banner: Label
var _banner_sub: Label
var _banner_tween: Tween
var _hint: PanelContainer
var _hint_label: Label
var _shown_distance := -1

var _menu_best: Label
var _tap_label: Label
var _menu_coins: Label
var _mode_toggle: Button
var _mode_hint: Label
var _settings_screen: Control
var _hero_screen: Control
var _cart_screen: Control
var _cart_buttons: Array[Button] = []
var _shop: Control
var _shop_panel: PanelContainer
var _shop_coins: Label
var _shop_rows := {}

var _over_panel: PanelContainer
var _over_title: Label
var _over_distance: Label
var _over_best: Label
var _over_coins: Label
var _over_stats: Array[Label] = []
var _over_buttons: Control

var _flash: ColorRect
var _sound_buttons: Array[Button] = []
var _vibration_buttons: Array[Button] = []
var _sound_on := true
var _vibration_on := true
const GIFT_SUBTITLE := "Choose a gift. It lasts until the end of this run"
var _boon_sub: Label
## Карточки веток развилки (вверху, на фоне неба).
var _fork_box: HBoxContainer
var _fork_cards: Array[PanelContainer] = []
var _fork_titles: Array[Label] = []
var _fork_texts: Array[Label] = []
var _fork_rewards: Array[Label] = []


func setup() -> void:
	layer = 10
	for icon_name in ICONS:
		_icons[icon_name] = load("res://assets/icons/%s.svg" % icon_name)
	for ui_name in UI:
		_ui[ui_name] = load("res://assets/ui/%s.svg" % ui_name)
	_compute_safe_area()
	_build_vignette()
	hud = _build_hud()
	menu = _build_menu()
	pause_menu = _build_pause()
	over_menu = _build_over()
	boon_menu = _build_boons()
	for screen in [hud, menu, pause_menu, over_menu, boon_menu]:
		add_child(screen)
		screen.visible = false
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)


func _process(delta: float) -> void:
	_time += delta
	if menu.visible and not _shop.visible:
		_tap_label.modulate.a = 0.55 + 0.45 * sin(_time * 3.2)


# ---------- общее ----------

## Затемнение по краям экрана: ночь сгущается вокруг луча. Лежит под интерфейсом.
func _build_vignette() -> void:
	var layer_node := CanvasLayer.new()
	layer_node.layer = 1
	add_child(layer_node)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.01, 0.01, 0.02, 0.18), Color(0.01, 0.01, 0.02, 0.62)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.55)
	texture.fill_to = Vector2(1.08, 1.12)
	texture.width = 256
	texture.height = 256
	var rect := TextureRect.new()
	rect.texture = texture
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer_node.add_child(rect)


func _compute_safe_area() -> void:
	if not OS.has_feature("mobile"):
		return
	var screen := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var view := get_viewport().get_visible_rect().size
	if screen.y <= 0 or safe.size.y <= 0:
		return
	var k := view.y / float(screen.y)
	_safe_top = safe.position.y * k
	_safe_bottom = (screen.y - safe.end.y) * k


func _screen() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


func _settings(size: int, display := true, color := Style.TEXT, outline := -1) -> LabelSettings:
	var settings := LabelSettings.new()
	settings.font = Style.display_font() if display else Style.body_font(600)
	settings.font_size = size
	settings.font_color = color
	settings.outline_size = outline if outline >= 0 else maxi(8, size / 6)
	settings.outline_color = Style.OUTLINE
	return settings


func _label(text: String, size: int, display := true, color := Style.TEXT, outline := -1) -> Label:
	var label := Label.new()
	label.text = text
	label.label_settings = _settings(size, display, color, outline)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Рамка из картинки, которая тянется серединой (углы остаются как нарисованы).
func _frame(ui_name: String, margin: float, content: Vector4 = Vector4(48, 22, 48, 26), tint := Color.WHITE) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = _ui[ui_name]
	box.set_texture_margin_all(margin)
	box.content_margin_left = content.x
	box.content_margin_top = content.y
	box.content_margin_right = content.z
	box.content_margin_bottom = content.w
	box.modulate_color = tint
	return box


func _panel_style(pad := 56.0) -> StyleBoxTexture:
	return _frame("panel", 64, Vector4(pad, pad - 6, pad, pad))


func _button_styles(button: Button, ui_name: String) -> void:
	var content := Vector4(54, 20, 54, 32)
	button.add_theme_stylebox_override("normal", _frame(ui_name, 60, content))
	button.add_theme_stylebox_override("hover", _frame(ui_name, 60, content))
	button.add_theme_stylebox_override("pressed", _frame(ui_name, 60, content, Color(0.78, 0.78, 0.78)))
	button.add_theme_stylebox_override("disabled", _frame(ui_name, 60, content, Color(0.6, 0.6, 0.6, 0.85)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(560, 136)
	_button_styles(button, "button_primary" if primary else "button_secondary")
	button.add_theme_font_override("font", Style.display_font())
	button.add_theme_font_size_override("font_size", 56)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Style.TEXT)
	button.add_theme_color_override("font_pressed_color", Style.TEXT.darkened(0.15))
	button.add_theme_color_override("font_disabled_color", Style.TEXT.darkened(0.3))
	button.add_theme_constant_override("outline_size", 12)
	button.add_theme_color_override("font_outline_color", Style.OUTLINE)
	return button


## Кнопка-значок на плитке (пауза, звук, вибрация).
func _icon_button(icon_name: String, size := 120.0) -> Button:
	var button := Button.new()
	button.icon = _icons[icon_name]
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(size, size)
	var pad := size * 0.2
	var content := Vector4(pad, pad, pad, pad)
	button.add_theme_stylebox_override("normal", _frame("tile_blue", 34, content))
	button.add_theme_stylebox_override("hover", _frame("tile_blue", 34, content))
	button.add_theme_stylebox_override("pressed", _frame("tile_blue", 34, content, Color(0.75, 0.75, 0.75)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _icon(icon_name: String, size: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = _icons[icon_name]
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Значок на плитке, как в UI-ките.
func _tile_icon(icon_name: String, size: float) -> PanelContainer:
	var tile := PanelContainer.new()
	var pad := size * 0.16
	tile.add_theme_stylebox_override("panel", _frame("tile", 34, Vector4(pad, pad, pad, pad)))
	tile.custom_minimum_size = Vector2(size, size)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(_icon(icon_name, size - pad * 2.0))
	return tile


func _picture(ui_name: String, size: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = _ui[ui_name]
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = size
	rect.size = size
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _toggle_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	var sound := _icon_button("sound_on")
	sound.pressed.connect(func(): _set_sound(not _sound_on, true))
	row.add_child(sound)
	_sound_buttons.append(sound)
	var vibration := _icon_button("vibration_on")
	vibration.pressed.connect(func(): _set_vibration(not _vibration_on, true))
	row.add_child(vibration)
	_vibration_buttons.append(vibration)
	return row


func _set_sound(on: bool, notify: bool) -> void:
	_sound_on = on
	for button in _sound_buttons:
		button.icon = _icons["sound_on" if on else "sound_off"]
	if notify:
		sound_toggled.emit(on)


func _set_vibration(on: bool, notify: bool) -> void:
	_vibration_on = on
	for button in _vibration_buttons:
		button.icon = _icons["vibration_on" if on else "vibration_off"]
	if notify:
		vibration_toggled.emit(on)


func set_toggles(sound_on: bool, vibration_on: bool) -> void:
	_set_sound(sound_on, false)
	_set_vibration(vibration_on, false)


func _center_column(top_anchor: float, separation := 28) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.anchor_left = 0.0
	column.anchor_right = 1.0
	column.anchor_top = top_anchor
	column.anchor_bottom = top_anchor
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", separation)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return column


# ---------- HUD ----------

func _build_hud() -> Control:
	var root := _screen()

	var corner := VBoxContainer.new()
	corner.position = Vector2(44, 30 + _safe_top)
	corner.add_theme_constant_override("separation", 2)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(corner)
	_distance = _label("0 m", 96)
	corner.add_child(_distance)
	_best = _label("", 40, false, Style.CANDLE, 8)
	corner.add_child(_best)
	_location = _label("", 40, false, Style.TEXT, 8)
	corner.add_child(_location)
	corner.add_child(_spacer(10))

	var upgrades := HBoxContainer.new()
	upgrades.add_theme_constant_override("separation", 18)
	upgrades.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_child(upgrades)
	for icon_name in ["fire_rate", "damage", "spread"]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(_tile_icon(icon_name, 84))
		var level := _label("0", 50)
		level.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item.add_child(level)
		upgrades.add_child(item)
		_upgrade_items.append(item)
		_upgrade_labels.append(level)

	var pause := _icon_button("pause", 128)
	pause.anchor_left = 1.0
	pause.anchor_right = 1.0
	pause.offset_left = -44 - 128
	pause.offset_right = -44
	pause.offset_top = 40 + _safe_top
	pause.offset_bottom = 40 + _safe_top + 128
	pause.pressed.connect(func(): pause_requested.emit())
	root.add_child(pause)

	# Полоса жизни Крысиного короля: железная рамка, красная заливка, портрет слева.
	_boss_box = Control.new()
	_boss_box.anchor_left = 0.5
	_boss_box.anchor_right = 0.5
	_boss_box.offset_left = -390
	_boss_box.offset_right = 390
	_boss_box.offset_top = 330 + _safe_top
	_boss_box.offset_bottom = 330 + _safe_top + 190
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var boss_title := _label("THE RAT KING", 48, true, Style.BAD)
	_boss_title = boss_title
	boss_title.position = Vector2(150, 0)
	boss_title.size = Vector2(630, 60)
	boss_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(boss_title)
	var fill_back := ColorRect.new()
	fill_back.color = Color("0e0c12")
	fill_back.position = Vector2(104, 88)
	fill_back.size = Vector2(652, 52)
	fill_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(fill_back)
	_boss_fill = ColorRect.new()
	_boss_fill.color = Color("d23a26")
	_boss_fill.position = Vector2(110, 94)
	_boss_fill.size = Vector2(640, 40)
	_boss_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(_boss_fill)
	var shine := ColorRect.new()
	_boss_shine = shine
	shine.color = Color(1.0, 0.6, 0.45, 0.35)
	shine.position = Vector2(110, 97)
	shine.size = Vector2(640, 7)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(shine)
	var frame := _picture("bar_frame", Vector2(720, 115))
	frame.position = Vector2(70, 56)
	_boss_box.add_child(frame)
	var portrait := _picture("rat_king", Vector2(170, 170))
	portrait.position = Vector2(0, 28)
	_boss_box.add_child(portrait)
	_boss_box.visible = false
	root.add_child(_boss_box)

	# «Вспышка» героя — большая кнопка внизу справа (на компьютере — пробел).
	_flash_button = _button("FLASH", true)
	_flash_button.custom_minimum_size = Vector2(300, 170)
	_flash_button.add_theme_font_size_override("font_size", 60)
	_flash_button.anchor_left = 1.0
	_flash_button.anchor_right = 1.0
	_flash_button.anchor_top = 1.0
	_flash_button.anchor_bottom = 1.0
	_flash_button.offset_left = -44 - 300
	_flash_button.offset_right = -44
	_flash_button.offset_top = -60 - 170 - _safe_bottom
	_flash_button.offset_bottom = -60 - _safe_bottom
	_flash_button.focus_mode = Control.FOCUS_NONE
	_flash_button.pressed.connect(func(): flash_requested.emit())
	root.add_child(_flash_button)

	var banner_column := _center_column(0.3, 0)
	_banner = _label("", 108)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_column.add_child(_banner)
	_banner_sub = _label("", 52, false, Style.TEXT, 10)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_column.add_child(_banner_sub)
	banner_column.modulate.a = 0.0
	root.add_child(banner_column)

	_hint = PanelContainer.new()
	_hint.add_theme_stylebox_override("panel", _frame("panel", 64, Vector4(56, 40, 56, 46)))
	_hint.anchor_left = 0.5
	_hint.anchor_right = 0.5
	_hint.anchor_top = 0.47
	_hint.anchor_bottom = 0.47
	_hint.offset_left = -480
	_hint.offset_right = 480
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label = _label("", 44, false, Style.TEXT, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_child(_hint_label)
	_hint.visible = false
	root.add_child(_hint)

	# Развилка: карточки веток слева направо, выбранная (где едет повозка) ярче.
	_fork_box = HBoxContainer.new()
	_fork_box.anchor_left = 0.0
	_fork_box.anchor_right = 1.0
	_fork_box.offset_left = 24
	_fork_box.offset_right = -24
	_fork_box.offset_top = 330 + _safe_top
	_fork_box.offset_bottom = 330 + _safe_top + 300
	_fork_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_fork_box.add_theme_constant_override("separation", 18)
	_fork_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style(34))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 4)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(column)
		var title := _label("", 54)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(title)
		var text := _label("", 34, false, Style.TEXT, 0)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(text)
		var reward := _label("", 34, false, Style.GOLD, 0)
		reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(reward)
		_fork_box.add_child(card)
		_fork_cards.append(card)
		_fork_titles.append(title)
		_fork_texts.append(text)
		_fork_rewards.append(reward)
	_fork_box.visible = false
	root.add_child(_fork_box)
	return root


## cards: [{title, color, text, reward}] слева направо (2 или 3).
func show_fork(cards: Array) -> void:
	var width := 500.0 if cards.size() <= 2 else 330.0
	for i in _fork_cards.size():
		var on := i < cards.size()
		_fork_cards[i].visible = on
		if not on:
			continue
		var c: Dictionary = cards[i]
		_fork_cards[i].custom_minimum_size = Vector2(width, 0)
		for label in [_fork_titles[i], _fork_texts[i], _fork_rewards[i]]:
			label.custom_minimum_size = Vector2(width - 70.0, 0)
		_fork_titles[i].text = c.title
		_fork_titles[i].label_settings.font_color = c.color
		_fork_texts[i].text = c.text
		_fork_rewards[i].text = c.reward
		_fork_rewards[i].visible = c.reward != ""
		_fork_cards[i].modulate = Color(1, 1, 1, 0.6)
	_fork_box.visible = true
	_fork_box.modulate.a = 0.0
	create_tween().tween_property(_fork_box, "modulate:a", 1.0, 0.3)


## Подсветить ветку, в которую едет повозка.
func set_fork_pick(index: int) -> void:
	for i in _fork_cards.size():
		_fork_cards[i].modulate = Color(1, 1, 1, 1.0) if i == index else Color(0.7, 0.7, 0.75, 0.6)
		_fork_cards[i].scale = Vector2.ONE


func hide_fork() -> void:
	if _fork_box.visible:
		create_tween().tween_property(_fork_box, "modulate:a", 0.0, 0.3).finished.connect(func(): _fork_box.visible = false)


func set_distance(meters: int) -> void:
	if meters == _shown_distance:
		return
	_shown_distance = meters
	_distance.text = "%d m" % meters


func set_best(meters: int) -> void:
	_best.text = ("Best %d m" % meters) if meters > 0 else ""


func set_upgrades(levels: Array) -> void:
	for i in levels.size():
		_upgrade_labels[i].text = str(levels[i])
		_upgrade_items[i].modulate.a = 1.0 if levels[i] > 0 else 0.4


## Значки улучшений: дальность, жар, ширина. Ширины в «трёх полосах» нет.
func set_width_available(on: bool) -> void:
	_upgrade_items[2].visible = on


func set_location(text: String) -> void:
	_location.text = text


## Кнопка «Вспышки»: готова, горит или сколько секунд до готовности.
func set_flash(cooldown: float, active: bool) -> void:
	var want := "on" if active else ("ready" if cooldown <= 0.0 else str(ceili(cooldown)))
	if want == _flash_state:
		return
	_flash_state = want
	match want:
		"on":
			_flash_button.text = "FLASH!"
			_flash_button.modulate = Color(1.3, 1.15, 0.8)
		"ready":
			_flash_button.text = "FLASH"
			_flash_button.modulate = Color.WHITE
			_button_styles(_flash_button, "button_primary")
		_:
			_flash_button.text = want
			_flash_button.modulate = Color(1, 1, 1, 0.55)
			_button_styles(_flash_button, "button_secondary")


func set_boss(visible_now: bool, ratio := 1.0, title := "") -> void:
	_boss_box.visible = visible_now
	if title != "":
		_boss_title.text = title
	_boss_ratio = clampf(ratio, 0.0, 1.0)
	_boss_fill.size.x = 640.0 * _boss_ratio
	_boss_shine.size.x = 640.0 * _boss_ratio


func banner(title: String, subtitle := "", color := Style.TEXT, hold := 1.4) -> void:
	_banner.text = title
	_banner.label_settings.font_color = color
	# Длинный заголовок уменьшается, чтобы влезть в ширину экрана.
	_banner.label_settings.font_size = clampi(int(980.0 / (maxf(title.length(), 1.0) * 0.68)), 56, 108)
	_banner_sub.text = subtitle
	var column: Control = _banner.get_parent()
	if _banner_tween:
		_banner_tween.kill()
	column.modulate.a = 0.0
	column.scale = Vector2(0.7, 0.7)
	column.pivot_offset = Vector2(540, 80)
	_banner_tween = create_tween()
	_banner_tween.tween_property(column, "modulate:a", 1.0, 0.18)
	_banner_tween.parallel().tween_property(column, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(hold)
	_banner_tween.tween_property(column, "modulate:a", 0.0, 0.35)


## Вспышка на весь экран (победа над боссом, дошедший босс).
func flash(color: Color, strength := 0.6) -> void:
	_flash.color = Color(color.r, color.g, color.b, strength)
	create_tween().tween_property(_flash, "color:a", 0.0, 0.35)


func show_hint(text: String) -> void:
	_hint_label.text = text
	_hint.visible = true
	_hint.modulate.a = 0.0
	create_tween().tween_property(_hint, "modulate:a", 1.0, 0.25)


func hide_hint() -> void:
	_hint.visible = false


func hint_visible() -> bool:
	return _hint.visible


# ---------- меню ----------

func _build_menu() -> Control:
	var root := _screen()

	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.03, 0.03, 0.05, 0.82))
	gradient.set_color(1, Color(0.03, 0.03, 0.05, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	shade.texture = texture
	shade.anchor_right = 1.0
	shade.offset_bottom = 1100
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	# Касание в любом свободном месте экрана начинает забег.
	var catcher := Control.new()
	catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	catcher.gui_input.connect(_on_menu_input)
	root.add_child(catcher)

	# Название — пока простым текстом (рисованный интерфейс будет позже).
	var title_box := VBoxContainer.new()
	title_box.anchor_left = 0.0
	title_box.anchor_right = 1.0
	title_box.offset_top = 170 + _safe_top
	title_box.offset_bottom = 170 + _safe_top + 220
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 0)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label("LAMPLIGHTERS", 118, true, Style.CANDLE, 22)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(title)
	var tagline := _label("Haul the lantern. Burn the rats.", 46, false, Style.TEXT, 10)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(tagline)
	root.add_child(title_box)

	root.add_child(_coin_box())

	var tap_column := _center_column(0.4)
	_tap_label = _label("Tap to start", 64)
	_tap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tap_column.add_child(_tap_label)
	root.add_child(tap_column)

	# Рекорд и подсказка о режиме.
	var modes := _center_column(0.5, 18)
	_mode_hint = _label("", 40, false, Style.TEXT, 10)
	_mode_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modes.add_child(_mode_hint)
	_menu_best = _label("", 56, true, Style.CANDLE, 12)
	_menu_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modes.add_child(_menu_best)
	root.add_child(modes)

	# Шестерёнка — настройки.
	var gear := _icon_button("settings", 120)
	gear.position = Vector2(44, 40 + _safe_top)
	gear.pressed.connect(func(): _open(_settings_screen))
	root.add_child(gear)

	var bottom := VBoxContainer.new()
	bottom.anchor_left = 0.0
	bottom.anchor_right = 1.0
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_top = -420 - _safe_bottom
	bottom.offset_bottom = -60 - _safe_bottom
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 40)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Герой, повозка, лавка; ниже — маленькая кнопка старого режима.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec in [["HERO", func(): _open(_hero_screen)], ["CART", func(): _open(_cart_screen)], ["SHOP", open_shop]]:
		var button := _button(spec[0], spec[0] == "SHOP")
		button.custom_minimum_size = Vector2(300, 130)
		button.add_theme_font_size_override("font_size", 56)
		button.pressed.connect(spec[1])
		row.add_child(button)
	bottom.add_child(row)
	_mode_toggle = _button("", false)
	_mode_toggle.custom_minimum_size = Vector2(420, 90)
	_mode_toggle.add_theme_font_size_override("font_size", 38)
	_mode_toggle.modulate = Color(1, 1, 1, 0.75)
	_mode_toggle.pressed.connect(func(): mode_selected.emit(_mode_toggle.get_meta("target", 1)))
	bottom.add_child(_centered(_mode_toggle))
	root.add_child(bottom)

	_shop = _build_shop()
	root.add_child(_shop)
	_shop.visible = false
	_settings_screen = _build_settings()
	_hero_screen = _build_hero()
	_cart_screen = _build_cart()
	for screen in [_settings_screen, _hero_screen, _cart_screen]:
		root.add_child(screen)
		screen.visible = false
	return root


## Открыто ли окно поверх меню (лавка, настройки, герой, повозка).
func overlay_open() -> bool:
	return _shop.visible or _settings_screen.visible or _hero_screen.visible or _cart_screen.visible


func _open(screen: Control) -> void:
	shop_opened.emit()
	screen.visible = true
	screen.modulate.a = 0.0
	create_tween().tween_property(screen, "modulate:a", 1.0, 0.2)


## Окно поверх меню: затемнение, панель, заголовок. Возвращает [окно, столбец].
func _overlay(title_text: String) -> Array:
	var root := _screen()
	root.add_child(_dim())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(54))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	column.custom_minimum_size = Vector2(880, 0)
	panel.add_child(column)
	var title := _label(title_text, 92, true, Style.CANDLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	return [root, column]


func _back_button(screen_ref: Callable) -> CenterContainer:
	var back := _button("Back", false)
	back.pressed.connect(func(): (screen_ref.call() as Control).visible = false)
	return _centered(back)


func _text(text: String, size: int, color := Style.TEXT) -> Label:
	var label := _label(text, size, false, color, 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(860, 0)
	return label


## Настройки: звук и вибрация; остальное — потом.
func _build_settings() -> Control:
	var parts := _overlay("SETTINGS")
	var column: VBoxContainer = parts[1]
	column.add_child(_toggle_row())
	column.add_child(_text("Sound · Vibration", 36, Style.MUTED))
	column.add_child(_spacer(10))
	column.add_child(_text("More settings are coming soon.", 40))
	column.add_child(_back_button(func(): return _settings_screen))
	return parts[0]


## Герой: пока один; места под будущих закрыты.
func _build_hero() -> Control:
	var parts := _overlay("HERO")
	var column: VBoxContainer = parts[1]
	var name_label := _label(HERO_TEXT[0], 64, true, Style.TEXT, 12)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(name_label)
	column.add_child(_text(HERO_TEXT[1], 38, Style.MUTED))
	column.add_child(_text(HERO_TEXT[2], 42, Style.GOOD))
	column.add_child(_text(HERO_TEXT[3], 42, Style.CANDLE))
	column.add_child(_spacer(10))
	var slots := HBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 22)
	for i in 2:
		var locked := _button("Coming soon", false)
		locked.custom_minimum_size = Vector2(400, 110)
		locked.add_theme_font_size_override("font_size", 40)
		locked.disabled = true
		locked.modulate = Color(1, 1, 1, 0.45)
		slots.add_child(locked)
	column.add_child(slots)
	column.add_child(_back_button(func(): return _hero_screen))
	return parts[0]


## Повозка: выбор линзы (запоминается).
func _build_cart() -> Control:
	var parts := _overlay("CART")
	var column: VBoxContainer = parts[1]
	column.add_child(_text("Choose the lens. It stays until you change it.", 38, Style.MUTED))
	for i in 3:
		var button := _button("", false)
		button.custom_minimum_size = Vector2(860, 190)
		button.add_theme_font_size_override("font_size", 46)
		button.pressed.connect(func(): lens_chosen.emit(i))
		column.add_child(_centered(button))
		_cart_buttons.append(button)
	column.add_child(_back_button(func(): return _cart_screen))
	return parts[0]


## lenses: [[id, название, описание, ...], ...]; current — выбранная.
func refresh_cart(lenses: Array, current: int) -> void:
	for i in _cart_buttons.size():
		_cart_buttons[i].text = "%s\n%s" % [lenses[i][1], lenses[i][2]]
		_button_styles(_cart_buttons[i], "button_primary" if i == current else "button_secondary")


## Монеты в правом верхнем углу.
func _coin_box() -> Control:
	var box := HBoxContainer.new()
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -420
	box.offset_right = -44
	box.offset_top = 44 + _safe_top
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_coins = _label("0", 64, true, Style.CANDLE, 12)
	box.add_child(_menu_coins)
	box.add_child(_icon("coin", 88))
	return box


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _on_menu_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		start_requested.emit()


# ---------- магазин ----------

func _build_shop() -> Control:
	var root := _screen()
	root.add_child(_dim())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_shop_panel = PanelContainer.new()
	_shop_panel.add_theme_stylebox_override("panel", _panel_style(54))
	center.add_child(_shop_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	column.custom_minimum_size = Vector2(900, 0)
	_shop_panel.add_child(column)

	var title := _label("SHOP", 92, true, Style.CANDLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var coins := HBoxContainer.new()
	coins.alignment = BoxContainer.ALIGNMENT_CENTER
	coins.add_theme_constant_override("separation", 12)
	_shop_coins = _label("0", 64, true, Style.CANDLE, 12)
	coins.add_child(_shop_coins)
	coins.add_child(_icon("coin", 80))
	column.add_child(coins)
	column.add_child(_spacer(6))

	for item in Meta.ITEMS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 22)
		row.add_child(_tile_icon(item.icon, 112))
		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.custom_minimum_size = Vector2(480, 0)
		texts.add_theme_constant_override("separation", 2)
		var name_label := _label(item.name, 46)
		texts.add_child(name_label)
		var level_label := _label("", 34, false, Style.MUTED, 0)
		level_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		level_label.custom_minimum_size = Vector2(480, 0)
		texts.add_child(level_label)
		var effect_label := _label("", 34, false, Style.GOOD, 0)
		effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		effect_label.custom_minimum_size = Vector2(480, 0)
		texts.add_child(effect_label)
		row.add_child(texts)
		var buy := _button("0", true)
		buy.custom_minimum_size = Vector2(230, 112)
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		buy.add_theme_font_size_override("font_size", 46)
		buy.icon = _icons["coin"]
		buy.add_theme_constant_override("icon_max_width", 52)
		buy.add_theme_constant_override("h_separation", 10)
		var item_id: String = item.id
		buy.pressed.connect(func(): purchase_requested.emit(item_id))
		row.add_child(buy)
		column.add_child(row)
		_shop_rows[item_id] = {"level": level_label, "effect": effect_label, "buy": buy}

	var note := _label("Upgrades stay forever. Every run earns candles: for meters and for kings.", 34, false, Style.MUTED, 0)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size = Vector2(880, 0)
	column.add_child(note)
	var close := _button("Back", false)
	close.pressed.connect(close_shop)
	column.add_child(_centered(close))
	return root


func open_shop() -> void:
	_shop.visible = true
	_shop.modulate.a = 0.0
	create_tween().tween_property(_shop, "modulate:a", 1.0, 0.2)
	shop_opened.emit()


func close_shop() -> void:
	_shop.visible = false
	shop_opened.emit()


## info: coins, save — обновить цены, уровни и доступность кнопок.
func refresh_shop(info: Dictionary) -> void:
	var save: SaveData = info.save
	_menu_coins.text = str(save.coins)
	_shop_coins.text = str(save.coins)
	for item in Meta.ITEMS:
		var row: Dictionary = _shop_rows[item.id]
		var level := save.level(item.id)
		var maxed := level >= int(item.max)
		if level > 0:
			row.level.text = "Level %d of %d: %s" % [level, item.max, Meta.describe(item.id, level)]
		else:
			row.level.text = "Level 0 of %d" % item.max
		row.effect.text = "Maxed out" if maxed else "Next: %s" % Meta.describe(item.id, level + 1)
		var buy: Button = row.buy
		if maxed:
			buy.text = "MAX"
			buy.icon = null
			buy.disabled = true
		else:
			var cost := Meta.price(item.id, level)
			buy.text = str(cost)
			buy.icon = _icons["coin"]
			buy.disabled = false
			buy.modulate.a = 1.0 if save.coins >= cost else 0.5


# ---------- пауза ----------

func _build_pause() -> Control:
	var root := _screen()
	root.add_child(_dim())
	var column := _center_column(0.4, 30)
	column.offset_top = -420
	column.offset_bottom = 420
	var title := _label("PAUSED", 120, true, Style.CANDLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	column.add_child(_spacer(30))
	var resume := _button("Resume", true)
	resume.pressed.connect(func(): resume_requested.emit())
	column.add_child(_centered(resume))
	var restart := _button("Restart", false)
	restart.pressed.connect(func(): restart_requested.emit())
	column.add_child(_centered(restart))
	var to_menu := _button("Menu", false)
	to_menu.pressed.connect(func(): menu_requested.emit())
	column.add_child(_centered(to_menu))
	column.add_child(_spacer(30))
	column.add_child(_toggle_row())
	root.add_child(column)
	return root


# ---------- дары короля ----------

func _build_boons() -> Control:
	var root := _screen()
	root.add_child(_dim())
	var column := _center_column(0.45, 34)
	column.offset_top = -520
	column.offset_bottom = 520
	# Путь: пройденные локации светятся, следующая — белая, дальние — тёмные.
	_boon_map = HBoxContainer.new()
	_boon_map.alignment = BoxContainer.ALIGNMENT_CENTER
	_boon_map.add_theme_constant_override("separation", 14)
	_boon_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_boon_map)
	_boon_title = _label("CHOOSE A GIFT", 96, true, Style.CANDLE)
	_boon_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_boon_title)
	var sub := _label(GIFT_SUBTITLE, 40, false, Style.MUTED, 0)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(900, 0)
	column.add_child(sub)
	_boon_sub = sub
	column.add_child(_spacer(20))
	for i in 3:
		var button := _button("", true)
		button.custom_minimum_size = Vector2(900, 200)
		button.add_theme_font_size_override("font_size", 50)
		button.pressed.connect(func(): boon_chosen.emit(i))
		column.add_child(_centered(button))
		_boon_buttons.append(button)
	root.add_child(column)
	return root


## boons: [[id, название, описание], ...]; locations — названия этапов пути,
## done — сколько пройдено, journey — показывать ли путь. Тот же экран выбирает
## и ночь после маяка (свои заголовок и подзаголовок).
func show_boons(boons: Array, locations: Array = [], done := 0, journey := false, title := "", subtitle := "") -> void:
	_boon_sub.text = subtitle if subtitle != "" else GIFT_SUBTITLE
	for child in _boon_map.get_children():
		child.queue_free()
	_boon_map.visible = journey
	if journey:
		var stops: Array = locations.duplicate()
		stops.append("Beacon")
		for i in stops.size():
			if i > 0:
				_boon_map.add_child(_label("·", 40, false, Style.MUTED, 0))
			var color := Style.CANDLE if i < done else (Style.TEXT if i == done else Style.MUTED)
			_boon_map.add_child(_label(str(stops[i]).replace("The ", ""), 36, false, color, 6))
		_boon_title.text = "%s IS LIT" % str(locations[mini(done - 1, locations.size() - 1)]).to_upper()
	else:
		_boon_title.text = "CHOOSE A GIFT"
	if title != "":
		_boon_title.text = title
	for i in _boon_buttons.size():
		var button := _boon_buttons[i]
		button.visible = i < boons.size()
		if i < boons.size():
			button.text = "%s\n%s" % [boons[i][1], boons[i][2]]
			_button_styles(button, "button_primary")
	boon_menu.visible = true
	boon_menu.modulate.a = 0.0
	create_tween().tween_property(boon_menu, "modulate:a", 1.0, 0.25)


func hide_boons() -> void:
	boon_menu.visible = false


func _dim() -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.04, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	return dim


func _centered(control: Control) -> CenterContainer:
	var box := CenterContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(control)
	return box


# ---------- итоги ----------

func _build_over() -> Control:
	var root := _screen()
	root.add_child(_dim())

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_over_panel = PanelContainer.new()
	_over_panel.add_theme_stylebox_override("panel", _panel_style(62))
	center.add_child(_over_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size = Vector2(820, 0)
	_over_panel.add_child(column)

	_over_title = _label("THE LIGHT IS OUT", 76)
	_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_over_title)
	_over_distance = _label("0 m", 150, true, Style.TEXT, 26)
	_over_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_over_distance)
	_over_best = _label("", 44, false, Style.MUTED, 0)
	_over_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_over_best)
	var coins := HBoxContainer.new()
	coins.alignment = BoxContainer.ALIGNMENT_CENTER
	coins.add_theme_constant_override("separation", 12)
	_over_coins = _label("", 60, true, Style.CANDLE, 12)
	coins.add_child(_over_coins)
	coins.add_child(_icon("coin", 76))
	column.add_child(coins)
	column.add_child(_spacer(18))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 18)
	for icon_name in ["rat", "crown", "squad", "fire_rate"]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 14)
		cell.custom_minimum_size = Vector2(370, 0)
		cell.add_child(_icon(icon_name, 76))
		var value := _label("", 44, false, Style.TEXT, 0)
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.add_child(value)
		grid.add_child(cell)
		_over_stats.append(value)
	column.add_child(_centered(grid))
	column.add_child(_spacer(26))

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 22)
	var again := _button("Again", true)
	again.pressed.connect(func(): restart_requested.emit())
	buttons.add_child(_centered(again))
	var to_menu := _button("Menu", false)
	to_menu.pressed.connect(func(): menu_requested.emit())
	buttons.add_child(_centered(to_menu))
	column.add_child(buttons)
	_over_buttons = buttons
	return root


# ---------- переключение экранов ----------

## info: mode, best, coins, save
func show_menu(info: Dictionary) -> void:
	var best: int = info.best
	var current: int = info.mode
	_menu_best.text = ("Best: %d m" % best) if best > 0 else ""
	_mode_hint.text = MODE_TITLES[current] + " · " + MODE_HINTS[current]
	var other := 1 - current
	_mode_toggle.text = "Play " + MODE_TITLES[other].to_lower().capitalize()
	_mode_toggle.set_meta("target", other)
	if info.has("lenses"):
		refresh_cart(info.lenses, info.lens)
	refresh_shop(info)
	_shop.visible = false
	hud.visible = false
	pause_menu.visible = false
	over_menu.visible = false
	boon_menu.visible = false
	menu.visible = true
	menu.modulate.a = 0.0
	create_tween().tween_property(menu, "modulate:a", 1.0, 0.3)


func show_hud(best: int) -> void:
	menu.visible = false
	pause_menu.visible = false
	over_menu.visible = false
	boon_menu.visible = false
	hud.visible = true
	_flash_state = ""
	_shown_distance = -1
	set_distance(0)
	set_best(best)
	set_upgrades([0, 0, 0])
	set_boss(false)
	hide_hint()
	_fork_box.visible = false


func show_pause() -> void:
	pause_menu.visible = true


func hide_pause() -> void:
	pause_menu.visible = false


## data: distance, best, record, kills, bosses, max_squad, upgrades, coins, total_coins
func show_game_over(data: Dictionary) -> void:
	hide_hint()
	set_boss(false)
	var record: bool = data.record
	var beacon: bool = data.get("beacon", false)
	var beacons: int = data.get("beacons", 1 if beacon else 0)
	var lit_text := "BEACON LIT!" if beacons == 1 else "%d BEACONS LIT!" % beacons
	_over_title.text = "NEW RECORD!" if record else (lit_text if beacons > 0 else "THE LIGHT IS OUT")
	_over_title.label_settings.font_color = Style.GOLD if record or beacon else Style.BAD
	_over_distance.text = "%d m" % data.distance
	_over_best.text = "" if record else "Best: %d m" % data.best
	_over_coins.text = "+%d" % data.coins
	_over_stats[0].text = "Rats: %d" % data.kills
	_over_stats[1].text = "Bosses: %d" % data.bosses if beacons == 0 else "Bosses: %d · Night %d" % [data.bosses, beacons + 1]
	_over_stats[2].text = "Crowd up to %d" % data.max_squad
	_over_stats[3].text = "Upgrades: %d" % data.upgrades
	over_menu.visible = true
	over_menu.modulate.a = 0.0
	_over_panel.pivot_offset = _over_panel.size * 0.5
	_over_panel.scale = Vector2(0.85, 0.85)
	var tween := create_tween()
	tween.tween_property(over_menu, "modulate:a", 1.0, 0.25)
	tween.parallel().tween_property(_over_panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
