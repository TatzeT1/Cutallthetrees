class_name ShopStyle
extends RefCounted
## Gemeinsame Farben, Rahmen und Bausteine für das Shop-Panel (M2 Teil B).
## Nur Darstellung; Inhalte kommen aus [ShopModel].

const COLOR_TEXT: Color = Color(0.93, 0.94, 0.9, 1)
const COLOR_MUTED: Color = Color(0.7, 0.75, 0.69, 1)
const COLOR_LOCKED: Color = Color(0.55, 0.58, 0.54, 1)
const COLOR_ACCENT: Color = Color(1, 0.86, 0.45, 1)
const COLOR_GOOD: Color = Color(0.62, 0.9, 0.55, 1)
const COLOR_ROW: Color = Color(0.11, 0.15, 0.12, 0.92)
const COLOR_ROW_LOCKED: Color = Color(0.09, 0.1, 0.09, 0.8)
const COLOR_ROW_CHOSEN: Color = Color(0.14, 0.26, 0.14, 0.95)
const COLOR_BORDER: Color = Color(0.86, 0.62, 0.32, 0.55)
const TOOLTIP_WIDTH: float = 380.0

const ICON_LOCK: Texture2D = preload("res://assets/icons/lock.svg")


## Hintergrund einer Zeile oder Karte.
static func box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 6) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.set_border_width_all(1)
		s.border_color = border
	s.content_margin_left = 10.0
	s.content_margin_right = 10.0
	s.content_margin_top = 7.0
	s.content_margin_bottom = 7.0
	return s


## Label ohne automatische Übersetzung (Texte werden im Code mit tr() gesetzt).
static func label(size: int, color: Color = COLOR_TEXT, wrapped: bool = false) -> Label:
	var l: Label = Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrapped:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Ohne Mindestbreite misst ein umbrechendes Label im Container 0 px.
		l.custom_minimum_size = Vector2(60, 0)
	return l


## Kauf-Button mit fester Mindestbreite.
static func buy_button(min_width: float) -> Button:
	var b: Button = Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(min_width, 34)
	b.add_theme_font_size_override("font_size", 15)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	style_button(b)
	return b


## Kauf- und Umschalt-Buttons: bezahlbar = warmer Akzent, gesperrt = dunkel und grau.
## Bei Umschaltern ([member BaseButton.toggle_mode]) markiert „pressed“ die aktive Wahl.
static func style_button(b: Button) -> void:
	var normal: StyleBoxFlat = box(Color(0.36, 0.27, 0.11, 0.95), COLOR_BORDER, 5)
	var hover: StyleBoxFlat = box(Color(0.48, 0.36, 0.14, 1.0), COLOR_ACCENT, 5)
	var pressed: StyleBoxFlat = box(Color(0.6, 0.44, 0.16, 1.0), COLOR_ACCENT, 5)
	var disabled: StyleBoxFlat = box(Color(0.1, 0.12, 0.1, 0.85), Color(1, 1, 1, 0.08), 5)
	for s: StyleBoxFlat in [normal, hover, pressed, disabled]:
		s.content_margin_top = 4.0
		s.content_margin_bottom = 4.0
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_color", COLOR_TEXT)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))
	b.add_theme_color_override("font_disabled_color", COLOR_LOCKED)


## Tooltip mit Zeilenumbruch und fester Breite (statt einer endlos breiten Zeile).
static func tooltip(text: String) -> Control:
	var l: Label = label(14, COLOR_TEXT, true)
	l.text = text
	l.custom_minimum_size = Vector2(TOOLTIP_WIDTH, 0)
	return l


## Effekt-Zeile übersetzen: tr(key) % ([tr(target),] wert).
static func effect_text(line: ShopModel.EffectLine) -> String:
	if line.target_key != "":
		return (
			TranslationServer.translate(line.key)
			% [TranslationServer.translate(line.target_key), line.value_text]
		)
	return TranslationServer.translate(line.key) % line.value_text


## Alle Effekt-Zeilen, mit „ · “ verbunden (für die Kurzzeile in der Liste).
static func effects_joined(lines: Array[ShopModel.EffectLine], sep: String = "  ·  ") -> String:
	var parts: PackedStringArray = []
	for l: ShopModel.EffectLine in lines:
		parts.append(effect_text(l))
	return sep.join(parts)


## Voraussetzungs-Text „Voraussetzung: 10 × Tagelöhner (vorhanden: 3)“.
static func req_text(fmt: NumberFormat, req_key: String, count: int, have: int) -> String:
	return (
		TranslationServer.translate("SHOP_LOCKED_REQ")
		% [fmt.integer(count), TranslationServer.translate(req_key), fmt.integer(have)]
	)
