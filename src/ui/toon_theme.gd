class_name ToonTheme
extends RefCounted
## Cartoon-Theme für HUD, Wachstumsstrategie und Dialoge (M5.5 Teil 5, Konzept 8.1): runde,
## fette Schrift (Fredoka, OFL), cremefarbene Flächen mit dicker dunkler Kontur, Eckenradius
## 14 und hartem Schlagschatten ohne Weichzeichner, kräftige Pfadfarben. Erzeugt das [Theme]
## im Code (keine .tres-Datei) und bietet Bausteine für Karten, Knöpfe, Tasten-Kappen und
## Texte über der Welt. Ersetzt den dunklen Shop-Stil aus M2 (shop_style.gd).
##
## Kontur in Tinten-Dunkelblau statt Dunkelbraun (Konzept 8.1): passt zu den gelieferten
## Comic-Icons (assets/ui/), deren Konturen dunkelblau sind, und zu Menü und Lizenz-Screen.

const COLOR_INK: Color = MenuStyle.COLOR_INK
const COLOR_PAPER: Color = MenuStyle.COLOR_PAPER
const COLOR_PAPER_DARK: Color = MenuStyle.COLOR_PAPER_DARK
## Texte auf Papier.
const COLOR_TEXT: Color = MenuStyle.COLOR_INK
const COLOR_MUTED: Color = Color(0.36, 0.38, 0.5, 1)
const COLOR_LOCKED: Color = Color(0.55, 0.56, 0.62, 1)
## Hervorhebung auf Papier (Geld, Titel): kräftiges Orange.
const COLOR_ACCENT: Color = Color(0.86, 0.42, 0.06, 1)
const COLOR_GOOD: Color = Color(0.2, 0.55, 0.16, 1)
const COLOR_BAD: Color = Color(0.82, 0.24, 0.18, 1)
## Rahmen, Trennlinien.
const COLOR_BORDER: Color = MenuStyle.COLOR_INK
## Zeilen in Listen (leicht dunkleres Papier), gesperrt, gewählt.
const COLOR_ROW: Color = Color(0.99, 0.93, 0.8, 1)
const COLOR_ROW_LOCKED: Color = Color(0.9, 0.88, 0.84, 1)
const COLOR_ROW_CHOSEN: Color = Color(0.83, 0.94, 0.7, 1)
## Pfadfarben der Wachstumsstrategie (Konzept 7.1).
const COLOR_WORKFORCE: Color = Color(0.42, 0.78, 0.28, 1)
const COLOR_EFFICIENCY: Color = Color(1.0, 0.78, 0.2, 1)
const COLOR_LOGISTICS: Color = Color(0.86, 0.62, 0.26, 1)
const COLOR_FORESTRY: Color = Color(0.2, 0.72, 0.42, 1)
const COLOR_FACTORY: Color = Color(0.98, 0.46, 0.38, 1)
const COLOR_CHARACTER: Color = Color(0.36, 0.7, 0.96, 1)
const COLOR_HQ: Color = Color(0.56, 0.52, 0.92, 1)
const COLOR_SUN: Color = MenuStyle.COLOR_SUN
const COLOR_CORAL: Color = MenuStyle.COLOR_CORAL
const COLOR_TEAL: Color = MenuStyle.COLOR_TEAL
const COLOR_LEAF: Color = MenuStyle.COLOR_LEAF
const OUTLINE: int = 4
const RADIUS: int = 14
const SHADOW: int = 4
const TOOLTIP_WIDTH: float = 380.0

const ICON_LOCK: Texture2D = preload("res://assets/icons/lock.svg")

static var _theme: Theme = null
static var _textures: Dictionary[String, Texture2D] = {}


## Farbe eines Pfads der Wachstumsstrategie.
static func path_color(path: String) -> Color:
	match path:
		SkillTree.PATH_WORKFORCE:
			return COLOR_WORKFORCE
		SkillTree.PATH_EFFICIENCY:
			return COLOR_EFFICIENCY
		SkillTree.PATH_LOGISTICS:
			return COLOR_LOGISTICS
		SkillTree.PATH_FORESTRY:
			return COLOR_FORESTRY
		SkillTree.PATH_FACTORY:
			return COLOR_FACTORY
		SkillTree.PATH_CHARACTER:
			return COLOR_CHARACTER
	return COLOR_HQ


## Fredoka in der Strichstärke [param weight].
static func font(weight: int = 600) -> Font:
	return MenuStyle.font(weight)


