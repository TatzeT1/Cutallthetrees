class_name BuildTool
extends RefCounted
## Zustand und Regeln des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2 bis 7.7), ohne
## Nodes: gewähltes Teil und Schnellleiste (10 Plätze), Drehung, Ebene, Ecke des L-Pfads,
## Reihenabstand,
## Ziehen (Anker), Modus (Setzen, Abriss, Blaupause aufnehmen), die Vorschau ([BuildPreview]) und
## das Abschicken der Befehle samt Gruppen für Strg+Z. Die Welt-Schicht ([BuildMode]) füttert
## das Zielfeld des Fadenkreuzes und die Eingaben; Befehle gehen über [member submit]
## (Spiel: [method GameManager.submit]).
##
## Zielfeld: [member aim] = (cx, cz, Ebene). Ein Klick ohne Ziehen setzt ein Teil, ein Zug
## (Halten, Fadenkreuz zu einem anderen Feld) zieht eine Reihe Maschinen oder eine Fundament-Fläche;
## im Abriss-Modus reißt ein Klick ein Teil ab und ein Zug ein Rechteck. Bänder gehen mit Klick →
## Klick: der erste Klick setzt den Anfang ([member dragging]), der zweite das Ende (Halten und
## Ziehen zu einem anderen Feld geht weiter); am Bandende, an Ports und seitlich auf einem Band
## sorgt [BuildBeltLink] für Kurve, Zusammenführung und Verteiler.

enum Mode { PLACE, DEMOLISH, COPY }

## Höchstzahl der Gruppen für Strg+Z (so viele Bau-Befehle merkt sich der Host).
const UNDO_DEPTH: int = FactoryBuildCmds.UNDO_DEPTH
## Reihenabstand (Felder) per Mausrad (7.2: 0/1/2).
const MAX_GAP: int = 2

var session: GameSession = null
## Befehl senden: (Dictionary) -> CommandResult.
var submit: Callable = Callable()
## Name einer neuen Blaupause: (Platz) -> String; die Oberfläche setzt den übersetzten Text.
var bp_name: Callable = Callable()

var mode: Mode = Mode.PLACE
## Schnellleiste: Eintrag je Platz (Tasten 1 bis 0; "" = leer): Bauteil-Typ oder `item:<id>`
## ([HotbarSlots]). Die Belegung gehört dem Spieler ([member PlayerState.hotbar]) und wird beim
## Binden der Partie ([method setup]) geladen; Änderungen gehen als Befehl `hotbar_set` raus.
var slots: PackedStringArray = BuildPalette.DEFAULT_SLOTS.duplicate()
## Gewählter Platz der Schnellleiste (−1: das Teil kam aus dem Menü oder der Pipette).
var bar_slot: int = 0
var rot: int = 0
## true nach R: der Ghost dreht sich nicht mehr von selbst auf Gegenstellen, bis das Feld wechselt.
var rot_manual: bool = false
var lvl: int = 0
## true: die Ebene folgt dem anvisierten Fundament (Umschalt+Rad schaltet es ab).
var lvl_auto: bool = true
var corner: int = FactoryBuild.CORNER_AUTO
var gap: int = 0
## Bandstufe (0 = höchste freie) und Rezept ("" = erstes freies).
var mk: int = 0
var recipe: String = ""
var aim: Vector3i = Vector3i.ZERO
var has_aim: bool = false
var dragging: bool = false
## Band: der Anfang ist gesetzt, der zweite Klick setzt das Ende (sonst Halten und Ziehen).
var belt_armed: bool = false
var anchor: Vector3i = Vector3i.ZERO
## Band-Ziehen: Ebenenunterschied des Ziels zum Start (Mausrad während des Ziehens).
var lvl_delta: int = 0
var preview: BuildPreview.Result = BuildPreview.Result.new()
## Ergebnis des letzten abgeschickten Befehls (null = noch keiner) und sein Grund-Feld.
var last: CommandResult = null
## Knoten, der das zuletzt abgelehnte (gesperrte) Teil bzw. die Blaupausen-Funktion freischaltet.
var last_unlock: String = ""
## Je Benutzeraktion die Zahl der Bau-Befehle im Host (neueste zuletzt); Strg+Z macht eine
## Aktion rückgängig.
var undo_groups: Array[int] = []
## Teil im Fadenkreuz (−1 keins); die Welt-Schicht trägt es ein, das Schild nennt es.
var hover_id: int = -1

