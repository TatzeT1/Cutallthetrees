extends GutTest
## Einstellungsmenü und Lizenz-Screen (M5 Schritt 4/5): Esc öffnet und schließt, Regler
## wirken sofort und werden beim Schließen gespeichert, der Lizenz-Screen zeigt alle
## Pflichtnennungen, die OFL, die Godot-Lizenz und die Drittkomponenten der Engine.

const TEST_SETTINGS: String = "user://test_menu_settings.cfg"

var _old_path: String = ""
var _old_volumes: Dictionary = {}


func before_each() -> void:
	_old_path = AudioManager.settings_path
	_old_volumes = AudioManager.volumes.to_dict()
	AudioManager.settings_path = TEST_SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	TranslationServer.set_locale("de")


func after_each() -> void:
	AudioManager.settings_path = _old_path
	for id: String in AudioMix.VOLUME_IDS:
		AudioManager.set_volume(id, _old_volumes[id] as float)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))


func _menu() -> SettingsMenu:
	var m: SettingsMenu = SettingsMenu.new()
	add_child_autofree(m)
	return m


func _esc() -> InputEventAction:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = SettingsMenu.ACTION_TOGGLE
	ev.pressed = true
	return ev


## M5.6b: Die Einstellungen sind eine Unterseite (Esc-Menü bzw. Hauptmenü): Esc schließt sie,
## öffnet sie aber nicht.
func test_esc_closes_but_does_not_open() -> void:
	var m: SettingsMenu = _menu()
	watch_signals(m)
	m._unhandled_input(_esc())
	assert_false(m.is_open(), "Esc öffnet nicht")
	m.open()
	assert_true(m.is_open())
	assert_signal_emitted(m, "opened")
	m._unhandled_input(_esc())
	assert_false(m.is_open(), "Esc schließt")
	assert_signal_emitted(m, "closed")


func test_sliders_apply_and_save_on_close() -> void:
	var m: SettingsMenu = _menu()
	m.open()
	assert_eq(m.slider(AudioMix.VOL_MUSIC).value, roundf(AudioManager.volume("music") * 100.0))
	m.set_slider(AudioMix.VOL_MUSIC, 0.2)
	m.set_slider(AudioMix.VOL_AMBIENCE, 0.0)
	assert_almost_eq(AudioManager.volume(AudioMix.VOL_MUSIC), 0.2, 1e-5, "wirkt sofort")
	assert_almost_eq(AudioManager.bus_db(AudioMix.VOL_MUSIC), AudioMix.slider_to_db(0.2), 0.01)
	assert_false(FileAccess.file_exists(TEST_SETTINGS), "gespeichert wird beim Schließen")
	m.close()
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(TEST_SETTINGS), OK, "gespeichert")
	assert_almost_eq(cfg.get_value("audio", "music", 1.0) as float, 0.2, 1e-5)
	assert_eq(cfg.get_value("audio", "ambience", 1.0) as float, 0.0)


func test_texts_are_translated() -> void:
	var m: SettingsMenu = _menu()
	m.open()
	var labels: Array[Node] = m.find_children("*", "Label", true, false)
	var texts: PackedStringArray = []
	for l: Node in labels:
		texts.append((l as Label).text)
	assert_true(texts.has("Einstellungen"), "Titel")
	assert_true(texts.has("Gesamtlautstärke"))
	for t: String in texts:
		assert_false(t.begins_with("MENU_") or t.begins_with("LICENSE_"), "Key übersetzt: %s" % t)


func test_license_screen_from_menu() -> void:
	var m: SettingsMenu = _menu()
	m.open()
	m.show_licenses()
	assert_true(m.license_screen.visible)
	m._unhandled_input(_esc())
	assert_false(m.license_screen.visible, "Esc schließt zuerst die Lizenzen")
	assert_true(m.is_open(), "Menü bleibt offen")


func test_license_tabs_contain_required_notices() -> void:
	var m: SettingsMenu = _menu()
	var ls: LicenseScreen = m.license_screen
	ls.open()
	var assets: String = ls.text_for(LicenseScreen.Tab.ASSETS)
	for needle: String in [
		"Quaternius", "Kenney", "KayKit", "poly.pizza", "Poly by Google", "CC BY 3.0", "ambientCG"
	]:
		assert_true(assets.contains(needle), "Grafik & Geräusche: %s" % needle)
	assert_true(assets.contains("rubberduck") and assets.contains("druki"), "Geräusche")
	assert_true(assets.contains("Eigene Werke"), "eigene Werke übersetzt")
	var music: String = ls.text_for(LicenseScreen.Tab.MUSIC)
	assert_eq(music.count("Kevin MacLeod (incompetech.com)\nLicensed under Creative Commons"), 6)
	assert_true(music.contains("Pro Sensory"))
	var fonts: String = ls.text_for(LicenseScreen.Tab.FONTS)
	assert_true(fonts.contains("Fredoka") and fonts.contains("Baloo"))
	assert_true(fonts.contains("SIL OPEN FONT LICENSE"), "OFL-Volltext")
	var engine: String = ls.text_for(LicenseScreen.Tab.ENGINE)
	assert_true(engine.contains("Permission is hereby granted"), "MIT-Lizenz")
	assert_true(engine.contains("Godot Engine"))
	var third: String = ls.text_for(LicenseScreen.Tab.THIRD_PARTY)
	var info: Array[Dictionary] = Engine.get_copyright_info()
	assert_true(third.contains(str(info[info.size() - 1]["name"])), "alle Komponenten")
	assert_gt(third.length(), 50000, "Lizenztexte der Engine")
	for tab: int in LicenseScreen.TAB_KEYS.size():
		ls.select_tab(tab)
		assert_eq(ls.current_tab(), tab)
		assert_gt(ls.text_for(tab as LicenseScreen.Tab).length(), 200, "Reiter %d gefüllt" % tab)


## M5.5 Teil 6: Grafik-Stufe umschalten wirkt sofort (Signal) und wird beim Schließen gespeichert.
func test_quality_button_cycles_and_saves_on_close() -> void:
	var m: SettingsMenu = _menu()
	watch_signals(m)
	m.open()
	var button: Button = m.find_child("QualityButton", true, false) as Button
	assert_not_null(button)
	assert_eq(button.text, tr("MENU_GFX_HIGH"))
	button.pressed.emit()
	assert_eq(m.quality.level, GraphicsQuality.MEDIUM)
	assert_eq(button.text, tr("MENU_GFX_MEDIUM"))
	button.pressed.emit()
	assert_eq(m.quality.level, GraphicsQuality.LOW)
	assert_eq(button.text, tr("MENU_GFX_LOW"))
	assert_signal_emitted(m, "quality_changed")
	assert_false(FileAccess.file_exists(TEST_SETTINGS), "gespeichert erst beim Schließen")
	m.close()
	assert_eq(GraphicsQuality.load_from(TEST_SETTINGS).level, GraphicsQuality.LOW)
	m.set_quality(GraphicsQuality.new())
	assert_eq(button.text, tr("MENU_GFX_HIGH"), "set_quality zeigt die Stufe")
