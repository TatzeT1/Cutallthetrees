class_name TickerBubble
extends Control
## News-Ticker als Sprechblase eines kleinen Kofferradios unten links (M5.5 Teil 5, Konzept
## 8.2, ersetzt die Laufschrift news_ticker_bar.gd): immer nur eine Meldung, die nach
## [constant HudModel.TICKER_SECONDS] ausblendet; nach einer kurzen Pause kommt die nächste.
## Vorgezogene Meldungen (Wahrzeichen, Widerstände, Berichte) unterbrechen die Pause.
## Welche Meldung kommt, entscheidet [NewsTicker] ([member GameSession.ticker]). Im Debug-/
## Screenshot-Stillstand ([member GameManager.frozen]) steht die Blase.

const BUBBLE_PATH: String = "res://assets/ui/hud/speech_bubble.png"
const WIDTH: float = 440.0
## Breitere Blase für lange Meldungen, damit sie bei höchstens drei Zeilen bleiben (A4: lange
## Ticker liefen bei 1280x720 auf vier Zeilen bis in die runden Ecken).
const WIDE_WIDTH: float = 548.0
const MAX_LINES: int = 3
## Innenabstände der Blase (px): Der Text liegt mit sichtbarem Rand in der cremefarbenen Fläche
## (Paket Q, H1: links 34 px lagen nur 6 px neben dem Rahmen, unten genau auf der Kante).
const PAD_LEFT: float = 46.0
const PAD_RIGHT: float = 52.0
const PAD_TOP: float = 32.0
const PAD_BOTTOM: float = 80.0
## Textbreite = Blasenbreite − [constant TEXT_INSET].
const TEXT_INSET: float = PAD_LEFT + PAD_RIGHT
## Pause zwischen zwei Meldungen (s).
const GAP_S: float = 3.0
const FADE_S: float = 0.35

var _row: HBoxContainer
var _radio: TextureRect
var _bubble: PanelContainer
var _label: Label
var _key: String = ""
## Alter der aktuellen Meldung bzw. der Pause (s).
var _age: float = 0.0
var _shown_count: int = 0
var _lift: float = 0.0
var _base_top: float = 0.0
var _base_bottom: float = 0.0


func _init() -> void:
	name = "NewsTicker"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	_row.name = "Row"
	_row.add_theme_constant_override("separation", -46)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	_bubble = PanelContainer.new()
	_bubble.name = "Bubble"
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var tex: Texture2D = ToonTheme.ui_texture(BUBBLE_PATH)
	if tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		# Die Spitze der Blase liegt rechts unten (x 154–211 von 277): rechter Rand ungedehnt.
		sb.texture_margin_left = 34.0
		sb.texture_margin_right = 128.0
		sb.texture_margin_top = 30.0
		# Unterer Rand ab der Unterkante der cremefarbenen Fläche (y 141 von 211): Rahmen und
		# Spitze bleiben ungedehnt, sonst wächst bei drei Zeilen der orange Rand mit.
		sb.texture_margin_bottom = 70.0
		# Text innerhalb der cremefarbenen Fläche (x 28–249, y 22–141 von 277 × 211; unten links
		# ist die Ecke bis x 37 gerundet) mit rund 10 px Abstand zum orangen Rand.
		sb.content_margin_left = PAD_LEFT
		sb.content_margin_right = PAD_RIGHT
		sb.content_margin_top = PAD_TOP
		sb.content_margin_bottom = PAD_BOTTOM
		_bubble.add_theme_stylebox_override("panel", sb)
	else:
		_bubble.add_theme_stylebox_override("panel", ToonTheme.card())
	_row.add_child(_bubble)
	_label = ToonTheme.label(17, ToonTheme.COLOR_INK, true, 600)
	_label.name = "Text"
	_label.custom_minimum_size = Vector2(WIDTH - TEXT_INSET, 46.0)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Notbremse: nie mehr als drei Zeilen (Tests halten alle Meldungen darunter).
	_label.max_lines_visible = MAX_LINES
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bubble.add_child(_label)
	_radio = TextureRect.new()
	_radio.name = "Radio"
	_radio.texture = SkillIcons.hud("news")
	_radio.custom_minimum_size = Vector2(56, 56)
	_radio.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_radio.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_radio.size_flags_vertical = Control.SIZE_SHRINK_END
	_radio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_radio)
	_bubble.modulate.a = 0.0


func _ready() -> void:
	_base_top = offset_top
	_base_bottom = offset_bottom
	_layout()


## Hebt die Blase um [param px] nach oben (Bau-Modus: über der Tastenhilfe, nicht dahinter).
## [param fit] skaliert sie (unten links als Anker). [param away] blendet sie ganz aus,
## wenn kein Platz bleibt (volle Tastenhilfe).
func set_lift(px: float, away: bool = false, fit: float = 1.0) -> void:
	var lift: float = maxf(px, 0.0)
	if not is_equal_approx(lift, _lift) and is_node_ready():
		offset_top = _base_top - lift
		offset_bottom = _base_bottom - lift
	_lift = lift
	# Bleibt zwischen Bau-Panel und Tastenhilfe zu wenig Platz, wird die Blase verkleinert.
	pivot_offset = Vector2(0.0, size.y)
	scale = Vector2.ONE * clampf(fit, 0.7, 1.0)
	modulate.a = 0.0 if away else 1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _key != "":
		_label.text = tr(_key)
		_layout()
	elif what == NOTIFICATION_RESIZED:
		_layout()