var _type: String = BuildPalette.DEFAULT_SLOTS[0]
var _dirty: bool = true
var _sig: String = ""
var _slot_entries: Array[BuildPalette.Entry] = []
var _cur: BuildPalette.Entry = null
var _cache_key: String = ""
## Belegung des Spielers beim letzten Abgleich (Änderungen von außen, z. B. im Inventar, holt
## [method _sync_slots] nach).
var _seen_layout: PackedStringArray = []


func setup(s: GameSession, submit_fn: Callable) -> void:
	session = s
	submit = submit_fn
	slots = HotbarSlots.layout(_player())
	_seen_layout = slots.duplicate()
	_cache_key = ""


## Der Spieler, dem die Schnellleiste gehört (im Einzelspiel der Host).
func _player() -> PlayerState:
	return session.state.player(session.state.host_player) if session != null else null


# --- Auswahl ---------------------------------------------------------------------------------


func works() -> FactoryWorks:
	return FactoryWorks.ensure(session.defs, session.state)


## Bestand, Freischaltung und Blaupausen-Buch zu einem Schlüssel: ändert er sich, werden die
## Einträge neu gebaut (die Schnellleiste fragt sie in jedem Bild).
func _key() -> String:
	var w: FactoryWorks = works()
	var p: PlayerState = _player()
	return (
		"%d|%d|%d|%d|%d|%s|%s|%d"
		% [
			w.map.rev,
			session.state.upgrades.size(),
			session.state.refinement_level,
			w.book.count(),
			session.state.get_instance_id(),
			_type,
			",".join(slots),
			p.inv.hash() if p != null else 0
		]
	)


## Hat der Spieler seine Belegung anderswo geändert (Inventar-Fenster), übernimmt die Leiste sie.
func _sync_slots() -> void:
	var now: PackedStringArray = HotbarSlots.layout(_player())
	if now != _seen_layout:
		_seen_layout = now
		slots = now.duplicate()
		bar_slot = slots.find(_type)


func _rebuild() -> void:
	_sync_slots()
	var key: String = _key()
	if key == _cache_key:
		return
	_cache_key = key
	_slot_entries.clear()
	var w: FactoryWorks = works()
	for t: String in slots:
		var e: BuildPalette.Entry = null
		if HotbarSlots.is_item(t):
			e = HotbarSlots.item_entry(session.defs, _player(), t)
		else:
			e = BuildPalette.entry_for(session.defs, session.state, w, t)
		if e == null:
			e = BuildPalette.Entry.new()
		_slot_entries.append(e)
	_cur = BuildPalette.entry_for(session.defs, session.state, w, _type)


## Einträge der zehn Plätze der Schnellleiste (leere Plätze: Eintrag ohne Typ).
func slot_entries() -> Array[BuildPalette.Entry]:
	_rebuild()
	return _slot_entries


## Gewählter Eintrag (null, wenn nichts gewählt ist oder es ihn nicht mehr gibt).
func current() -> BuildPalette.Entry:
	_rebuild()
	return _cur


func current_type() -> String:
	var e: BuildPalette.Entry = current()
	return e.type if e != null else ""


## Gegenstand auf Platz [param i] (Verbrauchsgut-ID; "" = Bauteil oder leer).
func slot_item(i: int) -> String:
	if i < 0 or i >= slots.size():
		return ""
	return HotbarSlots.item_id(slots[i])


## Taste 1 … 0 auf einem Gegenstand: ihn einnehmen (Befehl `consume`). null, wenn auf dem Platz kein
## Gegenstand liegt oder kein Befehlsweg gesetzt ist.
func use_slot_item(i: int) -> CommandResult:
	var id: String = slot_item(i)
	if id == "" or not submit.is_valid():
		return null
	return submit.call(GameCommand.consume(id))


