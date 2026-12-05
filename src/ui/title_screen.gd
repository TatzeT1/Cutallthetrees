class_name TitleScreen
extends Control
## Hauptmenü beim Start (M5.6b): Titelbild (eines von fünf aus `assets/ui/backgrounds/`, zufällig
## gewählt, sehr langsamer zentrierter Zoom; der Ladebildschirm würfelt neu), Schriftzug, sechs
## Knöpfe im Cartoon-Stil ([MenuStyle]):
## - Neues Spiel: Platz wählen ([SaveSlotsPanel] Ansicht NEW, warnt vor dem Überschreiben),
## - Spiel laden: Spielstand-Plätze mit Datum und Fortschritt (Ansicht LOAD, Löschen möglich),
## - Spiel beitreten: bis zum Koop-Update (M6.5) ausgeblendet,
## - Einstellungen: dasselbe [SettingsMenu] wie im Spiel (Ton, Grafik, Lizenzen),
## - Lizenzen: der [LicenseScreen],
## - Beenden.
## Solange eine Unterseite offen ist, ist das Knopf-Panel ausgeblendet (sonst schaute es unter
## kürzeren Dialogen hervor, Paket Q H3).
## Das Menü startet selbst keine Partie, sondern meldet [signal start_requested]; die Wurzel-Szene
## ([App]) ruft den GameManager und wechselt in die Spielszene. Musik und Regenwald-Ambiente
## laufen über [method AudioManager.attach_menu].

signal start_requested(slot: int, fresh: bool)
signal quit_requested

## Hintergründe für Hauptmenü und Ladebildschirm; jede Anzeige wählt zufällig eines davon.
const BG_PATHS: Array[String] = [
	"res://assets/ui/backgrounds/title_bg.jpg",
	"res://assets/ui/backgrounds/bg_night.jpg",
	"res://assets/ui/backgrounds/bg_factory.jpg",
	"res://assets/ui/backgrounds/bg_aerial.jpg",
	"res://assets/ui/backgrounds/bg_boardroom.jpg",
]
const PANEL_WIDTH: float = 430.0
## Ruhiger Zoom auf die Bildmitte (Playtest 2026-11-30: der seitliche Schwenk wirkte wackelig):
## Periode (s) und Zoom-Bereich.
const PAN_PERIOD_S: float = 120.0
const ZOOM_MIN: float = 1.02
const ZOOM_MAX: float = 1.06
const COLOR_TITLE: Color = Color(1.0, 0.84, 0.3)

var settings: SettingsMenu = null
var license_screen: LicenseScreen = null
var slots_panel: SaveSlotsPanel = null
## Laufzeit für den Schwenk (Screenshots setzen sie fest).
var pan_time: float = 0.0
## false: der Schwenk steht (Screenshots).
var animate: bool = true

## Index in [constant BG_PATHS] des gezeigten Hintergrunds.
var bg_index: int = 0

var _bg: TextureRect
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _title: Label
var _tagline: Label
var _menu_box: Control
var _buttons: Dictionary[String, Button] = {}
var _footer: Label
var _old_hint: Label
var _version: Label
var _loading: Control
var _loading_label: Label
var _infos: Array[SaveSlots.SlotInfo] = []


func _init() -> void:
	name = "TitleScreen"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg = TextureRect.new()
	_bg.name = "Background"
	_rng.randomize()
	set_background(_rng.randi_range(0, BG_PATHS.size() - 1))
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	add_child(_shade())
	_build_title()
	_build_menu()
	_build_footer()
	_build_loading()
	settings = SettingsMenu.new()
	add_child(settings)
	license_screen = LicenseScreen.new()
	add_child(license_screen)
	slots_panel = SaveSlotsPanel.new()
	slots_panel.new_game_requested.connect(_on_new_game)
	slots_panel.load_requested.connect(_on_load)
	slots_panel.delete_requested.connect(_on_delete)
	add_child(slots_panel)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings.set_quality(GraphicsQuality.load_from(AudioManager.settings_path))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.attach_menu(self)
	reload_slots()
	_fill_texts()
	resized.connect(_layout_bg)
	_layout_bg()


