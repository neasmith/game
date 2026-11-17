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

const BLUE := Color(0.42, 0.68, 1.0)
const PURPLE := Color(0.78, 0.52, 1.0)
const PANEL := Color(0.09, 0.07, 0.2, 0.86)
const PRIMARY := Color(0.24, 0.55, 1.0)
const SECONDARY := Color(1.0, 1.0, 1.0, 0.16)

const ICONS := [
	"fire_rate", "damage", "spread", "bomb", "squad", "slime", "crown", "distance",
	"pause", "sound_on", "sound_off", "vibration_on", "vibration_off",
]

var hud: Control
var menu: Control
var pause_menu: Control
var over_menu: Control

var _safe_top := 0.0
var _safe_bottom := 0.0
var _icons := {}
var _time := 0.0

var _distance: Label
var _best: Label
var _upgrade_items: Array[Control] = []
var _upgrade_labels: Array[Label] = []
var _boss_box: Control
var _boss_bar: ProgressBar
var _banner: Label
var _banner_sub: Label
var _banner_tween: Tween
var _hint: PanelContainer
var _hint_label: Label
var _shown_distance := -1

var _menu_best: Label
var _tap_label: Label

var _over_panel: PanelContainer
var _over_title: Label
var _over_distance: Label
var _over_best: Label
var _over_stats: Array[Label] = []
var _over_buttons: Control

var _flash: ColorRect
var _sound_buttons: Array[Button] = []
var _vibration_buttons: Array[Button] = []
var _sound_on := true
var _vibration_on := true


func setup() -> void:
	layer = 10
	for icon_name in ICONS:
		_icons[icon_name] = load("res://assets/icons/%s.svg" % icon_name)
	_compute_safe_area()
	hud = _build_hud()
	menu = _build_menu()
	pause_menu = _build_pause()
	over_menu = _build_over()
	for screen in [hud, menu, pause_menu, over_menu]:
		add_child(screen)
		screen.visible = false
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)


func _process(delta: float) -> void:
	_time += delta
	if menu.visible:
		_tap_label.modulate.a = 0.55 + 0.45 * sin(_time * 3.2)


# ---------- общее ----------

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


func _settings(size: int, display := true, color := Color.WHITE, outline := -1) -> LabelSettings:
	var settings := LabelSettings.new()
	settings.font = Style.display_font() if display else Style.body_font(600)
	settings.font_size = size
	settings.font_color = color
	settings.outline_size = outline if outline >= 0 else maxi(8, size / 6)
	settings.outline_color = Style.OUTLINE
	return settings


func _label(text: String, size: int, display := true, color := Color.WHITE, outline := -1) -> Label:
	var label := Label.new()
	label.text = text
	label.label_settings = _settings(size, display, color, outline)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _style(color: Color, radius := 36) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.content_margin_left = 48
	box.content_margin_right = 48
	box.content_margin_top = 22
	box.content_margin_bottom = 26
	return box