## Taste 1 … 0: Platz der Schnellleiste wählen (leerer Platz und Gegenstände: nichts, Gegenstände
## nimmt [method use_slot_item]).
func select_slot(i: int) -> bool:
	if i < 0 or i >= slots.size() or slots[i] == "" or HotbarSlots.is_item(slots[i]):
		return false
	bar_slot = i
	_type = slots[i]
	_after_pick()
	return true


## Zahl über einer Menükarte: [param type] auf Platz [param i] legen (und wählen, wenn der Platz
## gewählt ist). Ein Teil steht höchstens einmal in der Leiste.
func assign_slot(i: int, type: String) -> bool:
	if i < 0 or i >= slots.size():
		return false
	var key: String = type if HotbarSlots.is_item(type) else _normal(type)
	if not HotbarSlots.valid_key(session.defs, key):
		return false
	slots = HotbarSlots.assign(slots, i, key)
	if not HotbarSlots.is_item(key) and (i == bar_slot or _type == key):
		bar_slot = i
		_type = key
		_after_pick()
	_persist(i, key)
	_touch()
	return true


## Platz [param i] leeren (Rechtsklick im Menü).
func clear_slot(i: int) -> bool:
	if i < 0 or i >= slots.size() or slots[i] == "":
		return false
	slots = HotbarSlots.assign(slots, i, "")
	if bar_slot == i:
		bar_slot = slots.find(_type)
	_persist(i, "")
	_touch()
	return true


## Belegung in den Spielstand schreiben (Befehl `hotbar_set`).
func _persist(i: int, key: String) -> void:
	if submit.is_valid():
		submit.call(GameCommand.hotbar_set(i, key))


## Mausrad: von Platz zu Platz weiterblättern ([param step] Schritte, leere Plätze überspringen).
func scroll(step: int) -> void:
	var n: int = slots.size()
	var dir: int = signi(step)
	for _i: int in absi(step):
		var from: int = bar_slot if bar_slot >= 0 else (-1 if dir > 0 else 0)
		for k: int in range(1, n + 1):
			var at: int = posmod(from + dir * k, n)
			if slots[at] != "" and not HotbarSlots.is_item(slots[at]):
				select_slot(at)
				break


## Wählt [param type] (Menü, Pipette); false, wenn es kein Teil des Verzeichnisses ist. Steht es in
## der Schnellleiste, wird dieser Platz gewählt.
func select_type(type: String) -> bool:
	if not BuildPalette.is_known(session.defs, type):
		return false
	if (
		type.begins_with(BuildPalette.BP_PREFIX)
		and works().book.get_slot(BuildPalette.slot_of(type)) == null
	):
		return false
	_type = _normal(type)
	bar_slot = slots.find(_type)
	_after_pick()
	return true


## Bandstücke (Kurve, Rampe …) zählen als „belt“.
func _normal(type: String) -> String:
	return "belt" if type.begins_with("belt") or type == "bridge" else type


func _after_pick() -> void:
	mode = Mode.PLACE
	recipe = ""
	_reset_drag()
	_touch()


## Q auf ein Teil (Mittelklick): Typ, Drehung, Rezept und Bandstufe von [param p] übernehmen.
func pipette(p: FactoryMap.Part) -> bool:
	if p == null or not select_type(p.type):
		return false
	rot = p.rot
	rot_manual = true
	recipe = p.recipe
	mk = p.mk if session.defs.factory3.part(p.type).is_belt() else mk
	return true


func rotate_part(step: int) -> void:
	rot = posmod(rot + step, 4)
	rot_manual = true
	_touch()


## Höchste freie Ebene.
func max_level() -> int:
	return FactoryUnlocks.max_level(session.defs, session.state)


## Ebene, auf der das gewählte Teil steht (Fundamente beginnen bei 1).
func place_level() -> int:
	var t: String = current_type()
	if BuildPreviewGround.is_ground_tool(t):
		return 0
	var def: DefsFactory3.PartDef = session.defs.factory3.part(t)
	var floor_lvl: int = 1 if def != null and def.kind == DefsFactory3.KIND_FOUNDATION else 0
	return clampi(maxi(lvl, floor_lvl), floor_lvl, maxi(max_level(), floor_lvl))


