class_name HotbarStrip
extends HBoxContainer
## Die zehn Plätze der Schnellleiste als Reihe von [HotbarSlotView] (Playtest W5/W6): unten im
## Q-Menü und im Inventar zum Belegen (Ziehen, Klick auf einen Platz, Zahl beim Überfahren), in
## schmaler Form ([member items_only]) als Gegenstands-Leiste im Spiel. Die Reihe zeigt nur und
## meldet Klicks und abgelegte Einträge; belegt wird vom Besitzer (Befehl `hotbar_set`).

## Linksklick bzw. Rechtsklick auf Platz [param slot].
signal slot_clicked(slot: int, button: int)
## [param key] wurde auf Platz [param slot] gelegt ([param from_slot] −1: von außen).
signal slot_dropped(slot: int, key: String, from_slot: int)

## true: nur Plätze mit einem Gegenstand (Leiste im Spiel).
var items_only: bool = false
## Vorschaubilder der Bauteile (null = Symbole).
var thumbs: BuildThumbs = null
## true: ein Eintrag wartet auf einen Klick, die Plätze zeigen sich als Ziel.
var armed: bool = false
## Zuletzt gezeigte Belegung (Tests).
var shown: PackedStringArray = []

var _views: Array[HotbarSlotView] = []


func _init() -> void:
	name = "HotbarStrip"
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Zeigt die Belegung [param slots] des Spielers [param p] (Namen, Anzahl, Bilder).
func refresh(defs: Defs, state: GameState, p: PlayerState, slots: PackedStringArray) -> void:
	shown = slots.duplicate()
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_views.clear()
	var works: FactoryWorks = FactoryWorks.ensure(defs, state)
	for i: int in slots.size():
		var key: String = slots[i]
		if items_only and not HotbarSlots.is_item(key):
			continue
		var v: HotbarSlotView = HotbarSlotView.new(i)
		v.armed = armed
		var e: BuildPalette.Entry = null
		var tex: Texture2D = null
		var count_text: String = ""
		var grey: bool = false
		if HotbarSlots.is_item(key):
			e = HotbarSlots.item_entry(defs, p, key)
			if e != null:
				tex = ShopArt.icon(e.item)
				count_text = tr("HOTBAR_COUNT") % e.count
				grey = e.count <= 0
		elif key != "":
			e = BuildPalette.entry_for(defs, state, works, key)
			if e != null:
				tex = thumbs.texture(defs.factory3, key) if thumbs != null else null
				grey = not e.unlocked
		v.show_entry(key, e, tex, count_text, grey, str((i + 1) % 10))
		v.clicked.connect(func(s: int, b: int) -> void: slot_clicked.emit(s, b))
		v.dropped.connect(func(s: int, k: String, f: int) -> void: slot_dropped.emit(s, k, f))
		add_child(v)
		_views.append(v)


## Platz-Ansichten (Tests).
func views() -> Array[HotbarSlotView]:
	return _views
