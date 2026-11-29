class_name MenuStyle
extends RefCounted
## Cartoon-Look für Menü und Lizenz-Screen (M5): runde, fette Schrift (Fredoka, OFL),
## cremefarbene Tafeln mit dicker dunkelblauer Kontur und hartem Schatten, kräftige Knöpfe.
## Nur Darstellung. Das vollständige Cartoon-Theme für HUD und Dialoge folgt in M5.5 Teil 5.

const FONT_FILE: String = "res://assets/fonts/Fredoka-Variable.ttf"
const COLOR_INK: Color = Color(0.13, 0.16, 0.3)
const COLOR_PAPER: Color = Color(1.0, 0.96, 0.86)
const COLOR_PAPER_DARK: Color = Color(0.95, 0.88, 0.72)
const COLOR_MUTED: Color = Color(0.36, 0.38, 0.5)
const COLOR_SUN: Color = Color(1.0, 0.8, 0.26)
const COLOR_SUN_HOVER: Color = Color(1.0, 0.87, 0.45)
const COLOR_CORAL: Color = Color(0.98, 0.46, 0.38)
const COLOR_TEAL: Color = Color(0.2, 0.72, 0.66)
const COLOR_LEAF: Color = Color(0.45, 0.78, 0.3)
const COLOR_DIM: Color = Color(0.07, 0.1, 0.2, 0.55)
const OUTLINE: int = 4

static var _fonts: Dictionary[int, Font] = {}


## Fredoka in der Strichstärke [param weight] (400 normal, 600 halbfett, 700 fett).
static func font(weight: int = 600) -> Font:
	if _fonts.has(weight):
		return _fonts[weight]
	var base: FontFile = load(FONT_FILE) as FontFile
	var fv: FontVariation = FontVariation.new()
	fv.base_font = base
	var ts: TextServer = TextServerManager.get_primary_interface()
	fv.variation_opentype = {ts.name_to_tag("wght"): weight}
	_fonts[weight] = fv
	return fv


## Tafel: Papier, dicke Kontur, harter Schatten nach unten.
static func panel_box(bg: Color = COLOR_PAPER, radius: int = 26) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(OUTLINE)
	s.border_color = COLOR_INK
	s.shadow_color = Color(COLOR_INK, 0.55)
	s.shadow_offset = Vector2(0, 8)
	s.shadow_size = 1
	s.content_margin_left = 30.0
	s.content_margin_right = 30.0
	s.content_margin_top = 22.0
	s.content_margin_bottom = 24.0
	return s


## Label ohne automatische Übersetzung (Texte setzt der Code mit tr()).
static func label(size: int, color: Color = COLOR_INK, weight: int = 600) -> Label:
	var l: Label = Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Dicker Knopf mit Kontur und Schatten; gedrückt rutscht er nach unten.
static func button(min_width: float, bg: Color = COLOR_SUN, size: int = 22) -> Button:
	var b: Button = Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_width, 52)
	b.add_theme_font_override("font", font(600))
	b.add_theme_font_size_override("font_size", size)
	style_button(b, bg)
	return b


static func style_button(b: Button, bg: Color) -> void:
	var normal: StyleBoxFlat = button_box(bg, 5)
	var hover: StyleBoxFlat = button_box(bg.lightened(0.18), 5)
	var pressed: StyleBoxFlat = button_box(bg.darkened(0.08), 1)
	pressed.content_margin_top += 4.0
	var disabled: StyleBoxFlat = button_box(COLOR_PAPER_DARK, 2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c: String in [
		"font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"
	]:
		b.add_theme_color_override(c, COLOR_INK)
	b.add_theme_color_override("font_disabled_color", COLOR_MUTED)


static func button_box(bg: Color, shadow: int) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(16)
	s.set_border_width_all(3)
	s.border_color = COLOR_INK
	s.shadow_color = COLOR_INK
	s.shadow_offset = Vector2(0, shadow)
	s.shadow_size = 0 if shadow <= 0 else 1
	s.content_margin_left = 18.0
	s.content_margin_right = 18.0
	s.content_margin_top = 6.0
	s.content_margin_bottom = 8.0
	return s


## Schieberegler: dicke Spur mit Kontur, gefüllter Teil in [param fill], runder Knauf.
static func style_slider(s: HSlider, fill: Color) -> void:
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = COLOR_PAPER_DARK
	track.set_corner_radius_all(10)
	track.set_border_width_all(3)
	track.border_color = COLOR_INK
	track.content_margin_top = 8.0
	track.content_margin_bottom = 8.0
	var area: StyleBoxFlat = track.duplicate() as StyleBoxFlat
	area.bg_color = fill
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", area)
	s.add_theme_stylebox_override("grabber_area_highlight", area)
	var knob: Texture2D = knob_texture(30, Color.WHITE)
	s.add_theme_icon_override("grabber", knob)
	s.add_theme_icon_override("grabber_highlight", knob_texture(30, COLOR_SUN_HOVER))
	s.add_theme_icon_override("grabber_disabled", knob)
	s.custom_minimum_size = Vector2(0, 34)


## Runder Knauf mit Kontur als Textur (im Code gemalt, keine Datei nötig).
static func knob_texture(size_px: int, fill: Color) -> Texture2D:
	var img: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var c: float = (size_px - 1) * 0.5
	var r_out: float = c
	var r_in: float = c - 3.5
	for y: int in size_px:
		for x: int in size_px:
			var d: float = Vector2(x - c, y - c).length()
			var col: Color = Color(0, 0, 0, 0)
			if d <= r_in:
				col = fill
			elif d <= r_out:
				col = COLOR_INK
				col.a = clampf(r_out - d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)