## Höhe (m) der Ebene, auf die das Fadenkreuz zielt (Fundamente zielen auf den Boden unter sich).
func ray_level_m() -> float:
	var fd: DefsFactory3.Factory3Def = session.defs.factory3
	var def: DefsFactory3.PartDef = fd.part(current_type())
	var l: int = place_level()
	if def != null and def.kind == DefsFactory3.KIND_FOUNDATION:
		l -= 1
	return float(fd.level_height_cm(l)) / 100.0


## true, wenn die Ebene dem anvisierten Fundament folgen darf: nicht bei Fundamenten und
## Boden-Werkzeugen (sie zielen auf den Boden unter sich) und nur im Setzen-Modus.
func wants_auto_level() -> bool:
	if not lvl_auto or mode != Mode.PLACE:
		return false
	var t: String = current_type()
	if t == "" or BuildPreviewGround.is_ground_tool(t):
		return false
	var def: DefsFactory3.PartDef = session.defs.factory3.part(t)
	return def == null or def.kind != DefsFactory3.KIND_FOUNDATION


## Der Zielstrahl trifft die Oberkante eines Fundaments der Ebene [param l]: die Ebene folgt ihr
## (Fabrik-Umbau 2.1 Punkt 6); ohne Fundament unter dem Fadenkreuz fällt sie auf das Gelände.
func auto_level(l: int) -> void:
	if not wants_auto_level():
		return
	var next: int = clampi(l, 0, max_level())
	if next != lvl:
		lvl = next
		_retarget()


# --- Mausrad und Modifikatoren ---------------------------------------------------------------


## Mausrad-Schritt [param step] (±1): während des Ziehens Reihenabstand bzw. Ebene des Bandziels,
## mit Strg Rezept bzw. Bandstufe, mit Umschalt die Ebene, sonst blättern. Gibt zurück, was sich
## änderte: "gap", "lvl_to", "recipe", "mk", "lvl" oder "item".
func wheel(step: int, ctrl: bool, shift: bool) -> String:
	var def: DefsFactory3.PartDef = session.defs.factory3.part(current_type())
	var changed: String = ""
	if dragging and def != null:
		changed = _wheel_drag(def, step)
	elif ctrl and def != null and (def.is_belt() or def.is_machine()):
		if def.is_belt():
			_cycle_mk(step)
			changed = "mk"
		else:
			_cycle_recipe(def, step)
			changed = "recipe"
	elif shift:
		lvl = clampi(lvl + step, 0, max_level())
		lvl_auto = false
		_retarget()
		changed = "lvl"
	else:
		scroll(step)
		changed = "item"
	return changed


## Rad während des Ziehens: Ebene des Bandziels bzw. Reihenabstand ("" bei Fundament-Flächen).
func _wheel_drag(def: DefsFactory3.PartDef, step: int) -> String:
	var changed: String = ""
	if def.is_belt():
		lvl_delta = clampi(lvl_delta + step, -anchor.z, max_level() - anchor.z)
		changed = "lvl_to"
	elif def.kind != DefsFactory3.KIND_FOUNDATION:
		gap = clampi(gap + step, 0, MAX_GAP)
		changed = "gap"
	_touch()
	return changed


func _cycle_mk(step: int) -> void:
	var best: int = FactoryUnlocks.best_belt_mk(session.defs, session.state)
	var cur: int = mk if mk > 0 else best
	mk = clampi(cur + step, 1, best)
	_touch()


func _cycle_recipe(def: DefsFactory3.PartDef, step: int) -> void:
	var open: Array[String] = open_recipes(def.id)
	if open.is_empty():
		return
	var at: int = maxi(open.find(recipe), 0) if recipe != "" else 0
	recipe = open[posmod(at + step, open.size())]
	_touch()


## IDs der freigeschalteten Rezepte der Maschine [param machine].
func open_recipes(machine: String) -> Array[String]:
	var out: Array[String] = []
	var ok: Callable = FactoryUnlocks.recipe_check(session.defs, session.state)
	for r: DefsFactory3.RecipeDef in session.defs.factory3.recipes_for(machine):
		if ok.call(r.id):
			out.append(r.id)
	return out