func _exit_tree() -> void:
	AudioManager.detach(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill_texts()


func _process(delta: float) -> void:
	_sync_menu()
	if animate:
		pan_time += delta
		_layout_bg()


## Esc schließt die offene Unterseite (Einstellungen und Lizenzen schließen sich selbst).
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(PauseMenu.ACTION_TOGGLE):
		return
	if slots_panel.visible:
		slots_panel.close()
		get_viewport().set_input_as_handled()
	elif license_screen.visible:
		license_screen.close()
		get_viewport().set_input_as_handled()


## Knopf nach Kurzname (New, Load, Join, Settings, Licenses, Quit) für Tests und Smoke-Test.
func button(id: String) -> Button:
	return _buttons.get(id, null)


## Platz-Infos neu aus den Dateien lesen ([SaveSlots], ohne Offline-Rechnung). Ein alter
## Einzelstand wird vorher nach Platz 1 übernommen, damit er im Menü sichtbar ist.
func reload_slots() -> void:
	SaveManager.migrate_legacy_slot()
	var list: Array[SaveSlots.SlotInfo] = []
	if GameManager.ensure_defs():
		list = SaveManager.slots.infos(GameManager.defs)
	set_infos(list)


## Platz-Infos setzen (Screenshots zeigen feste Beispieldaten).
func set_infos(list: Array[SaveSlots.SlotInfo]) -> void:
	_infos = list
	slots_panel.refresh(list)
	_buttons["Load"].disabled = not SaveSlots.any_used(list)
	_old_hint.visible = SaveSlots.any_too_old(list)


func open_new_game() -> void:
	slots_panel.refresh(_infos)
	slots_panel.open(SaveSlotsPanel.Mode.NEW)
	_sync_menu()


func open_load_game() -> void:
	slots_panel.refresh(_infos)
	slots_panel.open(SaveSlotsPanel.Mode.LOAD)
	_sync_menu()


func open_settings() -> void:
	settings.open()
	_sync_menu()


func open_licenses() -> void:
	license_screen.open()
	_sync_menu()


## true, solange eine Unterseite (Plätze, Einstellungen, Lizenzen) offen ist.
func subpage_open() -> bool:
	return slots_panel.visible or settings.visible or license_screen.visible


## true, solange das Knopf-Panel zu sehen ist (nicht unter Unterseiten und Ladeanzeige).
func menu_shown() -> bool:
	return _menu_box.visible


func _sync_menu() -> void:
	_menu_box.visible = not subpage_open() and not _loading.visible


## Zeigt „Akten werden angelegt …“, bis die Spielszene steht.
func show_loading() -> void:
	slots_panel.visible = false
	set_background(random_other_background())
	_loading.visible = true
	_sync_menu()


## Zeigt den Hintergrund [param index] aus [constant BG_PATHS] (Screenshots setzen ihn fest).
func set_background(index: int) -> void:
	bg_index = posmod(index, BG_PATHS.size())
	_bg.texture = ToonTheme.ui_texture(BG_PATHS[bg_index])


## Ein zufälliger Hintergrund, der nicht der gerade gezeigte ist.
func random_other_background() -> int:
	return posmod(bg_index + _rng.randi_range(1, BG_PATHS.size() - 1), BG_PATHS.size())


func hide_loading() -> void:
	_loading.visible = false


func is_loading() -> bool:
	return _loading.visible


func _on_new_game(slot: int) -> void:
	show_loading()
	start_requested.emit(slot, true)


func _on_load(slot: int) -> void:
	show_loading()
	start_requested.emit(slot, false)


func _on_delete(slot: int) -> void:
	SaveManager.slots.delete(slot)
	reload_slots()


func _on_quit() -> void:
	quit_requested.emit()


# --- Aufbau ------------------------------------------------------------------------------


## Weicher Verlauf nach unten, damit Fußzeile und Knöpfe auf dem bunten Bild lesbar bleiben.
func _shade() -> TextureRect:
	var g: Gradient = Gradient.new()
	g.set_color(0, Color(MenuStyle.COLOR_INK, 0.0))
	g.set_color(1, Color(MenuStyle.COLOR_INK, 0.45))
	g.set_offset(0, 0.55)
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 8
	tex.height = 128
	var shade: TextureRect = TextureRect.new()
	shade.name = "Shade"
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	return shade


func _build_title() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "TitleBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", -6)
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -620.0
	box.offset_right = 620.0
	box.offset_top = 34.0
	box.offset_bottom = 230.0
	add_child(box)
	_title = MenuStyle.label(96, COLOR_TITLE, 700)
	_title.name = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_outline_color", MenuStyle.COLOR_INK)
	_title.add_theme_constant_override("outline_size", 26)
	_title.add_theme_color_override("font_shadow_color", Color(MenuStyle.COLOR_INK, 0.9))
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.add_theme_constant_override("shadow_offset_y", 10)
	_title.add_theme_constant_override("shadow_outline_size", 26)
	box.add_child(_title)
	var ribbon: CenterContainer = CenterContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(ribbon)
	var plate: PanelContainer = PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = MenuStyle.panel_box(MenuStyle.COLOR_PAPER, 18)
	style.content_margin_top = 6.0
	style.content_margin_bottom = 8.0
	style.content_margin_left = 26.0
	style.content_margin_right = 26.0
	plate.add_theme_stylebox_override("panel", style)
	plate.rotation_degrees = -1.5
	ribbon.add_child(plate)
	_tagline = MenuStyle.label(24, MenuStyle.COLOR_INK, 600)
	_tagline.name = "Tagline"
	plate.add_child(_tagline)
	plate.resized.connect(func() -> void: plate.pivot_offset = plate.size * 0.5)


