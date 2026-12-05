class_name BaseStations
extends Node3D
## Feste Stationen der Basis (Paket B9, `docs/PLAN_BASIS.md` 5.1 B9): Kartentisch, Werkzeugstand,
## Gym-Ecke und Teleporter-Station. Die Lagen kommen aus den festen Teilen des Start-Raums
## ([BaseLayout]); jede Station ist ein eigener Knoten in eigener Datei. Diese Klasse stellt sie
## auf, prüft den Blick des Spielers (Fadenkreuz) und führt die Taste E aus: Kartentisch und
## Werkzeugstand melden sich per Signal (die Fenster liegen in der Oberfläche), am Gym-Gerät
## beginnt die Einheit ([GymControl]). Der Hinweis neben dem Fadenkreuz kommt aus [Interaction].

## E am Kartentisch bzw. Werkzeugstand: das Fenster soll aufgehen (Hauptszene).
signal map_requested
signal shop_requested
## Kurze Meldung ohne Taste (Übersetzungs-Key), z. B. „Ohne Gym-Abo …“.
signal notice(key: String)

## Abstand der Blickprüfung (s) und so weit (m) sieht der Blick eine Station.
const PROBE_INTERVAL: float = 0.05
const REACH_VIEW: float = 7.0
## Name-Key je Station (Kartentisch, Werkzeugstand, Teleporter).
const NAME_KEYS: Dictionary[String, String] = {
	BaseLayout.MAP_TABLE: "BASE_MAP_TABLE_NAME",
	BaseLayout.TOOL_STAND: "BASE_TOOL_STAND_NAME",
	BaseLayout.TELEPORTER: "BASE_TELEPORTER_NAME",
}
## Abstand (m) des Ankunftsplatzes vor dem Teleporter-Feld.
const ARRIVAL_DIST: float = 3.4
## Fallback-Größe der Platzhalter (m) ohne Modell.
const FALLBACK_TABLE: Vector3 = Vector3(2.2, 1.0, 1.4)
const FALLBACK_STAND: Vector3 = Vector3(3.0, 2.2, 2.0)

var def: DefsBase.BaseDef = null
var map_table: BaseProp = null
var tool_stand: BaseProp = null
var teleporter: TeleporterStation = null
var gym: GymStation = null
## Angeschauter Kandidat und Hinweis (Stand der letzten Prüfung).
var target: Interaction.Target = Interaction.Target.new()
var prompt: Interaction.Prompt = Interaction.Prompt.new()
## Ankunftsplatz vor dem Teleporter (Basis-Koordinaten) und Blickrichtung (rad) dorthin.
var arrival_pos: Vector2 = Vector2.ZERO
var arrival_yaw: float = 0.0

var _base: BaseWorld = null
var _rig: PlayerRig = null
var _probe_acc: float = 0.0


## Stellt alle Stationen auf. [param p_walls] bekommt ihre Hindernisse.
func setup(p_base: BaseWorld, p_def: DefsBase.BaseDef, p_walls: PackedFloat32Array) -> void:
	name = "BaseStations"
	_base = p_base
	_rig = p_base.rig
	def = p_def
	var stage: int = 1
	if GameManager.is_running():
		stage = GameManager.session.state.base.stage
	var look: String = BaseModels.look_id(stage)
	map_table = _prop(BaseLayout.MAP_TABLE, "map_table_" + look, FALLBACK_TABLE, p_walls)
	tool_stand = _prop(BaseLayout.TOOL_STAND, "tool_stand_base", FALLBACK_STAND, p_walls)
	if BaseLayout.has(def, BaseLayout.TELEPORTER):
		var at: Vector2 = BaseLayout.center(def, BaseLayout.TELEPORTER)
		var yaw: float = _yaw_to_room(at)
		teleporter = TeleporterStation.new()
		add_child(teleporter)
		teleporter.build(at, BaseWorld.PAD_RADIUS, look, yaw)
		var fwd: Vector2 = Vector2(-sin(yaw), -cos(yaw))
		arrival_pos = at + fwd * ARRIVAL_DIST
		arrival_yaw = yaw
	if BaseLayout.has(def, BaseLayout.GYM):
		gym = GymStation.new()
		add_child(gym)
		gym.build(
			BaseLayout.rect_m(def, BaseLayout.GYM), look, p_walls, _base, _rig, _base.report_body
		)
		gym.control.notice.connect(func(key: String) -> void: notice.emit(key))


## Abschied: eine laufende Gym-Einheit endet (Szene wird freigegeben).
func leave() -> void:
	if gym != null and gym.control.using():
		gym.control.stop()