## Strg beim Band-Ziehen: Auto-Weg → L-Pfad erst x → erst z → Auto-Weg.
func toggle_corner() -> bool:
	if not dragging:
		return false
	corner = (corner + 1) % 3 if corner != FactoryBuild.CORNER_AUTO else 0
	_touch()
	return true


# --- Zielfeld und Vorschau -------------------------------------------------------------------


## Zielfeld des Fadenkreuzes (Ebene aus der Auswahl, [param at_lvl] ≥ 0 überstimmt sie, z. B. für
## ein Teil im Fadenkreuz beim Abriss). Gibt true zurück, wenn sich etwas änderte.
func set_aim(cx: int, cz: int, at_lvl: int = -1) -> bool:
	var next: Vector3i = Vector3i(cx, cz, place_level() if at_lvl < 0 else at_lvl)
	if has_aim and next == aim:
		return false
	if not has_aim or Vector2i(next.x, next.y) != Vector2i(aim.x, aim.y):
		rot_manual = false
	aim = next
	has_aim = true
	_touch()
	return true


func clear_aim() -> void:
	has_aim = false
	preview = BuildPreview.Result.new()
	_touch()


func _retarget() -> void:
	if has_aim:
		aim = Vector3i(aim.x, aim.y, place_level())
	_touch()


func _touch() -> void:
	_dirty = true


## Vorschau neu rechnen, wenn sich Ziel, Auswahl, Werk oder Kapital geändert haben.
func refresh() -> BuildPreview.Result:
	if session == null or not has_aim:
		return preview
	var w: FactoryWorks = works()
	if not _dirty and _sig_of(w) == _sig:
		return preview
	_dirty = false
	preview = _compute(w)
	_sig = _sig_of(w)
	return preview


## Schlüssel der Vorschau: Werk-Stand und ob das Kapital für den Ghost reicht. Das Kapital selbst
## steht nicht darin: ein tickender Kontostand rechnete sonst fast jedes Bild neu (Befund R1-01);
## die Kosten stehen in [member BuildPreview.Result.price].
func _sig_of(w: FactoryWorks) -> String:
	return "%d|%d" % [w.map.rev, 1 if session.state.capital >= preview.price else 0]


func _compute(w: FactoryWorks) -> BuildPreview.Result:
	var a: Vector3i = anchor if dragging else aim
	var a2: Vector2i = Vector2i(a.x, a.y)
	var b2: Vector2i = Vector2i(aim.x, aim.y)
	if mode == Mode.DEMOLISH:
		return BuildPreview.demolish(session, w, a2, b2, aim.z)
	if mode == Mode.COPY:
		var slot: int = free_slot()
		return BuildPreview.copy(session, w, a2, b2, aim.z, slot, _slot_name(slot))
	return _compute_place(w)


## Vorschau im Setzen-Modus: Blaupause, Band, Reihe, Fläche oder einzelnes Teil.
func _compute_place(w: FactoryWorks) -> BuildPreview.Result:
	var type: String = current_type()
	var def: DefsFactory3.PartDef = session.defs.factory3.part(type)
	var slot_no: int = BuildPalette.slot_of(type)
	var out: BuildPreview.Result = BuildPreview.Result.new()
	if BuildPreviewGround.is_ground_tool(type):
		var from: Vector3i = anchor if dragging else aim
		return BuildPreviewGround.preview(
			session, w, type, Vector2i(from.x, from.y), Vector2i(aim.x, aim.y)
		)
	if slot_no >= 0:
		out = BuildPreview.paste(session, w, slot_no, _paste_origin(w, slot_no), rot)
	elif def == null:
		return out
	elif def.is_belt() and not dragging:
		out = BuildPreview.belt_start(session, w, aim, mk, rot)
	elif dragging and def.is_belt():
		var to: Vector3i = Vector3i(aim.x, aim.y, anchor.z + lvl_delta)
		# Ohne Zug (Klick auf ein Feld) gilt die Drehung des Spielers, sonst die Pfadrichtung.
		var stay: bool = to == anchor
		out = BuildPreview.belt(
			session, w, anchor, to, mk, corner, rot if stay else -1, rot if stay else -1
		)
	elif dragging and aim != anchor and def.kind == DefsFactory3.KIND_FOUNDATION:
		out = BuildPreview.area(session, w, type, anchor, aim)
	elif dragging and aim != anchor:
		out = BuildPreview.row(session, w, type, anchor, aim, rot, gap, recipe)
	else:
		out = BuildPreview.place(session, w, type, aim, rot, recipe, mk, not rot_manual)
	return out


