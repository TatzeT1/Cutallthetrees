class_name ItemBar
extends PanelContainer
## Gegenstands-Leiste im Spiel (Playtest W6): unten in der Mitte stehen die Gegenstände, die der
## Spieler auf einen Platz der Schnellleiste gelegt hat (z. B. Bier auf 3), mit Tastenkappe, Bild
## und Anzahl; die Taste benutzt den Gegenstand. Im Bau-Modus übernimmt die [BuildHotbar] alle
## zehn Plätze, hier ist die Leiste dann aus. Ohne belegten Gegenstand bleibt sie unsichtbar.
## Die Tasten behandelt [InfoUi].

var _strip: HotbarStrip
var _sig: String = ""


func _init() -> void:
	name = "ItemBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var style: StyleBoxFlat = ToonTheme.card(Color(ToonTheme.COLOR_PAPER, 0.94), 14)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", style)
	_strip = HotbarStrip.new()
	_strip.items_only = true
	add_child(_strip)


## Zeichnet die Leiste neu, wenn sich Belegung oder Anzahl geändert haben; false = nichts zu zeigen.
func refresh(defs: Defs, state: GameState, p: PlayerState) -> bool:
	var slots: PackedStringArray = HotbarSlots.layout(p)
	var any: bool = false
	var counts: PackedStringArray = []
	for key: String in slots:
		if HotbarSlots.is_item(key):
			any = true
			counts.append("%s:%d" % [key, p.inv.get(HotbarSlots.item_id(key), 0) as int])
	if not any:
		_sig = ""
		return false
	var sig: String = ",".join(counts) + "|" + ",".join(slots)
	if sig != _sig:
		_sig = sig
		_strip.refresh(defs, state, p, slots)
		reset_size()
	return true