func _button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(560, 132)
	var base := PRIMARY if primary else SECONDARY
	button.add_theme_stylebox_override("normal", _style(base))
	button.add_theme_stylebox_override("hover", _style(base.lightened(0.12)))
	button.add_theme_stylebox_override("pressed", _style(base.darkened(0.2)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_override("font", Style.display_font())
	button.add_theme_font_size_override("font_size", 58)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color(0.9, 0.9, 0.9))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_constant_override("outline_size", 10)
	button.add_theme_color_override("font_outline_color", Style.OUTLINE)
	return button


func _icon_button(icon_name: String, size := 120.0) -> Button:
	var button := Button.new()
	button.icon = _icons[icon_name]
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(size, size)
	var flat := _style(Color(0.08, 0.06, 0.18, 0.45), int(size / 2))
	for side in ["left", "right", "top", "bottom"]:
		flat.set("content_margin_" + side, size * 0.18)
	button.add_theme_stylebox_override("normal", flat)
	button.add_theme_stylebox_override("hover", flat)
	button.add_theme_stylebox_override("pressed", flat)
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
	corner.position = Vector2(44, 34 + _safe_top)
	corner.add_theme_constant_override("separation", 2)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(corner)
	_distance = _label("0 м", 96)
	corner.add_child(_distance)
	_best = _label("", 40, false, Color(1, 1, 1, 0.85), 8)
	corner.add_child(_best)

	var upgrades := HBoxContainer.new()
	upgrades.add_theme_constant_override("separation", 22)
	upgrades.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_child(upgrades)
	for icon_name in ["fire_rate", "damage", "spread"]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(_icon(icon_name, 66))
		var level := _label("0", 48)
		item.add_child(level)
		upgrades.add_child(item)
		_upgrade_items.append(item)
		_upgrade_labels.append(level)

	var pause := _icon_button("pause", 124)
	pause.anchor_left = 1.0
	pause.anchor_right = 1.0
	pause.offset_left = -44 - 124
	pause.offset_right = -44
	pause.offset_top = 40 + _safe_top
	pause.offset_bottom = 40 + _safe_top + 124
	pause.pressed.connect(func(): pause_requested.emit())
	root.add_child(pause)

	_boss_box = VBoxContainer.new()
	_boss_box.anchor_left = 0.5
	_boss_box.anchor_right = 0.5
	_boss_box.offset_left = -320
	_boss_box.offset_right = 320
	_boss_box.offset_top = 330 + _safe_top
	_boss_box.add_theme_constant_override("separation", 6)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var boss_title := _label("БОСС", 50, true, Color(1.0, 0.45, 0.55))
	boss_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(boss_title)
	_boss_bar = ProgressBar.new()
	_boss_bar.custom_minimum_size = Vector2(640, 36)
	_boss_bar.show_percentage = false
	_boss_bar.max_value = 1.0
	_boss_bar.step = 0.0
	var bar_bg := _style(Color(0.08, 0.05, 0.12, 0.8), 18)
	bar_bg.set_content_margin_all(0)
	bar_bg.border_color = Style.OUTLINE
	bar_bg.set_border_width_all(4)
	var bar_fill := _style(Color(0.95, 0.25, 0.42), 18)
	bar_fill.set_content_margin_all(0)
	_boss_bar.add_theme_stylebox_override("background", bar_bg)
	_boss_bar.add_theme_stylebox_override("fill", bar_fill)
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(_boss_bar)
	_boss_box.visible = false
	root.add_child(_boss_box)

	var banner_column := _center_column(0.3, 0)
	_banner = _label("", 112)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_column.add_child(_banner)
	_banner_sub = _label("", 52, false, Color.WHITE, 10)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_column.add_child(_banner_sub)
	banner_column.modulate.a = 0.0
	root.add_child(banner_column)

	_hint = PanelContainer.new()
	var hint_style := _style(Color(0.07, 0.05, 0.16, 0.8), 34)
	hint_style.content_margin_left = 40
	hint_style.content_margin_right = 40
	_hint.add_theme_stylebox_override("panel", hint_style)
	_hint.anchor_left = 0.5
	_hint.anchor_right = 0.5
	_hint.anchor_top = 0.47
	_hint.anchor_bottom = 0.47
	_hint.offset_left = -470
	_hint.offset_right = 470
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label = _label("", 46, false, Color.WHITE, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_child(_hint_label)
	_hint.visible = false
	root.add_child(_hint)
	return root


func set_distance(meters: int) -> void:
	if meters == _shown_distance:
		return
	_shown_distance = meters
	_distance.text = "%d м" % meters


func set_best(meters: int) -> void:
	_best.text = ("Рекорд %d м" % meters) if meters > 0 else ""


func set_upgrades(levels: Array) -> void:
	for i in levels.size():
		_upgrade_labels[i].text = str(levels[i])
		_upgrade_items[i].modulate.a = 1.0 if levels[i] > 0 else 0.4


func set_boss(visible_now: bool, ratio := 1.0) -> void:
	_boss_box.visible = visible_now
	_boss_bar.value = ratio


func banner(title: String, subtitle := "", color := Color.WHITE, hold := 1.4) -> void:
	_banner.text = title
	_banner.label_settings.font_color = color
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


## Вспышка на весь экран (бомба, победа над боссом).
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
	gradient.set_color(0, Color(0.06, 0.04, 0.16, 0.8))
	gradient.set_color(1, Color(0.06, 0.04, 0.16, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	shade.texture = texture
	shade.anchor_right = 1.0
	shade.offset_bottom = 1100
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	# Касание в любом месте экрана начинает забег.
	var catcher := Control.new()
	catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	catcher.gui_input.connect(_on_menu_input)
	root.add_child(catcher)

	var column := _center_column(0.08, 4)
	column.offset_top = _safe_top
	column.add_child(_spacer(40))
	var title := _label("SQUAD", 190, true, BLUE, 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var subtitle := _label("vs SLIME", 120, true, PURPLE, 24)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	column.add_child(_spacer(24))
	var tagline := _label("Без рекламы. Честно.", 50, false, Color.WHITE, 16)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(tagline)
	column.add_child(_spacer(30))
	_menu_best = _label("", 56, true, Style.GOLD, 12)
	_menu_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_menu_best)
	root.add_child(column)

	var tap_column := _center_column(0.5)
	_tap_label = _label("Коснись, чтобы начать", 66)
	_tap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tap_column.add_child(_tap_label)
	root.add_child(tap_column)

	var toggles := _toggle_row()
	toggles.anchor_left = 0.0
	toggles.anchor_right = 1.0
	toggles.anchor_top = 1.0
	toggles.anchor_bottom = 1.0
	toggles.offset_top = -190 - _safe_bottom
	toggles.offset_bottom = -70 - _safe_bottom
	root.add_child(toggles)
	return root


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _on_menu_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		start_requested.emit()


# ---------- пауза ----------

func _build_pause() -> Control:
	var root := _screen()
	root.add_child(_dim())
	var column := _center_column(0.4, 30)
	column.offset_top = -420
	column.offset_bottom = 420
	var title := _label("ПАУЗА", 120)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	column.add_child(_spacer(30))
	var resume := _button("Продолжить", true)
	resume.pressed.connect(func(): resume_requested.emit())
	column.add_child(_centered(resume))
	var restart := _button("Заново", false)
	restart.pressed.connect(func(): restart_requested.emit())
	column.add_child(_centered(restart))
	var to_menu := _button("В меню", false)
	to_menu.pressed.connect(func(): menu_requested.emit())
	column.add_child(_centered(to_menu))
	column.add_child(_spacer(30))
	column.add_child(_toggle_row())
	root.add_child(column)
	return root


func _dim() -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.08, 0.6)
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
	var panel_style := _style(PANEL, 48)
	panel_style.content_margin_left = 60
	panel_style.content_margin_right = 60
	panel_style.content_margin_top = 50
	panel_style.content_margin_bottom = 56
	panel_style.border_color = Color(1, 1, 1, 0.12)
	panel_style.set_border_width_all(4)
	_over_panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(_over_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size = Vector2(820, 0)
	_over_panel.add_child(column)

	_over_title = _label("ОТРЯД РАЗБИТ", 76)
	_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_over_title)
	_over_distance = _label("0 м", 150, true, Color.WHITE, 26)
	_over_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_over_distance)
	_over_best = _label("", 44, false, Color(1, 1, 1, 0.8), 0)
	_over_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_over_best)
	column.add_child(_spacer(18))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 18)
	for icon_name in ["slime", "crown", "squad", "fire_rate"]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 14)
		cell.custom_minimum_size = Vector2(370, 0)
		cell.add_child(_icon(icon_name, 72))
		var value := _label("", 44, false, Color.WHITE, 0)
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.add_child(value)
		grid.add_child(cell)
		_over_stats.append(value)
	column.add_child(_centered(grid))
	column.add_child(_spacer(26))

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 22)
	var again := _button("Ещё раз", true)
	again.pressed.connect(func(): restart_requested.emit())
	buttons.add_child(_centered(again))
	var to_menu := _button("В меню", false)
	to_menu.pressed.connect(func(): menu_requested.emit())
	buttons.add_child(_centered(to_menu))
	column.add_child(buttons)
	_over_buttons = buttons
	return root


