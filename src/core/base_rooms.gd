class_name BaseRooms
extends RefCounted
## Räume der Basis und ihr Bauraster (Paket B4, `docs/PLAN_BASIS.md` 4.4). Reine Funktionen auf
## den Daten ([DefsBase.BaseDef]) und der Liste der freigeschalteten Räume ([member
## BaseState.rooms]); keine Nodes, kein eigener Zustand.
##
## Bauland ist ein Feld, das in einem freigeschalteten Raum liegt und von keinem festen Teil
## (Schacht, Teleporter, Kartentisch ...) belegt wird, oder ein Türfeld, dessen beide Räume offen
## sind. Die Wand dazwischen ist nie Bauland. Auf Türfeldern erlaubt [method FactoryMap.can_place]
## nur gerade Bänder in Durchgangsrichtung ([method door_axis]). Die Deckenhöhe ([method
## ceiling_cm]) begrenzt Plattformen und Teile nach oben.

const NO_SUCH_ROOM: String = "no_such_room"
const ALREADY_OPEN: String = "already_open"
const REQUIRES_ROOM: String = "requires_room"
const TOO_EXPENSIVE: String = "too_expensive"
const MAX_STAGE: String = "max_stage"
const NO_BASE: String = "no_base"


## Raum im Erdgeschoss, dessen Rechteck das Feld (cx, cz) enthält, oder null (auch bei gesperrten
## Räumen). Räume darüber ([member DefsBase.RoomDef.storey] > 0) gelten hier nicht.
static func room_at(def: DefsBase.BaseDef, cx: int, cz: int) -> DefsBase.RoomDef:
	var c: Vector2i = Vector2i(cx, cz)
	for r: DefsBase.RoomDef in def.rooms:
		if r.storey == 0 and r.rect.has_point(c):
			return r
	return null


## Freigeschalteter Raum, der das Feld enthält, oder null.
static func open_room_at(
	def: DefsBase.BaseDef, unlocked: PackedStringArray, cx: int, cz: int
) -> DefsBase.RoomDef:
	var r: DefsBase.RoomDef = room_at(def, cx, cz)
	return r if r != null and unlocked.has(r.id) else null


## Steht [param p] (Basis-Meter) mindestens [param margin] m innerhalb eines freigeschalteten
## Raums? Gespeicherte Lagen aus alten Ständen (Ursprung 0/0 = Hallenecke, Weltkoordinaten)
## fallen hier durch; die Basis nimmt dann den Ankunftsplatz.
static func spawn_ok(
	def: DefsBase.BaseDef, unlocked: PackedStringArray, p: Vector2, margin: float
) -> bool:
	if not p.is_finite():
		return false
	var c: Vector2i = FactoryWorks.cell_at(p.x, p.y)
	var r: DefsBase.RoomDef = open_room_at(def, unlocked, c.x, c.y)
	if r == null:
		return false
	var w: Rect2 = FactoryWorks.rect_world(r.rect.position.x, r.rect.position.y, r.rect.size)
	return w.grow(-margin).has_point(p)


## Tür, zu der das Feld gehört (offen oder nicht), oder null.
static func door_at(def: DefsBase.BaseDef, cx: int, cz: int) -> DefsBase.DoorDef:
	var c: Vector2i = Vector2i(cx, cz)
	for o: DefsBase.DoorDef in def.doors:
		if o.cells.has(c):
			return o
	return null


## true, wenn beide Räume der Tür freigeschaltet sind.
static func door_open(door: DefsBase.DoorDef, unlocked: PackedStringArray) -> bool:
	return unlocked.has(door.room_a) and unlocked.has(door.room_b)


## Durchgangsrichtung, wenn das Feld ein offenes Türfeld ist; sonst [constant Vector2i.ZERO].
static func door_axis(
	def: DefsBase.BaseDef, unlocked: PackedStringArray, cx: int, cz: int
) -> Vector2i:
	var o: DefsBase.DoorDef = door_at(def, cx, cz)
	return o.axis if o != null and door_open(o, unlocked) else Vector2i.ZERO


## true, wenn ein festes Teil (Schacht, Teleporter ...) das Feld belegt.
static func on_fixed(def: DefsBase.BaseDef, cx: int, cz: int) -> bool:
	var c: Vector2i = Vector2i(cx, cz)
	for r: DefsBase.RoomDef in def.rooms:
		if r.storey != 0 or not r.rect.has_point(c):
			continue
		for f: DefsBase.FixedDef in r.fixed:
			if f.rect.has_point(c):
				return true
		return false
	return false


