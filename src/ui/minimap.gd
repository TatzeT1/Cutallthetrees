class_name Minimap
extends Control
## Minimap im HUD (M6 Teil 4): runder Rahmen um einen quadratischen Ausschnitt der Umgebung um den
## Spieler, Norden oben (Marke „N“), Maßstab (Radius) unten links; gezeichnet von [MinimapCanvas].
## Der Rahmen schneidet den Inhalt mit abgerundeten Ecken zu (`clip_children`). Der Inhalt
## ([MapModel.Snapshot]) kommt zweimal je Sekunde von [MapUi], die Spielerlage jedes Bild.
## Ausblendbar in den Einstellungen ([MapSettings]); steht unten rechts über dem Baum-Knopf.

const SIZE_PX: float = MinimapCanvas.SIZE_PX
const RADIUS_PX: int = 14
const BORDER_PX: int = 5

var canvas: MinimapCanvas
## Radius des Ausschnitts in Metern (halbe Kantenlänge).
var radius_m: float:
	get:
		return canvas.radius_m

var _mask: StyleBoxFlat
var _frame: StyleBoxFlat
var _north: Label
var _scale: Label


func _init() -> void:
	name = "Minimap"
	custom_minimum_size = Vector2(SIZE_PX, SIZE_PX)
	size = Vector2(SIZE_PX, SIZE_PX)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Die eigene Zeichnung (abgerundetes Rechteck) ist die Maske für alle Kinder.
	clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_mask = ToonTheme.box(Color.WHITE, Color(0, 0, 0, 0), RADIUS_PX, 0)
	_frame = ToonTheme.box(Color(0, 0, 0, 0), ToonTheme.COLOR_INK, RADIUS_PX, BORDER_PX)
	canvas = MinimapCanvas.new()
	add_child(canvas)
	var ring: Control = Control.new()
	ring.name = "Ring"
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(func() -> void: ring.draw_style_box(_frame, Rect2(Vector2.ZERO, ring.size)))
	add_child(ring)
	_north = ToonTheme.label(15, Color.WHITE, false, 700)
	_north.add_theme_color_override("font_outline_color", ToonTheme.COLOR_INK)
	_north.add_theme_constant_override("outline_size", 6)
	_north.position = Vector2(SIZE_PX * 0.5 - 6.0, 6.0)
	add_child(_north)
	_scale = ToonTheme.label(13, Color.WHITE, false, 700)
	_scale.add_theme_color_override("font_outline_color", ToonTheme.COLOR_INK)
	_scale.add_theme_constant_override("outline_size", 5)
	_scale.position = Vector2(12.0, SIZE_PX - 26.0)
	add_child(_scale)


func _ready() -> void:
	_fill_texts()


func _draw() -> void:
	draw_style_box(_mask, Rect2(Vector2.ZERO, size))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill_texts()


func _fill_texts() -> void:
	_north.text = tr("HUD_COMPASS_N")
	_scale.text = tr("MAP_MINI_RADIUS") % GameManager.number_format.number(canvas.radius_m)


## Spielerlage und Blickrichtung (jedes Bild); zeichnet nur bei Änderung neu.
func set_player(p: Vector2, h: float) -> void:
	canvas.set_player(p, h)


func set_radius(r: float) -> void:
	canvas.set_radius(r)
	_fill_texts()


func set_snapshot(s: MapModel.Snapshot, marks: Array[MapMarkers.Marker]) -> void:
	canvas.set_snapshot(s, marks)


## Zeichnet den Inhalt neu (Geländebilder sind fertig geworden).
func redraw_content() -> void:
	canvas.queue_redraw()
