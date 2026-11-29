class_name StumpBar
extends Control
## Stamm-Leiste oben rechts (M5.5 Teil 5, Konzept 8.2, ersetzt log_bar.gd): schlanke Comic-
## Leiste (assets/ui/hud/progress_bar.png: Stumpf links, Baum rechts) mit logarithmischer
## Füllung, einer Kerbe je Zehnerpotenz und dem Fähnchen des nächsten Wahrzeichens.
## Darunter der Prozent-Gag als Stempel und der Name des nächsten Wahrzeichens. Rechnung
## weiter aus [ProgressTrack].

const BAR_PATH: String = "res://assets/ui/hud/progress_bar.png"
const BAR_SIZE: Vector2 = Vector2(330.0, 52.0)
## Innenfläche der Leiste im Bild (Anteile von Breite/Höhe).
const INNER: Rect2 = Rect2(0.136, 0.31, 0.746, 0.41)
const TEXT_WIDTH: float = 470.0
const COLOR_FILL: Color = Color(0.98, 0.68, 0.24)
const COLOR_FILL_HI: Color = Color(1.0, 0.86, 0.5)

## Logarithmischer Anteil 0..1 (wie [member ProgressTrack.View.log_fraction]).
var fraction: float = 0.0
## Lage des nächsten Wahrzeichens auf der Leiste (0..1, < 0 = keins mehr).
var landmark_fraction: float = -1.0
var target: float = 1.0

var landmark_label: Label
var percent_label: Label


func _init() -> void:
	name = "StumpBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = BAR_SIZE + Vector2(0.0, 52.0)
	var v: VBoxContainer = VBoxContainer.new()
	# Texte dürfen nach links über die Leiste hinausragen (rechtsbündig).
	v.position = Vector2(BAR_SIZE.x - TEXT_WIDTH, BAR_SIZE.y - 2.0)
	v.size = Vector2(TEXT_WIDTH, 52.0)
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	landmark_label = ToonTheme.world_label(17)
	landmark_label.name = "LandmarkLabel"
	landmark_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	landmark_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	landmark_label.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
	v.add_child(landmark_label)
	percent_label = ToonTheme.world_label(15, Color(0.82, 1.0, 0.72))
	percent_label.name = "PercentLabel"
	percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	percent_label.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
	v.add_child(percent_label)


## Neue Werte aus [ProgressTrack.View] (Anteile) setzen.
func set_progress(log_fraction: float, next_landmark_trees: float, p_target: float) -> void:
	fraction = clampf(log_fraction, 0.0, 1.0)
	target = p_target
	landmark_fraction = (
		ProgressTrack.log_fraction(next_landmark_trees, p_target)
		if next_landmark_trees > 0.0
		else -1.0
	)
	queue_redraw()


func _inner() -> Rect2:
	return Rect2(
		Vector2(INNER.position.x * BAR_SIZE.x, INNER.position.y * BAR_SIZE.y),
		Vector2(INNER.size.x * BAR_SIZE.x, INNER.size.y * BAR_SIZE.y)
	)


func _draw() -> void:
	var tex: Texture2D = ToonTheme.ui_texture(BAR_PATH)
	if tex != null:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, BAR_SIZE), false)
	else:
		draw_style_box(ToonTheme.card(Color(0.17, 0.2, 0.27), 12), Rect2(Vector2.ZERO, BAR_SIZE))
	var inner: Rect2 = _inner()
	if fraction > 0.0:
		var w: float = maxf(inner.size.x * fraction, 6.0)
		var fill: Rect2 = Rect2(inner.position, Vector2(w, inner.size.y))
		var sb: StyleBoxFlat = ToonTheme.box(COLOR_FILL, Color(0, 0, 0, 0), 6, 0)
		draw_style_box(sb, fill)
		draw_rect(
			Rect2(fill.position + Vector2(3, 2), Vector2(maxf(w - 6.0, 0.0), 3.0)), COLOR_FILL_HI
		)
	# Kerbe je Zehnerpotenz (jeder Strich ×10).
	var decades: int = maxi(ceili(log(maxf(target, 10.0)) / log(10.0)), 1)
	for d: int in range(1, decades):
		var x: float = inner.position.x + inner.size.x * float(d) / float(decades)
		draw_line(
			Vector2(x, inner.position.y + inner.size.y * 0.55),
			Vector2(x, inner.end.y),
			Color(1, 1, 1, 0.35),
			1.5
		)
	if landmark_fraction >= 0.0:
		var flag: Texture2D = SkillIcons.hud("landmark_flag")
		var x: float = inner.position.x + inner.size.x * landmark_fraction
		if flag != null:
			draw_texture_rect(flag, Rect2(Vector2(x - 6.0, -10.0), Vector2(26, 26)), false)
