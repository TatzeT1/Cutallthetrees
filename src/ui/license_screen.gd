class_name LicenseScreen
extends Control
## Lizenz-Screen (Plan M5 Schritt 5): Mitwirkende und Lizenzen im Spiel, in fünf Reitern:
## Grafik & Geräusche, Musik (mit den CC-BY-Pflichtnennungen), Schriften (mit dem
## OFL-Volltext), Godot Engine (MIT-Lizenz) und Drittkomponenten der Engine (Urheber und
## Lizenztexte aus [method Engine.get_copyright_info] und [method Engine.get_license_info]).
## Asset-Daten kommen aus data/credits.json ([Credits]); Überschriften sind Übersetzungs-Keys.
## Links lassen sich anklicken (öffnen den Browser).

signal closed

enum Tab { ASSETS, MUSIC, FONTS, ENGINE, THIRD_PARTY }

const TAB_KEYS: PackedStringArray = [
	"LICENSE_TAB_ASSETS",
	"LICENSE_TAB_MUSIC",
	"LICENSE_TAB_FONTS",
	"LICENSE_TAB_ENGINE",
	"LICENSE_TAB_THIRD_PARTY",
]
## Abschnitte je Reiter (Keys LICENSE_SECTION_<ID>).
const TAB_SECTIONS: Array[PackedStringArray] = [
	["models", "textures", "sfx", "ambience", "own"], ["music"], ["fonts"], [], []
]
const MARGIN: float = 48.0
const COLOR_LINK: Color = Color(0.1, 0.45, 0.62)

var credits: Credits = null

var _title: Label
var _intro: Label
var _tabs: Array[Button] = []
var _text: RichTextLabel
var _back: Button
var _tab: Tab = Tab.ASSETS
var _cache: Dictionary[int, String] = {}


