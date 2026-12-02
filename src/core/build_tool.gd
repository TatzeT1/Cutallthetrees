class_name BuildTool
extends RefCounted
## Zustand und Regeln des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2 bis 7.7), ohne
## Nodes: gewählte Hotbar-Gruppe und Teil, Drehung, Ebene, Ecke des L-Pfads, Reihenabstand,
## Ziehen (Anker), Modus (Setzen, Abriss, Blaupause aufnehmen), die Vorschau ([BuildPreview]) und
## das Abschicken der Befehle samt Gruppen für Strg+Z. Die Welt-Schicht ([BuildMode]) füttert
## das Zielfeld des Fadenkreuzes und die Eingaben; Befehle gehen über [member submit]
## (Spiel: [method GameManager.submit]).
##
## Zielfeld: [member aim] = (cx, cz, Ebene). Ein Klick ohne Ziehen setzt ein Teil, ein Zug
## (Halten, Fadenkreuz zu einem anderen Feld) zieht ein Band als Pfad, eine Reihe Maschinen oder
## eine Fundament-Fläche; im Abriss-Modus reißt ein Klick ein Teil ab und ein Zug ein Rechteck.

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
var group: int = 0
var picks: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var rot: int = 0
## true nach R: der Ghost dreht sich nicht mehr von selbst auf Gegenstellen, bis das Feld wechselt.
var rot_manual: bool = false
var lvl: int = 0
var corner: int = 0
var gap: int = 0
## Bandstufe (0 = höchste freie) und Rezept ("" = erstes freies).
var mk: int = 0
var recipe: String = ""
var aim: Vector3i = Vector3i.ZERO
var has_aim: bool = false
var dragging: bool = false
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

var _dirty: bool = true
var _sig: String = ""
var _entries: Array[BuildPalette.Entry] = []
var _entries_key: String = ""


func setup(s: GameSession, submit_fn: Callable) -> void:
	session = s
	submit = submit_fn


# --- Auswahl ---------------------------------------------------------------------------------


func works() -> FactoryWorks:
	return FactoryWorks.ensure(session.defs, session.state)


## Einträge der gewählten Gruppe; neu gebaut nur, wenn sich Gruppe, Bestand, Freischaltung oder
## Blaupausen-Buch ändern (die Auswahl fragt sie in jedem Bild).
func entries() -> Array[BuildPalette.Entry]:
	var w: FactoryWorks = works()
	var key: String = (
		"%d|%d|%d|%d|%d|%d"
		% [
			group,
			w.map.rev,
			session.state.upgrades.size(),
			session.state.refinement_level,
			w.book.count(),
			session.state.get_instance_id()
		]
	)
	if key != _entries_key:
		_entries_key = key
		_entries = BuildPalette.entries(session.defs, session.state, w, group)
	return _entries


## Gewählter Eintrag der Gruppe (null, wenn die Gruppe leer ist).
func current() -> BuildPalette.Entry:
	var list: Array[BuildPalette.Entry] = entries()
	if list.is_empty():
		return null
	return list[clampi(picks[group], 0, list.size() - 1)]


func current_type() -> String:
	var e: BuildPalette.Entry = current()
	return e.type if e != null else ""


## Taste 1 … 9: Gruppe wählen; dieselbe Gruppe nochmal = nächstes Teil.
func select_group(g: int) -> void:
	if g < 0 or g >= BuildPalette.group_count():
		return
	if g == group and mode == Mode.PLACE:
		scroll(1)
		return
	group = g
	mode = Mode.PLACE
	_reset_drag()
	_touch()


## Mausrad: in der Gruppe blättern.
func scroll(step: int) -> void:
	var n: int = entries().size()
	if n <= 0:
		return
	picks[group] = posmod(picks[group] + step, n)
	recipe = ""
	_touch()


## Wählt den Eintrag [param type] (Pipette); false, wenn er in keiner Gruppe steht.
func select_type(type: String) -> bool:
	var g: int = BuildPalette.group_of(type)
	if g < 0:
		return false
	var key: String = "belt" if g == 0 and type.begins_with("belt") or type == "bridge" else type
	group = g
	var i: int = BuildPalette.index_of(entries(), key)
	if i < 0:
		return false
	picks[g] = i
	mode = Mode.PLACE
	_touch()
	return true


## Q: Typ, Drehung, Rezept und Bandstufe von [param p] übernehmen.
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


## Strg beim Band-Ziehen: die andere Ecke des L-Pfads.
func toggle_corner() -> bool:
	if not dragging:
		return false
	corner = 1 - corner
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
	var sig: String = "%d|%d" % [w.map.rev, int(session.state.capital)]
	if not _dirty and sig == _sig:
		return preview
	_dirty = false
	_sig = sig
	preview = _compute(w)
	return preview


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


## Linke Maustaste gedrückt: beginnt einen Zug; ein Blaupausen-Ghost wirkt sofort (dann das
## Ergebnis des Einsetzens, sonst null).
func press() -> CommandResult:
	if not has_aim:
		return null
	refresh()
	if _is_paste():
		return _commit_preview()
	dragging = true
	anchor = aim
	lvl_delta = 0
	_touch()
	return null


## Linke Maustaste losgelassen: setzt, zieht oder reißt ab. Gibt das Ergebnis des letzten
## gesendeten Befehls zurück (bei einer Ablehnung vor dem Senden eines mit dem Grund der
## Vorschau); null, wenn nichts zu tun war.
func release() -> CommandResult:
	if not dragging:
		return null
	refresh()
	dragging = false
	var res: CommandResult = _commit_preview()
	if mode == Mode.COPY:
		mode = Mode.PLACE
	lvl_delta = 0
	_touch()
	return res


func cancel() -> void:
	_reset_drag()
	_touch()


func _reset_drag() -> void:
	dragging = false
	lvl_delta = 0


func _is_paste() -> bool:
	return mode == Mode.PLACE and BuildPalette.slot_of(current_type()) >= 0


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
		last_unlock = e.unlock_id if e != null and p.reason == FactoryMap.LOCKED else ""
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


## Strg+V: zur Gruppe „Blaupausen“ wechseln (zuletzt gewählter Platz); false ohne Blaupause.
func begin_paste() -> bool:
	if not FactoryUnlocks.of(session.defs, session.state).has(FactoryBuildRun.BLUEPRINTS_NODE):
		last = CommandResult.fail(FactoryMap.LOCKED)
		last_unlock = BuildPalette.BLUEPRINTS_NODE
		return false
	group = BuildPalette.GROUP_BLUEPRINTS
	mode = Mode.PLACE
	_reset_drag()
	_touch()
	if entries().is_empty():
		last = CommandResult.fail(FactoryBlueprint.EMPTY)
		return false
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