func _build_menu() -> void:
	var center: CenterContainer = CenterContainer.new()
	center.name = "MenuCenter"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.anchor_left = 0.0
	center.anchor_right = 1.0
	center.anchor_top = 0.0
	center.anchor_bottom = 1.0
	center.offset_top = 250.0
	center.offset_bottom = -54.0
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "MenuPanel"
	var style: StyleBoxFlat = MenuStyle.panel_box()
	style.content_margin_top = 24.0
	style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	center.add_child(panel)
	_menu_box = panel
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	for spec: Array in [
		["New", MenuStyle.COLOR_SUN, open_new_game],
		["Load", MenuStyle.COLOR_LEAF, open_load_game],
		["Join", MenuStyle.COLOR_PAPER_DARK, Callable()],
		["Settings", MenuStyle.COLOR_TEAL, open_settings],
		["Licenses", MenuStyle.COLOR_TEAL, open_licenses],
		["Quit", MenuStyle.COLOR_CORAL, _on_quit],
	]:
		var b: Button = MenuStyle.button(PANEL_WIDTH - 60.0, spec[1] as Color, 24)
		b.name = (spec[0] as String) + "Button"
		b.custom_minimum_size.y = 56.0
		var action: Callable = spec[2]
		if action.is_valid():
			b.pressed.connect(action)
		v.add_child(b)
		_buttons[spec[0] as String] = b
	# Koop folgt in M6.5. Bis dahin ist der Knopf ausgeblendet (Paket Q, M7: ein ausgegrauter
	# Knopf mit schräger Plakette wirkte im ersten Bild wie ein unfertiger Platzhalter).
	var join: Button = _buttons["Join"]
	join.disabled = true
	join.visible = false


func _build_footer() -> void:
	_footer = MenuStyle.label(17, MenuStyle.COLOR_PAPER, 600)
	_footer.name = "Footer"
	_footer.add_theme_color_override("font_outline_color", MenuStyle.COLOR_INK)
	_footer.add_theme_constant_override("outline_size", 6)
	_footer.anchor_left = 0.0
	_footer.anchor_right = 1.0
	_footer.anchor_top = 1.0
	_footer.anchor_bottom = 1.0
	_footer.offset_left = 24.0
	_footer.offset_right = -24.0
	_footer.offset_top = -40.0
	_footer.offset_bottom = -12.0
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(_footer)
	_old_hint = MenuStyle.label(17, MenuStyle.COLOR_PAPER, 600)
	_old_hint.name = "OldSaveHint"
	_old_hint.add_theme_color_override("font_outline_color", MenuStyle.COLOR_INK)
	_old_hint.add_theme_constant_override("outline_size", 6)
	_old_hint.anchor_left = 0.0
	_old_hint.anchor_right = 1.0
	_old_hint.anchor_top = 1.0
	_old_hint.anchor_bottom = 1.0
	_old_hint.offset_left = 24.0
	_old_hint.offset_right = -24.0
	_old_hint.offset_top = -72.0
	_old_hint.offset_bottom = -44.0
	_old_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_old_hint.visible = false
	add_child(_old_hint)
	_version = MenuStyle.label(17, MenuStyle.COLOR_PAPER, 600)
	_version.name = "Version"
	_version.add_theme_color_override("font_outline_color", MenuStyle.COLOR_INK)
	_version.add_theme_constant_override("outline_size", 6)
	_version.anchor_left = 0.0
	_version.anchor_right = 1.0
	_version.anchor_top = 1.0
	_version.anchor_bottom = 1.0
	_version.offset_left = 24.0
	_version.offset_right = -24.0
	_version.offset_top = -40.0
	_version.offset_bottom = -12.0
	_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_version)


func _build_loading() -> void:
	_loading = ColorRect.new()
	_loading.name = "Loading"
	(_loading as ColorRect).color = MenuStyle.COLOR_DIM
	_loading.visible = false
	_loading.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_loading)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuStyle.panel_box())
	center.add_child(panel)
	_loading_label = MenuStyle.label(30, MenuStyle.COLOR_INK, 700)
	panel.add_child(_loading_label)


## Ruhiger Zoom auf die Bildmitte (Ken-Burns ohne seitliches Gleiten), ohne Ränder.
func _layout_bg() -> void:
	var t: float = TAU * pan_time / PAN_PERIOD_S
	var zoom: float = lerpf(ZOOM_MIN, ZOOM_MAX, 0.5 - 0.5 * cos(t))
	var extra: Vector2 = size * (zoom - 1.0)
	_bg.size = size * zoom
	_bg.position = -extra * 0.5


func _fill_texts() -> void:
	_title.text = tr("TITLE_GAME")
	_tagline.text = tr("TITLE_TAGLINE")
	_buttons["New"].text = tr("TITLE_NEW_GAME")
	_buttons["Load"].text = tr("TITLE_LOAD_GAME")
	_buttons["Join"].text = tr("TITLE_JOIN_GAME")
	_buttons["Join"].tooltip_text = tr("TITLE_JOIN_TOOLTIP")
	_buttons["Settings"].text = tr("TITLE_SETTINGS")
	_buttons["Licenses"].text = tr("TITLE_LICENSES")
	_buttons["Quit"].text = tr("TITLE_QUIT")
	_footer.text = tr("TITLE_FOOTER")
	_old_hint.text = tr("TITLE_OLD_SAVE")
	_version.text = (
		tr("TITLE_VERSION") % str(ProjectSettings.get_setting("application/config/version"))
	)
	_loading_label.text = tr("TITLE_LOADING")