## true, wenn auf dem Feld gebaut werden darf (Raum offen und frei von festen Teilen, oder offenes
## Türfeld). Die Art des Teils prüft [method FactoryMap.can_place].
static func buildable(def: DefsBase.BaseDef, unlocked: PackedStringArray, cx: int, cz: int) -> bool:
	var r: DefsBase.RoomDef = open_room_at(def, unlocked, cx, cz)
	if r != null:
		return not on_fixed(def, cx, cz)
	return door_axis(def, unlocked, cx, cz) != Vector2i.ZERO


## Deckenhöhe (cm) über dem Feld: die des Raums, auf Türfeldern die niedrigere der beiden Räume;
## 0 außerhalb aller Räume.
static func ceiling_cm(def: DefsBase.BaseDef, cx: int, cz: int) -> int:
	var r: DefsBase.RoomDef = room_at(def, cx, cz)
	if r != null:
		return r.height_cm
	var o: DefsBase.DoorDef = door_at(def, cx, cz)
	if o == null:
		return 0
	var a: DefsBase.RoomDef = def.room(o.room_a)
	var b: DefsBase.RoomDef = def.room(o.room_b)
	return mini(a.height_cm, b.height_cm) if a != null and b != null else 0


## Alle Türfelder (Felder in der Wand), auch geschlossener Türen.
static func door_cells(def: DefsBase.BaseDef) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for o: DefsBase.DoorDef in def.doors:
		out.append_array(o.cells)
	return out


## Höchste Plattform-Ebene, deren Oberkante samt Kopffreiheit unter die Decke des Raums
## [param room] passt (0 = nur Boden), bei den Ebenenhöhen von [param fd].
static func max_level_under(fd: DefsFactory3.Factory3Def, room: DefsBase.RoomDef) -> int:
	var best: int = 0
	for lvl: int in range(1, fd.max_level + 1):
		if fd.level_height_cm(lvl) + FactoryStack.CLEAR_CM <= room.height_cm:
			best = lvl
	return best


# --- Freischalten ----------------------------------------------------------------------------


## Grund, warum Raum [param id] nicht freigeschaltet werden kann ("" = geht).
static func unlock_problem(defs: Defs, state: GameState, id: String) -> String:
	var r: DefsBase.RoomDef = defs.base.room(id)
	if r == null:
		return NO_SUCH_ROOM
	if state.base.rooms.has(id):
		return ALREADY_OPEN
	for req: String in r.requires:
		if not state.base.rooms.has(req):
			return REQUIRES_ROOM
	if state.capital < r.price:
		return TOO_EXPENSIVE
	return ""


## Schaltet Raum [param id] frei und bucht den Preis; "" bei Erfolg, sonst der Grund.
static func unlock(defs: Defs, state: GameState, id: String, data: Dictionary) -> String:
	var why: String = unlock_problem(defs, state, id)
	if why != "":
		return why
	var price: float = defs.base.room(id).price
	state.capital -= price
	state.base.rooms.append(id)
	data["room"] = id
	data["price"] = price
	return ""


## Grund, warum die nächste Ausbaustufe nicht gekauft werden kann ("" = geht).
static func stage_problem(defs: Defs, state: GameState) -> String:
	var next: DefsBase.StageDef = defs.base.stage(state.base.stage + 1)
	if next == null:
		return MAX_STAGE
	for req: String in next.requires_rooms:
		if not state.base.rooms.has(req):
			return REQUIRES_ROOM
	if state.capital < next.price:
		return TOO_EXPENSIVE
	return ""


## Kauft die nächste Ausbaustufe (Optik); "" bei Erfolg, sonst der Grund.
static func stage_up(defs: Defs, state: GameState, data: Dictionary) -> String:
	var why: String = stage_problem(defs, state)
	if why != "":
		return why
	var next: DefsBase.StageDef = defs.base.stage(state.base.stage + 1)
	state.capital -= next.price
	state.base.stage += 1
	data["stage"] = state.base.stage
	data["price"] = next.price
	return ""


## Führt einen Ausbau-Befehl der Basis aus (`room_unlock`, `base_stage_up`, `tube_upgrade`);
## "" bei Erfolg, sonst der Grund. [param data] bekommt die Nutzdaten für das Ereignis.
static func run_build(
	defs: Defs, state: GameState, type: String, cmd: Dictionary, data: Dictionary
) -> String:
	if type == GameCommand.ROOM_UNLOCK:
		return unlock(defs, state, GameCommand.arg_str(cmd, "room"), data)
	if type == GameCommand.TUBE_UPGRADE:
		return TubeUpgrade.run(defs, state, data)
	return stage_up(defs, state, data)