## Kleinste Zelle für das Einsetzen: die Blaupause wird am Zielfeld zentriert.
func _paste_origin(w: FactoryWorks, slot: int) -> Vector3i:
	var bp: FactoryBlueprint = w.book.get_slot(slot)
	if bp == null:
		return aim
	var turned: FactoryBlueprint = bp.rotated(session.defs.factory3, rot)
	return Vector3i(
		aim.x - floori(float(turned.w) * 0.5), aim.y - floori(float(turned.h) * 0.5), aim.z
	)


## Erster freier Blaupausen-Platz (−1 = alle belegt).
func free_slot() -> int:
	var book: FactoryBlueprint.Book = works().book
	for i: int in FactoryBlueprint.SLOTS:
		if book.get_slot(i) == null:
			return i
	return -1


func _slot_name(slot: int) -> String:
	if bp_name.is_valid():
		return str(bp_name.call(slot))
	return "Blueprint %d" % (slot + 1)


# --- Klicken und Ziehen ----------------------------------------------------------------------


## Linke Maustaste gedrückt: beginnt einen Zug (beim Band: setzt den Anfang; steht der Anfang
## schon, setzt der Klick das Ende); ein Blaupausen-Ghost wirkt sofort (dann das Ergebnis des
## Einsetzens, sonst null).
func press() -> CommandResult:
	if not has_aim:
		return null
	refresh()
	if _is_paste():
		return _commit_preview()
	if belt_armed:
		return _finish_belt()
	if _is_belt():
		if preview.kind == BuildPreview.KIND_BELT_START and not preview.ok:
			var fail: CommandResult = CommandResult.fail(preview.reason)
			fail.data = {"cx": preview.cell.x, "cz": preview.cell.y, "lvl": preview.cell.z}
			last = fail
			return fail
	dragging = true
	anchor = aim
	lvl_delta = 0
	_touch()
	return null


## Linke Maustaste losgelassen: setzt, zieht oder reißt ab. Gibt das Ergebnis des letzten
## gesendeten Befehls zurück (bei einer Ablehnung vor dem Senden eines mit dem Grund der
## Vorschau); null, wenn nichts zu tun war. Bänder: ein Loslassen auf dem Anfangsfeld lässt den
## Anfang stehen (Klick → Klick), nach einem Zug zu einem anderen Feld setzt es das Band.
func release() -> CommandResult:
	if not dragging:
		return null
	refresh()
	if belt_armed:
		return null
	if _is_belt() and aim == anchor:
		belt_armed = true
		_touch()
		return null
	dragging = false
	var res: CommandResult = _commit_preview()
	if mode == Mode.COPY:
		mode = Mode.PLACE
	lvl_delta = 0
	_touch()
	return res


## Zweiter Klick: das Band vom Anfang bis zum Zielfeld setzen. Bei einer Ablehnung bleibt der
## Anfang stehen (der Spieler zielt neu oder bricht mit Rechtsklick ab).
func _finish_belt() -> CommandResult:
	refresh()
	var res: CommandResult = _commit_preview()
	if res == null or res.ok:
		_reset_drag()
		_touch()
	return res


func cancel() -> void:
	_reset_drag()
	_touch()


func _reset_drag() -> void:
	dragging = false
	belt_armed = false
	lvl_delta = 0


func _is_paste() -> bool:
	return mode == Mode.PLACE and BuildPalette.slot_of(current_type()) >= 0


func _is_belt() -> bool:
	if mode != Mode.PLACE:
		return false
	var def: DefsFactory3.PartDef = session.defs.factory3.part(current_type())
	return def != null and def.is_belt()