func _process(delta: float) -> void:
	if not GameManager.is_running():
		return
	if GameManager.frozen:
		if _key == "":
			fill_static()
	else:
		advance(delta)
	if _key != "":
		_layout()


## Rückt die Blase um [param delta] Sekunden weiter: blendet aus, macht Pause, holt die
## nächste Meldung (vorgezogene sofort).
func advance(delta: float) -> void:
	_age += maxf(delta, 0.0)
	var session: GameSession = GameManager.session
	if session == null:
		return
	if _key != "":
		var urgent: bool = session.ticker.pending() > 0 and _age > 1.5
		if _age >= HudModel.TICKER_SECONDS or urgent:
			_key = ""
			_age = 0.0 if not urgent else GAP_S
	if _key == "" and (_age >= GAP_S or session.ticker.pending() > 0 or _shown_count == 0):
		_spawn()
	_bubble.modulate.a = (
		clampf((HudModel.TICKER_SECONDS - _age) / FADE_S, 0.0, 1.0) if _key != "" else 0.0
	)
	_radio.modulate.a = 1.0 if _key != "" else 0.55


## Zeigt sofort eine Meldung (Screenshots, Stillstand).
func fill_static() -> void:
	clear()
	_spawn()
	_bubble.modulate.a = 1.0
	_radio.modulate.a = 1.0


## Entfernt die aktuelle Meldung; die nächste kommt beim nächsten [method advance].
func clear() -> void:
	_key = ""
	_age = GAP_S
	_bubble.modulate.a = 0.0


## Keys der sichtbaren Meldung (höchstens eine; Tests).
func visible_keys() -> PackedStringArray:
	return PackedStringArray([_key]) if _key != "" else PackedStringArray()


## Rechteck des Textes relativ zur Blase (Tests: Text liegt in der cremefarbenen Fläche).
func text_rect_in_bubble() -> Rect2:
	return Rect2(_label.position, _label.size)


## Größe der Blase (Tests).
func bubble_size() -> Vector2:
	return _bubble.size


## Text der sichtbaren Meldung (nur Index 0; Tests).
func item_text(index: int) -> String:
	return _label.text if index == 0 and _key != "" else ""


## Anzahl gezeigter Meldungen seit dem Start (Tests).
func shown_count() -> int:
	return _shown_count


func _spawn() -> void:
	var session: GameSession = GameManager.session
	var key: String = session.ticker.next_key(session.tier())
	if key == "":
		return
	_key = key
	_age = 0.0
	_shown_count += 1
	_label.text = tr(key)
	_layout()


## Zeile unten links verankern; die Blase wächst mit dem Text nach oben.
func _layout() -> void:
	if _row == null:
		return
	# Autowrap-Labels melden ihre Höhe erst nach dem Umbruch: Zeilen selbst messen, damit die
	# Blase bei drei Zeilen mitwächst (Review-Fund M5.5).
	var font: Font = _label.get_theme_font("font")
	var fs: int = _label.get_theme_font_size("font_size")
	var text_h: float = 46.0
	var w: float = WIDTH - TEXT_INSET
	if font != null and _label.text != "":
		w = _fit_width(_label.text, font, fs)
		text_h = minf(_text_height(_label.text, font, fs, w), font.get_height(fs) * MAX_LINES)
	_label.custom_minimum_size.x = w
	_label.custom_minimum_size.y = maxf(46.0, ceilf(text_h) + 4.0)
	_row.reset_size()
	var ms: Vector2 = _row.get_combined_minimum_size()
	_row.position = Vector2(0.0, size.y - ms.y)
	_row.size = ms


## Zeilen, die [param text] in der Blase belegt (normale bzw. breite Blase; Tests: kein Ticker
## läuft in einer Sprache über [constant MAX_LINES] Zeilen).
func line_count(text: String) -> int:
	var font: Font = _label.get_theme_font("font")
	var fs: int = _label.get_theme_font_size("font_size")
	if font == null or text == "":
		return 0
	var h: float = _text_height(text, font, fs, _fit_width(text, font, fs))
	return roundi(h / font.get_height(fs))


func _fit_width(text: String, font: Font, fs: int) -> float:
	var w: float = WIDTH - TEXT_INSET
	if _text_height(text, font, fs, w) > font.get_height(fs) * MAX_LINES + 2.0:
		w = WIDE_WIDTH - TEXT_INSET
	return w


func _text_height(text: String, font: Font, fs: int, w: float) -> float:
	return (
		font
		. get_multiline_string_size(
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			w,
			fs,
			-1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		)
		. y
	)
