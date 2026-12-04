class_name DragTile
extends PanelContainer
## Kachel, die sich auf einen Platz der Schnellleiste ziehen lässt (Bauteil-Karte im Q-Menü,
## Gegenstands-Kachel im Inventar; Playtest W5/W6). Beim Ziehen hängt ein kleines Namensschild am
## Zeiger; abgelegt wird auf einem [HotbarSlotView].

## Was die Kachel auf die Leiste legt ([HotbarSlots]: Bauteil-Typ oder `item:<id>`; leer = nichts).
var drag_key: String = ""
## Name auf dem Schild am Zeiger.
var drag_label: String = ""


func _get_drag_data(_at: Vector2) -> Variant:
	if drag_key == "":
		return null
	set_drag_preview(preview(drag_label))
	return {HotbarSlotView.PAYLOAD_KEY: drag_key, HotbarSlotView.PAYLOAD_FROM: -1}


## Namensschild am Zeiger.
static func preview(text: String) -> Control:
	var p: PanelContainer = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_SUN, 10))
	var l: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	l.text = text
	p.add_child(l)
	p.modulate.a = 0.92
	return p