## Schickt die Befehle der Vorschau ab; merkt sich Ergebnis und Undo-Gruppe.
func _commit_preview() -> CommandResult:
	var p: BuildPreview.Result = preview
	if p.kind == BuildPreview.KIND_NONE:
		return null
	if not p.ok:
		var fail: CommandResult = CommandResult.fail(p.reason)
		fail.data = {"cx": p.cell.x, "cz": p.cell.y, "lvl": p.cell.z}
		last = fail
		var e: BuildPalette.Entry = current()
		last_unlock = ""
		if p.reason == FactoryMap.LOCKED:
			last_unlock = p.unlock_id if p.unlock_id != "" else (e.unlock_id if e != null else "")
		return fail
	var made: int = 0
	var res: CommandResult = null
	for cmd: Dictionary in p.commands:
		res = submit.call(cmd)
		last = res
		if not res.ok:
			break
		if (res.data.get("placed", 0) as int) > 0 or (res.data.get("removed", 0) as int) > 0:
			made += 1
	if res != null and not res.ok and made > 0 and p.commands.size() > 1:
		# Eine Aktion aus mehreren Befehlen gilt ganz oder gar nicht: Teilschritte zurücknehmen.
		var failed: CommandResult = res
		submit.call(GameCommand.factory_undo(made))
		last = failed
		made = 0
	if made > 0:
		undo_groups.append(made)
		_trim_undo()
	if res != null and res.ok and p.kind == BuildPreview.KIND_COPY:
		mode = Mode.PLACE
		select_type(BuildPalette.BP_PREFIX + str(p.slot))
	return res


func _trim_undo() -> void:
	var total: int = 0
	for n: int in undo_groups:
		total += n
	while total > UNDO_DEPTH and not undo_groups.is_empty():
		total -= undo_groups[0]
		undo_groups.remove_at(0)


# --- Modi und Undo ---------------------------------------------------------------------------


## X und Rechtsklick: Abriss-Modus an/aus.
func toggle_demolish() -> void:
	mode = Mode.PLACE if mode == Mode.DEMOLISH else Mode.DEMOLISH
	_reset_drag()
	_touch()


## Strg+C: Rechteck für eine Blaupause ziehen (nur mit dem Knoten „Blaupausen“).
func begin_copy() -> bool:
	if not FactoryUnlocks.of(session.defs, session.state).has(FactoryBuildRun.BLUEPRINTS_NODE):
		last = CommandResult.fail(FactoryMap.LOCKED)
		last_unlock = BuildPalette.BLUEPRINTS_NODE
		return false
	mode = Mode.COPY
	_reset_drag()
	_touch()
	return true


## Strg+V: eine Blaupause wählen (die zuletzt gewählte, sonst die erste); false ohne Blaupause.
func begin_paste() -> bool:
	if not FactoryUnlocks.of(session.defs, session.state).has(FactoryBuildRun.BLUEPRINTS_NODE):
		last = CommandResult.fail(FactoryMap.LOCKED)
		last_unlock = BuildPalette.BLUEPRINTS_NODE
		return false
	mode = Mode.PLACE
	_reset_drag()
	_touch()
	var list: Array[BuildPalette.Entry] = BuildPalette.entries(
		session.defs, session.state, works(), BuildPalette.CAT_BLUEPRINTS
	)
	if list.is_empty():
		last = CommandResult.fail(FactoryBlueprint.EMPTY)
		return false
	if not _type.begins_with(BuildPalette.BP_PREFIX) or BuildPalette.index_of(list, _type) < 0:
		select_type(list[0].type)
	return true


## Strg+Z: die letzte Aktion rückgängig (die Zahl ihrer Bau-Befehle; ohne Merkzettel einer).
func undo() -> CommandResult:
	var n: int = undo_groups.back() if not undo_groups.is_empty() else 1
	var res: CommandResult = submit.call(GameCommand.factory_undo(n))
	last = res
	if res.ok and (res.data.get("undone", 0) as int) >= n:
		if not undo_groups.is_empty():
			undo_groups.pop_back()
	else:
		undo_groups.clear()
	_touch()
	return res
