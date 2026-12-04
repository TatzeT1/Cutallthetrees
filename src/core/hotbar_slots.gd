class_name HotbarSlots
extends RefCounted
## Belegung der Schnellleiste 1 bis 0 (Playtest W6, `docs/BUGS_PLAYTEST_2026-12-04.md`): jeder der
## zehn Plätze hält ein Bauteil (Typ, wie in [BuildPalette]) ODER einen Gegenstand aus dem
## Inventar (`item:<id>`, z. B. `item:beer`). Die Belegung gehört zum Spieler ([member
## PlayerState.hotbar], im Spielstand als JSON, leer = Standardbelegung) und ändert sich nur über
## den Befehl `hotbar_set` ([GameCommand.HOTBAR_SET]). Ein Eintrag steht höchstens einmal in der
## Leiste. Reine Logik ohne Nodes.

## Vorsilbe der Gegenstands-Einträge.
const ITEM_PREFIX: String = "item:"
## Plätze der Leiste (Tasten 1 bis 9 und 0).
const COUNT: int = BuildPalette.SLOT_COUNT
## Längster erlaubter Eintrag (Spielstand-Härtung).
const MAX_KEY_LEN: int = 40
## Ablehnungsgründe von [method set_slot].
const BAD_SLOT: String = "bad_slot"
const BAD_ITEM: String = "bad_item"


## Eintrag für den Gegenstand [param id].
static func item_key(id: String) -> String:
	return ITEM_PREFIX + id


static func is_item(key: String) -> bool:
	return key.begins_with(ITEM_PREFIX)


## ID des Gegenstands aus `item:<id>` ("" sonst).
static func item_id(key: String) -> String:
	return key.substr(ITEM_PREFIX.length()) if is_item(key) else ""


## Standardbelegung ([constant BuildPalette.DEFAULT_SLOTS]).
static func default_layout() -> PackedStringArray:
	return BuildPalette.DEFAULT_SLOTS.duplicate()


## Belegung des Spielers [param p] (zehn Einträge, "" = frei); ohne eigene Belegung die
## Standardbelegung.
static func layout(p: PlayerState) -> PackedStringArray:
	if p == null or p.hotbar.size() != COUNT:
		return default_layout()
	return p.hotbar.duplicate()


## Liest eine Belegung tolerant aus dem Spielstand: Zahlen, zu lange Texte und doppelte Einträge
## werden zu freien Plätzen, fehlende Plätze aufgefüllt. Kein Feld (oder kein Array) = leer
## (Standardbelegung).
static func normalize(raw: Variant) -> PackedStringArray:
	var out: PackedStringArray = []
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return out
	var seen: Dictionary[String, bool] = {}
	for i: int in COUNT:
		var key: String = ""
		if i < (raw as Array).size() and typeof((raw as Array)[i]) == TYPE_STRING:
			key = (raw as Array)[i]
		if key.length() > MAX_KEY_LEN or seen.has(key):
			key = ""
		if key != "":
			seen[key] = true
		out.append(key)
	return out


## Belegung [param slots] mit [param key] auf Platz [param i]; ein früherer Platz desselben
## Eintrags wird frei. [param key] "" leert den Platz.
static func assign(slots: PackedStringArray, i: int, key: String) -> PackedStringArray:
	var out: PackedStringArray = slots.duplicate()
	if i < 0 or i >= out.size():
		return out
	if key != "":
		var old: int = out.find(key)
		if old >= 0:
			out[old] = ""
	out[i] = key
	return out


## Platz [param i] des Spielers [param p] belegen (Befehl `hotbar_set`). [param key] "" leert,
## `item:<id>` ein einnehmbares Verbrauchsgut, sonst ein Bauteil aus dem Verzeichnis. "" = ok,
## sonst [constant BAD_SLOT] oder [constant BAD_ITEM].
static func set_slot(defs: Defs, p: PlayerState, i: int, key: String) -> String:
	if i < 0 or i >= COUNT:
		return BAD_SLOT
	if key != "" and not valid_key(defs, key):
		return BAD_ITEM
	p.hotbar = assign(layout(p), i, key)
	return ""


## true, wenn [param key] auf die Leiste darf: einnehmbares Verbrauchsgut oder Bauteil (keine
## Blaupause; Bandstücke zählen als Band).
static func valid_key(defs: Defs, key: String) -> bool:
	if key.length() > MAX_KEY_LEN:
		return false
	if is_item(key):
		var c: DefsProgress.ConsumableDef = defs.progress.consumable(item_id(key))
		return c != null and c.usable()
	if key.begins_with(BuildPalette.BP_PREFIX):
		return false
	return BuildPalette.is_known(defs, key)


## Eintrag der Leiste zum Gegenstand [param key] (`item:<id>`) für den Spieler [param p]: Name,
## Anzahl im Inventar ([member BuildPalette.Entry.count]); null, wenn es den Gegenstand nicht gibt.
static func item_entry(defs: Defs, p: PlayerState, key: String) -> BuildPalette.Entry:
	var c: DefsProgress.ConsumableDef = defs.progress.consumable(item_id(key))
	if c == null:
		return null
	var e: BuildPalette.Entry = BuildPalette.Entry.new()
	e.type = key
	e.name_key = c.name_key
	e.item = c.id
	e.count = (p.inv[c.id] if p.inv.has(c.id) else 0) if p != null else 0
	e.unlocked = e.count > 0
	return e