## Läuft gerade eine Einheit am Gym-Gerät?
func gym_using() -> bool:
	return gym != null and gym.control.using()


func _process(delta: float) -> void:
	_probe_acc += delta
	if _probe_acc >= PROBE_INTERVAL:
		_probe_acc = 0.0
		probe()
	if teleporter != null:
		teleporter.set_charge(_base.pad_charge())


# --- Blick ----------------------------------------------------------------------------------


## Kandidat und Hinweis neu bestimmen.
func probe() -> void:
	target = find_target()
	var p: Interaction.Prompt = Interaction.Prompt.new()
	if GameManager.is_running() and _base.input_enabled and not GameManager.session.is_finished():
		var s: GameSession = GameManager.session
		var me: PlayerState = s.state.player(GameManager.local_player())
		p = Interaction.resolve(s.defs, s.eco, s.concession(), s.state, me, target)
	if not p.same_as(prompt):
		prompt = p


## Die nächste Station auf dem Blickstrahl (keine, solange die Eingabe aus ist oder geübt wird).
func find_target() -> Interaction.Target:
	var none: Interaction.Target = Interaction.Target.new()
	if not GameManager.is_running() or not _base.input_enabled or gym_using():
		return none
	var r: Array[Vector3] = _rig.ray(_rig.aim_screen_position())
	var from: Vector3 = r[0]
	var dir: Vector3 = r[1].normalized()
	var cands: Array[Interaction.Target] = []
	_station_target(map_table, BaseLayout.MAP_TABLE, from, dir, cands)
	_station_target(tool_stand, BaseLayout.TOOL_STAND, from, dir, cands)
	_station_target(teleporter, BaseLayout.TELEPORTER, from, dir, cands)
	if gym != null:
		var gt: Interaction.Target = gym.control.target_at(from, dir)
		if gt != null:
			cands.append(gt)
	return Interaction.nearest(cands)


func _station_target(
	node: Node3D, id: String, from: Vector3, dir: Vector3, cands: Array[Interaction.Target]
) -> void:
	if node == null:
		return
	var t: float = -1.0
	if node is BaseProp:
		t = (node as BaseProp).ray_hit(from, dir, REACH_VIEW)
	elif node is TeleporterStation:
		t = (node as TeleporterStation).ray_hit(from, dir, REACH_VIEW)
	if t < 0.0:
		return
	var c: Interaction.Target = Interaction.Target.of(Interaction.Kind.BASE_STATION, t)
	c.id = id
	c.name_key = NAME_KEYS.get(id, "")
	if id == BaseLayout.TELEPORTER and GameManager.is_running():
		var st: GameState = GameManager.session.state
		var w: DefsWorlds.WorldEntry = GameManager.session.defs.get_world(
			MapTable.destination(st, _base.destination)
		)
		c.status_key = w.name_key if w != null else ""
	cands.append(c)


# --- Taste E --------------------------------------------------------------------------------


## E gedrückt: Aktion des Hinweises (Fenster öffnen, Gerät benutzen); an einem Gerät beendet E die
## Einheit. true, wenn etwas geschah.
func press() -> bool:
	if gym_using():
		gym.control.stop(true)
		return true
	if not GameManager.is_running() or GameManager.session.is_finished():
		return false
	# Frische Körperlage für die Nähe-Prüfungen des Kerns (Laden), dann der Hinweis.
	_base.report_body()
	probe()
	var ok: bool = false
	match prompt.action:
		Interaction.Action.MAP_OPEN:
			map_requested.emit()
			ok = true
		Interaction.Action.SHOP_OPEN:
			shop_requested.emit()
			ok = true
		Interaction.Action.GYM_USE:
			ok = gym.control.start(target.id)
			probe()
	return ok


func _unhandled_input(event: InputEvent) -> void:
	if not _base.input_enabled and not gym_using():
		return
	if InputMap.has_action("interact") and event.is_action_pressed("interact", false, true):
		if press():
			get_viewport().set_input_as_handled()


# --- Aufstellen -----------------------------------------------------------------------------


func _prop(id: String, model: String, fallback: Vector3, walls: PackedFloat32Array) -> BaseProp:
	if not BaseLayout.has(def, id):
		return null
	var at: Vector2 = BaseLayout.center(def, id)
	var prop: BaseProp = BaseProp.new()
	add_child(prop)
	prop.build(id, model, at, _yaw_to_room(at), fallback, walls)
	return prop


## Drehung (rad), mit der die Front (−Z) eines Modells an [param at] zur Raummitte zeigt.
func _yaw_to_room(at: Vector2) -> float:
	var d: Vector2 = -at
	if d.length() < 0.01:
		return 0.0
	return atan2(-d.x, -d.y)