func _init() -> void:
	name = "LicenseScreen"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim: ColorRect = ColorRect.new()
	dim.color = MenuStyle.COLOR_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(MARGIN))
	add_child(margin)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", MenuStyle.panel_box())
	margin.add_child(panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	_title = MenuStyle.label(36, MenuStyle.COLOR_INK, 700)
	v.add_child(_title)
	_intro = MenuStyle.label(17, MenuStyle.COLOR_MUTED, 500)
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_intro)
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	v.add_child(tabs)
	var group: ButtonGroup = ButtonGroup.new()
	for i: int in TAB_KEYS.size():
		var b: Button = MenuStyle.button(0.0, MenuStyle.COLOR_PAPER_DARK, 18)
		b.name = "Tab%d" % i
		b.custom_minimum_size = Vector2(0, 46)
		b.toggle_mode = true
		b.button_group = group
		MenuStyle.style_button(b, MenuStyle.COLOR_PAPER_DARK)
		b.add_theme_stylebox_override("pressed", _tab_pressed_box())
		b.add_theme_stylebox_override("hover_pressed", _tab_pressed_box())
		b.pressed.connect(select_tab.bind(i))
		tabs.add_child(b)
		_tabs.append(b)
	var page: PanelContainer = PanelContainer.new()
	var page_box: StyleBoxFlat = MenuStyle.panel_box(Color(1, 1, 1, 0.92), 16)
	page_box.border_width_left = 3
	page_box.border_width_right = 3
	page_box.border_width_top = 3
	page_box.border_width_bottom = 3
	page_box.shadow_size = 0
	page_box.content_margin_left = 18.0
	page_box.content_margin_right = 8.0
	page_box.content_margin_top = 12.0
	page_box.content_margin_bottom = 12.0
	page.add_theme_stylebox_override("panel", page_box)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(page)
	_text = RichTextLabel.new()
	_text.name = "Text"
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_text.bbcode_enabled = true
	_text.scroll_active = true
	_text.selection_enabled = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_override("normal_font", MenuStyle.font(400))
	_text.add_theme_font_override("bold_font", MenuStyle.font(650))
	_text.add_theme_font_override("italics_font", MenuStyle.font(400))
	_text.add_theme_font_override("mono_font", MenuStyle.font(400))
	_text.add_theme_font_size_override("normal_font_size", 18)
	_text.add_theme_font_size_override("bold_font_size", 19)
	_text.add_theme_font_size_override("italics_font_size", 17)
	_text.add_theme_font_size_override("mono_font_size", 15)
	_text.add_theme_color_override("default_color", MenuStyle.COLOR_INK)
	_text.meta_clicked.connect(_on_meta_clicked)
	page.add_child(_text)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(foot)
	_back = MenuStyle.button(200.0, MenuStyle.COLOR_SUN, 20)
	_back.name = "BackButton"
	_back.pressed.connect(close)
	foot.add_child(_back)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(get_node("Margin") as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_cache.clear()
		_fill_texts()


func open(tab: Tab = Tab.ASSETS) -> void:
	if credits == null:
		credits = Credits.load_file()
		if not credits.is_valid():
			push_error("Lizenz-Screen: data/credits.json ungültig: %s" % str(credits.errors))
	visible = true
	select_tab(tab)


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func current_tab() -> Tab:
	return _tab


## Zeigt Reiter [param tab] (Text wird beim ersten Mal gebaut und zwischengespeichert).
func select_tab(tab: int) -> void:
	_tab = clampi(tab, 0, TAB_KEYS.size() - 1) as Tab
	for i: int in _tabs.size():
		_tabs[i].set_pressed_no_signal(i == _tab)
	_text.text = text_for(_tab)
	_text.scroll_to_line(0)


## BBCode-Text eines Reiters (auch für Tests).
func text_for(tab: Tab) -> String:
	if _cache.has(tab):
		return _cache[tab]
	if credits == null:
		credits = Credits.load_file()
	var out: String = ""
	match tab:
		Tab.ENGINE:
			out = _engine_text()
		Tab.THIRD_PARTY:
			out = _third_party_text()
		_:
			out = _credits_text(TAB_SECTIONS[tab])
			if tab == Tab.MUSIC:
				out = _p(tr("LICENSE_MUSIC_INTRO")) + out
			elif tab == Tab.FONTS:
				out += _font_licenses()
	_cache[tab] = out
	return out


func _credits_text(sections: PackedStringArray) -> String:
	var out: String = ""
	for sid: String in sections:
		var list: Array[Credits.Entry] = credits.section(sid)
		if list.is_empty():
			continue
		out += (
			"[font_size=22][b]%s[/b][/font_size]\n" % _esc(tr("LICENSE_SECTION_" + sid.to_upper()))
		)
		for e: Credits.Entry in list:
			out += _entry_text(e)
		out += "\n"
	return out


func _entry_text(e: Credits.Entry) -> String:
	var title: String = tr(e.title_key) if e.title_key != "" else e.title
	var author: String = tr(e.author_key) if e.author_key != "" else e.author
	var line: String = "[b]%s[/b] – %s\n" % [_esc(title), _esc(author)]
	var meta: PackedStringArray = [tr("LICENSE_FIELD_LICENSE") % _link(e.license, e.license_url)]
	if e.url != "":
		meta.append(tr("LICENSE_FIELD_SOURCE") % _link(e.url, e.url))
	line += "[indent]%s[/indent]\n" % "  ·  ".join(meta)
	if e.attribution != "":
		line += "[indent][i]%s[/i][/indent]\n" % _esc(e.attribution)
	return line + "[font_size=8]\n[/font_size]"


func _font_licenses() -> String:
	var out: String = ""
	for path: String in credits.license_files():
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			continue
		out += "[font_size=20][b]%s[/b][/font_size]\n" % _esc(path.get_file())
		out += "[code]%s[/code]\n\n" % _esc(text.strip_edges())
	return out


func _engine_text() -> String:
	var out: String = _p(
		tr("LICENSE_ENGINE_INTRO") % _esc(str(Engine.get_version_info()["string"]))
	)
	out += _p(_link("https://godotengine.org/license", "https://godotengine.org/license"))
	out += "[code]%s[/code]\n" % _esc(Engine.get_license_text().strip_edges())
	return out


func _third_party_text() -> String:
	var out: String = _p(tr("LICENSE_THIRD_PARTY_INTRO"))
	for comp: Dictionary in Engine.get_copyright_info():
		out += "[b]%s[/b]\n" % _esc(str(comp.get("name", "")))
		for part: Dictionary in comp.get("parts", []) as Array:
			var holders: PackedStringArray = []
			for c: Variant in part.get("copyright", []) as Array:
				holders.append("© " + str(c))
			out += (
				"[indent]%s  ·  %s[/indent]\n"
				% [
					_esc(", ".join(holders)),
					_esc(tr("LICENSE_FIELD_LICENSE") % str(part.get("license", "")))
				]
			)
	out += "\n"
	var texts: Dictionary = Engine.get_license_info()
	var names: Array = texts.keys()
	names.sort()
	for n: Variant in names:
		out += "[font_size=20][b]%s[/b][/font_size]\n" % _esc(str(n))
		out += "[code]%s[/code]\n\n" % _esc(str(texts[n]).strip_edges())
	return out


func _fill_texts() -> void:
	_title.text = tr("LICENSE_TITLE")
	_intro.text = tr("LICENSE_INTRO")
	for i: int in _tabs.size():
		_tabs[i].text = tr(TAB_KEYS[i])
	_back.text = tr("LICENSE_BACK")
	if visible:
		select_tab(_tab)


func _on_meta_clicked(meta: Variant) -> void:
	var url: String = str(meta)
	if url.begins_with("http"):
		OS.shell_open(url)


func _tab_pressed_box() -> StyleBoxFlat:
	var s: StyleBoxFlat = MenuStyle.button_box(MenuStyle.COLOR_SUN, 1)
	s.content_margin_top += 4.0
	return s


func _p(text: String) -> String:
	return text + "\n\n"


func _link(text: String, url: String) -> String:
	if not url.begins_with("http"):
		return _esc(text)
	return "[url=%s][color=#%s]%s[/color][/url]" % [url, COLOR_LINK.to_html(false), _esc(text)]


## BBCode-Klammern im Text maskieren.
static func _esc(text: String) -> String:
	return text.replace("[", "[lb]")