## Das gemeinsame Theme (einmal gebaut): Schrift, Papier-Flächen, Knöpfe, Tooltips.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t: Theme = Theme.new()
	t.default_font = font(600)
	t.default_font_size = 18
	t.set_color("font_color", "Label", COLOR_TEXT)
	t.set_stylebox("panel", "PanelContainer", card())
	t.set_stylebox("panel", "TooltipPanel", card(COLOR_PAPER, 10))
	t.set_color("font_color", "TooltipLabel", COLOR_TEXT)
	t.set_font_size("font_size", "TooltipLabel", 16)
	var b: Button = Button.new()
	style_button(b)
	for s: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(s, "Button", b.get_theme_stylebox(s))
	for c: String in [
		"font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"
	]:
		t.set_color(c, "Button", b.get_theme_color(c))
	b.free()
	t.set_stylebox("background", "ProgressBar", box(COLOR_PAPER_DARK, COLOR_INK, 8, 2))
	t.set_stylebox("fill", "ProgressBar", box(COLOR_SUN, COLOR_INK, 8, 2))
	_theme = t
	return t


## Fläche: Füllung, dicke Kontur, Eckenradius, harter Schatten nach unten.
static func box(
	bg: Color, border: Color = COLOR_INK, radius: int = RADIUS, width: int = 3
) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(maxi(radius, 6))
	if border.a > 0.0 and width > 0:
		s.set_border_width_all(width)
		s.border_color = border
	s.content_margin_left = 12.0
	s.content_margin_right = 12.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 9.0
	return s


## Karte (Papier, 4 px Kontur, Radius 14, harter Schatten 0/4 px).
static func card(bg: Color = COLOR_PAPER, radius: int = RADIUS) -> StyleBoxFlat:
	var s: StyleBoxFlat = box(bg, COLOR_INK, radius, OUTLINE)
	s.shadow_color = Color(COLOR_INK, 0.9)
	s.shadow_offset = Vector2(0, SHADOW)
	s.shadow_size = 1
	s.content_margin_left = 16.0
	s.content_margin_right = 16.0
	s.content_margin_top = 12.0
	s.content_margin_bottom = 14.0
	return s


## Label ohne automatische Übersetzung (Texte setzt der Code mit tr()).
static func label(
	size: int, color: Color = COLOR_TEXT, wrapped: bool = false, weight: int = 600
) -> Label:
	var l: Label = Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrapped:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Ohne Mindestbreite misst ein umbrechendes Label im Container 0 px.
		l.custom_minimum_size = Vector2(60, 0)
	return l


## Text direkt über der Welt: hell mit dicker Tinten-Kontur (lesbar auf Himmel und Wald).
static func world_label(size: int, color: Color = COLOR_PAPER, weight: int = 700) -> Label:
	var l: Label = label(size, color, false, weight)
	l.add_theme_color_override("font_outline_color", COLOR_INK)
	l.add_theme_constant_override("outline_size", maxi(6, roundi(size / 3.0)))
	return l


## Dicker Kauf-/Aktions-Knopf mit fester Mindestbreite.
static func buy_button(min_width: float, bg: Color = COLOR_SUN) -> Button:
	var b: Button = Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(min_width, 42)
	b.add_theme_font_override("font", font(600))
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	style_button(b, bg)
	return b


## Langer Knopftext bricht um, statt den Knopf (und seine Karte) zu verbreitern (Paket Q, H2).
static func wrap_button(b: Button) -> void:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = minf(b.custom_minimum_size.x, 120.0)


## Knopf-Stil: Füllung [param bg], Kontur, harter Schatten; gedrückt rutscht er nach unten.
static func style_button(b: Button, bg: Color = COLOR_SUN) -> void:
	MenuStyle.style_button(b, bg)
	var disabled: StyleBoxFlat = MenuStyle.button_box(COLOR_ROW_LOCKED, 2)
	disabled.border_color = COLOR_LOCKED
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_disabled_color", COLOR_LOCKED)


## Tasten-Kappe („E“, „Tab“, „Q“): kleine helle Taste mit Kontur und Schatten.
static func key_cap(text: String, size: int = 18) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s: StyleBoxFlat = box(Color.WHITE, COLOR_INK, 8, 3)
	s.shadow_color = COLOR_INK
	s.shadow_offset = Vector2(0, 3)
	s.shadow_size = 1
	s.content_margin_left = 8.0
	s.content_margin_right = 8.0
	s.content_margin_top = 1.0
	s.content_margin_bottom = 3.0
	p.add_theme_stylebox_override("panel", s)
	var l: Label = label(size, COLOR_INK, false, 700)
	l.name = "Cap"
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(size * 0.9, 0)
	p.add_child(l)
	return p


## Tooltip mit Zeilenumbruch und fester Breite.
static func tooltip(text: String) -> Control:
	var l: Label = label(16, COLOR_TEXT, true)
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


## Alle Effekt-Zeilen, mit „ · “ verbunden.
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


## Bild aus assets/ui laden (null, wenn die Datei fehlt), mit Cache.
static func ui_texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_textures[path] = tex
	return tex