# ---------- переключение экранов ----------

func show_menu(best: int) -> void:
	_menu_best.text = ("Рекорд: %d м" % best) if best > 0 else ""
	hud.visible = false
	pause_menu.visible = false
	over_menu.visible = false
	menu.visible = true
	menu.modulate.a = 0.0
	create_tween().tween_property(menu, "modulate:a", 1.0, 0.3)


func show_hud(best: int) -> void:
	menu.visible = false
	pause_menu.visible = false
	over_menu.visible = false
	hud.visible = true
	_shown_distance = -1
	set_distance(0)
	set_best(best)
	set_upgrades([0, 0, 0])
	set_boss(false)
	hide_hint()


func show_pause() -> void:
	pause_menu.visible = true


func hide_pause() -> void:
	pause_menu.visible = false


## data: distance, best, record, kills, bosses, max_squad, upgrades
func show_game_over(data: Dictionary) -> void:
	hide_hint()
	set_boss(false)
	var record: bool = data.record
	_over_title.text = "НОВЫЙ РЕКОРД!" if record else "ОТРЯД РАЗБИТ"
	_over_title.label_settings.font_color = Style.GOLD if record else Color(1.0, 0.55, 0.6)
	_over_distance.text = "%d м" % data.distance
	_over_best.text = "" if record else "Рекорд: %d м" % data.best
	_over_stats[0].text = "Слизней: %d" % data.kills
	_over_stats[1].text = "Боссов: %d" % data.bosses
	_over_stats[2].text = "Отряд до %d" % data.max_squad
	_over_stats[3].text = "Улучшений: %d" % data.upgrades
	over_menu.visible = true
	over_menu.modulate.a = 0.0
	_over_panel.pivot_offset = _over_panel.size * 0.5
	_over_panel.scale = Vector2(0.85, 0.85)
	var tween := create_tween()
	tween.tween_property(over_menu, "modulate:a", 1.0, 0.25)
	tween.parallel().tween_property(_over_panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
